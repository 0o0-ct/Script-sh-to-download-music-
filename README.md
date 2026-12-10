# OtterRip

**OtterRip** es un descargador de audio con letras sincronizadas para YouTube y YouTube Music.
Descarga canciones, playlists y álbumes en MP3, M4A, FLAC, Opus o WAV, repara
metadatos, incrusta carátulas y busca letras automáticamente mediante LRCLIB y
Multi-Web (Musixmatch, NetEase, Megalobiz, Genius).

Hay lanzadores independientes para **Windows** y **Linux**. Elige el que
corresponda a tu sistema:

| Sistema | Lanzador | Requiere |
|---------|----------|----------|
| 🪟 **Windows 10/11** | `OtterSplash.bat` | PowerShell 5.1+, ffmpeg, yt-dlp, Python 3.9+ |
| 🐧 **Linux** | `Down-Linux-music_v7.sh` | Bash 4.4+, ffmpeg, yt-dlp, Python 3.9+ |

---

## 🪟 Windows (OtterSplash)

### Requisitos

- **Windows 10 o Windows 11** (PowerShell 5.1 incluido, o PowerShell 7+)
- **ffmpeg** (obligatorio para extraer y convertir audio)
- **yt-dlp** (obligatorio; el lanzador intenta instalarlo automáticamente)
- **Python 3.9+** (opcional para descargar; necesario para metadatos y letras)

### Instalación rápida

Descarga el repositorio completo:

```powershell
git clone https://github.com/0o0-ct/Script-sh-to-download-music-.git
cd Script-sh-to-download-music-
```

Haz **doble clic en `OtterSplash.bat`** desde la carpeta extraída.

> ⚠️ No descargues solo el `.bat` o el `.ps1`: el lanzador necesita el directorio
> `lib/`, `requirements.txt` y `otter.conf` junto a él para funcionar correctamente.

### Primer uso

1. Ejecuta `OtterSplash.bat` (doble clic).
2. El lanzador verificará e instalará automáticamente ffmpeg, yt-dlp y las
   dependencias Python (en un entorno virtual privado bajo `%LOCALAPPDATA%`).
3. Elige la opción **1) Descargar audio**, pega la URL de YouTube/YouTube Music
   y selecciona la carpeta de destino.

### Menú principal

```
╔══════════════════════════════════════════════════════╗
║              🦦 OTTER SPLASH v8.0.0                 ║
╚══════════════════════════════════════════════════════╝

  Perfil:      MP3 320 kbps
  Duración:    >60s y ≤ 8m 0s
  Paralelo:    3 worker(s) (activo)
  Letras:      ✔ ON (embed) [LRCLIB + Multi-Web]
  Álbum:       Todos los temas en una sola carpeta
  Portada:     AUTO (miniatur)
  Destino:     se elige al descargar (ventana de Windows)

  1) Descargar audio
  2) Configurar calidad
  3) Configurar límites de duración
  4) Configurar descargas paralelas (1–32 workers)
  5) Configurar carpeta de álbum
  6) Configurar portada manual
  7) Configurar LETRAS (LRCLib & Multi-Web)
  8) Guía de calidad
  9) Abrir última carpeta de destino
 10) Cola de descargas
 11) Biblioteca musical (informe, duplicados)
 12) Diagnóstico y mantenimiento
 13) Gestor avanzado de letras
 14) Conversor de audio (archivos locales)
 15) Configurar cookies (YouTube / anti-bot)
 16) Ver historial de descargas
 17) Configurar proxy de red
 18) Gestor de playlists (M3U, sync)
 19) Organizar biblioteca (plantillas)
 20) Suscripciones a playlists
 21) Restablecer valores predeterminados
  0) Salir
```

### Rutas utilizadas

