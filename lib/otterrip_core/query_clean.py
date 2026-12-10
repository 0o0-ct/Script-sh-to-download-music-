#!/usr/bin/env python3
"""Query cleaning — pure, testable module for normalising search terms.

Strips common YouTube / streaming noise from titles and artists so that
provider lookups (LRCLIB, Multi-Web) return better matches.
"""

from __future__ import annotations

import re
import unicodedata

# Tokens commonly appended to YouTube titles — removed case-insensitively.
_TITLE_NOISE = (
    r"\(official\s*(?:video|audio|lyric(?:\s*video)?|visualizer|visualiser|video\s*lyrics?)\)",
    r"\[official\s*(?:video|audio|lyric(?:\s*video)?|visualizer|visualiser)\]",
    r"\(official\s+music\s*video\)",
    r"\[official\s+music\s*video\]",
    r"\(lyrics?\)",
    r"\[lyrics?\]",
    r"\(lyric\s*video\)",
    r"\[lyric\s*video\]",
    r"\(video\)",
    r"\[video\]",
    r"\(hd\)",
    r"\[hd\]",
    r"\(4k\)",
    r"\[4k\]",
    r"\(remaster(?:ed)?\s*(?:2\d{3})?\)",
    r"\(\s*(?:2\d{3}\s+)?remaster(?:ed)?(?:\s*2\d{3})?\s*\)",
    r"\[\s*(?:2\d{3}\s+)?remaster(?:ed)?(?:\s*2\d{3})?\s*\]",
    r"\(4k\s+remaster(?:ed)?\s*(?:2\d{3})?\)",
    r"\[4k\s+remaster(?:ed)?\s*(?:2\d{3})?\]",
    r"\(remaster\)",
    r"\[remaster\]",
    r"\b4k\s+remaster\b",
    r"\[remaster(?:ed)?\s*(?:2\d{3})?\]",
    r"\(live.*?\)",
    r"\[live.*?\]",
    r"\(en\s+vivo.*?\)",
    r"\[en\s+vivo.*?\]",
    r"\(acoustic.*?\)",
    r"\[acoustic.*?\]",
    r"\(ac[úu]stico.*?\)",
    r"\[ac[úu]stico.*?\]",
    r"\(feat\..*?\)",
    r"\[feat\..*?\]",
    r"\(ft\..*?\)",
    r"\[ft\..*?\]",
    r"\(featuring.*?\)",
    r"\[featuring.*?\]",
    # YouTube Music appends artist after │ (fullwidth) or | (pipe) separator in title
    r"\s*[│\uFF5C|]\s*.*$",
    # Spanish: (Letra) standalone
    r"\(letra\)",
    # (En Vivo desde ...)
    r"\(en\s+vivo\s+desde\s+.*?\)",
    # (Versión ...)
    r"\(versi[óo]n\s+.*?\)",
    # (Audio Oficial) / (Official Audio)
    r"\(audio\s+oficial\)",
    r"\(official\s+audio\)",
    r"official\s*(?:video|audio|lyric)",
    r"lyrics?\s*video",
    r"\bhd\b",
    r"\b4k\b",
    # Más etiquetas habituales de YouTube (letra/color/subtítulos/resolución)
    r"\(color\s+coded(?:\s+lyrics)?\)",
    r"\[color\s+coded(?:\s+lyrics)?\]",
    r"\(letra\s+oficial\)",
    r"\[letra\s+oficial\]",
    r"\(con\s+letra\)",
    r"\[con\s+letra\]",
    r"\(with\s+lyrics\)",
    r"\[with\s+lyrics\]",
    r"\(sub(?:t[ií]tulos)?\s+(?:espa[ñn]ol|english|ingl[eé]s)\)",
    r"\[sub(?:t[ií]tulos)?\s+(?:espa[ñn]ol|english|ingl[eé]s)\]",
    r"\(traduc(?:ci[óo]n|ida)\)",
    r"\[traduc(?:ci[óo]n|ida)\]",
    r"\(mv\)",
    r"\[mv\]",
    r"\(m/v\)",
    r"\[m/v\]",
    r"\(pv\)",
    r"\[pv\]",
    r"\((?:480|720|1080|1440|2160)p\)",
    r"\[(?:480|720|1080|1440|2160)p\]",
    r"\(hq\)",
    r"\[hq\]",
    r"\(high\s+quality\)",
    r"\[high\s+quality\]",
    r"\(audio\s+only\)",
    r"\[audio\s+only\]",
    r"\(visuali[sz]er\)",
    r"\[visuali[sz]er\]",
    r"\(remasteri[sz]ado(?:\s+\d{4})?\)",
    r"\[remasteri[sz]ado(?:\s+\d{4})?\]",
    r"\(full\s+album\)",
    r"\[full\s+album\]",
    r"\(free\s+download\)",
    r"\[free\s+download\]",
    r"\(explicit\)",
    r"\[explicit\]",
    r"\(clean\s+version\)",
    r"\[clean\s+version\]",
    r"\(radio\s+edit\)",
    r"\(extended\s+(?:mix|version)\)",
    r"\(bonus\s+track\)",
    r"\(deluxe(?:\s+edition)?\)",
    r"\(digital\s+remaster(?:ed)?\)",
    # YouTube video ID in brackets/parens at end of title, e.g. [NdYWuo9OFAw]
    r"\s*\[[a-zA-Z0-9_-]{11}\s*\]",
    r"\s*\([a-zA-Z0-9_-]{11}\s*\)",
    # Bare trailing tags without brackets ("Song - Official Video",
    # "Song - Lyrics", "Song (MV)", "Song [Audio]") — common on YouTube
    # Music uploads where the noise is not parenthesised.
    r"\s*-\s*official\s*(?:music\s*)?(?:video|audio|lyric(?:\s*video)?|visualizer|visualiser)\s*$",
    r"\s*-\s*(?:video\s+oficial|audio\s+oficial|videoclip(?:\s+oficial)?)\s*$",
    r"\s*-\s*(?:lyrics?|letra)\s*$",
    r"\s*-\s*remaster(?:ed)?(?:\s*2\d{3})?\s*$",
    r"\s*-\s*topic\s*$",
    r"[\[(]\s*(?:mv|m/v|audio|video)\s*[\])]",
    r"\b(?:official\s+music\s+video|official\s+video|official\s+audio|video\s+oficial|audio\s+oficial)\b",
    # Bare feat. to end of title ("Song feat. X", "Song ft X") — the
    # featured artist is a collaborator, not part of the search title.
    r"\s+(?:feat\.?|ft\.?|featuring)\s+.+$",
    # Trailing bracketed id/tag token ("Hello [def456]", "Song [a1B2c3]"):
    # downloads keep a short or full video id in the filename/title.
    r"\s*\[[a-zA-Z0-9_-]{6,}\s*\]\s*$",
    r"\s*\([a-zA-Z0-9_-]{6,}\s*\)\s*$",
)

