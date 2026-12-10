#!/usr/bin/env python3
"""Clean YouTube junk from downloaded filenames and rewrite manifests.

The yt-dlp output template is ``%(title)s.%(ext)s`` (plus playlist
indexes), so every downloaded file carries YouTube noise: ``[Official
Music Video]``, ``[4K Remaster]``, the video id ``[NdYWuo9OFAw]`` …
This module renames those files to a clean
``Artista feat. Colaborador - Canción.ext`` form:

* the *title tag* (cleaned with :func:`otterrip_core.query_clean.clean_title`)
  is preferred over the noisy file name;
* the *artist tag* is preferred over any artist embedded in the file name;
* collaborators are kept in the artist part (``A feat. B``) while the
  lyric search later uses only the primary artist;
* cover art / subtitle side-cars follow the audio file they belong to;
* the embedded title/artist tags are rewritten to the clean values so the
  lyrics engine searches with clean metadata;
* any JSON-line session manifest that references the old paths (keys
  ``filepath`` or ``file``) is rewritten too, so the verification / lyrics
  pipeline keeps working after the rename.

Note: a single ``Artista - Canción`` prefix is intentionally KEPT (that is
the desired final name).  Only a repeated artist prefix (``Artista -
Artista - Canción``, from YouTube Music) is removed — that happens inside
``clean_title``.
"""

from __future__ import annotations

import json
import os
import re
from pathlib import Path

from otterrip_core.query_clean import (
    _ARTIST_TOPIC_RE,
    _ARTIST_VEVO_RE,
    clean_artist_keep_collabs,
    clean_title,
    is_suspicious_artist,
    normalize_unicode,
    parse_filename_for_metadata,
    primary_artist,
    split_feat,
    strip_artist_from_title,
)

try:  # mutagen is optional: without it only the file name is cleaned.
    import mutagen
    from mutagen.flac import FLAC
    from mutagen.id3 import TIT2, TPE1
    from mutagen.mp3 import MP3
    from mutagen.mp4 import MP4

    HAS_MUTAGEN = True
except ImportError:  # pragma: no cover - exercised when mutagen is absent
    HAS_MUTAGEN = False


# Extensions eligible for renaming: audio files plus side-cars yt-dlp may
# leave behind (cover art, subtitles, converted lyrics).
AUDIO_EXTS = {".mp3", ".m4a", ".flac", ".webm", ".mkv", ".mp4", ".opus", ".ogg", ".wav"}
SIDECAR_EXTS = {".lrc", ".elrc", ".jpg", ".webp", ".png", ".vtt", ".srt", ".txt"}
ALLOWED_EXTS = AUDIO_EXTS | SIDECAR_EXTS

# Compound subtitle extensions: "<base>.<lang>.<container>", e.g. ".en.lrc",
# ".es.vtt", ".es-419.lrc".
_COMPOUND_EXT_RE = re.compile(
    r"^(?P<lang>[A-Za-z]{2}(?:[-_][A-Za-z0-9]{2,8})?)\.(?P<container>lrc|vtt|srt)$",
    re.IGNORECASE,
)

# Manifest JSON keys that hold a file path.
_PATH_KEYS = ("filepath", "file")


def _path_key(value: str) -> str:
    """Comparable path key (case-insensitive on Windows, absolute)."""
    return os.path.normcase(os.path.abspath(value))


# Windows reserved device names (a file called CON.mp3 is unusable).
_RESERVED_NAMES = {
    "con",
    "prn",
    "aux",
    "nul",
    *(f"com{i}" for i in range(1, 10)),
    *(f"lpt{i}" for i in range(1, 10)),
}

# Keep room for the extension + playlist directory under the classic
# 260-char MAX_PATH limit.
_MAX_STEM = 170
_INVALID_CHARS_RE = re.compile(r'[<>:"/\\|?*\x00-\x1f]')
_WS_RE = re.compile(r"\s+")
_LEADING_TRACK_RE = re.compile(r"^\s*\d{1,3}\s*[-–—.)]\s+(?=\S)")


def split_ext(name: str) -> tuple[str, str]:
    """Split a filename into (base, extension), honouring compound forms.

    Returns ("Song [Official]", ".en.lrc") for "Song [Official].en.lrc".
    """
    stem, ext = os.path.splitext(name)
    if ext and stem:
        inner_stem, inner_ext = os.path.splitext(stem)
        if inner_ext.startswith("."):
            compound = inner_ext + ext
            if _COMPOUND_EXT_RE.match(compound.lstrip(".")):
                return inner_stem, compound
    return stem, ext


