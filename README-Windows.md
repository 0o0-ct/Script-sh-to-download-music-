# OtterSplash v8.0 - Windows Edition

Lanzador de PowerShell para Windows de **OtterRip**. Tiene su propio menú y
todavía no incluye todas las opciones de línea de comandos de la versión Linux.

## 🚀 Inicio rápido

### Opción 1: Descargar el repositorio completo (recomendado)

Descarga el repositorio con **Code → Download ZIP** en GitHub y extrae la
carpeta, o clónalo con Git. No descargues solamente el `.bat` o el `.ps1`: el
lanzador necesita `lib/` y `requirements.txt` para las funciones Python.

Haz **doble clic en `OtterSplash.bat`** desde la carpeta extraída. Este es
el lanzador Windows actual. `download-music_v7-windows.bat` es una copia
independiente alternativa; esta guía corresponde a `OtterSplash.bat`.

### Opción 2: Desde PowerShell
```powershell
# Alternativa desde PowerShell, en la carpeta del repositorio
.\OtterSplash.ps1

# Si la política de ejecución bloquea el script
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\OtterSplash.ps1

# Modo diagnostico (reporte para soporte)
OtterSplash.bat --diagnostico
```

## ✨ Características

| Función | Descripción |
|---------|-------------|
| **Descarga de audio** | YouTube, YouTube Music, playlists, álbumes |
| **Formatos** | MP3, M4A (AAC), FLAC, Opus, WAV, Original |
| **Calidades** | 320k, 256k, 160k, Lossless (16/44.1, 24/96) |
| **Barra de progreso** | Fija, con % de la canción en curso y avance global de la playlist/álbum |
| **Paralelismo** | 1-32 workers concurrentes para playlists/álbumes |
| **Limpieza de nombres** | `Artista feat. Colaborador - Canción` (quita `[Official Video]`, `(HD)`, IDs…) |
| **Letras** | Todas las plataformas: LRCLIB + Musixmatch + NetEase + Megalobiz + Genius |
| **2ª pasada de letras** | Reintenta automáticamente las pistas que quedaron sin letra |
| **Auto-alineación** | Ajusta las letras sincronizadas al audio usando librosa |
| **Metadatos** | Reparación automática (portada, artista/título, colaboradores) |
| **Portadas** | Automáticas (thumbnail) o manuales (JPG/PNG) |
| **Configuración** | Persistente en `%APPDATA%\OtterSplash\config.json` |
| **Cola de descargas** | Añadir, listar, cancelar y procesar URLs en cola |
| **Biblioteca musical** | Informe, duplicados, carátulas y letras faltantes |
| **Diagnóstico** | Comprobación completa del sistema |
| **Gestor de letras** | Verificar, reparar, desplazar offset, overrides |
| **Conversor de audio** | Convertir archivos locales entre formatos |
| **Cookies** | Configurar cookies de navegador o archivo cookies.txt |
| **Historial** | Ver y limpiar historial de descargas |
| **Proxy** | Configurar proxy de red para yt-dlp (credenciales enmascaradas en consola y logs) |
| **Gestor de playlists** | Exportar/sincronizar/listar playlists M3U |
| **Organizar biblioteca** | Organizar archivos con plantillas personalizadas |
| **Suscripciones** | Suscribirse a playlists; en Windows usa el Programador de tareas |
| **Runtime JS** | Detecta Deno/Node/Bun/QuickJS para las descargas de YouTube |
| **Normalización** | Ajuste de volumen opcional (ReplayGain o loudnorm) al terminar |
| **Reintentos** | Repite las pistas fallidas (0-10 pasadas, por defecto 1) |
| **Avisos** | Notificación de escritorio al terminar una descarga |
| **Descargas verificadas** | SHA-256 de ffmpeg/yt-dlp y del paquete del backend cuando está disponible |

## 📋 Requisitos

- **Windows 10/11** (PowerShell 5.1+ incluido, o PowerShell 7+)
- **ffmpeg** (obligatorio para extraer y convertir audio)
- **yt-dlp** (obligatorio; el lanzador intenta instalarlo)
- **Python 3.9+** (opcional para descargar; necesario para metadatos y letras)

## 🛠 Instalación de dependencias

Al iniciar, el script intenta instalar `ffmpeg` y `yt-dlp` usando (en orden de
preferencia):

1. **winget** (Windows Package Manager - incluido en Windows 10/11)
2. **scoop** (si lo tienes instalado)
3. **chocolatey** (si lo tienes instalado)
4. **Descarga directa** (fallback para yt-dlp)