# Trailing genre/channel suffixes — applied separately so $ anchor works.
_TRAILING_SUFFIX_RE = re.compile(
    r"\s*-\s*(?:musica\s+catolica|catholic\s+music|music\s+catolica)\s*$",
    re.IGNORECASE,
)

_TITLE_NOISE_RE = re.compile("|".join(_TITLE_NOISE), re.IGNORECASE)

# Trailing " - Topic" / "Topic" suffixes on YouTube Music artist channels.
_ARTIST_TOPIC_RE = re.compile(r"\s*-\s*Topic\s*$", re.IGNORECASE)

# Multiple whitespace.
_WS_RE = re.compile(r"\s+")

# Parenthesised feat./ft. pattern — does NOT require end-of-string,
# because titles often have trailing noise like [Lyrics] after (feat. ...).
_FEAT_PAREN_RE = re.compile(r"\s*[\(\[\s]*(?<!\w)(?:feat\.?|ft\.?|featuring|with|w/)\s+(.+?)\s*[\)\]]", re.IGNORECASE)


def normalize_unicode(value: str) -> str:
    """NFKD-normalise, strip combining marks, lowercase."""
    if not value:
        return ""
    decomposed = unicodedata.normalize("NFKD", value)
    stripped = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    return stripped.casefold().strip()


def _norm_eq(a: str, b: str) -> bool:
    """Accent- and case-insensitive equality ("Pablo Martínez" == "Pablo Martinez")."""
    return normalize_unicode(a) == normalize_unicode(b)


# Album tags that carry no information — sent as a filter they poison the
# exact-match lookup ("Descalzos" exists, but album_name=NA returns 404).
_GARBAGE_ALBUMS = frozenset(
    {
        "",
        "na",
        "n/a",
        "none",
        "null",
        "unknown",
        "unknown album",
        "album desconocido",
        "desconocido",
        "single",
        "untitled",
    }
)


