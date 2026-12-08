#!/usr/bin/env python3
"""Fix audio metadata (fix-metadata command)."""

from __future__ import annotations

import json
import re
from pathlib import Path

try:
    import mutagen
    from mutagen.flac import FLAC
    from mutagen.id3 import APIC, ID3, SYLT, TALB, TCON, TDRC, TIT2, TPE1, TRCK, USLT, ID3NoHeaderError
    from mutagen.mp3 import MP3
    from mutagen.mp4 import MP4, MP4Cover

    HAS_MUTAGEN = True
except ImportError:
    HAS_MUTAGEN = False


# Noise patterns to clean from titles
NOISE_PATTERNS = [
    re.compile(r"\s*\(Official\s+(Video|Audio|Music\s+Video)\)\s*", re.I),
    re.compile(r"\s*\[Lyrics?\]\s*", re.I),
    re.compile(r"\s*\[Official\s+\w+\]\s*", re.I),
    re.compile(r"\s*\(Lyrics?\)\s*", re.I),
    re.compile(r"\s*\(Lyric\s+Video\)\s*", re.I),
    re.compile(r"\s*—?\s*Topic\s*$", re.I),
]


def _clean_title(title: str) -> str:
    """Remove noise from title."""
    for pat in NOISE_PATTERNS:
        title = pat.sub("", title)
    return title.strip()


def _get_audio_file(filepath: str):
    """Open an audio file with mutagen."""
    if not HAS_MUTAGEN:
        return None
    try:
        ext = Path(filepath).suffix.lower()
        if ext == ".mp3":
            return MP3(filepath)
        elif ext == ".flac":
            return FLAC(filepath)
        elif ext == ".m4a":
            return MP4(filepath)
        return mutagen.File(filepath)
    except Exception:
        return None


def _read_session(session_path: str) -> list[str]:
    """Read verified session file (JSON lines with file paths)."""
    import json

    files = []
    p = Path(session_path)
    if not p.is_file():
        return files
    try:
        for line in p.read_text(encoding="utf-8-sig", errors="replace").splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                info = json.loads(line)
            except json.JSONDecodeError:
                # Rutas de Windows con backslashes sin escapar no son JSON
                # válido: reintentar con "/" antes de rendirse.
                try:
                    info = json.loads(line.replace("\\", "/"))
                except json.JSONDecodeError:
                    files.append(line)
                    continue
            if not isinstance(info, dict):
                files.append(line)
                continue
            # El manifiesto del motor Python usa "filepath"; el de yt-dlp,
            # "file". Ambos deben ser aceptados.
            files.append(info.get("file", "") or info.get("filepath", ""))
    except OSError:
        pass
    return files


def _set_tags(audio, title: str, artist: str, album: str, track: str, year: str, genre: str) -> None:
    """Set basic tags on an audio file."""
    if audio is None:
        return
    try:
        ext = ""
        if isinstance(audio, MP3):
            ext = "mp3"
            if audio.tags is None:
                audio.add_tags()
            # Los frames vacíos (TDRC="", TRCK="") hacen que mutagen lance
            # TypeError y el try/except descartaba TODOS los cambios.
            # mutagen moderno exige instancias de Frame (no cadenas).
            if title:
                audio.tags["TIT2"] = TIT2(encoding=3, text=[title])
            if artist:
                audio.tags["TPE1"] = TPE1(encoding=3, text=[artist])
            if album:
                audio.tags["TALB"] = TALB(encoding=3, text=[album])
            if year:
                audio.tags["TDRC"] = TDRC(encoding=3, text=[str(year)])
            if track:
                audio.tags["TRCK"] = TRCK(encoding=3, text=[str(track)])
            if genre:
                audio.tags["TCON"] = TCON(encoding=3, text=[genre])
        elif isinstance(audio, FLAC):
            ext = "flac"
            if title:
                audio["title"] = title
            if artist:
                audio["artist"] = artist
            if album:
                audio["album"] = album
            if track:
                audio["tracknumber"] = track
            if year:
                audio["date"] = year
            if genre:
                audio["genre"] = genre
        elif isinstance(audio, MP4):
            ext = "m4a"
            if title:
                audio["\xa9nam"] = title
            if artist:
                audio["\xa9ART"] = artist
            if album:
                audio["\xa9alb"] = album
            if track:
                audio["trkn"] = [(int(track.split("/")[0]), 0)] if "/" in track else [int(track), 0]
            if year:
                audio["\xa9day"] = year
            if genre:
                audio["\xa9gen"] = genre
    except Exception:
        pass


