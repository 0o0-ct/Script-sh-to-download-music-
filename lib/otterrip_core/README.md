# OtterRip Core — Backend Python

Backend Python para OtterRip v8.0, descargador de audio con letras sincronizadas.

## Arquitectura

Módulos incluidos en el backend (46 archivos `.py`):

```
lib/otterrip_core/
├── __init__.py, __main__.py   # Paquete y dispatcher CLI (py_core)
├── cli.py                    # Subcomandos y parsing de opciones
├── models.py                 # LyricsResult, SyncLevel, SongQuery
│
├── Descarga y postproceso
│   ├── detect_url.py         # Detección de URL (canción/playlist)
│   ├── download_engine.py    # Motor de descarga y reintentos
│   ├── ytdlp_manager.py      # Gestión/actualización de yt-dlp
│   ├── post_process.py       # Metadatos, portada y letras incrustadas
│   ├── clean_names.py        # Limpieza de nombres de archivo
│   ├── query_clean.py        # Normalización de búsquedas
│   ├── normalize.py          # Normalización de volumen
│   ├── convert.py            # Conversor de audio (ffmpeg)
│   ├── cover_art.py          # Portadas
│   └── organize.py           # Organización de biblioteca
│
├── Letras
│   ├── lyrics.py             # Fallback y procesamiento concurrente
│   ├── lyrics_tool.py        # show, compare, shift, convert, set
│   ├── lyrics_bundle.py      # Paquetes de letras
│   ├── lyrics_overrides.py   # Anulaciones manuales
│   ├── lyrics_verify.py      # Verificación de letras
│   ├── lrc_cache.py          # Caché de LRC
│   ├── lrc_validator.py      # Validación LRC
│   ├── enhanced_lrc.py       # LRC enriquecido
│   ├── aligner.py            # Alineación letra↔audio
│   ├── align.py              # Alineación de texto
│   ├── offset.py             # Desplazamiento temporal
│   ├── musicbrainz.py        # Metadatos MusicBrainz
│   ├── audio_fingerprint.py  # Huellas acústicas
│   ├── rate_limiter.py       # Límites de peticiones
│   └── adapters/
│       ├── adapters/__init__.py     # Paquete de adaptadores
│       ├── adapters/base.py         # Interfaz BaseProvider + SongQuery
│       ├── adapters/lrclib.py       # Adaptador LRCLIB.net
│       ├── adapters/multiweb.py     # Adaptador Multi-Web (syncedlyrics)
│       └── adapters/syncedlyrics_adapter.py  # Adaptador syncedlyrics
│
├── Sesiones y estado
│   ├── state_db.py           # Base de datos de estado
│   ├── verify_session.py     # Verificación de integridad
│   ├── merge_sessions.py     # Fusión de sesiones
│   ├── queue.py              # Cola de descargas
│   ├── subscriptions.py      # Suscripciones
│   └── classify_log.py       # Clasificación de errores yt-dlp
│
├── Biblioteca y mantenimiento
│   ├── library.py            # Informe de biblioteca musical
│   ├── playlist_manager.py   # Gestión de playlists
│   ├── fix_metadata.py       # Reparación de metadatos y portadas
│   ├── repair.py             # Reparador con dry-run
│   ├── doctor.py             # Diagnóstico del sistema
│   ├── dashboard.py          # Panel de estado
│   └── rich_output.py        # Salida enriquecida
```

## Motor de Letras

### Fallback y concurrencia

Los proveedores configurados se consultan en orden. Si un proveedor falla,
devuelve contenido vacío o un resultado inválido, se prueba el siguiente. Las
consultas síncronas de `syncedlyrics` se ejecutan fuera del loop de `asyncio`.
Las pistas se procesan concurrentemente con el límite `--jobs`, que el script
Bash ajusta al número configurado de workers.

### Evaluación y selección

Se rechazan resultados vacíos, con confianza menor a 0.3 o que no coincidan en
título/artista normalizados cuando la fuente incluye esos datos. Los resultados
de `syncedlyrics` se solicitan con el texto de título y artista exactos y solo
se aceptan si incluyen entradas LRC válidas.

El mejor resultado se selecciona automáticamente.

### Incrustación

- **MP3**: USLT (texto) + SYLT (sincronizado)
- **FLAC**: LYRICS tag
- **M4A**: ©lyr tag
- **Modo archivo**: .lrc para sincronizadas, .txt para planas

## Proveedores

| Proveedor | Estado | Sync | Auth |
|-----------|--------|------|------|
| LRCLIB | Implementado | Líneas / plana | Ninguna |
| Musixmatch (syncedlyrics) | Implementado | Líneas | Ninguna |
| LRCLIB (syncedlyrics) | Implementado | Líneas / plana | Ninguna |
| NetEase (syncedlyrics) | Implementado | Líneas | Ninguna |
| Megalobiz (syncedlyrics) | Implementado | Líneas | Ninguna |
| Genius (syncedlyrics) | Implementado | Plana | Ninguna |

Las fuentes Multi-Web se consultan secuencialmente. KuGou, BiniLyrics,
PaxSenix, Unison y YouTube Music/Captions no están disponibles en la API
integrada y no se habilitan.

## Comandos

```bash
# Diagnóstico
python3 -m otterrip_core doctor

# Buscar e incrustar letras
python3 -m otterrip_core lyrics <carpeta> mp3 --providers lrclib,multiweb --jobs 3

# Reparar metadatos
python3 -m otterrip_core repair <carpeta> --apply

# Verificar sesión
python3 -m otterrip_core verify-session --session s --ext mp3 --dest d --archive a --out-ok ok --out-failed fail
```

## Tests

```bash
PYTHONPATH=lib python3 -m unittest tests.test_core -v
```