def _clean_album(album: str) -> str:
    """Lowercase-agnostic drop of placeholder album tags ("NA", "Unknown", …)."""
    if not album:
        return ""
    cleaned = _WS_RE.sub(" ", album).strip(" -–—|").strip()
    if normalize_unicode(cleaned) in _GARBAGE_ALBUMS:
        return ""
    return cleaned


def _strip_repeated_artist_prefix(title: str) -> tuple[str, str | None]:
    """Remove repeated artist prefix from YouTube Music titles.

    YouTube Music sometimes embeds the artist name twice at the start of the
    title, e.g. "JON CARLO - Jon Carlo - Quema Mi Vida".  This function detects
    that pattern (first two dash-separated segments match) and strips the
    duplicate prefix so only the actual track name remains.

    Returns ``(cleaned_title, extracted_artist)``.  The extracted artist is
    useful when the metadata artist field is empty.

    Examples:
        "JON CARLO - Jon Carlo - Quema Mi Vida" → ("Quema Mi Vida", "Jon Carlo")
        "ARTISTA - Artista - Canción" → ("Canción", "Artista")
        "Riptide" → ("Riptide", None)
    """
    # Normalise en/em dashes to hyphen before splitting
    norm = title.replace("–", "-").replace("—", "-")
    parts = norm.split(" - ", 2)
    if len(parts) >= 3:
        part1 = parts[0].strip()
        part2 = parts[1].strip()
        if part1 and part2 and _norm_eq(part1, part2):
            return parts[2].strip(), part2
    return title, None


def strip_artist_from_title(title: str, artist: str) -> str:
    """Remove the artist name from a compound YouTube title.

    Handles the patterns exact-match lyrics APIs cannot tolerate:
        "Artist - Song"             → "Song"   (prefix)
        "Song - Artist"             → "Song"   (suffix)
        "Song - Artist - Playlist"  → "Song"   (suffix + uploader context)
    Comparisons are accent- and case-insensitive, so "Pablo Martínez"
    still matches the tag "Pablo Martinez".

    A segment equal to the artist also discards everything after it: in
    "Un Paso A La Vez - Aldana Canale - Oración para momentos difíciles"
    the trailing part is the playlist name, not part of the song title.
    """
    if not artist or not title:
        return title
    norm = title.replace("–", "-").replace("—", "-")
    parts = [p.strip() for p in norm.split(" - ")]
    if len(parts) < 2:
        return title
    # Leading duplicated artist: "Artist - Song" / "Artist - Artist - Song".
    start = 0
    if _norm_eq(parts[0], artist):
        start = 1
        if len(parts) >= 2 and _norm_eq(parts[1], artist):
            start = 2
    # Trailing/mid artist: drop that segment and everything after it.
    end = len(parts)
    for i in range(len(parts) - 1, start, -1):
        if _norm_eq(parts[i], artist):
            end = i
            break
    cleaned = " - ".join(parts[start:end]).strip()
    return cleaned or title


# Bracket / parenthesis group removal for titles.
# Leading round-paren group at the very start followed by more text is part
# of the title itself: "(I Can't Get No) Satisfaction" → keep the group.
_LEADING_GROUP_RE = re.compile(r"^\s*\([^()\[\]{}（）［］【】]*\)(?=\s*\S)")
# Any closed bracket group: (…), […], {…}, 【…】 (no nested brackets inside).
_GROUP_RE = re.compile(r"\s*[\(\[\{（［【][^()\[\]{}（）［］【】]*[\)\]\}）］】]")
# Dangling unclosed group up to end of string.
_DANGLING_RE = re.compile(r"\s*[\(\[\{（［【][^)\]\}）］】]*$")


def strip_bracket_groups(text: str) -> str:
    """Remove every bracket/parenthesis group and its content.

    Closed groups are removed iteratively (nested included).  An unclosed
    group is removed up to end of string.  Trailing " | texto" / "｜ texto"
    and "#hashtag" tails are removed.  A leading round-paren group followed
    by more text is part of the title and is preserved.  If the result would
    be empty, the original text is returned unchanged.
    """
    if not text:
        return text
    head, body = "", text
    m = _LEADING_GROUP_RE.match(body)
    if m:
        head, body = body[: m.end()], body[m.end() :]
    prev = None
    while prev != body:
        prev = body
        body = _GROUP_RE.sub("", body)
    body = _DANGLING_RE.sub("", body)
    body = re.sub(r"\s+[|｜]\s+.*$", "", body)
    body = re.sub(r"\s+#\w+", "", body)
    out = (head + body).strip()
    return out or text.strip()


