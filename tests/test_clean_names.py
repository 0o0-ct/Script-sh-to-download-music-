#!/usr/bin/env python3
"""Tests for otterrip_core.clean_names (filename cleaning)."""
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))

from otterrip_core.clean_names import (
    _unique_target,
    container_ext,
    clean_and_rename,
    plan_name,
    plan_track_name,
    split_ext,
)


class TestSplitExt(unittest.TestCase):
    def test_plain_extension(self):
        self.assertEqual(split_ext("Song [Official].mp3"), ("Song [Official]", ".mp3"))

    def test_compound_subtitles(self):
        self.assertEqual(split_ext("Song [Official].en.lrc"), ("Song [Official]", ".en.lrc"))
        self.assertEqual(split_ext("Song [Official].es.vtt"), ("Song [Official]", ".es.vtt"))
        self.assertEqual(split_ext("Song [Official].es-419.lrc"), ("Song [Official]", ".es-419.lrc"))

    def test_double_digit_lang_without_container_match(self):
        # ".en.m4a" is not a compound subtitle form: plain splitext applies.
        self.assertEqual(split_ext("Song.en.m4a"), ("Song.en", ".m4a"))

    def test_no_extension(self):
        self.assertEqual(split_ext("README"), ("README", ""))


class TestContainerExt(unittest.TestCase):
    def test_plain(self):
        self.assertEqual(container_ext(".mp3"), ".mp3")

    def test_compound(self):
        self.assertEqual(container_ext(".en.lrc"), ".lrc")
        self.assertEqual(container_ext(".es.vtt"), ".vtt")

    def test_empty(self):
        self.assertEqual(container_ext(""), "")


class TestPlanName(unittest.TestCase):
    def test_user_example(self):
        base = (
            "Goo Goo Dolls – Iris [Official Music Video] "
            "[4K Remaster] [NdYWuo9OFAw]"
        )
        self.assertEqual(plan_name(base), "Goo Goo Dolls - Iris")

    def test_keeps_single_artist_song_form(self):
        self.assertEqual(plan_name("Goo Goo Dolls - Iris"), "Goo Goo Dolls - Iris")

    def test_removes_repeated_artist_prefix(self):
        self.assertEqual(
            plan_name("JON CARLO - Jon Carlo - Quema Mi Vida"),
            "Quema Mi Vida",
        )

    def test_removes_common_noise(self):
        self.assertEqual(plan_name("Song (Lyric Video) [HD]"), "Song")
        self.assertEqual(plan_name("Song (En Vivo desde Bogotá)"), "Song")
        self.assertEqual(plan_name("Song - Musica Catolica"), "Song")

    def test_already_clean_unchanged(self):
        self.assertEqual(plan_name("Artista - Canción"), "Artista - Canción")

    def test_empty(self):
        self.assertEqual(plan_name(""), "")


