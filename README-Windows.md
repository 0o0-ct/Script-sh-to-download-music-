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
| **Proxy** | Configurar proxy de red para yt-dlp |
| **Gestor de playlists** | Exportar/sincronizar/listar playlists M3U |
| **Organizar biblioteca** | Organizar archivos con plantillas personalizadas |
| **Suscripciones** | Suscribirse a playlists para descargas automáticas |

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
- Si falta `lib\otterrip_core`, lo **restaura** desde el paquete
  `otterrip-backend-*.tar.gz` incluido en la carpeta del proyecto.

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
- Actualiza yt-dlp y vuelve a intentarlo; el lanzador lo actualiza al iniciar.
- Usa el menú 15 para configurar cookies de tu navegador o un archivo cookies.txt.
- Usa el menú 17 para configurar un proxy si estás detrás de uno.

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

# Barra de progreso de Windows (PowerShell puro)
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_otter_progress.ps1
```

En Windows, algunas pruebas heredadas de la versión Linux (bash, uv, rutas
POSIX) se omiten o fallan por el sistema operativo; las del backend, limpieza
de nombres, letras y barra de progreso se ejecutan normalmente.

## 📝 Licencia

Misma licencia que el proyecto original (MIT/Apache-2.0). Ver `LICENSE`.

## 🔗 Enlaces

- **Repositorio original**: https://github.com/0o0-ct/Script-sh-to-download-music-
- **LRCLIB API**: https://lrclib.net
- **syncedlyrics**: https://github.com/moose2312/syncedlyrics