def clean_title(title: str) -> str:
    """Remove YouTube noise from a track title.

    Examples:
        "Bohemian Rhapsody (Official Video)" → "Bohemian Rhapsody"
        "Shape of You [Lyrics]" → "Shape of You"
        "Blinding Lights (feat. Kendrick Lamar)" → "Blinding Lights"
        "JON CARLO - Jon Carlo - Quema Mi Vida" → "Quema Mi Vida"
        "Mi Gran Pasión (Audio Oficial) - Musica Catolica" → "Mi Gran Pasión"
    """
    if not title:
        return title
    # Strip repeated artist prefix first (before other noise removal)
    cleaned, _ = _strip_repeated_artist_prefix(title)
    cleaned = _TITLE_NOISE_RE.sub("", cleaned)
    # Remove trailing genre/channel suffixes like "- Musica Catolica"
    cleaned = _TRAILING_SUFFIX_RE.sub("", cleaned)
    # Strip bracket/parenthesis groups ([...], (...), {…}, 【…】) and
    # trailing separators (|, #hashtags).  Collaborators inside brackets
    # are extracted to the artist before the group itself is removed.
    cleaned = strip_bracket_groups(cleaned)
    cleaned = cleaned.replace("–", "-").replace("—", "-")
    # Normalise dash separators but keep meaningful ones inside title
    cleaned = _WS_RE.sub(" ", cleaned).strip(" -–—|")
    return cleaned.strip()


# Collaborator separators in artist metadata: "A, B", "A; B", "A & B",
# "A feat. B", "A ft. B", "A x B", "A × B".  The search uses ONLY the
# primary (first) artist — providers match far better on a single name
# than on the full collaborator list YouTube Music puts in the tag.
_COLLAB_SEP_RE = re.compile(
    r"\s*(?:[,;]\s*|&\s*|(?<=\s)[x×](?=\s+(?!(?:feat|ft|featuring)\b)\w)\s*|×\s*|(?<!\w)feat\.?\s+|(?<!\w)ft\.?\s+|(?<!\w)featuring\s+)",
    re.IGNORECASE,
)


def primary_artist(artist: str) -> str:
    """Return only the main artist, dropping every collaborator.

    Examples:
        "Un Corazón, Kim Richards, Marco Barrientos" → "Un Corazón"
        "Artist feat. Guest"                          → "Artist"
        "Artist & Guest"                              → "Artist"
        "Artist x Guest"                              → "Artist"
        "X Ambassadors"                               → "X Ambassadors"
            (a leading standalone "x" is part of the name, not a separator)
    """
    if not artist:
        return artist
    artist = _ARTIST_TOPIC_RE.sub("", artist)
    for match in _COLLAB_SEP_RE.finditer(artist):
        if match.start() > 0:
            # rstrip("(") covers "Artist (feat. B)" → "Artist", not "Artist (".
            return artist[: match.start()].strip().rstrip("(").strip()
    return artist.strip()


def clean_artist(artist: str) -> str:
    """Remove YouTube Music " - Topic" channel suffix and noise, and
    keep only the primary artist (see :func:`primary_artist`)."""
    if not artist:
        return artist
    cleaned = _ARTIST_TOPIC_RE.sub("", artist)
    cleaned = primary_artist(cleaned)
    cleaned = _WS_RE.sub(" ", cleaned).strip(" -–—|")
    return cleaned.strip()


#: "ArtistVEVO" / "Artist - VEVO" channel suffixes.
_ARTIST_VEVO_RE = re.compile(r"\s*(?:-\s*)?VEVO\s*$", re.IGNORECASE)


def clean_artist_keep_collabs(artist: str) -> str:
    """Like :func:`clean_artist` but KEEPS every collaborator.

    Used for the final file name / artist tag, where the user wants
    "artista y colaboradores" (``A, B & C``), while lyric searches use
    only :func:`primary_artist`.

    Removes the YouTube Music ``- Topic`` and ``VEVO`` suffixes, drops
    duplicated names and normalises separators:

        "A - Topic"            → "A"
        "A, B, A"              → "A, B"
        "A & B"                → "A, B"
        "ArtistVEVO"           → "Artist"
    """
    if not artist:
        return artist
    cleaned = _ARTIST_TOPIC_RE.sub("", artist)
    cleaned = _ARTIST_VEVO_RE.sub("", cleaned)
    cleaned = _WS_RE.sub(" ", cleaned).strip(" -–—|")
    if not cleaned:
        return ""
    segments = [s.strip() for s in re.split(r"\s*[,;]\s*|\s+&\s+|\s+[xX]\s+", cleaned) if s.strip()]
    if not segments:
        return cleaned
    seen: set[str] = set()
    unique: list[str] = []
    for seg in segments:
        key = normalize_unicode(seg)
        if key in seen:
            continue
        seen.add(key)
        unique.append(seg)
    return ", ".join(unique)


