# OtterRip v8.0 - Windows Edition

Lanzador de PowerShell para Windows de **OtterRip**. Tiene su propio menú y
todavía no incluye todas las opciones de línea de comandos de la versión Linux.

## 🚀 Inicio rápido

### Opción 1: Descargar el repositorio completo (recomendado)

Descarga el repositorio con **Code → Download ZIP** en GitHub y extrae la
carpeta, o clónalo con Git. No descargues solamente el `.bat` o el `.ps1`: el
lanzador necesita `lib/` y `requirements.txt` para las funciones Python.

Haz **doble clic en `OtterRip-Windows.bat`** desde la carpeta extraída. Este es
el lanzador Windows actual. `download-music_v7-windows.bat` es una copia
independiente alternativa; esta guía corresponde a `OtterRip-Windows.bat`.

### Opción 2: Desde PowerShell
```powershell
# Alternativa desde PowerShell, en la carpeta del repositorio
.\OtterRip-Windows.ps1

# Si la política de ejecución bloquea el script
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\OtterRip-Windows.ps1
```

## ✨ Características

| Función | Descripción |
|---------|-------------|
| **Descarga de audio** | YouTube, YouTube Music, playlists, álbumes |
| **Formatos** | MP3, M4A (AAC), FLAC, Opus, WAV, Original |
| **Calidades** | 320k, 256k, 160k, Lossless (16/44.1, 24/96) |
| **Paralelismo** | 1-32 workers concurrentes para playlists/álbumes |
| **Letras** | LRCLIB + Multi-Web (Musixmatch, NetEase, Megalobiz, Genius) |
| **Auto-alineación** | Sincroniza letras con el audio usando librosa |
| **Metadatos** | Reparación automática (MusicBrainz, portada, artista/título) |
| **Portadas** | Automáticas (thumbnail) o manuales (JPG/PNG) |
| **Configuración** | Persistente en `%APPDATA%\OtterRip\config.json` |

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

Cuando Python está disponible, OtterRip crea un entorno virtual privado en
`%LOCALAPPDATA%\OtterRip\venv` e instala allí `requirements.txt`. La primera
instalación puede tardar unos minutos. Los errores de los instaladores y de
`pip` se muestran en la consola; no cierres la ventana hasta leerlos.

## 📁 Estructura de directorios

```
%APPDATA%\OtterRip\          # Configuración (config.json)
%LOCALAPPDATA%\OtterRip\     # Datos, caché, estado, venv Python
%USERPROFILE%\Music\OtterRip\ # Carpeta de descargas por defecto
```

## ⌨️ Menú principal

```
╔══════════════════════════════════════════════════╗
║              🦦 OTTER RIP v8.0                   ║
╚═══════════════════════════════════════════════════╝

  Perfil:      MP3 320 kbps
  Duración:    >60s y ≤ 8m 0s
  Paralelo:    3 worker(s) (activo)
  Letras:      ✔ ON (embed) [LRCLIB + Multi-Web]
  Álbum:       Todos los temas en una sola carpeta
  Portada:     AUTO (thumbnail)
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
  0) Salir
```

## 🎵 Uso típico

1. **Ejecuta** `OtterRip-Windows.bat`
2. **Opción 1** → Pega la URL de YouTube/YouTube Music
3. **Elige carpeta** → Se abre el selector de carpetas de Windows
4. **Espera** → Descarga paralela con barra de progreso
5. **Listo** → Metadatos reparados + letras incrustadas automáticamente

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
- La edición Windows actual no tiene opciones de cookies o proxy en su menú.

### Python no encontrado / falla la instalación de dependencias
- Instala Python: `winget install Python.Python.3.12`
- Cierra y vuelve a abrir el lanzador para que Windows detecte la instalación.
- Revisa el error de `pip` en la consola. Las dependencias van en el entorno
  virtual, no en el Python global.

### Letras no se encuentran
- Verifica que `syncedlyrics` esté instalado (se instala auto con Python)
- Prueba servidor local LRCLIB (Opción 5 en menú de letras)
- La auto-alineación (Opción 7) requiere `librosa` (Opción 8 para instalar)

## 📝 Licencia

Misma licencia que el proyecto original (MIT/Apache-2.0). Ver `LICENSE`.

## 🔗 Enlaces

- **Repositorio original**: https://github.com/0o0-ct/Script-sh-to-download-music-
- **LRCLIB API**: https://lrclib.net
- **syncedlyrics**: https://github.com/moose2312/syncedlyrics