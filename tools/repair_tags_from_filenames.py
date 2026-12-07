#!/usr/bin/env python3
"""Repara title/artist desde el nombre de archivo, sin tocar el audio.

Los archivos descargados en sessions anteriores pueden quedar solo con
etiquetas de codificador y portada (©too / covr). El buscador de letras
descarta esas pistas porque no tiene artista, asi que esta herramienta
rellena ©nam/©ART (o TIT2/TPE1 en mp3, title/artist en flac).

Uso:
    python3 tools/repair_tags_from_filenames.py CARPETA              # vista previa
    python3 tools/repair_tags_from_filenames.py CARPETA --apply      # aplica
    python3 tools/repair_tags_from_filenames.py --restore SNAPSHOT   # deshace

El snapshot JSON se guarda dentro de CARPETA como .tag_backup_*.json.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import datetime
from pathlib import Path

from mutagen import File as MutagenFile

AUDIO_EXTS = {".mp3", ".flac", ".m4a"}

QUOTED_RE = re.compile(r"^(.+?)\s*[＂\"“«](.+?)[＂\"”»]\s*$")
PIPE_SEPARATORS = "｜│⧸"

# Ruido de calidad/formato que estropea la busqueda de letras.
NOISE_RES = [
    re.compile(r"\s*\([^)]*(?:En Vivo|Video|HD|HQ|4K)[^)]*\).*$", re.I),
    re.compile(r"\s*[\[(][^\])]*(?:HD|HQ|4K|Remaster|Video|Oficial|Audio|En Vivo|\d{4})[^\])]*[\])]\s*$", re.I),
    re.compile(r"\s*-\s*(?:HD|HQ|4K)[^-]*$", re.I),
    re.compile(r"\s*\([^)]*\d{4}[^)]*\)\s+(?:HD|HQ|4K).*$", re.I),
    re.compile(r"\s+(?:HD|HQ|4K)\s+Remaster.*$", re.I),
    re.compile(r"\s+AI\s+Remaster.*$", re.I),
    re.compile(r"\s+(?:Full\s+HD|4K\s+Remaster).*$", re.I),
    re.compile(r"\s+(?:Video\s+Original).*$", re.I),
    re.compile(r"\s*\((?:Español|Spanish|Inglés|English)[^)]*\)\s*$", re.I),
    re.compile(r"\s*\d{4}\s*$"),
    re.compile(r"[？?！!\s]+$"),
]


def split_top_level(text: str) -> list[str]:
    """Separa en '｜/│/⧸' o ' - ' solo fuera de paréntesis y corchetes."""
    parts: list[str] = []
    buffer: list[str] = []
    depth = 0
    i = 0
    while i < len(text):
        char = text[i]
        if char in "([":
            depth += 1
            buffer.append(char)
        elif char in ")]":
            depth = max(0, depth - 1)
            buffer.append(char)
        elif depth == 0 and char in PIPE_SEPARATORS:
            parts.append("".join(buffer))
            buffer = []
        elif (
            depth == 0
            and char == "-"
            and i > 0
            and i + 1 < len(text)
            and text[i - 1].isspace()
            and text[i + 1].isspace()
        ):
            parts.append("".join(buffer))
            buffer = []
            i += 1
        else:
            buffer.append(char)
        i += 1
    parts.append("".join(buffer))
    return [p.strip() for p in parts if p.strip()]


def clean_title(text: str) -> str:
    """Quita sufijos tecnicos típicos de nombres de yt-dlp."""
    result = text.strip()
    for pattern in NOISE_RES:
        previous = result
        result = pattern.sub("", result).strip()
        if result != previous:
            # Volver a aplicar desde el principio por si quedan varios sufijos.
            return clean_title(result)
    return result.strip(" -｜│⧸")


def parse_filename(filename: str) -> tuple[str, str] | None:
    """Devuelve (artista, titulo) a partir del nombre de archivo."""
    stem = Path(filename).stem
    if stem.startswith("NA - "):
        stem = stem[5:].strip()

    # "Artista ＂Titulo＂" (comillas angulares usadas por yt-dlp).
    quoted = QUOTED_RE.match(stem)
    if quoted:
        artist, title = quoted.group(1).strip(), quoted.group(2).strip()
        if artist and title:
            return artist, clean_title(title)

    parts = split_top_level(stem)
    if len(parts) < 2:
        return None

    artist = parts[0]
    title = clean_title(" - ".join(parts[1:]))
    if not artist or not title:
        return None
    return artist, title


def get_basic_tags(path: Path) -> dict[str, str]:
    audio = MutagenFile(str(path))
    if audio is None or audio.tags is None:
        return {"title": "", "artist": "", "album": ""}
    keys = {
        ".m4a": ("\xa9nam", "\xa9ART", "\xa9alb"),
        ".mp3": ("TIT2", "TPE1", "TALB"),
        ".flac": ("title", "artist", "album"),
    }
    t, a, al = keys.get(path.suffix.lower(), keys[".m4a"])
    values = []
    for key in (t, a, al):
        raw = audio.tags.get(key, "")
        if isinstance(raw, list):
            raw = raw[0] if raw else ""
        values.append(str(raw))
    return dict(zip(("title", "artist", "album"), values))


def set_basic_tags(path: Path, tags: dict[str, str]) -> bool:
    """Escribe title/artist/album; cadena vacia borra la etiqueta."""
    audio = MutagenFile(str(path))
    if audio is None:
        return False
    if audio.tags is None:
        try:
            audio.add_tags()
        except Exception:
            return False
    keys = {
        ".m4a": ("\xa9nam", "\xa9ART", "\xa9alb"),
        ".mp3": ("TIT2", "TPE1", "TALB"),
        ".flac": ("title", "artist", "album"),
    }
    t, a, al = keys.get(path.suffix.lower(), keys[".m4a"])
    for key, field in ((t, "title"), (a, "artist"), (al, "album")):
        value = tags.get(field, "")
        if value:
            try:
                audio.tags[key] = value
            except Exception:
                pass
        elif key in audio.tags:
            try:
                del audio.tags[key]
            except Exception:
                pass
    try:
        audio.save()
        return True
    except Exception as exc:
        print(f"  ✘ No se pudo guardar {path.name}: {exc}", file=sys.stderr)
        return False


def collect(directory: Path) -> tuple[list[tuple[Path, str, str]], list[Path]]:
    reparables, sin_datos = [], []
    for path in sorted(p for p in directory.rglob("*") if p.is_file() and p.suffix.lower() in AUDIO_EXTS):
        parsed = parse_filename(path.name)
        if parsed is None:
            sin_datos.append(path)
        else:
            reparables.append((path, parsed[0], parsed[1]))
    return reparables, sin_datos


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory", nargs="?", type=Path, help="Carpeta con archivos de audio")
    parser.add_argument("--apply", action="store_true", help="Escribe las etiquetas (por defecto solo vista previa)")
    parser.add_argument("--restore", type=Path, metavar="SNAPSHOT", help="Restaura etiquetas desde un snapshot JSON")
    args = parser.parse_args()

    if args.restore:
        if not args.restore.is_file():
            print(f"Snapshot no encontrado: {args.restore}", file=sys.stderr)
            return 1
        data = json.loads(args.restore.read_text(encoding="utf-8"))
        fixed = 0
        for name, tags in data.items():
            path = Path(name)
            if path.exists() and set_basic_tags(path, tags):
                fixed += 1
        print(f"  Restauradas {fixed} pista(s) desde {args.restore.name}")
        return 0

    if args.directory is None or not args.directory.is_dir():
        parser.error("Debes indicar una carpeta válida")

    reparables, sin_datos = collect(args.directory)
    print(f"  Archivos de audio: {len(reparables) + len(sin_datos)}")
    print(f"  Reparables (artista + titulo): {len(reparables)}")
    print(f"  Sin titulo identifiable:       {len(sin_datos)}")
    print("\n  Vista previa (primeras 25):")
    for path, artist, title in reparables[:25]:
        print(f"    {path.name[:58]}")
        print(f"      → {artist}  |  {title}")
    if len(reparables) > 25:
        print(f"    ... y {len(reparables) - 25} más")
    print("\n  Sin titulo (no se tocan):")
    for path in sin_datos[:8]:
        print(f"    {path.name[:70]}")
    if len(sin_datos) > 8:
        print(f"    ... y {len(sin_datos) - 8} más")

    if not args.apply:
        print("\n  Modo vista previa. Usa --apply para escribir las etiquetas.")
        return 0

    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    snapshot = args.directory / f".tag_backup_{stamp}.json"
    backup = {str(path): get_basic_tags(path) for path, _, _ in reparables}
    snapshot.write_text(json.dumps(backup, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\n  Snapshot de etiquetas: {snapshot}")

    fixed = 0
    for path, artist, title in reparables:
        tags = get_basic_tags(path)
        tags["title"], tags["artist"] = title, artist
        if set_basic_tags(path, tags):
            fixed += 1
    print(f"  Etiquetas reparadas: {fixed} de {len(reparables)}")
    print(f"  Para deshacer: python3 {Path(__file__).name} --restore '{snapshot}'")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