def split_feat(title: str) -> tuple[str, str | None]:
    """Split ``feat.`` / ``ft.`` artists out of a title.

    Handles ``(feat. ...)``, ``(ft. ...)``, ``[feat. ...]``, ``[ft ...]``,
    ``(with X)`` and ``(w/ X)`` forms, anywhere in the string.
    Returns ``(clean_title, feat_artist)``.
    """
    if not title:
        return title, None
    # Try parenthetical/bracket form first — matches anywhere in the string.
    m = _FEAT_PAREN_RE.search(title)
    if m:
        return title[: m.start()].strip(), m.group(1).strip()
    # Fallback to standard form (no parentheses/brackets).
    m = re.search(r"\s+(?:feat\.?|ft\.?|featuring|with|w/)\s+(.+?)\s*$", title, re.IGNORECASE)
    if m:
        return title[: m.start()].strip(), m.group(1).strip()
    return title, None


# Patterns that indicate the artist field is actually a playlist/channel
# name rather than a real artist.  When detected, we fall back to parsing
# the filename for the actual artist and title.
_SUSPICIOUS_ARTIST_PATTERNS = [
    r"\bhits\b",
    r"\bplaylist\b",
    r"\bcompilation\b",
    r"\bvarious\s+artists\b",
    r"\bbest\s+of\b",
    r"\btop\s+\d+",
    r"\b60['’]?s\s+70['’]?s\b",
    r"\b70['’]?s\s+80['’]?s\b",
    r"\b80['’]?s\s+90['’]?s\b",
    r"\b90['’]?s\b",
    r"\b\d+['’]?s\b.*\b\d+['’]?s\b",  # e.g. "70s 80s"
    r"\bchannel\b",
    r"\btopic\b",
    r"\bvevo\b",
    r"\bmusic\s+official\b",
    r"\bofficial\s+music\b",
]
_SUSPICIOUS_ARTIST_RE = re.compile("|".join(_SUSPICIOUS_ARTIST_PATTERNS), re.IGNORECASE)


def is_suspicious_artist(artist: str) -> bool:
    """Return True if the artist string looks like a playlist/channel name.

    Examples of suspicious artists:
        "60's 70's 80's 90's Hits"
        "Various Artists"
        "70s 80s"
        "Phillip Boa and the Voodooclub - 60's 70's 80's 90's 10"
    """
    if not artist:
        return False
    return bool(_SUSPICIOUS_ARTIST_RE.search(artist))


def _strip_known_extension(filename: str) -> str:
    """Quitar sólo extensiones conocidas, nunca un punto dentro del título.

    Los caller (p. ej. ``clean_names.plan_track_name``) ya pasan el nombre
    sin extensión.  Un ``rsplit(".", 1)`` ciego recortaba títulos como
    "The Killers - Mr. Brightside" → "The Killers - Mr".  Importamos
    ``clean_names`` de forma diferida para evitar el ciclo de imports
    (ese módulo ya importa ``clean_title`` de aquí).
    """
    from otterrip_core.clean_names import ALLOWED_EXTS, container_ext, split_ext

    stem, ext = split_ext(filename)
    if ext and container_ext(ext).lower() in ALLOWED_EXTS:
        return stem
    return filename