Si la instalación automática falla, instala cada paquete por separado:
```powershell
# winget (recomendado; un paquete por comando)
winget install -e --id Gyan.FFmpeg
winget install -e --id yt-dlp.yt-dlp
winget install -e --id Python.Python.3.12

# scoop
scoop install ffmpeg yt-dlp python

# chocolatey
choco install ffmpeg yt-dlp python
```

Además, OtterSplash funciona de forma autónoma en cada arranque:

- Instala **ffmpeg** y **yt-dlp** con winget/scoop/choco si están disponibles y,
  si no, los descarga directamente (ffmpeg desde gyan.dev; yt-dlp desde GitHub).
- Instala **Python** automáticamente con winget si no lo encuentra.
- Crea un entorno virtual privado en `%LOCALAPPDATA%\OtterSplash\venv` e instala
  allí `requirements.txt` (con reintento sin caché si falla). La primera
  instalación puede tardar unos minutos.
- Intenta instalar **librosa** (opcional, solo si la auto-alineación está
  activa); nunca instala `stable-ts`/PyTorch. Si falla, el programa sigue funcionando.
- Detecta un **runtime JS** para YouTube (Deno, Node, Bun o QuickJS). Si no hay
  ninguno y `winget` está disponible, ofrece instalar Deno.
- Verifica con **SHA-256** las descargas directas de ffmpeg y yt-dlp cuando el
  proyecto publica el hash; si no coincide, cancela esa instalación. Si el hash
  no se puede obtener, avisa y continúa.
- Actualiza `yt-dlp` como máximo **una vez cada 24 h**, y solo el ejecutable que
  gestiona el propio lanzador en `bin\` (nunca el de winget/scoop/choco).
  Respeta `OTTERRIP_CHECK_UPDATES=false` en `config.json`.
- Si falta `lib\otterrip_core`, lo **restaura** desde
  `packages\otterrip-backend-v<versión>.tar.gz` (o, si no existe, desde el
  `otterrip-backend-*.tar.gz` de la raíz eligiendo la versión semántica más
  alta). Cuando el paquete coincide con la versión actual, comprueba su SHA-256
  contra el `BACKEND_SHA256` de `Down-Linux-music_v7.sh` y valida que el tar no
  contenga rutas absolutas, `..` ni unidades de disco antes de extraerlo.
- Depura los logs: conserva los `ottersplash_*.log` de los últimos 14 días y
  como máximo los 20 más recientes.

Los errores de los instaladores y de `pip` se muestran en la consola; no
cierres la ventana hasta leerlos.

## 📁 Estructura de directorios

```
%APPDATA%\OtterSplash\          # Configuración (config.json)
%LOCALAPPDATA%\OtterSplash\     # Datos, caché, estado, venv Python
%LOCALAPPDATA%\OtterSplash\logs # Logs de diagnóstico
%USERPROFILE%\Music\OtterSplash\ # Carpeta de descargas por defecto
```

Archivos clave del lanzador:

```
OtterSplash.bat / OtterSplash.ps1   # interfaz de Windows
otter.conf                          # reglas de limpieza de títulos para yt-dlp
lib/OtterProgress.ps1               # barra de progreso fija de las descargas
lib/otterrip_core/                  # backend Python (descarga, letras, nombres, tags)
```

## ⌨️ Menú principal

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
  4) Configurar descargas paralelas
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
  22) Opciones avanzadas (normalización, reintentos, avisos)
  0) Salir
```

## 🎵 Uso típico

1. **Ejecuta** `OtterSplash.bat` (doble clic)
2. **Opción 1** → Pega la URL de YouTube/YouTube Music
3. **Elige carpeta** → Se abre el selector de carpetas de Windows
4. **Espera** → Barra fija de progreso (canción en curso + total de la playlist/álbum)
5. **Limpieza automática** → Los archivos quedan como `Artista feat. Colaborador - Canción`
6. **Letras** → Se buscan letras sincronizadas con solo el artista principal y el
   nombre de la canción, se incrustan y al final hay una **segunda pasada**
   para las que no se encontraron

## 🔤 Limpieza de nombres

Después de descargar, cada archivo se renombra usando sus etiquetas:

```
Entrada:  JAWED - Me at the zoo (Official Video) [HD] [jNQXAC9IVRw].mp3
Salida:   jawed - Me at the zoo.mp3
```

- Se eliminan etiquetas de YouTube: `[Official Music Video]`, `(Lyrics)`,
  `[HD]`, `(4K)`, `(Audio Oficial)`, IDs de vídeo, `- Topic`, `VEVO`, etc.