def container_ext(ext: str) -> str:
    """Last container of a (possibly compound) extension.

    ".en.lrc" → ".lrc"; ".m4a" → ".m4a"; "" → "".
    """
    if not ext:
        return ""
    return "." + ext.lstrip(".").rsplit(".", 1)[-1]


def plan_name(base: str) -> str:
    """Return the cleaned base name (without extension) for a file stem."""
    if not base:
        return ""
    new_base = clean_title(base)
    return new_base.strip(" -–—_|.")


# ─── Tag reading / writing ─────────────────────────────────────────────────


def read_tags(path: Path) -> dict[str, str]:
    """Read title/artist/album tags from *path* (empty dict on failure)."""
    if not HAS_MUTAGEN:
        return {}
    try:
        audio = mutagen.File(str(path))
    except Exception:
        return {}
    if audio is None:
        return {}
    tags: dict[str, str] = {}
    try:
        if isinstance(audio, MP3) and audio.tags is not None:
            tags["title"] = str(audio.tags.get("TIT2", "") or "")
            tags["artist"] = str(audio.tags.get("TPE1", "") or "")
            tags["album"] = str(audio.tags.get("TALB", "") or "")
        elif isinstance(audio, FLAC):
            tags["title"] = (audio.get("title", [""]) or [""])[0]
            tags["artist"] = (audio.get("artist", [""]) or [""])[0]
            tags["album"] = (audio.get("album", [""]) or [""])[0]
        elif isinstance(audio, MP4) and audio.tags is not None:
            tags["title"] = (audio.tags.get("\xa9nam", [""]) or [""])[0]
            tags["artist"] = (audio.tags.get("\xa9ART", [""]) or [""])[0]
            tags["album"] = (audio.tags.get("\xa9alb", [""]) or [""])[0]
        else:
            get = getattr(audio, "get", None)
            if callable(get):
                tags["title"] = (get("title", [""]) or [""])[0]
                tags["artist"] = (get("artist", [""]) or [""])[0]
                tags["album"] = (get("album", [""]) or [""])[0]
    except Exception:
        return {}
    return {k: str(v) for k, v in tags.items() if v}


def _write_clean_tags(path: Path, title: str, artist: str) -> bool:
    """Rewrite the embedded title/artist tags.  Returns True on change."""
    if not HAS_MUTAGEN or not title:
        return False
    try:
        audio = mutagen.File(str(path))
        if audio is None:
            return False
        changed = False
        if isinstance(audio, MP3):
            if audio.tags is None:
                audio.add_tags()
            if str(audio.tags.get("TIT2", "") or "") != title:
                audio.tags["TIT2"] = TIT2(encoding=3, text=[title])
                changed = True
            if artist and str(audio.tags.get("TPE1", "") or "") != artist:
                audio.tags["TPE1"] = TPE1(encoding=3, text=[artist])
                changed = True
        elif isinstance(audio, FLAC):
            if (audio.get("title", [""]) or [""])[0] != title:
                audio["title"] = [title]
                changed = True
            if artist and (audio.get("artist", [""]) or [""])[0] != artist:
                audio["artist"] = [artist]
                changed = True
        elif isinstance(audio, MP4):
            if audio.tags is None:
                audio.add_tags()
            if (audio.tags.get("\xa9nam", [""]) or [""])[0] != title:
                audio.tags["\xa9nam"] = [title]
                changed = True
            if artist and (audio.tags.get("\xa9ART", [""]) or [""])[0] != artist:
                audio.tags["\xa9ART"] = [artist]
                changed = True
        else:
            if not hasattr(audio, "get"):
                return False
            if (audio.get("title", [""]) or [""])[0] != title:
                audio["title"] = [title]
                changed = True
            if artist and (audio.get("artist", [""]) or [""])[0] != artist:
                audio["artist"] = [artist]
                changed = True
        if changed:
            audio.save()
        return changed
    except Exception:
        return False


# ─── Final name planning ───────────────────────────────────────────────────


def _collapse_repeated_artist(artist: str) -> str:
    """``JON CARLO - Jon Carlo`` → ``Jon Carlo`` (YouTube Music duplicate)."""
    if not artist:
        return artist
    norm = artist.replace("–", "-").replace("—", "-")
    parts = [p.strip() for p in norm.split(" - ")]
    if len(parts) >= 2 and parts[0] and normalize_unicode(parts[0]) == normalize_unicode(parts[1]):
        return parts[1]
    return artist