def parse_filename_for_metadata(
    filename: str,
) -> tuple[str, str]:
    """Extract title and artist from a typical yt-dlp filename.

    Handles common patterns:
        "001 - Artist - Title.ext"       → ("Title", "Artist")
        "Artist - Title.ext"             → ("Title", "Artist")
        "001 - Title.ext"                → ("Title", "")
        "Title.ext"                      → ("Title", "")

    Returns ``(title, artist)``.
    """
    # Strip only *known* extensions ("Mr. Brightside" must keep its dot).
    stem = _strip_known_extension(filename)
    # Normalise dashes
    norm = stem.replace("–", "-").replace("—", "-")
    parts = [p.strip() for p in norm.split(" - ")]

    if len(parts) >= 3:
        # "001 - Artist - Title" — first part is a track number
        first = parts[0]
        if first.isdigit() or (len(first) <= 3 and first.replace(" ", "").isdigit()):
            return clean_title(parts[2]), clean_artist(parts[1])
        # "Artist1, Artist2 - Title" or similar — all parts are meaningful
        return clean_title(parts[-1]), clean_artist(" - ".join(parts[:-1]))
    elif len(parts) == 2:
        first = parts[0]
        if first.isdigit() or (len(first) <= 3 and first.replace(" ", "").isdigit()):
            # "001 - Title"
            return clean_title(parts[1]), ""
        # "Artist - Title"
        return clean_title(parts[1]), clean_artist(parts[0])
    else:
        # Just a title
        return clean_title(stem), ""


def build_query_terms(
    title: str,
    artist: str,
    album: str = "",
    feat_artist: str | None = None,
    filename: str = "",
) -> dict[str, str]:
    """Build cleaned query terms for provider lookups.

    Returns a dict with keys ``title``, ``artist``, ``album`` and
    ``search`` (combined title + artist for fallback providers).

    When the title contains a repeated artist prefix (e.g. "JON CARLO - Jon Carlo -
    Quema Mi Vida") and the artist field is empty, the artist name is extracted
    from the title automatically.

    When the artist field looks like a playlist/channel name (e.g. "60's 70's
    80's 90's Hits") and a ``filename`` is provided, the function falls back
    to parsing the filename for the actual artist and title.
    """
    # ── Fallback: parse filename when artist is suspicious ──
    # Clean first: a legitimate "Adele - Topic" channel suffix must not
    # look suspicious (the "topic" pattern would otherwise trigger the
    # filename fallback and its noisier title).
    _clean_check = clean_artist(artist) if artist else ""
    if filename and (not _clean_check or is_suspicious_artist(_clean_check)):
        fn_title, fn_artist = parse_filename_for_metadata(filename)
        if fn_artist:
            # Use filename-derived metadata — it's more reliable than the tags
            title = fn_title or title
            artist = fn_artist
            logger = __import__("logging", fromlist=["getLogger"]).getLogger(__name__)
            logger.info(
                "metadatos sospechosos '%s' → fallback filename: artist='%s', title='%s'",
                artist,
                fn_artist,
                fn_title,
            )

    # Strip repeated artist prefix and extract artist if available
    stripped_title, extracted_artist = _strip_repeated_artist_prefix(title)
    clean_t = clean_title(stripped_title)

    # Use extracted artist from title if the provided artist is empty
    if not artist and extracted_artist:
        clean_a = clean_artist(extracted_artist)
    else:
        clean_a = clean_artist(artist)

    # Remove the artist from compound titles — "Artist - Song",
    # "Song - Artist", "Song - Artist - Playlist". Accent/case-insensitive:
    # including the artist again in the title makes the query overly
    # specific and exact-match providers fail to find the track.  Every
    # collaborator segment is tried, not only the primary artist, so
    # "Song - A, B" also reduces to "Song".
    if clean_t:
        candidates = [clean_a] if clean_a else []
        for seg in re.split(r"[,;&]", artist or ""):
            seg = seg.strip()
            if seg and seg not in candidates:
                candidates.append(seg)
        for cand in candidates:
            stripped = strip_artist_from_title(clean_t, cand)
            if stripped and stripped != clean_t:
                clean_t = stripped
                break
        # Also handle "Artist: Song" form (length-guarded: NFKD can change
        # the string length, in which case we skip the slice).
        n_t = normalize_unicode(clean_t)
        n_prefix = normalize_unicode(clean_a + ":")
        if n_t.startswith(n_prefix) and len(n_t) == len(clean_t) and len(n_prefix) == len(clean_a) + 1:
            clean_t = clean_t[len(clean_a) + 1 :].strip()

    # NOTE: ``feat_artist`` is deliberately NOT appended to the query.
    # The search is made with only the primary artist and the song name;
    # adding every collaborator ("Artist Guest") makes exact-match
    # providers (LRCLIB /api/get) fail.  The parameter is kept for API
    # compatibility with callers that already extracted it.
    _ = feat_artist

    return {
        "title": clean_t,
        "artist": clean_a,
        "album": _clean_album(album),
        "search": f"{clean_t} {clean_a}".strip(),
    }