- Se conserva el artista y sus colaboradores (`A feat. B`, `A, B`).
- Los `.lrc`, portadas y subtítulos acompañan al audio renombrado.
- Las etiquetas internas también se corrigen.

## 🧩 Opciones avanzadas (menú 22)

Este menú es aditivo: no cambia la numeración 1-21 ni los valores por defecto.

```
  1) Normalizar volumen al terminar: OFF        (NORMALIZE_VOLUME)
  2) Modo de normalización: replaygain          (NORMALIZE_MODE)
  3) Conservar miniatura del video: OFF         (KEEP_VIDEO_THUMBNAIL)
  4) Reintentos de pistas fallidas: 1           (MAX_RETRY_PASSES)
  5) Notificación al terminar: ON               (OTTERRIP_NOTIFY)
```

- **Normalizar volumen**: tras descargar ejecuta
  `py_core normalize <destino> --mode replaygain|loudnorm`.
- **Conservar miniatura del video**: si está activado y hay una portada manual,
  se mantiene la miniatura incrustada por yt-dlp en lugar de sustituirla.
- **Reintentos**: repite las pistas fallidas hasta N pasadas (0-10). El archivo
  `--download-archive` evita volver a bajar las que ya terminaron.
- **Notificación**: globo de Windows al terminar, sin módulos externos.
- Los cambios se guardan en `config.json` al instante.

## 🟨 Runtime JS para YouTube

YouTube puede exigir un runtime JavaScript externo. OtterSplash detecta, en
este orden, **Deno**, **Node**, **Bun** y **QuickJS** (`qjs`). Deno funciona sin
argumentos extra; para los demás se pasa `--js-runtimes <nombre>` solo si el
yt-dlp instalado admite esa opción. Si no hay ninguno, se muestra un aviso y,
con `winget` disponible, se ofrece instalar Deno (`DenoLand.Deno`). El estado
aparece en `--diagnostico`.

## 🔐 Proxy y credenciales

El proxy se guarda en `config.json` (clave `OTTERRIP_PROXY`) tal cual, porque
yt-dlp lo necesita para conectarse. En la consola, en el comando mostrado y en
los logs, las credenciales `usuario:clave@` se muestran como `***@`.

## ⚙️ Configuración persistente (config.json)

- Solo se cargan las claves conocidas (lista blanca compartida con el guardado);
  cualquier clave o valor no válido se ignora con un aviso y se mantiene el
  valor por defecto.
- El guardado es **atómico** (archivo temporal + `Move-Item -Force`).
- Se validan rangos: `PARALLEL_JOBS` 1-32, `QUALITY_CHOICE` 1-8, duraciones,
  `MAX_RETRY_PASSES` 0-10, `LYRICS_MIN_CONFIDENCE` 0-1 y `LYRICS_OFFSET_MS`
  ±60000.
- Si `config.json` está corrupto, se renombra a
  `config.json.corrupt-<fecha>` y se continúa con los valores por defecto.

## 📅 Suscripciones en Windows

El backend configura un timer de **systemd**, que no existe en Windows. Por eso,
en Windows la opción 5 del menú de suscripciones crea una **tarea del Programador
de tareas** (`OtterSplashSubscriptions`) que ejecuta diariamente a las 03:30:

```
python -m otterrip_core subscriptions check --download
```

La tarea define `OTTERRIP_STATE_DIR`, `OTTERRIP_DATA_DIR`, `OTTERRIP_CACHE_DIR`,
`OTTERRIP_DOWNLOAD_DIR` y `PYTHONPATH`, y escribe su salida en
`%LOCALAPPDATA%\OtterSplash\logs\subscriptions.log`. Elegir "No" en el menú
elimina la tarea. No se modifica el backend Python.

## 🎤 Búsqueda de letras

1. Se consulta **LRCLIB primero** y luego **todas las plataformas**
   disponibles vía `syncedlyrics` (Musixmatch, NetEase, Megalobiz, Genius).
2. La consulta usa **solo el artista principal + el nombre de la canción**
   (sin colaboradores ni ruido de YouTube), lo que mejora la coincidencia.
3. Se prefiere **letra sincronizada** (LRC) y, si `librosa` está instalado,
   se auto-alinea con el audio real.
4. Si no hay letra sincronizada, la segunda pasada acepta texto plano.
5. La letra se incrusta en el audio (ID3/FLAC/M4A/Opus/WAV) y se escribe un
   `.lrc` de acompañamiento.

