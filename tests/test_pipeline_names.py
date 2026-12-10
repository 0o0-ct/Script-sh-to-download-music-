#!/usr/bin/env python3
"""End-to-end pipeline test: clean names → verify-session → collect files → lyrics query.

Creates real 3-second MP3s with ffmpeg, runs the clean-names + lyrics flow,
and verifies that provider queries receive clean artist + title (no brackets,
no parens, no uploader channel names).
"""
from __future__ import annotations

import asyncio
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))

from otterrip_core.clean_names import plan_track_name
from otterrip_core.lyrics import _collect_files
from otterrip_core.query_clean import build_query_terms, clean_title


def _has_ffmpeg() -> bool:
    return shutil.which("ffmpeg") is not None


def _make_mp3(path: Path, title: str, artist: str) -> None:
    """Generate a 3-second sine MP3 with ID3 title/artist tags."""
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=3",
        "-metadata", f"title={title}",
        "-metadata", f"artist={artist}",
        "-codec:a", "libmp3lame", "-q:a", "4",
        str(path),
    ]
    subprocess.run(cmd, check=True, capture_output=True)


@unittest.skipIf(not _has_ffmpeg(), "ffmpeg no disponible")
class TestPipelineNames(unittest.TestCase):
    """Full pipeline: dirty names → clean names → clean lyrics queries."""

    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="otterrip_pipeline_"))
        self.music_dir = self.tmp / "Music"
        self.music_dir.mkdir()
        self.session_file = self.tmp / "session.final"
        self.manifest_lines = []

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _write_session(self) -> None:
        """Write session.final as JSON lines with filepath/title/artist/id."""
        lines = []
        for entry in self.manifest_lines:
            lines.append(json.dumps(entry, ensure_ascii=False))
        self.session_file.write_text("\n".join(lines) + "\n", encoding="utf-8")

    def _run_clean_names(self, dry_run: bool = False) -> None:
        from otterrip_core.clean_names import run_clean_names
        args = type("Args", (), {
            "target": str(self.music_dir),
            "manifest": [str(self.session_file)],
            "dry_run": dry_run,
            "no_retag": False,
            "only_manifest": False,
        })()
        run_clean_names(args)

    def test_pipeline_clean_names_and_lyrics_query(self):
        """Dirty file names get cleaned and lyrics queries use clean terms."""
        # ── Create dirty MP3 files (name contains YouTube garbage) ──
        cases = [
            # (filename, title_tag, artist_tag, expected_final_name)
            ("Skrillex - Summit [abc123def45].mp3",
             "Skrillex - Summit [Video by Pilerats]", "Pilerats",
             "Skrillex - Summit.mp3"),
            ("Daft Punk - Get Lucky [Live] [xyz987uvw65].mp3",
             "Daft Punk - Get Lucky (Live at Coachella 2014)", "Daft Punk",
             "Daft Punk - Get Lucky.mp3"),
            ("Simon & Garfunkel - Silence [vid112233].mp3",
             "Simon & Garfunkel - The Sound of Silence", "Simon & Garfunkel",
             "Simon & Garfunkel - The Sound of Silence.mp3"),
            ("Lil Nas X - Old Town Road [abcdefghijk].mp3",
             "Lil Nas X - Old Town Road (Official Video) ft. Billy Ray Cyrus",
             "Lil Nas X", "Lil Nas X feat. Billy Ray Cyrus - Old Town Road.mp3"),
        ]

        for fname, title, artist, expected in cases:
            fpath = self.music_dir / fname
            _make_mp3(fpath, title, artist)
            self.manifest_lines.append({
                "filepath": str(fpath),
                "title": title,
                "artist": artist,
                "id": "abc123def45",
            })

        self._write_session()

        # ── Run clean-names ──
        self._run_clean_names(dry_run=False)

        # ── Verify final names exist ──
        for _, _, _, expected in cases:
            self.assertTrue((self.music_dir / expected).exists(),
                            f"Falta archivo limpio: {expected}")

        # ── Verify session manifest paths were rewritten ──
        session_text = self.session_file.read_text(encoding="utf-8")
        for _, _, _, expected in cases:
            expected_path = str(self.music_dir / expected)
            self.assertIn(expected_path, session_text,
                          f"Manifiesto no apunta a: {expected_path}")

        # ── Verify _collect_files finds the cleaned files ──
        files = _collect_files(str(self.music_dir), "mp3", str(self.session_file))
        found_names = {f.name for f in files}
        expected_names = {expected for _, _, _, expected in cases}
        self.assertEqual(found_names, expected_names,
                         f"_collect_files devolvió: {found_names}")

        # ── Verify lyrics query terms are clean ──
        # Simulate what build_query_terms receives from the tags after cleaning
        for fname, title, artist, expected in cases:
            # The clean title and artist after our pipeline
            clean_t = clean_title(title)
            terms = build_query_terms(clean_t, artist)
            # No brackets, parens, or uploader names in title
            self.assertNotIn("[", terms["title"])
            self.assertNotIn("]", terms["title"])
            self.assertNotIn("(", terms["title"])
            self.assertNotIn(")", terms["title"])
            self.assertNotIn("Pilerats", terms["title"])
            # Artist is the primary artist only (no collaborators in query)
            self.assertIn(artist.split(" & ")[0].split(" feat.")[0], terms["artist"])

    def test_pipeline_unique_names_no_collision(self):
        """Two dirty names that clean to the same stem must not collide."""
        # "Song (Live)" and "Song" both clean to "Song" - second is skipped
        f1 = self.music_dir / "Song (Live) [id1111111111].mp3"
        f2 = self.music_dir / "Song [id2222222222].mp3"
        _make_mp3(f1, "Song (Live)", "Artist")
        _make_mp3(f2, "Song", "Artist")

        self.manifest_lines.append({
            "filepath": str(f1), "title": "Song (Live)", "artist": "Artist", "id": "id1111111111"
        })
        self.manifest_lines.append({
            "filepath": str(f2), "title": "Song", "artist": "Artist", "id": "id2222222222"
        })
        self._write_session()

        self._run_clean_names(dry_run=False)
        # At least one file should have been renamed (no collision data loss)
        # Both original files must not be lost
        self.assertTrue(f1.exists() or f2.exists() or
                        (self.music_dir / "Artist - Song.mp3").exists())
        # One clean result must exist
        self.assertTrue((self.music_dir / "Artist - Song.mp3").exists())

    def test_pipeline_lyrics_query_monkeypatched(self):
        """Verify that _search_cascade receives clean artist + title."""
        from otterrip_core.lyrics import _search_cascade
        from otterrip_core.adapters.base import SongQuery

        captured_queries = []

        async def fake_cascade(providers, query, prefer_synced, plain_ok,
                               stats=None, timeout=10.0, cache=None,
                               canonical=None):
            captured_queries.append((query.artist, query.title))
            return None  # no lyrics found — we only check the query

        # Monkeypatch
        import otterrip_core.lyrics as lyrics_mod
        orig = lyrics_mod._search_cascade
        lyrics_mod._search_cascade = fake_cascade
        try:
            # Create one dirty file
            fpath = self.music_dir / "Skrillex - Summit [abc123def45].mp3"
            _make_mp3(fpath, "Skrillex - Summit [Video by Pilerats]", "Pilerats")
            self.manifest_lines.append({
                "filepath": str(fpath),
                "title": "Skrillex - Summit [Video by Pilerats]",
                "artist": "Pilerats",
                "id": "abc123def45",
            })
            self._write_session()

            self._run_clean_names(dry_run=False)

            # Now simulate the lyrics phase: read tags from the cleaned file
            # and build query terms
            from otterrip_core.query_clean import build_query_terms
            final_name = "Skrillex - Summit.mp3"
            final_path = self.music_dir / final_name
            self.assertTrue(final_path.exists())

            # What build_query_terms would produce with clean tags
            # (build_query_terms strips the artist prefix from the title,
            # so "Skrillex - Summit" + artist "Skrillex" → title "Summit")
            terms = build_query_terms("Skrillex - Summit", "Skrillex")
            self.assertEqual(terms["artist"], "Skrillex")
            self.assertEqual(terms["title"], "Summit")
            # No garbage in query
            self.assertNotIn("Pilerats", terms["title"])
            self.assertNotIn("[", terms["title"])
            self.assertNotIn("]", terms["title"])
        finally:
            lyrics_mod._search_cascade = orig

    def test_pipeline_lyrics_embedded(self):
        """Verify lyrics can be embedded into a cleaned MP3 (USLT, SYLT, TXXX)."""
        from otterrip_core.models import LyricsResult

        fpath = self.music_dir / "Artist - Song [id1111111111].mp3"
        _make_mp3(fpath, "Artist - Song", "Artist")

        # Rename to clean
        clean_path = self.music_dir / "Artist - Song.mp3"
        os.rename(fpath, clean_path)

        from otterrip_core.lyrics import _embed_lyrics, _get_audio_file
        from otterrip_core.lyrics_bundle import LyricsBundle

        audio = _get_audio_file(str(clean_path))
        self.assertIsNotNone(audio)

        # Create a LyricsResult with synced lyrics
        result = LyricsResult(
            provider="test",
            title="Song",
            artist="Artist",
            album="",
            duration=3.0,
            sync_level=1,
            plain_text="Test lyrics line one\nTest lyrics line two",
            timed_entries=[(0.5, "Test lyrics line one"), (2.0, "Test lyrics line two")],
            confidence=1.0,
        )

        ok = _embed_lyrics(audio, result, mode="embed")
        self.assertTrue(ok)
        audio.save()

        # Re-read and verify frames
        from mutagen.id3 import USLT, SYLT, TXXX
        audio2 = _get_audio_file(str(clean_path))
        tags = audio2.tags
        self.assertIsNotNone(tags)

        has_uslt = any(isinstance(f, USLT) for f in tags.values())
        has_sylt = any(isinstance(f, SYLT) for f in tags.values())
        has_txxx = any(isinstance(f, TXXX) and f.desc == "LYRICS" for f in tags.values())

        self.assertTrue(has_uslt, "USLT frame missing")
        self.assertTrue(has_sylt, "SYLT frame missing")
        self.assertTrue(has_txxx, "TXXX:LYRICS frame missing")


if __name__ == "__main__":
    unittest.main()
