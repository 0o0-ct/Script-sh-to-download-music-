#!/usr/bin/env python3
"""Search terms are ONLY: primary artist + cleaned song name.

Providers get queried with just those two pieces, so YouTube /
YouTube Music junk ("(Official Video)", "- Lyrics", channel suffixes,
collaborator lists, bare "feat.") must all be gone before the search.
"""

from __future__ import annotations

import pytest
from otterrip_core.query_clean import (
    build_query_terms,
    clean_artist,
    clean_artist_keep_collabs,
    clean_title,
    primary_artist,
)


class TestCleanTitleGarbage:
    @pytest.mark.parametrize(
        "dirty,expected",
        [
            ("Bohemian Rhapsody (Official Video)", "Bohemian Rhapsody"),
            ("Song - Official Video", "Song"),
            ("Song (Official Lyric Video)", "Song"),
            ("Song [MV]", "Song"),
            ("Song (Audio)", "Song"),
            ("Song [Audio]", "Song"),
            ("Mi Canción - Lyrics", "Mi Canción"),
            ("Mi Canción - Audio Oficial", "Mi Canción"),
            ("Mi Canción (Audio Oficial) - Musica Catolica", "Mi Canción"),
            ("Canción (feat. Guest)", "Canción"),
            ("Canción feat. Guest", "Canción"),
            ("Canción ft Guest", "Canción"),
            ("Song - Topic", "Song"),
            ("Song (2024 Remaster)", "Song"),
            ("Song - Remastered 2023", "Song"),
            ("Song [4K Remaster]", "Song"),
            ("JON CARLO - Jon Carlo - Quema Mi Vida", "Quema Mi Vida"),
            ("Forofos ｜ Hakuna Group Music", "Forofos"),
            ("Hello [def456]", "Hello"),
        ],
    )
    def test_clean_title(self, dirty, expected):
        assert clean_title(dirty) == expected


class TestPrimaryArtist:
    @pytest.mark.parametrize(
        "artist,expected",
        [
            ("Un Corazón, Kim Richards, Marco Barrientos", "Un Corazón"),
            ("Artist feat. Guest", "Artist"),
            ("Artist ft. Guest", "Artist"),
            ("Artist featuring Guest", "Artist"),
            ("Artist & Guest", "Artist"),
            ("Artist x Guest", "Artist"),
            ("Artist × Guest", "Artist"),
            ("Artist; Guest", "Artist"),
            ("Artist (feat. Guest)", "Artist"),
            ("Artist - Topic", "Artist"),
            # A leading standalone "x" belongs to the name itself.
            ("X Ambassadors", "X Ambassadors"),
            ("Aldana Canale", "Aldana Canale"),
        ],
    )
    def test_primary_artist(self, artist, expected):
        assert primary_artist(artist) == expected
        assert clean_artist(artist) == expected


class TestBuildQueryTermsOnlyPrimaryAndTitle:
    def test_feat_not_appended_to_artist(self):
        terms = build_query_terms(
            "Blinding Lights (feat. Kendrick Lamar)", "The Weeknd"
        )
        assert terms["artist"] == "The Weeknd"
        assert terms["title"] == "Blinding Lights"
        assert terms["search"] == "Blinding Lights The Weeknd"

    def test_collaborator_list_reduces_to_primary(self):
        terms = build_query_terms(
            "Salmo 23", "Un Corazón, Kim Richards, Marco Barrientos"
        )
        assert terms["artist"] == "Un Corazón"
        assert terms["title"] == "Salmo 23"

    def test_topic_suffix_is_not_suspicious(self):
        # "Adele - Topic" is a legit channel suffix: the filename
        # fallback must NOT replace the clean tag title with the
        # filename's "[id]"-suffixed one.
        terms = build_query_terms(
            "Hello (Official Music Video)",
            "Adele - Topic",
            "Unknown",
            filename="Adele - Hello (Official Music Video) [def456].mp3",
        )
        assert terms["title"] == "Hello"
        assert terms["artist"] == "Adele"

    def test_compound_title_with_collaborators_strips_to_song(self):
        terms = build_query_terms("Song - Artist1", "Artist1, Artist2")
        assert terms["title"] == "Song"
        assert terms["artist"] == "Artist1"


class TestCleanArtistKeepCollabs:
    @pytest.mark.parametrize(
        "artist,expected",
        [
            ("A - Topic", "A"),
            ("ArtistVEVO", "Artist"),
            ("A, B, A", "A, B"),
            ("A & B", "A, B"),
            ("A x B", "A, B"),
            ("X Ambassadors", "X Ambassadors"),
            ("", ""),
        ],
    )
    def test_keep_collabs(self, artist, expected):
        assert clean_artist_keep_collabs(artist) == expected

    def test_more_noise_tags_are_removed(self):
        assert clean_title("Song [Color Coded Lyrics]") == "Song"
        assert clean_title("Song (1080p)") == "Song"
        assert clean_title("Song [Letra Oficial]") == "Song"
        assert clean_title("Song (Sub Español)") == "Song"