def _set_cover(audio, cover_path: str) -> None:
    """Embed a cover image."""
    if audio is None or not cover_path or not Path(cover_path).is_file():
        return
    try:
        cover_data = Path(cover_path).read_bytes()
        if isinstance(audio, MP3):
            if audio.tags is None:
                audio.add_tags()
            audio.tags.delall("APIC:")
            audio.tags.add(APIC(encoding=3, mime="image/jpeg", type=3, desc="Cover", data=cover_data))
        elif isinstance(audio, FLAC):
            audio.add_picture(cover_data)
        elif isinstance(audio, MP4):
            audio.tags["covr"] = [MP4Cover(cover_data, imageformat=MP4Cover.FORMAT_JPEG)]
    except Exception:
        pass


def _get_tags(audio) -> dict:
    """Extract tags from an audio file."""
    tags = {}
    if audio is None:
        return tags
    try:
        if isinstance(audio, MP3) and audio.tags:
            tags["title"] = str(audio.tags.get("TIT2", ""))
            tags["artist"] = str(audio.tags.get("TPE1", ""))
            tags["album"] = str(audio.tags.get("TALB", ""))
            tags["track"] = str(audio.tags.get("TRCK", ""))
            tags["date"] = str(audio.tags.get("TDRC", ""))
            tags["genre"] = str(audio.tags.get("TCON", ""))
        elif isinstance(audio, FLAC) and audio.tags:
            tags["title"] = audio.get("title", [""])[0]
            tags["artist"] = audio.get("artist", [""])[0]
            tags["album"] = audio.get("album", [""])[0]
            tags["track"] = audio.get("tracknumber", [""])[0]
            tags["date"] = audio.get("date", [""])[0]
            tags["genre"] = audio.get("genre", [""])[0]
        elif isinstance(audio, MP4) and audio.tags:
            tags["title"] = audio.get("\xa9nam", [""])[0]
            tags["artist"] = audio.get("\xa9ART", [""])[0]
            tags["album"] = audio.get("\xa9alb", [""])[0]
            tags["date"] = audio.get("\xa9day", [""])[0]
            tags["genre"] = audio.get("\xa9gen", [""])[0]
    except Exception:
        pass
    return tags


def run_fix_metadata(args) -> int:
    """Fix metadata for downloaded audio files."""
    target = args.target
    fmt = args.fmt
    session = args.session
    cover = args.cover

    if not HAS_MUTAGEN:
        print("  mutagen no disponible. Saltando reparación de metadatos.")
        return 0

    # Collect files + metadatos del manifiesto (el motor Python emite JSON
    # con title/artist/album; sin esto las pistas quedaban sin etiquetas y
    # el buscador de letras las descartaba por "metadatos incompletos").
    files: list[str] = []
    session_info: dict[str, dict] = {}
    if session:
        files = _read_session(session)
        try:
            for raw in Path(session).read_text(encoding="utf-8", errors="replace").splitlines():
                if not raw.strip().startswith("{"):
                    continue
                info = json.loads(raw)
                filepath = info.get("filepath") or info.get("file", "")
                if filepath:
                    session_info[str(filepath)] = info
        except (OSError, ValueError):
            pass
    elif Path(target).is_dir():
        for ext in [".mp3", ".flac", ".m4a", ".ogg", ".opus", ".wav"]:
            files.extend(str(f) for f in Path(target).rglob(f"*{ext}"))
    elif Path(target).is_file():
        files = [target]

    if not files:
        print("  No se encontraron archivos para reparar.")
        return 0

    fixed = 0
    for fpath in files:
        if not Path(fpath).is_file():
            continue
        audio = _get_audio_file(fpath)
        if audio is None:
            continue

        # Completar etiquetas desde el manifiesto y limpiar ruido del título.
        tags = _get_tags(audio)
        info: dict = session_info.get(str(fpath), {})
        if not info:
            for key, value in session_info.items():
                if Path(key).name == Path(fpath).name:
                    info = value
                    break

        title = tags.get("title", "") or str(info.get("title", "") or "")
        artist = tags.get("artist", "") or str(
            info.get("artist") or info.get("uploader") or info.get("creator") or ""
        )
        album = tags.get("album", "") or str(info.get("album", "") or "")
        cleaned = _clean_title(title) if title else ""

        if (
            cleaned or artist or album
        ) and (
            cleaned != tags.get("title", "")
            or artist != tags.get("artist", "")
            or album != tags.get("album", "")
        ):
            _set_tags(
                audio,
                cleaned,
                artist,
                album,
                tags.get("track", ""),
                tags.get("date", ""),
                tags.get("genre", ""),
            )
            audio.save()
            fixed += 1
            print(f"  Etiquetas completadas: {Path(fpath).name}")

        # Set cover
        if cover:
            _set_cover(audio, cover)
            audio.save()
            fixed += 1

    print(f"  Reparados: {fixed} archivo(s)")
    return 0