class TestCleanAndRename(unittest.TestCase):
    def _write(self, path: Path, content: str = "x") -> None:
        path.write_text(content, encoding="utf-8")

    def test_renames_files_and_manifests(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp) / "Music"
            (dest / "Mi Playlist").mkdir(parents=True)
            self._write(dest / "Goo Goo Dolls – Iris [Official Music Video] [4K Remaster] [NdYWuo9OFAw].m4a")
            self._write(dest / "Goo Goo Dolls – Iris [Official Music Video] [4K Remaster] [NdYWuo9OFAw].en.lrc")
            self._write(dest / "Goo Goo Dolls – Iris [Official Music Video] [4K Remaster] [NdYWuo9OFAw].jpg")
            self._write(dest / "Mi Playlist" / "Song (Official Audio) [xYz_-123456].mp3")
            # No renombrar: extensión no soportada / nombre ya limpio.
            self._write(dest / "Song [Official].part")
            self._write(dest / "Artista - Canción.m4a")

            session = Path(tmp) / "session.final"
            verified = Path(tmp) / "session.verified"
            session.write_text(
                json.dumps({
                    "filepath": str(dest / "Goo Goo Dolls – Iris [Official Music Video] [4K Remaster] [NdYWuo9OFAw].m4a"),
                    "title": "Goo Goo Dolls – Iris (Official Music Video)",
                    "id": "NdYWuo9OFAw",
                }, ensure_ascii=False) + "\n",
                encoding="utf-8",
            )
            verified.write_text(
                json.dumps({
                    "file": str(dest / "Mi Playlist" / "Song (Official Audio) [xYz_-123456].mp3"),
                    "duration": 180.0,
                    "cover_missing": False,
                }, ensure_ascii=False) + "\n"
                + "NdYWuo9OFAw\n",  # línea cruda (id): debe conservarse tal cual
                encoding="utf-8",
            )

            renamed = clean_and_rename(
                str(dest), [str(session), str(verified)]
            )
            self.assertEqual(renamed, 4)

            names = sorted(p.name for p in dest.rglob("*") if p.is_file())
            self.assertIn("Goo Goo Dolls - Iris.m4a", names)
            self.assertIn("Goo Goo Dolls - Iris.en.lrc", names)
            self.assertIn("Goo Goo Dolls - Iris.jpg", names)
            self.assertIn("Song.mp3", names)
            self.assertIn("Song [Official].part", names)
            self.assertIn("Artista - Canción.m4a", names)
            self.assertNotIn(
                "Goo Goo Dolls – Iris [Official Music Video] [4K Remaster] [NdYWuo9OFAw].m4a",
                names,
            )

            session_info = json.loads(session.read_text(encoding="utf-8").splitlines()[0])
            self.assertEqual(
                session_info["filepath"],
                str(dest / "Goo Goo Dolls - Iris.m4a"),
            )
            verified_lines = verified.read_text(encoding="utf-8").splitlines()
            self.assertEqual(
                json.loads(verified_lines[0])["file"],
                str(dest / "Mi Playlist" / "Song.mp3"),
            )
            # La línea cruda se preserva sin cambios.
            self.assertEqual(verified_lines[1], "NdYWuo9OFAw")

    def test_collision_is_skipped(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            self._write(dest / "Song [Official Video].m4a", "junk")
            self._write(dest / "Song.m4a", "real")
            renamed = clean_and_rename(str(dest))
            self.assertEqual(renamed, 0)
            self.assertTrue((dest / "Song [Official Video].m4a").exists())
            self.assertEqual((dest / "Song.m4a").read_text(encoding="utf-8"), "real")

    def test_missing_dest_returns_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(
                clean_and_rename(str(Path(tmp) / "no-existe")), 0
            )

    def test_dry_run_touches_nothing(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            self._write(dest / "Song [Official Video].m4a")
            renamed = clean_and_rename(str(dest), dry_run=True)
            self.assertEqual(renamed, 1)
            self.assertTrue((dest / "Song [Official Video].m4a").exists())


class TestPlanTrackName(unittest.TestCase):
    def test_uses_tags_and_cleans_noise(self):
        new_base, title, artist = plan_track_name(
            "Me at the zoo (Official Video) [HD]",
            {"title": "Me at the zoo (Official Video) [HD]", "artist": "jawed - Topic"},
        )
        self.assertEqual(new_base, "jawed - Me at the zoo")
        self.assertEqual(title, "Me at the zoo")
        self.assertEqual(artist, "jawed")

    def test_keeps_collaborators_from_artist_tag(self):
        new_base, _title, artist = plan_track_name(
            "Song",
            {"title": "Song", "artist": "A, B"},
        )
        self.assertEqual(new_base, "A, B - Song")
        self.assertEqual(artist, "A, B")

    def test_feat_moves_from_title_to_artist(self):
        new_base, title, artist = plan_track_name(
            "Song (feat. C)",
            {"title": "Song (feat. C)", "artist": "A"},
        )
        self.assertEqual(new_base, "A feat. C - Song")
        self.assertEqual(title, "Song")
        self.assertEqual(artist, "A feat. C")

    def test_feat_stays_in_title_when_no_artist(self):
        # Sin artista no se puede inventar uno: no se debe poner el feat como artista.
        self.assertEqual(
            plan_track_name("Song", {"title": "Song (feat. C)"})[0],
            "Song (feat. C)",
        )

    def test_track_number_prefix_is_removed(self):
        self.assertEqual(plan_track_name("01 - Song")[0], "Song")

    def test_artist_from_tag_when_filename_has_none(self):
        self.assertEqual(
            plan_track_name("Song", {"title": "Song", "artist": "X"})[0],
            "X - Song",
        )

    def test_already_clean_single_artist(self):
        self.assertEqual(plan_track_name("Goo Goo Dolls - Iris")[0], "Goo Goo Dolls - Iris")

    def test_artist_repeated_prefix_collapses(self):
        self.assertEqual(
            plan_track_name("JON CARLO - Jon Carlo - Quema Mi Vida")[0],
            "Jon Carlo - Quema Mi Vida",
        )

    def test_plan_track_name_mandatory_cases(self):
        cases = [
            # (base, tags, expected_base)
            ("Skrillex - Summit [Video by Pilerats]",
             {"title": "Skrillex - Summit [Video by Pilerats]", "artist": "Pilerats"},
             "Skrillex - Summit"),
            ("Skrillex - Summit [Video by Pilerats]",
             {"title": "Skrillex - Summit [Video by Pilerats]", "artist": "Skrillex"},
             "Skrillex - Summit"),
            ("Daft Punk - Get Lucky (Live at Coachella 2014)",
             {"title": "Daft Punk - Get Lucky (Live at Coachella 2014)", "artist": "Daft Punk"},
             "Daft Punk - Get Lucky"),
            ("Bebe Rexha - I Got You (Official Music Video)",
             {"title": "Bebe Rexha - I Got You (Official Music Video)", "artist": "Bebe Rexha - Topic"},
             "Bebe Rexha - I Got You"),
            ("Artist - Song (feat. Other Guy)",
             {"title": "Artist - Song (feat. Other Guy)", "artist": "Artist"},
             "Artist feat. Other Guy - Song"),
            ("Artist - Song [feat. Other Guy]",
             {"title": "Artist - Song [feat. Other Guy]", "artist": "Artist"},
             "Artist feat. Other Guy - Song"),
            ("Lil Nas X - Old Town Road (Official Video) ft. Billy Ray Cyrus",
             {"title": "Lil Nas X - Old Town Road (Official Video) ft. Billy Ray Cyrus", "artist": "Lil Nas X"},
             "Lil Nas X feat. Billy Ray Cyrus - Old Town Road"),
            ("Simon & Garfunkel - The Sound of Silence",
             {"title": "Simon & Garfunkel - The Sound of Silence", "artist": "Simon & Garfunkel"},
             "Simon & Garfunkel - The Sound of Silence"),
            ("Hall & Oates - Maneater (Official HD Video)",
             {"title": "Hall & Oates - Maneater (Official HD Video)", "artist": "Hall & Oates"},
             "Hall & Oates - Maneater"),
            ("Mumford & Sons - Little Lion Man (Official Video)",
             {"title": "Mumford & Sons - Little Lion Man (Official Video)", "artist": "Mumford & Sons"},
             "Mumford & Sons - Little Lion Man"),
            ("Drake & Future - Jumpman",
             {"title": "Drake & Future - Jumpman", "artist": "Drake"},
             "Drake & Future - Jumpman"),
            ("Artist - Song [FREE DOWNLOAD] (Prod. by Someone) #shorts",
             {"title": "Artist - Song [FREE DOWNLOAD] (Prod. by Someone) #shorts", "artist": "Artist"},
             "Artist - Song"),
            ("【MV】 YOASOBI - アイドル (Idol) 【Official】",
             {"title": "【MV】 YOASOBI - アイドル (Idol) 【Official】", "artist": "Ayase"},
             "YOASOBI - アイドル"),
            ("Artist - Song | Pilerats",
             {"title": "Artist - Song | Pilerats", "artist": "Pilerats"},
             "Artist - Song"),
            ("Taylor Swift - Shake It Off (Taylor's Version) [Lyric Video]",
             {"title": "Taylor Swift - Shake It Off (Taylor's Version) [Lyric Video]", "artist": "Taylor Swift"},
             "Taylor Swift - Shake It Off"),
            ("(I Can't Get No) Satisfaction",
             {"title": "(I Can't Get No) Satisfaction", "artist": "The Rolling Stones"},
             "The Rolling Stones - (I Can't Get No) Satisfaction"),
            ("Mr. Brightside",
             {"title": "Mr. Brightside", "artist": "The Killers"},
             "The Killers - Mr. Brightside"),
            ("Song (Official Video",
             {"title": "Song (Official Video", "artist": "Someone"},
             "Someone - Song"),
        ]
        for base, tags, expected in cases:
            new_base, _, _ = plan_track_name(base, tags)
            self.assertEqual(new_base, expected,
                f"plan_track_name({base!r}, {tags!r}) = {new_base!r}, expected {expected!r}")


class TestManifestEdgeCases(unittest.TestCase):
    def _write(self, path: Path, content: str = "x") -> None:
        path.write_text(content, encoding="utf-8")

    def test_raw_paths_and_bom_are_rewritten(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            audio = dest / "Song [Official Video].mp3"
            self._write(audio)
            session = dest / "session.txt"
            # PowerShell 5.1 escribe UTF-8 con BOM y yt-dlp escribe rutas crudas.
            session.write_text(str(audio) + "\n", encoding="utf-8-sig")

            renamed = clean_and_rename(str(dest), [str(session)], only_manifest=True)
            self.assertEqual(renamed, 1)
            self.assertTrue((dest / "Song.mp3").exists())
            self.assertEqual(session.read_text(encoding="utf-8-sig").strip(), str(dest / "Song.mp3"))

    def test_only_manifest_leaves_other_files_alone(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            listed = dest / "A [Official Video].mp3"
            other = dest / "B [Official Video].mp3"
            self._write(listed)
            self._write(other)
            session = dest / "session.txt"
            session.write_text(str(listed) + "\n", encoding="utf-8")

            renamed = clean_and_rename(str(dest), [str(session)], only_manifest=True)
            self.assertEqual(renamed, 1)
            self.assertTrue((dest / "A.mp3").exists())
            self.assertTrue(other.exists())

    def test_case_only_rename_is_allowed(self):
        # En Windows "song.mp3" y "Song.mp3" son el mismo archivo: el cambio
        # de mayúsculas debe permitirse (no tratarse como colisión).
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "song.mp3"
            src.write_text("x", encoding="utf-8")
            self.assertIsNotNone(_unique_target(Path(tmp) / "Song.mp3", source=src))

    def test_sidecar_follows_audio_rename(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            self._write(dest / "Song [Official Video].m4a")
            self._write(dest / "Song [Official Video].lrc")
            renamed = clean_and_rename(str(dest))
            self.assertEqual(renamed, 2)
            self.assertTrue((dest / "Song.m4a").exists())
            self.assertTrue((dest / "Song.lrc").exists())


if __name__ == "__main__":
    unittest.main()