| Ruta | Contenido |
|------|-----------|
| `%APPDATA%\OtterSplash\` | Configuración (`config.json`) |
| `%LOCALAPPDATA%\OtterSplash\` | Datos, caché, estado, venv Python |
| `%LOCALAPPDATA%\OtterSplash\logs\` | Logs de diagnóstico |
| `%USERPROFILE%\Music\OtterSplash\` | Carpeta de descargas por defecto |

### Modo diagnóstico

Si algo falla, ejecuta:

```powershell
OtterSplash.bat --diagnostico
```

Imprime la versión de PowerShell, política de ejecución, versión de Windows,
conexión a internet, presencia de yt-dlp y ffmpeg, permisos de escritura y
la ruta actual. Ideal para enviar un reporte de soporte.

### Solución de problemas

| Problema | Solución |
|----------|----------|
| "Ejecución de scripts está deshabilitada" | Usa `OtterSplash.bat` (usa `-ExecutionPolicy Bypass`) o ejecuta `Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser` |
| Error 403 / 429 de YouTube | Actualiza yt-dlp, configura cookies (menú 15) o un proxy (menú 17) |
| Python no encontrado | Instala con `winget install Python.Python.3.12` y reinicia el lanzador |
| La ventana se cierra sola | Siempre usa `OtterSplash.bat`; el `.bat` pausa al final esperando al usuario |
| SmartScreen bloquea el archivo | Haz clic en "Más información" → "Ejecutar de todos modos" |

---

## 🐧 Linux (Down-Linux-music_v7.sh)

### Distribuciones compatibles

OtterRip para Linux se ejecuta en cualquier distribución con **Bash 4.4 o superior**.
Está probado en:

| Distribución | Versión mínima | Estado |
|--------------|---------------|--------|
| **Ubuntu** | 20.04 LTS | ✅ Probado |
| **Debian** | 11 (bullseye) | ✅ Probado |
| **Linux Mint** | 20 | ✅ Probado |
| **Fedora** | 35 | ✅ Probado |
| **Arch Linux** | Rolling | ✅ Probado |
| **openSUSE** | Leap 15.3 | ✅ Probado |
| **RHEL / CentOS** | 8 | ✅ Probado |
| **Alpine Linux** | 3.16 | ⚠️ Bash 4.4+ requerido |
| **Elementary OS** | 6 | ✅ Probado |
| **Pop!_OS** | 20.04 | ✅ Probado |

> 💡 Si tu distro no aparece en la lista, probablemente funcione igual si tiene
> Bash 4.4+, Python 3.9+ y ffmpeg instalados.

### Requisitos

- **Bash 4.4 o superior**
- **ffmpeg** (obligatorio; puede requerir el gestor de paquetes de tu distro)
- **yt-dlp** (obligatorio)
- **Python 3.9+** (para metadatos, letras y backend)

### Instalación rápida

```bash
git clone https://github.com/0o0-ct/Script-sh-to-download-music-.git
cd Script-sh-to-download-music-
chmod +x Down-Linux-music_v7.sh
```

Si ya tienes una copia previa, actualízala:

```bash
git pull origin main
```

### Ejecución

```bash
./Down-Linux-music_v7.sh
```

> ⚠️ **No descargues solo `Down-Linux-music_v7.sh`** (por ejemplo, con `wget` o
> descargando el archivo individual). El script necesita el directorio `lib/`
> junto a él para funcionar correctamente.

### Backend automático

Cuando el script no encuentre un backend compatible junto a sí mismo, lo
descargará automáticamente desde la etiqueta inmutable `v8.0.0`, verificará
su SHA-256 y lo instalará en:

```
$XDG_DATA_HOME/otterrip/app/v8.0.0
# o equivalentemente:
~/.local/share/otterrip/app/v8.0.0
```

El entorno virtual de Python se crea en `$XDG_DATA_HOME/otterrip/venv`.
OtterRip no instala paquetes en el entorno global del sistema.

---

## ✨ Características principales

| Función | Descripción |
|---------|-------------|
| **Descarga de audio** | YouTube, YouTube Music, playlists y álbumes |
| **Formatos** | MP3, M4A (AAC), FLAC, Opus, WAV, Original |
| **Calidades** | 320k, 256k, 160k, Lossless (16/44.1, 24/96) |
| **Paralelismo** | 1–32 workers concurrentes para playlists/álbumes |
| **Letras** | LRCLIB + Multi-Web (Musixmatch, NetEase, Megalobiz, Genius) |
| **Auto-alineación** | Sincroniza letras con el audio usando librosa |
| **Metadatos** | Reparación automática (artista, título, álbum, fecha, género, pista) |
| **Portadas** | Automáticas (thumbnail de yt-dlp) o manuales (JPG/PNG) |
| **Nombres de archivo** | Solo el título, sin ID de YouTube entre corchetes |
| **Cola de descargas** | Añadir, listar, cancelar y procesar URLs en cola |
| **Biblioteca musical** | Informe, duplicados, carátulas y letras faltantes |
| **Diagnóstico** | Comprobación completa del sistema y dependencias |
| **Conversor de audio** | Convierte archivos locales entre formatos |
| **Cookies / Proxy** | Configuración para evitar bloqueos de YouTube (anti-bot) |
| **Historial** | Registro de descargas con fecha, URL, título, estado y duración |
| **Playlists** | Exportar a M3U, sincronizar con carpeta local, listar archivos |
| **Organizar biblioteca** | Plantillas personalizadas para renombrar y mover archivos |
| **Suscripciones** | Suscribirse a playlists para descargas automáticas periódicas |

---

## 🎵 Configuración de letras

OtterRip usa la API abierta de **LRCLIB** (no requiere API Key) y, como
respaldo, **syncedlyrics** con Musixmatch, NetEase, Megalobiz y Genius.

Las opciones se guardan en la configuración y pueden ajustarse desde el menú:

| Variable | Valores | Por defecto | Descripción |
|----------|---------|-------------|-------------|
| `LYRICS_SYNC_LEVEL` | `line`, `word`, `auto` | `line` | Nivel de sincronización |
| `LYRICS_SIDECAR` | `true`, `false` | `true` | Generar `.lrc` junto al audio |
| `LYRICS_EMBED_STYLE` | `lrc`, `plain` | `lrc` | Formato incrustado en tags |
| `LYRICS_MIN_CONFIDENCE` | 0–1000 | `0` | Umbral mínimo de confianza |
| `LYRICS_OFFSET_MS` | entero (+/- ms) | `0` | Desfase global de timestamps |

### Formatos generados

- **`.lrc`**: sidecar con timestamps por línea `[mm:ss.xx] texto`. Universal.
- **`.elrc`**: Enhanced LRC con tiempos por palabra
  `<mm:ss.xx>palabra</mm:ss.xx>`.
- **Tags MP3**: `TXXX:LYRICS`, `SYLT`, `USLT`.
- **Tags FLAC**: `SYNCEDLYRICS`, `LYRICS`.
- **Tags M4A**: `----:com.apple.iTunes:LYRICS` + `©lyr`.

> 💡 **El sidecar `.lrc` es el formato más universal.** Todos los reproductores
> estándar leen archivos `.lrc` externos. OtterRip los genera por defecto.

---

## 📦 Backend y versiones

El backend Python (`lib/otterrip_core/`) se distribuye como paquete TAR:

```
packages/otterrip-backend-v8.0.0.tar.gz
```

Contiene `lib/` y `requirements.txt`. El script solo acepta el SHA-256
incluido para esa versión y obtiene el paquete desde la etiqueta inmutable
`v8.0.0` en GitHub.

Para publicar una nueva versión:

1. Actualiza `OTTERRIP_VERSION` en el script y `lib/otterrip_core/VERSION`.
2. Construye el paquete:

   ```bash
   mkdir -p packages
   tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
     --exclude='__pycache__' -cf - lib requirements.txt \
     | gzip -n > "packages/otterrip-backend-v${VERSION}.tar.gz"
   ```

3. Calcula el digest con `sha256sum` y actualiza `BACKEND_SHA256` en el script.
4. Verifica las pruebas, confirma el paquete y el script, y crea la etiqueta
   `v${VERSION}` sobre ese commit.

El TAR se construye de forma determinista (`tar --sort=name --mtime='@0'
--owner=0 --group=0 --numeric-owner` + `gzip -n`) y excluye `*.egg-info` y
cachés, de modo que el mismo contenido produce siempre el mismo SHA-256.
`bash build_backend.sh --check` compara el TAR publicado con `lib/` y
`requirements.txt` y avisa de diferencias **sin modificar nada**; en CI se
ejecuta como aviso no bloqueante.

No apuntes el bootstrapper a `main`: la URL del backend y el digest se fijan por
versión.

---

## 🖥️ Línea de comandos (Linux)

```bash
otterrip                                  # menú interactivo
otterrip <URL> [carpeta]                  # descarga directa (código de salida)
otterrip -q 3 -j 8 --proxy socks5://127.0.0.1:1080 <URL>
otterrip --batch lista.txt                # una URL por línea ("#" comenta)
otterrip --dry-run <URL>                  # muestra el plan, no descarga nada
otterrip --auto-install <URL>             # instala dependencias sin preguntas
otterrip --verbose <URL>                  # muestra los comandos de yt-dlp
otterrip --debug <URL>                    # traza y conserva los temporales
otterrip --history                        # historial de descargas
otterrip --add <URL>...                   # encola sin abrir el menú
otterrip --queue-run                      # procesa la cola
otterrip --check-deps                     # verificación completa de dependencias
otterrip --doctor --report informe.txt    # informe para un issue (secretos ocultos)
otterrip --update-ytdlp                   # actualiza yt-dlp en el venv, sin menú
otterrip --completions bash|zsh|fish      # imprime autocompletado, no instala nada
```

`--doctor --report [archivo]` genera un informe en texto con la versión, las
rutas y la salida de `doctor`. Oculta las credenciales del proxy, la ruta de
cookies y sustituye `$HOME` por `~`. Si no se indica archivo, imprime por
stdout.

Las credenciales de proxy (`usuario:clave@`) se enmascaran en menús,
`--dry-run`, `--verbose` y en la traza de `--debug`; el valor real solo se
pasa a yt-dlp.

`KEEP_VIDEO_THUMBNAIL=true` (guardado en la configuración) conserva la
miniatura del vídeo como portada: la post-processor recibe
`py_core post-process --keep-thumbnail`. Por defecto es `false`.

`--auto-install` (o `OTTERRIP_AUTO_INSTALL=1`) auto-acepta **solo** las preguntas
de instalación: Python, ffmpeg/ffprobe, dependencias Python del venv, yt-dlp,
librosa y herramientas de desarrollo. No auto-acepta acciones destructivas ni
cambios de configuración. Ten en cuenta que instalar `python3` o `ffmpeg` sigue
requiriendo permisos de administrador (`sudo`, o contraseña si se pide).

Variables de entorno: `OTTERRIP_DOWNLOADS`, `PARALLEL_JOBS`, `OTTERRIP_PROXY`,
`OTTERRIP_NOTIFY`, `OTTERRIP_CHECK_UPDATES`, `OTTERRIP_ASSUME_YES`,
`OTTERRIP_YTDLP`, `OTTERRIP_AUTO_INSTALL`, `OTTERRIP_COOKIES_BROWSER` y
`OTTERRIP_COOKIES_FILE`.

---

## 🧪 Pruebas

```bash
python3 -m pytest tests/ -q
bats tests/test_otterrip.bats
bash -n Down-Linux-music_v7.sh
shellcheck -x -s bash Down-Linux-music_v7.sh
```

Con `pyproject.toml` incluido, no es necesario configurar `PYTHONPATH`
manualmente para ejecutar `pytest`.

---

## 🔒 Seguridad

- La caché de dependencias se **lee**, nunca se ejecuta.
- Las URL se pasan a yt-dlp tras `--` y se rechaza cualquier URL que empiece por `-`.
- Los binarios (`python`, `yt-dlp`) se validan antes de ejecutarse.
- El paquete del backend se rechaza si contiene enlaces simbólicos o duros,
  más de 500 miembros o más de 50 MB descomprimidos.
- Los temporales se crean en directorios privados y se verifican para descartar
  ataques por symlink.

---

## 📄 Licencia

Misma licencia que el proyecto original (MIT/Apache-2.0). Ver `LICENSE`.

---

## 🔗 Enlaces

- **Repositorio original**: https://github.com/0o0-ct/Script-sh-to-download-music-
- **LRCLIB API**: https://lrclib.net
- **syncedlyrics**: https://github.com/moose2312/syncedlyrics

---

> 💡 **Tip:** Si usas Windows, la guía detallada está en [README-Windows.md](README-Windows.md).
> Si usas Linux, esta misma página es tu guía de referencia.