def _merge_feat(artist: str, feat: str | None) -> str:
    """Append a featured artist to *artist* unless already mentioned."""
    if not feat:
        return artist
    if not artist:
        return feat
    haystack = normalize_unicode(artist)
    missing = [
        part.strip()
        for part in re.split(r"\s*(?:[,;&]|\bfeat\.?\b|\bft\.?\b|\bwith\b)\s*", feat, flags=re.IGNORECASE)
        if part.strip() and normalize_unicode(part.strip()) not in haystack
    ]
    if not missing:
        return artist
    return f"{artist} feat. {', '.join(missing)}"


def _sanitize_stem(name: str) -> str:
    """Make *name* a safe Windows file stem (chars, length, reserved)."""
    name = _INVALID_CHARS_RE.sub("_", name)
    name = _WS_RE.sub(" ", name).strip(" .-–—_|")
    if len(name) > _MAX_STEM:
        name = name[:_MAX_STEM].rstrip(" .-–—_|")
    if name.split(".")[0].lower() in _RESERVED_NAMES:
        name = "_" + name
    return name


def plan_track_name(base: str, tags: dict[str, str] | None = None) -> tuple[str, str, str]:
    """Plan the final name for one audio file.

    Returns ``(new_base, clean_title, display_artist)``.  ``new_base`` is
    ``""`` when the name should not change.
    """
    tags = tags or {}
    fn_title, fn_artist = parse_filename_for_metadata(base)

    raw_title = (tags.get("title") or "").strip() or fn_title or base
    raw_artist = (tags.get("artist") or "").strip() or fn_artist

    title_no_feat, feat_artist = split_feat(raw_title)
    clean_t = clean_title(title_no_feat) or clean_title(raw_title) or clean_title(base)

    artist = _collapse_repeated_artist(clean_artist_keep_collabs(raw_artist))
    if (not artist or is_suspicious_artist(artist)) and fn_artist:
        fallback = _collapse_repeated_artist(clean_artist_keep_collabs(fn_artist))
        if fallback and not is_suspicious_artist(fallback):
            artist = fallback

    # ── Título manda sobre la etiqueta ──────────────────────────────
    # Si el texto a la izquierda de " - " en el título coincide (sin
    # acentos ni mayúsculas) con la etiqueta de artista (quitando " - Topic"
    # y VEVO) o con el artista ya resuelto, ese texto es el artista TAL CUAL
    # se escribió (conserva "&") y se elimina del título.  Esto arregla
    # Simon & Garfunkel, Hall & Oates, Mumford & Sons, Years & Years.
    # Si la etiqueta es el canal subidor (p. ej. "Pilerats") y su nombre no
    # aparece en la parte izquierda del título, el artista es la parte
    # izquierda y el título la derecha.
    # Si la parte izquierda EMPIEZA por el artista de la etiqueta y añade
    # colaboradores ("Drake & Future - Jumpman" con etiqueta "Drake"),
    # el artista es la parte izquierda completa.
    if artist and clean_t and " - " in clean_t:
        left, _, right = clean_t.partition(" - ")
        left = left.strip()
        right = right.strip()
        if left and right:
            # Comparar contra la etiqueta RAW (antes de clean_artist_keep_collabs,
            # que convierte "&" en ", ") tras quitar sufijos de canal.
            raw_artist_tag = (tags.get("artist") or "").strip()
            tag_clean = _ARTIST_TOPIC_RE.sub("", raw_artist_tag)
            tag_clean = _ARTIST_VEVO_RE.sub("", tag_clean).strip()
            norm_left = normalize_unicode(left)
            norm_tag = normalize_unicode(tag_clean) if tag_clean else normalize_unicode(artist)
            # Caso 1: la izquierda es exactamente la etiqueta de artista
            if norm_left == norm_tag:
                artist = left  # conserva "&" tal cual escrito
                clean_t = right
            # Caso 2: la izquierda empieza por el artista + colaboradores
            elif norm_left.startswith(norm_tag) and len(norm_left) > len(norm_tag):
                artist = left  # parte izquierda completa (con colaboradores)
                clean_t = right
            # Caso 3: la etiqueta es un canal subidor (uploader) que no aparece
            # en la izquierda del título → la izquierda ES el artista.
            elif norm_tag and norm_tag not in norm_left and norm_left not in norm_tag:
                artist = left
                clean_t = right

    # "Artist - Artist - Song" → "Song"; "Artist - Song" → "Song".
    if artist and clean_t:
        main = primary_artist(artist)
        stripped = strip_artist_from_title(clean_t, main)
        if stripped and stripped != clean_t:
            clean_t = stripped

    clean_t = _LEADING_TRACK_RE.sub("", clean_t).strip()
    if feat_artist and not artist:
        # Sin artista principal no se puede inventar uno: el feat se queda
        # en el título en vez de convertirse en el artista.
        clean_t = f"{clean_t} (feat. {feat_artist})".strip()
        display_artist = ""
    else:
        display_artist = _merge_feat(artist, feat_artist)

    if display_artist and clean_t:
        if normalize_unicode(display_artist) == normalize_unicode(clean_t):
            new_base = clean_t
        else:
            new_base = f"{display_artist} - {clean_t}"
    else:
        new_base = clean_t or display_artist

    new_base = _sanitize_stem(new_base)
    if not new_base:
        return "", clean_t, display_artist
    return new_base, clean_t, display_artist


