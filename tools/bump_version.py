#!/usr/bin/env python3
"""Synchronize OtterRip version declarations and rebuild the backend archive."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SEMVER = re.compile(r"^\d+\.\d+\.\d+$")


def replace_once(path: Path, pattern: str, replacement: str) -> None:
    text = path.read_text(encoding="utf-8")
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.MULTILINE)
    if count != 1:
        raise RuntimeError(f"Expected one match in {path.relative_to(ROOT)}")
    path.write_text(updated, encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("version", help="New semantic version, for example 8.1.0")
    args = parser.parse_args()
    version = args.version
    if not SEMVER.fullmatch(version):
        parser.error("version must use MAJOR.MINOR.PATCH")

    version_file = ROOT / "lib" / "otterrip_core" / "VERSION"
    previous_version = version_file.read_text(encoding="utf-8").strip()
    if not SEMVER.fullmatch(previous_version):
        raise RuntimeError(f"Invalid current version in {version_file.relative_to(ROOT)}")
    if version == previous_version:
        parser.error("new version must differ from the current version")

    version_file.write_text(version + "\n", encoding="utf-8")

    replace_once(
        ROOT / "pyproject.toml",
        r'^version = "[^"]+"$',
        f'version = "{version}"',
    )
    replace_once(
        ROOT / "Down-Linux-music_v7.sh",
        r'^OTTERRIP_VERSION="[^"]+"$',
        f'OTTERRIP_VERSION="{version}"',
    )
    replace_once(
        ROOT / "OtterSplash.ps1",
        r"\$script:OTTERRIP_VERSION = '[^']+'",
        f"$script:OTTERRIP_VERSION = '{version}'",
    )

    old_version_pattern = re.escape(previous_version)
    old_power_shell = ROOT / "OtterSplash.ps1"
    text = old_power_shell.read_bytes().decode("utf-8")
    text = re.sub(
        rf"(?<![\d.])v{old_version_pattern}(?![\d.])",
        f"v{version}",
        text,
    )
    old_power_shell.write_bytes(text.encode("utf-8"))

    for relative in ("README.md", "README-Windows.md"):
        path = ROOT / relative
        text = path.read_text(encoding="utf-8")
        text = re.sub(
            rf"(?<![\d.])v{old_version_pattern}(?![\d.])",
            f"v{version}",
            text,
        )
        text = re.sub(
            rf"(?<![\d.]){old_version_pattern}(?![\d.])",
            version,
            text,
        )
        path.write_text(text, encoding="utf-8")

    result = subprocess.run(
        ["bash", str(ROOT / "build_backend.sh")],
        cwd=ROOT,
        check=False,
    )
    return result.returncode


if __name__ == "__main__":
    sys.exit(main())
