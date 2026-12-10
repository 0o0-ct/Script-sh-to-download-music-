#!/usr/bin/env python3
"""Lyrics phase: progress bar sync + cascade early exit.

The bar must reflect tracks actually processed (found/notfound/already
as they finish), and once a provider returns synced lyrics the cascade
must stop querying the remaining providers for that track.
"""

from __future__ import annotations

import asyncio
import io
from pathlib import Path

from otterrip_core.adapters.base import BaseProvider, SongQuery
from otterrip_core.lyrics import (
    _LyricsProgress,
    _process_files_concurrently,
    _search_cascade,
    _similar_text,
)
from otterrip_core.lyrics_bundle import LyricsBundle


class TestLyricsProgressBar:
    def test_bar_reflects_completed_tracks(self):
        stream = io.StringIO()
        bar = _LyricsProgress(total=4, stream=stream)
        bar.complete("found")
        out = stream.getvalue()
        assert "(1/4)" in out
        assert "25%" in out
        assert "✔1" in out

        bar.complete("notfound")
        bar.complete("already")
        out = stream.getvalue()
        assert "(3/4)" in out
        assert "75%" in out

    def test_finish_draws_100_and_newline(self):
        stream = io.StringIO()
        bar = _LyricsProgress(total=2, stream=stream)
        bar.complete("found")
        bar.complete("found")
        bar.finish()
        out = stream.getvalue()
        assert "100%" in out
        assert out.endswith("\n")

    def test_zero_total_is_silent(self):
        stream = io.StringIO()
        bar = _LyricsProgress(total=0, stream=stream)
        bar.complete("found")
        bar.finish()
        assert stream.getvalue() == "\n"


class TestSimilarText:
    def test_exact(self):
        assert _similar_text("Song", "Song")

    def test_accents_and_case(self):
        assert _similar_text("Canción", "CANCION")

    def test_collaborator_suffix(self):
        assert _similar_text("A feat. B", "A")

    def test_different_tracks(self):
        assert not _similar_text("Blinding Lights", "Bohemian Rhapsody")


class TestConcurrentOnDone:
    def test_on_done_called_once_per_file(self):
        async def processor(path: Path) -> str:
            await asyncio.sleep(0)
            return "found"

        seen: list[str] = []

        async def run() -> list[str]:
            files = [Path(f"t{i}.mp3") for i in range(5)]
            return await _process_files_concurrently(
                files, processor, jobs=2, on_done=seen.append
            )

        results = asyncio.run(run())
        assert len(results) == 5
        assert seen == ["found"] * 5


class TestCascadeEarlyExit:
    def test_synced_result_stops_the_cascade(self):
        query = SongQuery(title="Song", artist="Artist")

        class FakeProvider(BaseProvider):
            def __init__(self, name, results):
                self.name = name
                self._results = results
                self.calls = 0

            async def search(self, _query):
                self.calls += 1
                return self._results

        synced = LyricsBundle(
            kind="line",
            lines=[(1000, "line")],
            source="first",
            confidence=0.9,
            title="Song",
            artist="Artist",
        )
        first = FakeProvider("first", [synced])
        second = FakeProvider("second", [synced])

        best = asyncio.run(
            _search_cascade(
                [first, second], query, prefer_synced=True, plain_ok=False
            )
        )
        assert best is not None
        assert best.has_sync
        assert first.calls == 1
        assert second.calls == 0

    def test_plain_result_upgrades_to_synced_then_stops(self):
        query = SongQuery(title="Song", artist="Artist")

        class FakeProvider(BaseProvider):
            def __init__(self, name, results):
                self.name = name
                self._results = results
                self.calls = 0

            async def search(self, _query):
                self.calls += 1
                return self._results

        plain = LyricsBundle(
            kind="plain",
            plain="only words",
            source="first",
            confidence=0.5,
            title="Song",
            artist="Artist",
        )
        synced = LyricsBundle(
            kind="line",
            lines=[(1000, "line")],
            source="second",
            confidence=0.9,
            title="Song",
            artist="Artist",
        )
        third = FakeProvider("third", [synced])
        second = FakeProvider("second", [synced])

        best = asyncio.run(
            _search_cascade(
                [FakeProvider("first", [plain]), second, third],
                query,
                prefer_synced=True,
                plain_ok=False,
            )
        )
        assert best is not None
        assert best.has_sync
        assert second.calls == 1
        assert third.calls == 0