# ─── Manifest handling ────────────────────────────────────────────────────


def _read_manifest_lines(path: Path) -> list[str]:
    try:
        # utf-8-sig: PowerShell 5.1 (Set-Content -Encoding UTF8) escribe BOM.
        return path.read_text(encoding="utf-8-sig", errors="replace").splitlines()
    except OSError:
        return []


def _write_manifest_lines(path: Path, lines: list[str]) -> None:
    tmp = path.with_name(path.name + ".tmp")
    try:
        tmp.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
        os.replace(tmp, path)
    except OSError:
        try:
            tmp.unlink()
        except OSError:
            pass


def _manifest_path_set(paths: list[Path]) -> set[str]:
    """Absolute file paths referenced by JSON-line or raw-path manifests."""
    out: set[str] = set()
    for path in paths:
        for line in _read_manifest_lines(path):
            stripped = line.strip()
            if not stripped:
                continue
            if stripped.startswith("{"):
                try:
                    info = json.loads(stripped)
                except json.JSONDecodeError:
                    try:
                        info = json.loads(stripped.replace("\\", "/"))
                    except json.JSONDecodeError:
                        continue
                if isinstance(info, dict):
                    for key in _PATH_KEYS:
                        value = info.get(key)
                        if isinstance(value, str) and value:
                            out.add(_path_key(value))
                            break
            else:
                out.add(_path_key(stripped))
    return out


def _rewrite_manifest(path: Path, mapping: dict[str, str]) -> bool:
    """Apply *mapping* (old abs path → new abs path) to a JSON-line manifest.

    Only JSON lines whose ``filepath``/``file`` value changes are rewritten;
    everything else (raw ids, non-JSON lines) is preserved verbatim.
    """
    lines = _read_manifest_lines(path)
    changed = False
    out: list[str] = []
    for line in lines:
        stripped = line.strip()
        replaced = False
        if stripped.startswith("{"):
            try:
                info = json.loads(stripped)
            except json.JSONDecodeError:
                info = None
            if isinstance(info, dict):
                for key in _PATH_KEYS:
                    value = info.get(key)
                    if isinstance(value, str) and value:
                        new = mapping.get(_path_key(value))
                        if new and new != value:
                            info[key] = new
                            out.append(json.dumps(info, ensure_ascii=True))
                            changed = True
                            replaced = True
                        break
        elif stripped:
            # yt-dlp escribe rutas crudas (--print-to-file after_move:filepath),
            # no solo JSON: también hay que actualizarlas o la fase de letras
            # buscaría archivos que ya no existen con el nombre antiguo.
            new = mapping.get(_path_key(stripped))
            if new and new != stripped:
                out.append(new)
                changed = True
                replaced = True
        if not replaced:
            out.append(line)
    if changed:
        _write_manifest_lines(path, out)
    return changed


# ─── Rename engine ────────────────────────────────────────────────────────


def _unique_target(path: Path, source: Path | None = None) -> Path | None:
    """Return *path* when free, else ``None`` (never overwrite a track).

    A case-only rename ("artist - song.mp3" → "Artist - Song.mp3") is
    allowed even though Windows considers both names to exist: the target
    is the same file.
    """
    if not os.path.lexists(path):
        return path
    if source is not None and os.path.normcase(str(path)) == os.path.normcase(str(source)):
        return path
    return None