## ⚙️ Configuración avanzada (Opción 7 - Letras)

```
  Estado:        ACTIVO
  Modo:          embed (Incrustar en tags)
  Servidor API:  https://lrclib.net
  Motores:       LRCLIB + Multi-Web (Musixmatch, NetEase, Megalobiz)

  1) Activar/Desactivar letras
  2) Modo: Incrustar en archivo (ID3/FLAC/M4A/Opus)
  3) Modo: Archivo .lrc/.txt separado
  4) Servidor Oficial LRCLIB
  5) Servidor Local (http://localhost:3300)
  6) URL personalizada
  7) Auto-alineación con audio: ON/OFF
  8) Instalar librosa (para auto-alineación)
```

## 🔧 Solución de problemas

### "No se puede cargar el archivo... porque la ejecución de scripts está deshabilitada"
Usa el archivo `.bat` incluido, o ejecuta:
```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

### Error 403 / 429 de YouTube
- Actualiza yt-dlp y vuelve a intentarlo. El lanzador actualiza como máximo una
  vez cada 24 h el `yt-dlp.exe` que gestiona en `bin\`; para el instalado con
  winget/scoop/choco, actualízalo con su propio gestor.
- Usa el menú 15 para configurar cookies de tu navegador o un archivo cookies.txt.
- Usa el menú 17 para configurar un proxy si estás detrás de uno.
- Si usas muchos workers, baja `PARALLEL_JOBS` (más de 8 aumenta el riesgo de 429).
- Comprueba el runtime JS en `--diagnostico`; si falta, instala Deno.

### Python no encontrado / falla la instalación de dependencias
- Instala Python: `winget install Python.Python.3.12`
- Cierra y vuelve a abrir el lanzador para que Windows detecte la instalación.
- Revisa el error de `pip` en la consola. Las dependencias van en el entorno
  virtual, no en el Python global.

### Letras no se encuentran
- Verifica que `syncedlyrics` esté instalado (se instala automáticamente con Python).
- Prueba servidor local LRCLIB (Opción 5 en menú de letras).
- La auto-alineación (Opción 7) requiere `librosa` (Opción 8 para instalar).

### La ventana se cierra sola
- Siempre usa `OtterSplash.bat` (no ejecutes el `.ps1` directamente por doble clic).
- El `.bat` siempre pausa al final mostrando el código de salida.
- Si el problema persiste, ejecuta `OtterSplash.bat --diagnostico` y envía el reporte.

### SmartScreen / Antivirus
- Si Windows SmartScreen bloquea el archivo, haz clic en "Más información" y luego "Ejecutar de todos modos".
- Algunos antivirus pueden detectar yt-dlp como falso positivo. Añade una exclusión si es necesario.

### Ejecución desde consola
```cmd
:: Desde cmd.exe
OtterSplash.bat

:: Desde PowerShell
.\OtterSplash.bat

:: Modo diagnostico
OtterSplash.bat --diagnostico
```

## 🧪 Pruebas

```powershell
# Suite del backend Python (con las dependencias de requirements.txt)
$env:PYTHONPATH = 'lib'
python -m pytest tests -q

# Suite de Windows (Pester): lanzador, nombres, config y barra de progreso
Invoke-Pester -Path tests\Windows

# Barra de progreso, script independiente (se conserva por compatibilidad)
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_otter_progress.ps1
```

`tests\Windows` incluye:

- `OtterRip.Tests.ps1` y `OtterRip.Windows.Tests.ps1` (existentes).
- `OtterSplash.Tests.ps1`: funciones del lanzador, `Clean-FileNames`,
  lista blanca/rangos de `config.json`, guardado atómico y menú 22.
- `OtterProgress.Tests.ps1`: equivalente Pester de la barra de progreso.
- `OtterConf.Tests.ps1`: valida las reglas de `otter.conf` con el parser real de
  yt-dlp y una tabla de 28 títulos. Se **omite** si no hay Python + yt-dlp.

En Windows, algunas pruebas heredadas de la versión Linux (bash, uv, rutas
POSIX) se omiten o fallan por el sistema operativo; las del backend, limpieza
de nombres, letras y barra de progreso se ejecutan normalmente.

## 📝 Licencia

Misma licencia que el proyecto original (MIT/Apache-2.0). Ver `LICENSE`.

## 🔗 Enlaces

- **Repositorio original**: https://github.com/0o0-ct/Script-sh-to-download-music-
- **LRCLIB API**: https://lrclib.net
- **syncedlyrics**: https://github.com/moose2312/syncedlyrics