def clean_and_rename(
    dest: str,
    manifests: list[str] | None = None,
    dry_run: bool = False,
    retag: bool = True,
    only_manifest: bool = False,
) -> int:
    """Clean filenames under *dest* and rewrite *manifests* to match.

    Audio files are renamed to ``Artista feat. Colaborador - Canción.ext``
    using their embedded tags when available (falling back to the file
    name).  Side-cars (.lrc/.jpg/…) are renamed with their audio file.

    With *only_manifest* only the files listed in *manifests* (and their
    side-cars) are touched, so previously downloaded music is left alone.

    Returns the number of files renamed.
    """
    try:
        dest_path = Path(dest).resolve()
    except OSError:
        return 0
    if not dest_path.is_dir():
        return 0

    manifest_paths = [Path(raw) for raw in (manifests or []) if raw and Path(raw).is_file()]
    allowed: set[str] | None = None
    if only_manifest:
        allowed = _manifest_path_set(manifest_paths)
        if not allowed:
            return 0

    mapping: dict[str, str] = {}
    renamed = 0

    # Pass 1: audio files (and the tags to rewrite afterwards).
    audio_map: dict[tuple[str, str], str] = {}
    retag_jobs: list[tuple[str, str, str]] = []
    for root, _dirs, files in os.walk(dest_path):
        for name in sorted(files):
            base, ext = split_ext(name)
            if container_ext(ext).lower() not in AUDIO_EXTS:
                continue
            fpath = os.path.join(root, name)
            if allowed is not None and _path_key(fpath) not in allowed:
                continue
            tags = read_tags(Path(fpath))
            new_base, clean_t, display_artist = plan_track_name(base, tags)
            if not new_base:
                continue
            audio_map[(root, base)] = new_base
            if retag and (clean_t or display_artist):
                retag_jobs.append((fpath, clean_t, display_artist))
            if new_base == base:
                continue
            new_path = os.path.join(root, new_base + ext)
            target = _unique_target(Path(new_path), source=Path(fpath))
            if target is None:
                # Nunca sobrescribir otra pista: el audio conserva su nombre
                # y sus side-cars también.
                audio_map[(root, base)] = base
                continue
            if not dry_run:
                try:
                    os.rename(fpath, str(target))
                except OSError:
                    audio_map[(root, base)] = base
                    continue
            mapping[_path_key(fpath)] = os.path.abspath(str(target))
            renamed += 1

    # Pass 2: side-cars follow their audio file (compound extensions kept).
    for root, _dirs, files in os.walk(dest_path):
        for name in sorted(files):
            base, ext = split_ext(name)
            if container_ext(ext).lower() not in SIDECAR_EXTS:
                continue
            fpath = os.path.join(root, name)
            new_base = ""
            best_len = -1
            for (aroot, old_stem), new_stem in audio_map.items():
                if aroot != root or len(old_stem) <= best_len:
                    continue
                if base == old_stem or base.startswith(old_stem + "."):
                    new_base = new_stem + base[len(old_stem) :]
                    best_len = len(old_stem)
            if not new_base:
                if allowed is not None:
                    continue
                new_base = plan_name(base) or base
            if new_base == base:
                continue
            new_path = os.path.join(root, new_base + ext)
            target = _unique_target(Path(new_path), source=Path(fpath))
            if target is None:
                continue
            if not dry_run:
                try:
                    os.rename(fpath, str(target))
                except OSError:
                    continue
            mapping[_path_key(fpath)] = os.path.abspath(str(target))
            renamed += 1

    if not dry_run:
        # Rewrite clean tags last: paths above are the final ones.
        for fpath, clean_t, display_artist in retag_jobs:
            final = mapping.get(_path_key(fpath), fpath)
            _write_clean_tags(Path(final), clean_t, display_artist)

        for m in manifest_paths:
            _rewrite_manifest(m, mapping)

    return renamed


def run_clean_names(args) -> int:
    """CLI entry point for the ``clean-names`` subcommand."""
    manifests = list(getattr(args, "manifest", None) or [])
    retag = not getattr(args, "no_retag", False)
    only_manifest = bool(getattr(args, "only_manifest", False))
    renamed = clean_and_rename(
        args.target,
        manifests,
        dry_run=args.dry_run,
        retag=retag,
        only_manifest=only_manifest,
    )
    if args.dry_run:
        print(f"  · Simulación: {renamed} archivo(s) se renombrarían")
    elif renamed:
        print(f"  ✔ Nombres de archivo limpiados: {renamed}")
    else:
        print("  ✔ Nombres ya limpios")
    return 0
