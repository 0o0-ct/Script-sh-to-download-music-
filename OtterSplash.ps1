#!/usr/bin/env pwsh
# ═════════════════════════════════════════════════════════════════════════════
#  OtterSplash v8.0.0 — Windows PowerShell Edition
#  Descargador de audio + letras con backend Python (lib/otterrip_core)
#  Compatible con Windows 10/11 (PowerShell 5.1+ / PowerShell 7+)
#  ⚠ Este archivo debe guardarse UTF-8 con BOM y finales de línea CRLF.
# ════════════════════════════════════════════════════════════════════════════

#Requires -Version 5.1

# ─── Modo diagnostico (soportado tambien si se ejecuta .ps1 directamente) ──
$script:DIAG_MODE = $false
if ($Args -contains '--diagnostico') { $script:DIAG_MODE = $true }

# ─── Strict modo y manejo de errores ───────────────────────────────────────
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ─── Consola UTF-8 ─────────────────────────────────────────────────────────
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
    $env:PYTHONUTF8 = '1'
    $env:PYTHONIOENCODING = 'utf-8'
    $env:PYTHONUNBUFFERED = '1'
} catch {}

# ─── Banner de inicio inmediato ────────────────────────────────────────────
Write-Host ""
Write-Host "╔═══════════════════════════════════════════════════════════════════╗"
Write-Host "║  🦦 OTTER SPLASH v8.0.0 — Iniciando...                          ║"
Write-Host "╚═══════════════════════════════════════════════════════════════════╝"
Write-Host ""

# ─── Version y rutas ───────────────────────────────────────────────────────
$script:OTTERRIP_VERSION = '8.0.0'
$script:APP_NAME = 'OtterSplash'
$script:SCRIPT_DIR = Split-Path -Parent $MyInvocation.MyCommand.Definition
# PowerShell 5.1 puede resolver mal $MyInvocation.MyCommand.Definition cuando
# se invoca desde un .bat en otra carpeta. Usar variable de entorno como respaldo.
if (-not (Test-Path -LiteralPath $script:SCRIPT_DIR -PathType Container)) {
    if ($env:OTTERRIP_SCRIPT_DIR) {
        $script:SCRIPT_DIR = $env:OTTERRIP_SCRIPT_DIR.TrimEnd('\')
    }
}
$script:LIB_DIR = Join-Path $SCRIPT_DIR 'lib'
$script:REQUIREMENTS_FILE = Join-Path $SCRIPT_DIR 'requirements.txt'
$script:BIN_DIR = Join-Path $SCRIPT_DIR 'bin'
$script:CONFIG_DIR = Join-Path $env:APPDATA 'OtterSplash'
$script:DATA_DIR = Join-Path $env:LOCALAPPDATA 'OtterSplash'
$script:CACHE_DIR = Join-Path $env:LOCALAPPDATA 'OtterSplash\Cache'
$script:STATE_DIR = Join-Path $env:LOCALAPPDATA 'OtterSplash\State'
$script:LOG_DIR = Join-Path $env:LOCALAPPDATA 'OtterSplash\logs'
$script:DOWNLOADS_DIR = Join-Path $env:USERPROFILE 'Music\OtterSplash'
$script:VENV_DIR = Join-Path $DATA_DIR 'venv'
$script:CONFIG_FILE = Join-Path $CONFIG_DIR 'config.json'
$script:LOG_FILE = Join-Path $LOG_DIR 'ottersplash.log'
$script:SESSIONS_DIR = Join-Path $STATE_DIR 'sessions'
$script:OTTER_CONF = Join-Path $SCRIPT_DIR 'otter.conf'

# Verificar que existe otter.conf (reglas de limpieza de títulos de YouTube)
if (-not (Test-Path -LiteralPath $script:OTTER_CONF -PathType Leaf)) {
    Write-Host ""
    Write-Host "═════════════════════════════════════════════════════════════════"
    Write-Host "  OTTERSPLASH - ERROR"
    Write-Host "═════════════════════════════════════════════════════════════════"
    Write-Host "  No se encuentra otter.conf en: $script:OTTER_CONF"
    Write-Host "  Este archivo es obligatorio para limpiar etiquetas de YouTube"
    Write-Host "  (Official Music Video, Lyrics, HD, etc.) de los nombres de archivo."
    Write-Host ""
    Write-Host "  Asegúrese de que otter.conf esté en la misma carpeta que"
    Write-Host "  OtterSplash.ps1 y OtterSplash.bat."
    Write-Host ""
    Write-Host "  Presione cualquier tecla para cerrar..."
    try { $null = Read-Host "" } catch { Start-Sleep -Seconds 10 }
    exit 1
}

# ─── Libreria dedicada de progreso (barra fija de descargas) ───────────────
$script:PROGRESS_LIB = Join-Path $SCRIPT_DIR 'lib\OtterProgress.ps1'
if (Test-Path -LiteralPath $script:PROGRESS_LIB -PathType Leaf) {
    . $script:PROGRESS_LIB
} else {
    # Sin la libreria el programa sigue funcionando, solo que sin barra.
    $script:DLState = @{ Active = @{} }
    function Initialize-DownloadBar { param([int]$Total = 0, [string]$Label = '') }
    function Update-DownloadBar {
        param([int]$Done = -1, [int]$Total = -1, [int]$Ok = -1, [int]$Err = -1, [int]$Skip = -1,
              [int]$Pct = -1, [string]$Speed = '', [string]$Eta = '', [string]$Stage = '')
    }
    function Draw-DownloadBar { param([switch]$Force) }
    function Write-BarMessage {
        param([string]$Text = '', [string]$Color = '')
        if ($Color) { Write-Host $Text -ForegroundColor $Color } else { Write-Host $Text }
    }
    function Complete-DownloadBar {}
    function Update-AggregateProgress { param([switch]$Parallel) }
    function Update-DownloadBarFromLine { param([string]$Line, [int]$Index = 0, [switch]$Sequential) }
    function Get-ProgressPercentFromText { param([string]$Text) return -1 }
    function Get-SpeedEtaFromText { param([string]$Text) return @{ Speed = ''; Eta = '' } }
    function Get-FileTailText { param([string]$Path, [int]$MaxBytes = 4096) return '' }
    function Get-ProcessExitCode { param($Process) return 0 }
    function Invoke-YtDlpWithProgress {
        param([string]$YtDlpBin, [string[]]$Arguments = @(), [string]$Url = '', [int]$TotalHint = 1)
        & $YtDlpBin @Arguments $Url
        return $LASTEXITCODE
    }
}

# ─── Directorios de estado para el backend Python ─────────────────────────
# Sin estas variables, los comandos state-db/queue/lyrics-cache del backend
# fallaban con "OTTERRIP_STATE_DIR not set".
$env:OTTERRIP_STATE_DIR = $STATE_DIR
$env:OTTERRIP_DATA_DIR = $DATA_DIR
$env:OTTERRIP_CACHE_DIR = $CACHE_DIR
$env:OTTERRIP_DOWNLOAD_DIR = $DOWNLOADS_DIR

# ─── Estado global (espejo del script Linux) ───────────────────────────────
$script:AFMT = 'mp3'
$script:AQ = '320K'
$script:PP_VALUE = ''
$script:PROFILE_NAME = 'MP3 320 kbps'
$script:QUALITY_CHOICE = 1
$script:COVER_LOCAL = ''
$script:DUR_MIN = 60
$script:DUR_MAX = 480
$script:ALBUM_LAYOUT = 'single'
$script:FETCH_LYRICS = $true
$script:LYRICS_MODE = 'embed'
$script:LRCLIB_HOST = 'https://lrclib.net'
$script:LYRICS_LANG = ''
$script:LYRICS_PROVIDERS = 'all'
$script:LYRICS_PREFER_SYNCED = $true
$script:LYRICS_AUTO_ALIGN = $true
$script:LYRICS_UPGRADE_PLAIN = $false
$script:LYRICS_SYNC_LEVEL = 'line'
$script:LYRICS_SIDECAR = $true
$script:LYRICS_EMBED_STYLE = 'lrc'
$script:LYRICS_MIN_CONFIDENCE = 0
$script:LYRICS_OFFSET_MS = 0
$script:PARALLEL_JOBS = 3
$script:LAST_DOWNLOAD_FOLDER = 'Music'
$script:MAX_RETRY_PASSES = 1
$script:NORMALIZE_VOLUME = $false
$script:NORMALIZE_MODE = 'replaygain'
$script:KEEP_VIDEO_THUMBNAIL = $false
$script:OTTERRIP_PROXY = ''
$script:OTTERRIP_NOTIFY = $true
$script:OTTERRIP_CHECK_UPDATES = $true
$script:COOKIES_BROWSER = ''
$script:COOKIES_FILE = ''

$script:YTDLP_BIN = $null
$script:PY_EXE = $null
$script:PY_ARGS = @()
$script:HAS_MUTAGEN = $false
$script:HAS_LYRICS = $false
$script:HAS_SYNCED = $false
$script:HAS_LIBROSA = $false
$script:DET_TYPE = 'song'
$script:DET_TITLE = ''
$script:DET_COUNT = ''
$script:WORK_DIR = ''
$script:WORK_DONE = $false
$script:CHILD_PIDS = @()
$script:COMMON_FLAGS = @()
$script:QUEUE_TASK_ID = ''
$script:QUEUE_ACTIVE_TASK = ''
$script:DRY_RUN = $false
$script:VERBOSITY = 0

# ─── Colores ───────────────────────────────────────────────────────────────
$script:COLORS = @{
    RED     = [ConsoleColor]::Red
    GREEN   = [ConsoleColor]::Green
    YELLOW  = [ConsoleColor]::Yellow
    CYAN    = [ConsoleColor]::Cyan
    MAGENTA = [ConsoleColor]::Magenta
    WHITE   = [ConsoleColor]::White
    GRAY    = [ConsoleColor]::DarkGray
    BOLD    = 'BOLD'
    NC      = 'NC'
}

# ─── Logging global ────────────────────────────────────────────────────────
$script:TRANSCRIPT_STARTED = $false
function Start-AppLog {
    if ($script:TRANSCRIPT_STARTED) { return }
    try {
        if (-not (Test-Path $LOG_DIR)) {
            New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
        }
        $tsFile = Join-Path $LOG_DIR ("ottersplash_" + (Get-Date -Format 'yyyyMMdd_HHmmss') + ".log")
        Start-Transcript -Path $tsFile -IncludeInvocationHeader | Out-Null
        $script:TRANSCRIPT_STARTED = $true
        Write-AppLog 'INFO' "OtterSplash v$OTTERRIP_VERSION iniciado"
    } catch {
        # Si no puede iniciar transcript, seguir sin log de archivo
    }
}

function Write-AppLog {
    param([string]$Level = 'INFO', [string]$Message)
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$ts] [$Level] $Message"
    try {
        if (-not (Test-Path $LOG_DIR)) {
            New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
        }
        $line | Out-File -FilePath $LOG_FILE -Encoding UTF8 -Append
    } catch {}
    # También escribir al transcript si esta activo
    if ($script:TRANSCRIPT_STARTED) {
        try { $line | Out-Host } catch {}
    }
}

# ─── Manejador global de errores (imprime y espera tecla) ──────────────────
function Show-FatalError {
    param([string]$Message, [string]$Details)
    try { $host.UI.RawUI.ForegroundColor = 'Red' } catch {}
    Write-Host ""
    Write-Host "═════════════════════════════════════════════════════════════════"
    Write-Host "  OTTERSPLASH - ERROR"
    Write-Host "═════════════════════════════════════════════════════════════════"
    Write-Host "  $Message"
    if ($Details) {
        Write-Host ""
        Write-Host "  Detalles:"
        Write-Host "  $Details"
    }
    Write-Host ""
    Write-Host "  Los detalles tambien se guardaron en: $LOG_FILE"
    Write-Host "  Si necesita ayuda, copie el contenido del archivo de log y"
    Write-Host "  el reporte de diagnostico (OtterSplash.bat --diagnostico)."
    Write-Host ""
    Write-Host "  Presione cualquier tecla para cerrar..."
    try {
        $null = Read-Host ""
    } catch {
        Start-Sleep -Seconds 10
    }
}

# ─── Helpers ───────────────────────────────────────────────────────────────
function Write-Log {
    param([string]$Level = 'INFO', [string]$Message)
    Write-AppLog -Level $Level -Message $Message
}

function Say {
    param([string]$Text = '', [switch]$NoNewLine)
    $colors = @{ 'r' = 'Red'; 'g' = 'Green'; 'y' = 'Yellow'; 'c' = 'Cyan'; 'm' = 'Magenta'; 'b' = 'White'; 'd' = 'Gray' }
    $color = $null
    $i = 0
    while ($i -lt $Text.Length) {
        if ($Text[$i] -eq '{' -and $i + 2 -lt $Text.Length -and $Text[$i + 2] -eq '}') {
            $t = $Text[$i + 1]
            if ($t -eq '/') {
                $color = $null
            } elseif ($colors.ContainsKey($t)) {
                $color = $colors[$t]
            }
            $i += 3
        } else {
            $next = $Text.IndexOf('{', $i)
            if ($next -lt 0) { $next = $Text.Length }
            $segment = $Text.Substring($i, $next - $i)
            if ($color) {
                Write-Host $segment -NoNewline -ForegroundColor $color
            } else {
                Write-Host $segment -NoNewline
            }
            $i = $next
        }
    }
    if (-not $NoNewLine) { Write-Host '' }
}

function Ask([string]$Prompt) {
    try {
        $input = Read-Host $Prompt
        if ($null -eq $input) { return '' }
        return $input.Trim()
    } catch {
        return ''
    }
}

function Confirm([string]$Prompt) {
    if ($env:OTTERRIP_ASSUME_YES -eq '1') { return $true }
    if (-not [Console]::IsInputRedirected) {
        $ans = Read-Host "  $Prompt [s/N]"
        return $ans -match '^[sSyY]'
    }
    return $false
}

function Test-Cmd([string]$Name) {
    return [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)
}

function Test-PositiveInt($v) {
    return ($v -match '^[0-9]+$') -and ([int64]$v -gt 0)
}

function ConvertTo-SafeName([string]$s) {
    $s = $s -replace '[<>:"/\\|?*\x00-\x1f]', '_'
    return $s.Trim().TrimEnd('.', ' ')
}

function ConvertTo-QuotedArg([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    $a = $a -replace '(\\*)"', '$1$1\"'
    $a = $a -replace '(\\+)$', '$1$1'
    return '"' + $a + '"'
}

function Enable-VT {
    try {
        if (-not ('OtterSplash.ConsoleVT' -as [type])) {
            $sig = @'
[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int n);
[DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m);
[DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);
'@
            Add-Type -Namespace OtterSplash -Name ConsoleVT -MemberDefinition $sig
        }
        $h = [OtterSplash.ConsoleVT]::GetStdHandle(-11)
        $mode = [uint32]0
        if (-not [OtterSplash.ConsoleVT]::GetConsoleMode($h, [ref]$mode)) { return $false }
        return [OtterSplash.ConsoleVT]::SetConsoleMode($h, ($mode -bor 4))
    } catch { return $false }
}

# ─── Limpieza de nombres de archivo (PowerShell nativo, sin depender del backend) ──
function Clean-FileNames {
    param([string]$Folder)
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { return 0 }

    $audioExts = @('.mp3', '.m4a', '.flac', '.opus', '.wav', '.webm', '.mkv', '.mp4')
    $sidecarExts = @('.lrc', '.jpg', '.webp', '.png', '.vtt', '.srt')
    $allowedExts = $audioExts + $sidecarExts

    $files = Get-ChildItem -LiteralPath $Folder -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $allowedExts -contains $_.Extension.ToLower() }

    $renamed = 0
    foreach ($f in $files) {
        try {
            $stem = $f.BaseName
            $ext  = $f.Extension
            $newStem = $stem

            # Quitar ruido entre corchetes: [Official Music Video], [Lyric Video], [HD], [4K], etc.
            $newStem = $newStem -replace '\[(?i:(?:official|video|music video|audio|lyric video|lyrics|hd|4k|remastered|explicit|visualizer|clip|videoclip|official audio|official video|lyric)).*?\]', ''

            # Quitar IDs de YouTube entre corchetes al final: [abc123XYZ]
            $newStem = $newStem -replace '\s*\[[a-zA-Z0-9_-]{11}\]\s*$', ''

            # Quitar ruido entre paréntesis: (Official), (Lyrics), (Audio), etc.
            $newStem = $newStem -replace '\((?i:(?:official|video|music video|audio|lyric video|lyrics|hd|4k|remastered|explicit|visualizer|clip|videoclip|official audio|official video|lyric)).*?\)', ''

            # Quitar sufijos comunes de ruido: - Musica Catolica, - Audio Oficial, - Video Oficial, - En Vivo
            $newStem = $newStem -replace '(?i:\s*[-–—]\s*(?:musica catolica|m[uú]sica cat[oó]lica|audio oficial|video oficial|en vivo).*$)', ''

            # Quitar sufijos de tipo: (En Vivo), (Acústico), (Versión ...), (Letra)
            $newStem = $newStem -replace '\s*\((?i:en vivo|ac[uú]stico|versión.*?|letra).*?\)\s*$', ''

            # Quitar artista repetido al inicio: "Artista - Artista - Título" → "Artista - Título"
            if ($newStem -match '^(.+?)\s*[-–—]\s*\1\s*[-–—]\s*(.+)$') {
                $newStem = "$($Matches[1]) - $($Matches[2])"
            }

            # Colapsar espacios múltiples y recortar
            $newStem = ($newStem -replace '\s+', ' ').Trim().Trim('- ', '.')

            if ($newStem -and $newStem -ne $stem) {
                $newName = $newStem + $ext
                $newPath = Join-Path $f.DirectoryName $newName
                # Evitar colisiones: si ya existe, agregar sufijo numérico
                $counter = 1
                $baseNewPath = $newPath
                while (Test-Path -LiteralPath $newPath -PathType Leaf) {
                    $newPath = Join-Path $f.DirectoryName ("{0} ({1}){2}" -f $newStem, $counter, $ext)
                    $counter++
                }
                Rename-Item -LiteralPath $f.FullName -NewName $newPath -ErrorAction SilentlyContinue
                if ($counter -gt 1 -or (Test-Path -LiteralPath $newPath -PathType Leaf)) {
                    $renamed++
                }
            }
        } catch {}
    }
    return $renamed
}

function Update-SessionPath {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $paths = @($m, $u, $env:Path, $BIN_DIR) |
        ForEach-Object { $_ -split ';' } |
        Where-Object { $_ } |
        Select-Object -Unique
    $env:Path = $paths -join ';'
}

# ─── Configuracion persistente ─────────────────────────────────────────────
function Load-Config {
    if (-not (Test-Path $CONFIG_FILE)) { return }
    try {
        $json = Get-Content $CONFIG_FILE -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $json.PSObject.Properties) {
            $key = $prop.Name
            $value = $prop.Value
            if ($key -in (Get-Variable -Scope Script).Name) {
                Set-Variable -Scope Script -Name $key -Value $value
            }
        }
        Write-Log 'INFO' "Config cargada desde $CONFIG_FILE"
    } catch {
        Write-Log 'WARN' "No se pudo cargar la configuracion: $_"
    }
}

function Save-Config {
    $keys = @('AFMT','AQ','PP_VALUE','PROFILE_NAME','QUALITY_CHOICE','COVER_LOCAL',
        'DUR_MIN','DUR_MAX','ALBUM_LAYOUT','FETCH_LYRICS','LYRICS_MODE','LRCLIB_HOST',
        'LYRICS_LANG','LYRICS_PROVIDERS','LYRICS_PREFER_SYNCED','LYRICS_AUTO_ALIGN',
        'LYRICS_UPGRADE_PLAIN','LYRICS_SYNC_LEVEL','LYRICS_SIDECAR','LYRICS_EMBED_STYLE',
        'LYRICS_MIN_CONFIDENCE','LYRICS_OFFSET_MS','PARALLEL_JOBS','LAST_DOWNLOAD_FOLDER',
        'MAX_RETRY_PASSES','NORMALIZE_VOLUME','NORMALIZE_MODE','KEEP_VIDEO_THUMBNAIL',
        'OTTERRIP_PROXY','OTTERRIP_NOTIFY','OTTERRIP_CHECK_UPDATES',
        'COOKIES_BROWSER','COOKIES_FILE')
    $obj = @{}
    foreach ($k in $keys) {
        $v = Get-Variable -Scope Script -Name $k -ValueOnly
        $obj[$k] = $v
    }
    try {
        if (-not (Test-Path $CONFIG_DIR)) { New-Item -ItemType Directory -Path $CONFIG_DIR -Force | Out-Null }
        $obj | ConvertTo-Json -Depth 5 | Set-Content $CONFIG_FILE -Encoding UTF8
        Write-Log 'INFO' "Config guardada en $CONFIG_FILE"
    } catch {
        Write-Log 'ERROR' "No se pudo guardar la configuracion: $_"
    }
}

function Apply-QualityChoice([int]$choice) {
    switch ($choice) {
        1 { $script:AFMT='mp3'; $script:AQ='320K'; $script:PP_VALUE=''; $script:PROFILE_NAME='MP3 320 kbps' }
        2 { $script:AFMT='m4a'; $script:AQ='256K'; $script:PP_VALUE='ffmpeg:-c:a aac -b:a 256k'; $script:PROFILE_NAME='M4A AAC 256 kbps' }
        3 { $script:AFMT='m4a'; $script:AQ='320K'; $script:PP_VALUE='ffmpeg:-c:a aac -b:a 320k'; $script:PROFILE_NAME='M4A AAC 320 kbps' }
        4 { $script:AFMT='flac'; $script:AQ='0'; $script:PP_VALUE='ffmpeg:-sample_fmt s16 -ar 44100'; $script:PROFILE_NAME='FLAC 16-bit/44.1kHz' }
        5 { $script:AFMT='flac'; $script:AQ='0'; $script:PP_VALUE='ffmpeg:-sample_fmt s32 -ar 96000'; $script:PROFILE_NAME='FLAC 24-bit/96kHz' }
        6 { $script:AFMT='original'; $script:AQ=''; $script:PP_VALUE=''; $script:PROFILE_NAME='Original (formato fuente)' }
        7 { $script:AFMT='opus'; $script:AQ='160K'; $script:PP_VALUE=''; $script:PROFILE_NAME='Opus 160 kbps' }
        8 { $script:AFMT='wav'; $script:AQ='0'; $script:PP_VALUE=''; $script:PROFILE_NAME='WAV PCM 16-bit' }
        default { return $false }
    }
    $script:QUALITY_CHOICE = $choice
    return $true
}

function Normalize-Jobs([int]$v) {
    if (-not (Test-PositiveInt $v)) { $v = 3 }
    if ($v -gt 32) { $v = 32 }
    return $v
}

function Get-DurationMatchFilter {
    return "duration > $DUR_MIN & duration <= $DUR_MAX"
}

# ─── Instalacion de dependencias ───────────────────────────────────────────
function Install-Tool {
    param([string]$Cmd, [string]$WingetId, [string]$ScoopName, [string]$ChocoName)
    if ($WingetId -and (Test-Cmd winget)) {
        Say "  {y}⚙{/} Instalando $Cmd via winget..."
        & winget install -e --id $WingetId --accept-source-agreements --accept-package-agreements 2>$null | Out-Host
        if ($LASTEXITCODE -eq 0) {
            Update-SessionPath
            if (Test-Cmd $Cmd) { return $true }
        }
    }
    if ($ScoopName -and (Test-Cmd scoop)) {
        Say "  {y}⚙{/} Instalando $Cmd via scoop..."
        & scoop install $ScoopName 2>$null | Out-Host
        if ($LASTEXITCODE -eq 0) {
            Update-SessionPath
            if (Test-Cmd $Cmd) { return $true }
        }
    }
    if ($ChocoName -and (Test-Cmd choco)) {
        Say "  {y}⚙{/} Instalando $Cmd via chocolatey..."
        & choco install $Cmd -y 2>$null | Out-Host
        if ($LASTEXITCODE -eq 0) {
            Update-SessionPath
            if (Test-Cmd $Cmd) { return $true }
        }
    }
    return $false
}

function Install-FfmpegDirect {
    # Ultimo recurso sin gestores de paquetes: descargar el build de gyan.dev
    # y dejar ffmpeg.exe/ffprobe.exe en bin\ (que ya esta en el PATH de la app).
    $zipUrl = 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip'
    $zip = Join-Path $env:TEMP ('ffmpeg_' + [guid]::NewGuid().ToString('N') + '.zip')
    $extract = Join-Path $env:TEMP ('ffmpeg_' + [guid]::NewGuid().ToString('N'))
    try {
        Say "  {y}⚙{/} Descargando ffmpeg directamente (puede tardar un poco)..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri $zipUrl -OutFile $zip -ErrorAction Stop
        Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force -ErrorAction Stop
        $exe = Get-ChildItem -Path $extract -Recurse -Filter 'ffmpeg.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $exe) { return $false }
        if (-not (Test-Path -LiteralPath $BIN_DIR)) { New-Item -ItemType Directory -Path $BIN_DIR -Force | Out-Null }
        Copy-Item -LiteralPath $exe.FullName -Destination $BIN_DIR -Force
        $probe = Join-Path $exe.DirectoryName 'ffprobe.exe'
        if (Test-Path -LiteralPath $probe) { Copy-Item -LiteralPath $probe -Destination $BIN_DIR -Force }
        Update-SessionPath
        return (Test-Cmd ffmpeg)
    } catch {
        Say "  {r}✘ Error al descargar ffmpeg: $_{/}"
        return $false
    } finally {
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $extract -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-Ffmpeg {
    if (Test-Cmd ffmpeg) {
        $v = (& ffmpeg -version 2>&1 | Select-Object -First 1) -split '\s+'
        Say "  {g}✔{/} ffmpeg $($v[2])"
        return $true
    }
    Say "  {y}⚙{/} Instalando ffmpeg..."
    if (Install-Tool -Cmd 'ffmpeg' -WingetId 'Gyan.FFmpeg' -ScoopName 'ffmpeg' -ChocoName 'ffmpeg') {
        Say "  {g}✔{/} ffmpeg instalado"
        return $true
    }
    if (Install-FfmpegDirect) {
        Say "  {g}✔{/} ffmpeg instalado en $BIN_DIR"
        return $true
    }
    Say "  {r}✘ No se pudo instalar ffmpeg. Instalelo manualmente: winget install Gyan.FFmpeg{/}"
    return $false
}

function Install-YtDlp {
    if (Test-Cmd yt-dlp) {
        $v = (& yt-dlp --version 2>$null)
        Say "  {g}✔{/} yt-dlp $v"
        Say "  {y}⟳{/} Actualizando yt-dlp..."
        try { & yt-dlp -U --quiet 2>$null | Out-Null } catch {}
        return $true
    }
    Say "  {y}⚙{/} Instalando yt-dlp..."
    if (Install-Tool -Cmd 'yt-dlp' -WingetId 'yt-dlp.yt-dlp' -ScoopName 'yt-dlp' -ChocoName 'yt-dlp') {
        Say "  {g}✔{/} yt-dlp instalado"
        return $true
    }
    # Fallback: descarga directa
    Say "  {y}⚙{/} Descargando yt-dlp.exe desde GitHub..."
    try {
        if (-not (Test-Path $BIN_DIR)) { New-Item -ItemType Directory -Path $BIN_DIR -Force | Out-Null }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $ytdlpExe = Join-Path $BIN_DIR 'yt-dlp.exe'
        Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' -OutFile $ytdlpExe -ErrorAction Stop
        if ((Get-Item -LiteralPath $ytdlpExe).Length -lt 1MB) {
            throw 'la descarga de yt-dlp quedo incompleta'
        }
        Update-SessionPath
        if (Test-Cmd yt-dlp) {
            Say "  {g}✔{/} yt-dlp instalado"
            return $true
        }
    } catch {
        Say "  {r}✘ Error al descargar yt-dlp: $_{/}"
    }
    Say "  {r}✘ No se pudo instalar yt-dlp. Instalelo manualmente: winget install yt-dlp.yt-dlp{/}"
    return $false
}

function Find-Python {
    # Launchers en PATH + instalaciones tipicas que aun no estan en PATH
    # (recien instaladas o instaladas "solo para mi").
    $candidates = @('py -3', 'python', 'python3')
    foreach ($pattern in @(
            "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
            "$env:ProgramFiles\Python3*\python.exe",
            "C:\Python3*\python.exe"
        )) {
        try {
            Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue |
                Sort-Object FullName -Descending |
                ForEach-Object { $candidates += $_.FullName }
        } catch {}
    }

    foreach ($cand in $candidates) {
        $parts = $cand -split ' '
        $exe = $parts[0]
        $extra = @($parts | Select-Object -Skip 1)
        if (-not (Test-Cmd $exe)) { continue }
        try { $v = & $exe @extra -c "import sys; print('%d.%d' % sys.version_info[:2])" 2>$null } catch { $v = $null }
        if ("$v".Trim() -match '^3\.(\d+)$' -and [int]$Matches[1] -ge 9) {
            $script:PY_EXE = $exe
            $script:PY_ARGS = $extra
            return $true
        }
    }
    return $false
}

function Test-Mutagen {
    return (Test-PyImport 'import mutagen')
}

function Test-PyImport([string]$Stmt) {
    if (-not $PY_EXE) { return $false }
    try {
        & $PY_EXE @PY_ARGS -c $Stmt 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Create-Venv {
    if (-not (Test-Cmd $PY_EXE)) { return $false }
    $venvPython = Join-Path $VENV_DIR 'Scripts\python.exe'
    if (Test-Path -LiteralPath $venvPython) {
        $script:PY_EXE = $venvPython
        $script:PY_ARGS = @()
        return $true
    }
    if (Test-Path -LiteralPath $VENV_DIR) {
        Say "  {y}⚠{/} El entorno Python esta incompleto; se recreara: $VENV_DIR"
        try {
            Remove-Item -LiteralPath $VENV_DIR -Recurse -Force -ErrorAction Stop
        } catch {
            Say "  {r}✘ No se pudo eliminar el entorno roto: $_{/}"
            return $false
        }
    }
    Say "  {y}⚙{/} Creando entorno virtual en $VENV_DIR..."
    & $PY_EXE @PY_ARGS -m venv $VENV_DIR | Out-Host
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $venvPython)) {
        Say "  {r}✘ Fallo la creacion del entorno virtual.{/}"
        return $false
    }
    $script:PY_EXE = $venvPython
    $script:PY_ARGS = @()
    return $true
}

function Get-RequirementsFile {
    # Si falta requirements.txt se usa una lista minima equivalente para que
    # el programa siga siendo autonomo.
    if (Test-Path -LiteralPath $REQUIREMENTS_FILE) { return $REQUIREMENTS_FILE }
    $fallback = Join-Path $env:TEMP 'ottersplash_requirements.txt'
    @(
        'mutagen>=1.47.0',
        'requests>=2.31.0',
        'aiohttp>=3.9.0',
        'syncedlyrics>=1.0.1,<2',
        'rapidfuzz>=3.0.0',
        'yt-dlp',
        'typer>=0.9.0',
        'rich>=13.0.0'
    ) | Set-Content -LiteralPath $fallback -Encoding ASCII
    Say "  {y}⚠{/} requirements.txt no encontrado; se usa la lista interna."
    return $fallback
}

function Install-PythonDeps {
    if (-not $PY_EXE) { return $false }
    $reqFile = Get-RequirementsFile
    Say "  {y}⚙{/} Preparando pip..."
    & $PY_EXE @PY_ARGS -m ensurepip --upgrade 2>$null | Out-Null
    & $PY_EXE @PY_ARGS -m pip install --disable-pip-version-check --upgrade pip setuptools wheel 2>$null | Out-Null
    Say "  {y}⚙{/} Instalando dependencias Python..."
    $pipArgs = @('-m', 'pip', 'install', '--disable-pip-version-check', '--upgrade', '--retries', '3', '--timeout', '60', '-r', $reqFile)
    if ($PY_EXE -notlike '*\venv\Scripts\python.exe') { $pipArgs += '--user' }
    & $PY_EXE @PY_ARGS @pipArgs | Out-Host
    if ($LASTEXITCODE -ne 0) {
        Say "  {y}⟳{/} Reintentando sin cache..."
        & $PY_EXE @PY_ARGS @pipArgs --no-cache-dir | Out-Host
    }
    if ($LASTEXITCODE -ne 0) {
        Say "  {r}✘ Fallo la instalacion de dependencias Python.{/}"
        return $false
    }
    Say "  {g}✔{/} Dependencias Python instaladas"
    return $true
}

function Install-AlignmentDeps {
    # librosa es opcional (auto-alineacion de letras). Se intenta instalar
    # automaticamente, pero un fallo no rompe nada.
    param([switch]$Force)
    if (-not $PY_EXE) { return $false }
    if (Test-PyImport 'import librosa') { return $true }

    $marker = Join-Path $STATE_DIR 'librosa_install_failed.txt'
    if (-not $Force -and (Test-Path -LiteralPath $marker)) {
        try {
            $ageDays = ((Get-Date) - (Get-Item -LiteralPath $marker).LastWriteTime).TotalDays
            if ($ageDays -lt 7) { return $false }
        } catch {}
    }

    Say "  {y}⚙{/} Instalando soporte de alineacion (librosa)..."
    $alignReq = Join-Path $SCRIPT_DIR 'requirements-align.txt'
    try {
        if (Test-Path -LiteralPath $alignReq) {
            & $PY_EXE @PY_ARGS -m pip install --disable-pip-version-check -q -r $alignReq 2>$null | Out-Null
        } else {
            & $PY_EXE @PY_ARGS -m pip install --disable-pip-version-check -q librosa 2>$null | Out-Null
        }
    } catch {}
    if (Test-PyImport 'import librosa') {
        Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
        Say "  {g}✔{/} librosa disponible (auto-alineacion de letras)"
        return $true
    }
    try {
        if (-not (Test-Path -LiteralPath $STATE_DIR)) { New-Item -ItemType Directory -Path $STATE_DIR -Force | Out-Null }
        (Get-Date).ToString('o') | Set-Content -LiteralPath $marker -Encoding ASCII
    } catch {}
    Say "  {y}⚠{/} librosa no se pudo instalar; la auto-alineacion queda desactivada (opcion 8 del menu de letras para reintentar)."
    return $false
}

function Ensure-Backend {
    # Si falta lib\otterrip_core, intentar restaurarlo desde el paquete
    # otterrip-backend-*.tar.gz que viaja junto al lanzador.
    $coreEntry = Join-Path $LIB_DIR 'otterrip_core\__main__.py'
    if (Test-Path -LiteralPath $coreEntry) { return $true }

    $archive = Get-ChildItem -LiteralPath $SCRIPT_DIR -Filter 'otterrip-backend-*.tar.gz' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $archive) { return $false }
    if (-not (Test-Cmd tar)) {
        Say "  {y}⚠{/} Backend ausente y 'tar' no disponible para restaurarlo."
        return $false
    }

    Say "  {y}⚙{/} Restaurando backend Python desde $($archive.Name)..."
    $tmp = Join-Path $env:TEMP ('otter_backend_' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Path $tmp -Force | Out-Null
        & tar -xzf $archive.FullName -C $tmp 2>$null | Out-Null
        $found = Get-ChildItem -Path $tmp -Recurse -Directory -Filter 'otterrip_core' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) { return $false }
        if (-not (Test-Path -LiteralPath $LIB_DIR)) { New-Item -ItemType Directory -Path $LIB_DIR -Force | Out-Null }
        Copy-Item -LiteralPath $found.FullName -Destination $LIB_DIR -Recurse -Force
        return (Test-Path -LiteralPath $coreEntry)
    } catch {
        return $false
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-Deps {
    Say "`n{c}══ Verificando dependencias ══{/}`n"

    # ffmpeg
    if (-not (Install-Ffmpeg)) {
        Show-FatalError -Message "No se pudo instalar ffmpeg." -Details "ffmpeg es obligatorio para extraer y convertir audio."
        exit 1
    }

    # yt-dlp
    if (-not (Install-YtDlp)) {
        Show-FatalError -Message "No se pudo instalar yt-dlp." -Details "yt-dlp es obligatorio para descargar audio de YouTube."
        exit 1
    }
    $script:YTDLP_BIN = (Get-Command yt-dlp -CommandType Application -ErrorAction SilentlyContinue).Source

    # Python + mutagen (se instala solo si falta: el programa es autonomo)
    if (-not (Find-Python)) {
        Say "  {y}⚠{/} Python no encontrado (necesario para metadatos, portada y letras)."
        if (Test-Cmd winget) {
            Say "  {y}⚙{/} Instalando Python automaticamente con winget..."
            & winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements 2>$null | Out-Host
            Update-SessionPath
            [void](Find-Python)
        }
        if (-not $PY_EXE) {
            Say "  {y}⚠{/} No se pudo instalar Python. Instalelo manualmente: winget install Python.Python.3.12"
        }
    }

    $script:HAS_MUTAGEN = $false
    $script:HAS_LYRICS = $false
    $script:HAS_SYNCED = $false
    $script:HAS_LIBROSA = $false
    if ($PY_EXE) {
        $requiredImports = 'import mutagen, requests, aiohttp, syncedlyrics, rapidfuzz, yt_dlp, typer, rich'
        if (-not (Create-Venv)) {
            Say "  {y}⚠{/} No se pudo crear el venv; se intentara con el Python del sistema (--user)."
        }
        if ((Test-PyImport $requiredImports) -or (Install-PythonDeps)) {
            $script:HAS_MUTAGEN = Test-Mutagen
            $script:HAS_LYRICS = $HAS_MUTAGEN -and (Test-PyImport 'import requests')
            $script:HAS_SYNCED = $HAS_LYRICS -and (Test-PyImport 'import syncedlyrics')
            $script:HAS_LIBROSA = $HAS_LYRICS -and (Test-PyImport 'import librosa')
            if ($HAS_MUTAGEN) { Say "  {g}✔{/} Metadatos: mutagen disponible" }
            if ($HAS_LYRICS) { Say "  {g}✔{/} Letras LRCLIB: requests disponible" }
            else { Say "  {y}⚠{/} Letras no disponibles: faltan mutagen o requests.{/}" }
            if ($HAS_SYNCED) { Say "  {g}✔{/} syncedlyrics (Multi-Web)" }
            if ($HAS_LIBROSA) {
                Say "  {g}✔{/} librosa (auto-alineacion de letras)"
            } elseif ($HAS_LYRICS) {
                # Opcional: se instala sola una vez; si falla se reintenta en 7 dias.
                $script:HAS_LIBROSA = Install-AlignmentDeps
            }
        } else {
            Say "  {y}⚠{/} Funciones Python desactivadas; las descargas con yt-dlp seguiran disponibles.{/}"
            $script:PY_EXE = $null
            $script:PY_ARGS = @()
        }
    } else {
        Say "  {y}⚠{/} Python no disponible; metadatos y letras estaran desactivados.{/}"
    }

    Say "`n{g}  Dependencias listas.{/}`n"
    Start-Sleep -Seconds 1
}

# ─── py_core wrapper ───────────────────────────────────────────────────────
function Invoke-PyCore {
    # OJO: el parámetro NO puede llamarse $Args: choca con la variable
    # automática de PowerShell y la splatación @Args termina usando la
    # automática (vacía) en lugar de los argumentos recibidos.
    param([string[]]$PyArgs)
    if (-not $PY_EXE) { return 1 }
    $env:PYTHONPATH = "$LIB_DIR;$($env:PYTHONPATH)"
    $env:PYTHONDONTWRITEBYTECODE = '1'
    # En PowerShell 5.1, la salida de stderr de un ejecutable nativo genera
    # ErrorRecords: con ErrorActionPreference=Stop eso abortaba el comando
    # (y activaba el fallback) aunque Python solo estuviera avisando.
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        # Out-Host: la salida de Python debe verse en consola, no formar parte
        # del valor devuelto (antes el stdout se mezclaba con el código de
        # salida y las llamadas se interpretaban como fallidas).
        & $PY_EXE @PY_ARGS -m otterrip_core @PyArgs | Out-Host
        return $LASTEXITCODE
    } catch {
        Write-Log 'ERROR' "py_core fallo: $_"
        return 1
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

# ─── Reparacion de metadatos ───────────────────────────────────────────────
function Repair-Metadata {
    param([string]$Dir, [string]$Fmt, [long]$Since, [string]$Cover = '', [string]$Session = '')
    # Intento con py_core primero
    try {
        $coreArgs = @('fix-metadata', $Dir, $Fmt)
        if ($Session) { $coreArgs += @('--session', $Session) }
        if ($Cover) { $coreArgs += @('--cover', $Cover) }
        $rc = Invoke-PyCore $coreArgs
        if ($rc -eq 0) { return }
    } catch {}
    # Fallback a script Python local
    if (-not $HAS_MUTAGEN -or -not $PY_EXE) { return }

    $pyScript = @'
import sys, re
from pathlib import Path
try:
    from mutagen.mp3 import MP3
    from mutagen.id3 import ID3, TIT2, TPE1, APIC, ID3NoHeaderError
    from mutagen.flac import FLAC, Picture
    from mutagen.mp4 import MP4, MP4Cover
except ImportError:
    sys.exit(0)

target = Path(sys.argv[1])
fmt = sys.argv[2]
since = float(sys.argv[3])
cover = Path(sys.argv[4]) if len(sys.argv) > 4 else None

cover_data = None
cover_mime = "image/jpeg"
if cover and cover.is_file():
    cover_data = cover.read_bytes()
    if cover.suffix.lower() == ".png":
        cover_mime = "image/png"

PATTERN = re.compile(r'^(?P<artist>.+?)\s*[-–—]\s*(?P<title>.+)$')
ext_map = {"mp3": ".mp3", "flac": ".flac", "m4a": ".m4a", "opus": ".opus", "wav": ".wav"}
ext = ext_map.get(fmt, "." + fmt)
count = 0

for fp in sorted(target.rglob("*" + ext)):
    try:
        if fp.stat().st_mtime < since:
            continue
        if fmt == "mp3":
            MP3(fp)
            try: tags = ID3(fp)
            except ID3NoHeaderError: tags = ID3()
            artist_tag = tags.get("TPE1")
            title_tag = tags.get("TIT2")
            if (not artist_tag or not str(artist_tag)) and title_tag:
                m = PATTERN.match(str(title_tag))
                if m:
                    tags.setall("TPE1", [TPE1(encoding=3, text=m.group("artist"))])
                    tags.setall("TIT2", [TIT2(encoding=3, text=m.group("title"))])
            if cover_data:
                tags.delall("APIC")
                tags.add(APIC(encoding=3, mime=cover_mime, type=3, desc="Cover", data=cover_data))
            tags.save(str(fp), v2_version=3, v1=2)
        elif fmt == "flac":
            audio = FLAC(fp)
            artist = audio.get("artist", [""])[0]
            title = audio.get("title", [""])[0]
            if not artist and title:
                m = PATTERN.match(title)
                if m:
                    audio["artist"] = [m.group("artist")]
                    audio["title"] = [m.group("title")]
            if cover_data:
                pic = Picture()
                pic.type = 3; pic.mime = cover_mime; pic.desc = "Cover"; pic.data = cover_data
                audio.clear_pictures(); audio.add_picture(pic)
            audio.save()
        elif fmt == "m4a":
            audio = MP4(fp)
            if audio.tags is None: audio.add_tags()
            artist = (audio.tags.get("\xa9ART") or [""])[0]
            title = (audio.tags.get("\xa9nam") or [""])[0]
            if not artist and title:
                m = PATTERN.match(title)
                if m:
                    audio.tags["\xa9ART"] = [m.group("artist")]
                    audio.tags["\xa9nam"] = [m.group("title")]
            if cover_data:
                fmt_c = MP4Cover.FORMAT_PNG if cover_mime == "image/png" else MP4Cover.FORMAT_JPEG
                audio.tags["covr"] = [MP4Cover(cover_data, imageformat=fmt_c)]
            audio.save()
        elif fmt == "opus":
            audio = MP4(fp)
            if audio.tags is None: audio.add_tags()
            artist = (audio.tags.get("\xa9ART") or [""])[0]
            title = (audio.tags.get("\xa9nam") or [""])[0]
            if not artist and title:
                m = PATTERN.match(title)
                if m:
                    audio.tags["\xa9ART"] = [m.group("artist")]
                    audio.tags["\xa9nam"] = [m.group("title")]
            if cover_data:
                fmt_c = MP4Cover.FORMAT_PNG if cover_mime == "image/png" else MP4Cover.FORMAT_JPEG
                audio.tags["covr"] = [MP4Cover(cover_data, imageformat=fmt_c)]
            audio.save()
        count += 1
    except Exception:
        pass

if count:
    print(f"  -> Metadatos verificados en {count} archivo(s).")
'@

    $pyFile = Join-Path $env:TEMP 'ottersplash_fixmeta.py'
    [System.IO.File]::WriteAllText($pyFile, $pyScript, [System.Text.Encoding]::UTF8)
    $dirArg = if ($Dir.Length -gt 3) { $Dir.TrimEnd('\') } else { $Dir + '.' }
    $pyArgs = @($PY_ARGS) + @($pyFile, $dirArg, $Fmt, "$Since")
    if ($Cover -and (Test-Path -LiteralPath $Cover)) { $pyArgs += $Cover }
    & $PY_EXE @pyArgs 2>$null | Out-Null
}

# ─── Busqueda de letras (PowerShell wrapper llamando a Python) ─────────────
function Invoke-Lyrics {
    param([string]$Dir, [string]$Fmt, [string]$SessionFile = '')
    if (-not $FETCH_LYRICS) { return }
    if (-not $HAS_LYRICS -or -not $PY_EXE) {
        Say "  {y}⚠ Letras omitidas: requiere Python + mutagen + requests.{/}"
        return
    }

    # Intento con py_core primero
    try {
        $result = Invoke-PyCore @('lyrics', $Dir, $Fmt)
        if ($LASTEXITCODE -eq 0) { return }
    } catch {}

    # Fallback a script Python embebido
    $pyScript = @'
import sys, os, re, time
from pathlib import Path
from urllib.parse import quote

try:
    from mutagen.mp3 import MP3
    from mutagen.id3 import ID3, USLT, SYLT, ID3NoHeaderError
    from mutagen.flac import FLAC
    from mutagen.mp4 import MP4
    import requests
except ImportError as e:
    print(f"  Error importando librerias: {e}")
    sys.exit(1)

if os.environ.get('OTTERRIP_NOCOLOR'):
    GREEN = YELLOW = CYAN = MAGENTA = RED = BOLD = NC = ''
else:
    GREEN = '\033[0;32m'
    YELLOW = '\033[1;33m'
    CYAN = '\033[0;36m'
    MAGENTA = '\033[0;35m'
    RED = '\033[0;31m'
    BOLD = '\033[1m'
    NC = '\033[0m'

target = Path(sys.argv[1])
fmt = sys.argv[2]
mode = sys.argv[3]
api_host = sys.argv[4].rstrip('/') if len(sys.argv) > 4 and sys.argv[4] else "https://lrclib.net"
synced_dir = sys.argv[5] if len(sys.argv) > 5 else ""
session_file = sys.argv[6] if len(sys.argv) > 6 else ""

if synced_dir and os.path.isdir(synced_dir):
    sys.path.insert(0, synced_dir)

try:
    import syncedlyrics
    HAS_SYNCEDLYRICS = True
except Exception:
    HAS_SYNCEDLYRICS = False

API_GET = f"{api_host}/api/get"
API_SEARCH = f"{api_host}/api/search"
EXT = {"mp3": ".mp3", "flac": ".flac", "m4a": ".m4a", "opus": ".opus", "wav": ".wav"}.get(fmt, f".{fmt}")

session = requests.Session()
session.headers.update({
    "User-Agent": "OtterSplash/8.0 (https://github.com/0o0-ct/Script-sh-to-download-music-; contact=music-app)",
    "Accept": "application/json"
})

def safe_request(url, params):
    for attempt in range(2):
        try:
            resp = session.get(url, params=params, timeout=8)
            if resp.status_code == 429:
                retry_after = 2.0
                try: retry_after = float(resp.headers.get("Retry-After", 2.0))
                except: pass
                print(f"       {YELLOW}⏳ Limite de velocidad. Pausando {retry_after:.1f}s...{NC}")
                time.sleep(retry_after)
                continue
            return resp
        except requests.RequestException:
            pass
        time.sleep(0.5)
    return None

def extract_primary_artist(raw_artist):
    if not raw_artist: return ""
    clean = re.sub(r'\[.*?\]|\(.*?\)', '', raw_artist).strip()
    parts = re.split(r'(?i:\s+(?:feat\.?|ft\.?|featuring|with)\s+|\s*[,;/]\s*|\s*&\s*|\s*[xX]\s*|\s*y\s+)', clean)
    return parts[0].strip() if parts and parts[0].strip() else clean

def extract_clean_track(raw_title, primary_artist=""):
    if not raw_title: return ""
    s = raw_title
    s = re.sub(r'\s*\[[a-zA-Z0-9_-]{11}\]\s*$', '', s)
    noise_patterns = [
        r'\[(?i:(?:official|video|music video|audio|lyric video|lyrics|hd|4k|remastered|explicit|visualizer|clip|videoclip)).*?\]',
        r'\((?i:(?:official|video|music video|audio|lyric video|lyrics|hd|4k|remastered|explicit|visualizer|clip|videoclip oficial)).*?\)',
        r'[\(\[]\s*(?i:feat\.?|ft\.?|featuring|with)\s+[^)\]]+[\)\]]',
        r'(?i:\s+(?:feat\.?|ft\.?|featuring|with)\s+[^\-\(\]]*?)(?=\s*[-–—\(\[]|$)',
        r'(?i:\s*[-–—]\s*(?:musica catolica|m[uú]sica cat[oó]lica|audio oficial|video oficial|en vivo).*$)',
        r'(?i:\s+(?:musica catolica|m[uú]sica cat[oó]lica|audio oficial|video oficial).*$)'
    ]
    for p in noise_patterns:
        s = re.sub(p, '', s)
    s = re.sub(r'\s+', ' ', s).strip()
    if " - " in s:
        parts = [p.strip() for p in s.split(" - ") if p.strip()]
        if len(parts) >= 2:
            if primary_artist and primary_artist.lower() in parts[0].lower():
                s = parts[1]
            elif not primary_artist:
                s = parts[1]
    s = re.sub(r'(?i:\s*[-–—]?\s*m[uú]sica cat[oó]lica.*$)', '', s).strip()
    return s.strip()

def fetch_lyrics_hybrid(primary_artist, clean_track, duration=None):
    search_query = f"{primary_artist} {clean_track}".strip()
    try:
        params = {"artist_name": primary_artist, "track_name": clean_track}
        if duration and isinstance(duration, (int, float)) and duration > 0:
            params["duration"] = int(round(duration))
        resp = safe_request(API_GET, params)
        if resp and resp.status_code == 200:
            data = resp.json()
            synced = data.get("syncedLyrics") or data.get("synchronizedLyrics")
            if synced and "[00:" in synced:
                return synced, True, "LRCLIB"
        search_params = {"track_name": clean_track, "artist_name": primary_artist}
        resp_s = safe_request(API_SEARCH, search_params)
        if not resp_s or resp_s.status_code != 200 or not resp_s.json():
            resp_s = safe_request(API_SEARCH, {"q": search_query})
        if resp_s and resp_s.status_code == 200:
            results = resp_s.json()
            if isinstance(results, list):
                synced_candidates = [r for r in results if (r.get("syncedLyrics") or r.get("synchronizedLyrics")) and "[00:" in (r.get("syncedLyrics") or r.get("synchronizedLyrics"))]
                if synced_candidates:
                    best = None
                    if duration and duration > 0:
                        close = [c for c in synced_candidates if c.get("duration") and abs(c["duration"] - duration) <= 4.5]
                        if close: best = min(close, key=lambda c: abs(c["duration"] - duration))
                    if not best: best = synced_candidates[0]
                    synced = best.get("syncedLyrics") or best.get("synchronizedLyrics")
                    return synced, True, "LRCLIB"
    except Exception:
        pass
    if HAS_SYNCEDLYRICS:
        try:
            lrc_synced = syncedlyrics.search(search_query, synced_only=True)
            if lrc_synced and "[00:" in lrc_synced:
                return lrc_synced, True, "Multi-Web (Musixmatch/NetEase)"
        except Exception: pass
        try:
            lrc_plain = syncedlyrics.search(search_query, plain_only=True)
            if lrc_plain and lrc_plain.strip():
                return lrc_plain.strip(), False, "Genius/Musixmatch (Texto)"
        except Exception: pass
    return None, False, ""

def parse_lrc_for_sylt(lrc_text):
    entries = []
    pattern = re.compile(r"\[(\d+):(\d+(?:\.\d+)?)\](.*)")
    for line in lrc_text.splitlines():
        m = pattern.match(line.strip())
        if m:
            minutes = int(m.group(1))
            seconds = float(m.group(2))
            ms = int((minutes * 60 + seconds) * 1000)
            txt = m.group(3).strip()
            entries.append((txt, ms))
    return entries

def save_lyrics_to_file(audio_path, text, is_synced=False):
    ext = ".lrc" if is_synced and "[00:" in text else ".txt"
    txt_path = audio_path.with_suffix(ext)
    with open(txt_path, 'w', encoding='utf-8') as f:
        f.write(text)
    return txt_path

def embed_lyrics_mp3(path, text, is_synced=False):
    try: audio = MP3(path, ID3=ID3)
    except ID3NoHeaderError:
        audio = MP3(path); audio.add_tags()
    if not audio.tags: audio.add_tags()
    frame_uslt = USLT(encoding=3, lang='eng', desc='', text=text)
    audio.tags.setall('USLT', [frame_uslt])
    if is_synced:
        sylt_entries = parse_lrc_for_sylt(text)
        if sylt_entries:
            try:
                frame_sylt = SYLT(encoding=3, lang='eng', format=1, type=1, desc='Lyrics', text=sylt_entries)
                audio.tags.setall('SYLT', [frame_sylt])
            except Exception: pass
    audio.save(v2_version=3)

def embed_lyrics_flac(path, text, is_synced=False):
    audio = FLAC(path)
    audio['LYRICS'] = text
    audio.save()

def embed_lyrics_m4a(path, text, is_synced=False):
    audio = MP4(path)
    if not audio.tags: audio.add_tags()
    audio.tags['\xa9lyr'] = text
    audio.save()

def embed_lyrics_opus(path, text, is_synced=False):
    audio = MP4(path)
    if not audio.tags: audio.add_tags()
    audio.tags['\xa9lyr'] = text
    audio.save()

audio_files = []
if session_file and os.path.isfile(session_file):
    with open(session_file, 'r', encoding='utf-8', errors='ignore') as sf:
        for line in sf:
            raw_p = line.strip()
            if raw_p:
                p = Path(raw_p)
                if p.is_file() and p.suffix.lower() == EXT.lower() and p not in audio_files:
                    audio_files.append(p)
else:
    if target.is_file():
        audio_files = [target] if target.suffix.lower() == EXT.lower() else []
    elif target.is_dir():
        audio_files = sorted([f for f in target.rglob("*") if f.is_file() and f.suffix.lower() == EXT.lower()])

total = len(audio_files)
if total == 0:
    print(f"  {YELLOW}-> No se encontraron pistas nuevas ({EXT}) para procesar.{NC}")
    sys.exit(0)

print(f"\n{BOLD}{CYAN}══ Busqueda e Incrustacion Automatica de Letras ══{NC}")
print(f"  {BOLD}Servidor:{NC} {api_host}")
if HAS_SYNCEDLYRICS:
    print(f"  {BOLD}Metabuscador:{NC} Multi-Web activo")
print(f"  {BOLD}Pistas:{NC} {total}\n")

count_already = 0; count_processed = 0; count_notfound = 0

for idx, fp in enumerate(audio_files, 1):
    try:
        artist = ""; title = str(fp.stem); duration = 0; has_lyrics_already = False
        clean_title = title
        if " - " in title:
            parts = title.split(" - ", 1)
            artist = parts[0].strip()
            clean_title = parts[1].strip()
        try:
            if fmt == "mp3":
                t = ID3(fp)
                if t.get("TPE1"): artist = str(t["TPE1"])
                if t.get("TIT2"): clean_title = str(t["TIT2"])
                if t.get("SYLT") or (t.get("USLT") and "[00:" in str(t.get("USLT"))):
                    has_lyrics_already = True
                audio_obj = MP3(fp); duration = audio_obj.info.length
            elif fmt == "flac":
                t = FLAC(fp)
                if t.get("artist"): artist = t["artist"][0]
                if t.get("title"): clean_title = t["title"][0]
                if t.get("lyrics") and "[00:" in str(t.get("lyrics")[0]):
                    has_lyrics_already = True
                audio_obj = FLAC(fp); duration = audio_obj.info.length
            elif fmt == "m4a":
                t = MP4(fp)
                if t.tags.get("\xa9ART"): artist = t.tags["\xa9ART"][0]
                if t.tags.get("\xa9nam"): clean_title = t.tags["\xa9nam"][0]
                if t.tags.get("\xa9lyr") and "[00:" in str(t.tags.get("\xa9lyr")[0]):
                    has_lyrics_already = True
                audio_obj = MP4(fp); duration = audio_obj.info.length
            elif fmt == "opus":
                t = MP4(fp)
                if t.tags.get("\xa9ART"): artist = t.tags["\xa9ART"][0]
                if t.tags.get("\xa9nam"): clean_title = t.tags["\xa9nam"][0]
                if t.tags.get("\xa9lyr") and "[00:" in str(t.tags.get("\xa9lyr")[0]):
                    has_lyrics_already = True
                audio_obj = MP4(fp); duration = audio_obj.info.length
        except Exception: pass

        primary_artist = extract_primary_artist(artist)
        clean_track = extract_clean_track(clean_title, primary_artist)
        display_name = f"{primary_artist} - {clean_track}" if primary_artist else clean_track
        print(f"  [{idx}/{total}] 🎵 {BOLD}{display_name}{NC}")
        if artist and primary_artist and artist.strip() != primary_artist.strip():
            print(f"       {MAGENTA}👤 Colaboracion: \"{artist}\" -> {primary_artist}{NC}")

        if has_lyrics_already:
            print(f"       {GREEN}✔ Ya tiene letras sincronizadas. Omitiendo.{NC}")
            count_already += 1
            continue

        lyrics = None; is_synced = False; provider_name = "Local"
        lrc_file = fp.with_suffix('.lrc')
        if lrc_file.exists():
            try:
                with open(lrc_file, 'r', encoding='utf-8') as lf:
                    content = lf.read()
                    if "[00:" in content:
                        lyrics = content; is_synced = True
                        print(f"       {GREEN}✔ Archivo .lrc local sincronizado.{NC}")
            except Exception: pass

        if not lyrics:
            print(f"       {CYAN}🔍 Buscando letra ({primary_artist} - {clean_track})...{NC}")
            lyrics, is_synced, provider_name = fetch_lyrics_hybrid(primary_artist, clean_track, duration)
            time.sleep(0.35)

        if lyrics:
            if mode == "file":
                out_p = save_lyrics_to_file(fp, lyrics, is_synced)
                ltype = "sincronizada" if is_synced else "texto plano"
                print(f"       {GREEN}✔ Letra {ltype} [{provider_name}] guardada en {out_p.name}{NC}")
            else:
                if fmt == "mp3": embed_lyrics_mp3(fp, lyrics, is_synced)
                elif fmt == "flac": embed_lyrics_flac(fp, lyrics, is_synced)
                elif fmt == "m4a": embed_lyrics_m4a(fp, lyrics, is_synced)
                elif fmt == "opus": embed_lyrics_opus(fp, lyrics, is_synced)
                if is_synced:
                    print(f"       {GREEN}✔ Letra sincronizada [{provider_name}] incrustada.{NC}")
                else:
                    print(f"       {YELLOW}✔ Letra texto plano [{provider_name}] incrustada.{NC}")
            count_processed += 1
        else:
            print(f"       {YELLOW}⚠ No se encontro letra.{NC}")
            count_notfound += 1
    except Exception as e:
        print(f"       {RED}✘ Error: {e}{NC}")

print(f"\n  {BOLD}Resumen:{NC}")
print(f"  -> {GREEN}Procesadas:{NC} {count_processed}")
print(f"  -> {CYAN}Ya tenian:{NC} {count_already}")
print(f"  -> {YELLOW}Sin letra:{NC} {count_notfound}")
'@

    $pyFile = Join-Path $env:TEMP 'ottersplash_lyrics.py'
    [System.IO.File]::WriteAllText($pyFile, $pyScript, [System.Text.Encoding]::UTF8)

    $syncedDir = Join-Path $SCRIPT_DIR 'letras-webs-buscar'
    $dirArg = if ($Dir.Length -gt 3) { $Dir.TrimEnd('\') } else { $Dir + '.' }
    $env:OTTERRIP_NOCOLOR = $(if (Enable-VT) { '' } else { '1' })

    & $PY_EXE @PY_ARGS $pyFile $dirArg $Fmt $LYRICS_MODE $LRCLIB_HOST $syncedDir $SessionFile
}

# ─── Deteccion de URL ──────────────────────────────────────────────────────
function Get-UrlInfo {
    param([string]$Url)
    $script:DET_TYPE = 'song'; $script:DET_TITLE = ''; $script:DET_COUNT = ''

    $fmt = '%(playlist_id|)s~~~%(playlist_title|)s~~~%(playlist_count|)s~~~%(album|)s~~~%(title|)s'
    $common = @('--print', $fmt, '--no-warnings', '--playlist-items', '1', '--ignore-errors')

    $line = (& $YTDLP_BIN @common '--no-playlist' $Url 2>$null | Select-Object -First 1)
    if (-not $line) { $line = (& $YTDLP_BIN @common $Url 2>$null | Select-Object -First 1) }
    if (-not $line) { return $false }

    $f = @("$line".Trim() -split '~~~')
    while ($f.Count -lt 5) { $f += '' }
    $plId = $f[0]; $plTitle = $f[1]; $plCount = $f[2]; $album = $f[3]; $title = $f[4]

    $u = $Url.ToLower()
    $isCollection = ($plId -ne '') -or ($plTitle -ne '')
    $looksAlbum = ($u -match '/albums?/') -or ($album -and $plTitle -and ($album.Trim() -eq $plTitle.Trim())) -or (($u -match 'music\.youtube\.com') -and $plId.StartsWith('OLAK5uy_'))

    $script:DET_TYPE = if ($isCollection -and $looksAlbum) { 'album' } elseif ($isCollection) { 'playlist' } else { 'song' }
    $script:DET_TITLE = if ($plTitle) { $plTitle } elseif ($album) { $album } else { $title }
    $script:DET_COUNT = $plCount
    return $true
}

function Get-TypeLabel([string]$t) {
    switch ($t) { 'song' { 'Cancion individual' } 'playlist' { 'Playlist' } 'album' { 'Album' } default { 'Desconocido' } }
}

# (La barra de progreso vive en lib/OtterProgress.ps1)

# ─── Selector de carpeta ───────────────────────────────────────────────────
function Select-DestFolder {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.Application]::EnableVisualStyles()
    if ($script:LAST_DOWNLOAD_FOLDER -and (Test-Path -LiteralPath $script:LAST_DOWNLOAD_FOLDER)) {
        $start = $script:LAST_DOWNLOAD_FOLDER
    } else {
        $start = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyMusic)
    }
    $owner = New-Object System.Windows.Forms.Form
    $owner.TopMost = $true
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "Selecciona la carpeta de destino para la descarga"
    $dlg.ShowNewFolderButton = $true
    $dlg.SelectedPath = $start
    $chosen = $null
    try {
        if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK -and $dlg.SelectedPath) {
            $chosen = $dlg.SelectedPath
        }
    } catch {
        # Selector fallo, volver a ruta por texto
    } finally {
        $dlg.Dispose(); $owner.Dispose()
    }
    if (-not $chosen) {
        $manual = Ask "  Seleccion cancelada. Escriba la ruta de la carpeta (Enter para usar $start):"
        if ($manual) { $chosen = $manual }
        else { $chosen = $start }
    }
    return $chosen
}

# ─── Worker para descargas paralelas (compatible PS 5.1) ───────────────────
function Start-Worker {
    param([string[]]$WArgs, [int]$Index)
    $out = [IO.Path]::GetTempFileName()
    $errf = [IO.Path]::GetTempFileName()
    $argStr = ($WArgs | ForEach-Object { ConvertTo-QuotedArg $_ }) -join ' '
    $p = Start-Process -FilePath $YTDLP_BIN -ArgumentList $argStr -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $errf
    $null = $p.Handle
    return [pscustomobject]@{ Proc = $p; Out = $out; Err = $errf; Index = $Index }
}

# ─── Menu principal ────────────────────────────────────────────────────────
function Get-AlbumLayoutLabel {
    if ($ALBUM_LAYOUT -eq 'single') { return 'Todos los temas en una sola carpeta' }
    return 'Una carpeta por album'
}

function Show-MainMenu {
    while ($true) {
        Clear-Host
        Say "{c}  ╔══════════════════════════════════════════════════╗{/}"
        Say "{c}  ║              🦦 OTTER SPLASH v$OTTERRIP_VERSION              ║{/}"
        Say "{c}  ╚══════════════════════════════════════════════════╝{/}"
        $durTxt = ">$($DUR_MIN)s y ≤ $([math]::Floor($DUR_MAX / 60))m $($DUR_MAX % 60)s"
        $parTxt = if ($PARALLEL_JOBS -gt 1) { '(activo)' } else { '(secuencial)' }
        $coverTxt = if ($COVER_LOCAL) { $COVER_LOCAL } else { 'AUTO (miniatur)' }
        $destTxt = if ($LAST_DOWNLOAD_FOLDER) { "se elige al descargar (ultima: $LAST_DOWNLOAD_FOLDER)" } else { 'se elige al descargar (ventana de Windows)' }
        $lyEng = if ($HAS_SYNCED) { 'LRCLIB + Multi-Web' } else { 'LRCLIB' }
        $lyTxt = if ($FETCH_LYRICS) { "{g}✔ ON{/} ($LYRICS_MODE) [$lyEng]" } else { '{r}✘ OFF{/}' }
        Say "  {b}Perfil:{/}      $PROFILE_NAME"
        Say "  {b}Duracion:{/}    $durTxt"
        Say "  {b}Paralelo:{/}    $PARALLEL_JOBS worker(s) $parTxt"
        Say "  {b}Letras:{/}      $lyTxt"
        Say "  {b}Album:{/}       $(Get-AlbumLayoutLabel)"
        Say "  {b}Portada:{/}     $coverTxt"
        Say "  {b}Destino:{/}     $destTxt"
        Say ""
        Say "  {c}1){/} Descargar audio"
        Say "  {c}2){/} Configurar calidad"
        Say "  {c}3){/} Configurar limites de duracion"
        Say "  {c}4){/} Configurar descargas paralelas"
        Say "  {c}5){/} Configurar carpeta de album"
        Say "  {c}6){/} Configurar portada manual"
        Say "  {c}7){/} Configurar LETRAS (LRCLib & Multi-Web)"
        Say "  {c}8){/} Guia de calidad"
        Say "  {c}9){/} Abrir ultima carpeta de destino"
        Say "  {c}10){/} Cola de descargas"
        Say "  {c}11){/} Biblioteca musical (informe, duplicados)"
        Say "  {c}12){/} Diagnostico y mantenimiento"
        Say "  {c}13){/} Gestor avanzado de letras"
        Say "  {c}14){/} Conversor de audio (archivos locales)"
        Say "  {c}15){/} Configurar cookies (YouTube / anti-bot)"
        Say "  {c}16){/} Ver historial de descargas"
        Say "  {c}17){/} Configurar proxy de red"
        Say "  {c}18){/} Gestor de playlists (M3U, sync)"
        Say "  {c}19){/} Organizar biblioteca (plantillas)"
        Say "  {c}20){/} Suscripciones a playlists"
        Say "  {c}21){/} Restablecer valores predeterminados"
        Say "  {c}0){/} Salir"
        Say ""
        $op = Ask "  Opcion"
        switch ($op) {
            '1' { Invoke-DownloadMenu }
            '2' { Show-QualityMenu }
            '3' { Show-DurationMenu }
            '4' { Show-ParallelMenu }
            '5' { Show-AlbumLayoutMenu }
            '6' { Show-CoverMenu }
            '7' { Show-LyricsMenu }
            '8' { Show-GuideMenu }
            '9' {
                if ($LAST_DOWNLOAD_FOLDER -and (Test-Path -LiteralPath $LAST_DOWNLOAD_FOLDER)) {
                    $p = $LAST_DOWNLOAD_FOLDER
                } else {
                    $p = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyMusic)
                }
                Invoke-Item -LiteralPath $p
            }
            '10' { Show-QueueMenu }
            '11' { Show-LibraryMenu }
            '12' { Show-DoctorMenu }
            '13' { Show-LyricsManagerMenu }
            '14' { Show-ConvertMenu }
            '15' { Show-CookiesMenu }
            '16' { Show-HistoryMenu }
            '17' { Show-ProxyMenu }
            '18' { Show-PlaylistMenu }
            '19' { Show-OrganizeMenu }
            '20' { Show-SubscriptionsMenu }
            '21' { Show-ResetDefaultsMenu }
            '0' { Say "`n  {g}¡Hasta luego!{/}`n"; exit 0 }
            default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
        }
    }
}

# ─── Menus de configuracion ────────────────────────────────────────────────
function Show-QualityMenu {
    Clear-Host
    Say "{c}══ Calidad de audio ══{/}`n"
    Say "  {c}1){/} MP3  320 kbps"
    Say "  {c}2){/} M4A  AAC 256 kbps"
    Say "  {c}3){/} M4A  AAC 320 kbps"
    Say "  {c}4){/} FLAC 16-bit / 44.1 kHz"
    Say "  {c}5){/} FLAC 24-bit / 96 kHz"
    Say "  {c}6){/} Original (formato fuente)"
    Say "  {c}7){/} Opus 160 kbps"
    Say "  {c}8){/} WAV PCM 16-bit"
    Say ""
    $q = Ask "  Opcion"
    if (Apply-QualityChoice $q) { Save-Config; Say "  {g}✔ $PROFILE_NAME{/}" } else { Say "  {r}Invalido.{/}" }
    Start-Sleep -Seconds 1
}

function Show-DurationMenu {
    Clear-Host
    Say "{c}══ Limites de duracion ══{/}`n"
    Say "  Solo se descargan audios con: {g}duracion > minima{/} y {g}duracion menor o igual maxima{/}"
    Say ""; Say "  Actual → mins: {b}$($DUR_MIN)s{/}   max: {b}$($DUR_MAX)s{/}"
    Say ""
    $dmin = Ask "  Duracion minima en segundos (Enter=$DUR_MIN)"
    $dmax = Ask "  Duracion maxima en segundos (Enter=$DUR_MAX)"
    if (-not $dmin) { $dmin = "$DUR_MIN" }
    if (-not $dmax) { $dmax = "$DUR_MAX" }
    if (-not (Test-PositiveInt $dmin) -or -not (Test-PositiveInt $dmax) -or ([int64]$dmin -ge [int64]$dmax)) {
        Say "  {r}✘ Rango invalido.{/}"; Start-Sleep -Seconds 2; return
    }
    $script:DUR_MIN = [int]$dmin; $script:DUR_MAX = [int]$dmax
    Save-Config
    Say "`n  {g}✔ Rango: >$($DUR_MIN)s y <=$($DUR_MAX)s{/}"; Start-Sleep -Seconds 1
}

function Show-ParallelMenu {
    Clear-Host
    Say "{c}══ Descargas paralelas ══{/}`n"
    Say "  Cuantas canciones se descargan {b}al mismo tiempo{/} en playlists/albumes."
    Say "  Workers actuales: {b}$PARALLEL_JOBS{/}"
    Say ""; Say "  {c}Recomendaciones:{/}"
    Say "   1 → Secuencial"; Say "   3 → Equilibrado  {g}← recomendado{/}"
    Say "   5 → Rapido"; Say "   8 → Maximo (puede fallar si la fuente limita)"
    Say ""
    $n = Ask "  Numero de workers [1-32] (Enter=$PARALLEL_JOBS)"
    if (-not $n) { Say "  {g}Sin cambios.{/}" }
    elseif ($n -match '^[1-9]$|^[12][0-9]$|^3[0-2]$') {
        $nInt = [int]$n
        $script:PARALLEL_JOBS = Normalize-Jobs $nInt; Save-Config
        Say "  {g}✔ Workers: $PARALLEL_JOBS{/}"
    } else { Say "  {r}Invalido. Elija entre 1 y 32.{/}" }
    Start-Sleep -Seconds 1
}

function Show-AlbumLayoutMenu {
    Clear-Host
    Say "{c}══ Organizacion de albumes ══{/}`n"
    Say "  {c}1){/} Todos los temas del album en UNA sola carpeta"
    Say "  {c}2){/} UNA carpeta separada por album"
    Say ""
    $a = Ask "  Opcion [1/2] (Enter=1)"
    if (-not $a) { $a = '1' }
    switch ($a) {
        '1' { $script:ALBUM_LAYOUT = 'single' }
        '2' { $script:ALBUM_LAYOUT = 'split' }
        default { Say "  {r}Invalido.{/}"; Start-Sleep -Seconds 1; return }
    }
    Save-Config; Say "  {g}✔ $(Get-AlbumLayoutLabel){/}"; Start-Sleep -Seconds 1
}

function Show-CoverMenu {
    Clear-Host
    Say "{c}══ Portada manual ══{/}`n"
    Say "  Deje vacio para usar miniatur automatica."
    Say "  (Puede arrastrar el archivo a esta ventana para pegar su ruta.)"
    Say ""
    $raw = (Ask "  Ruta JPG/PNG").Trim('"')
    if (-not $raw) {
        $script:COVER_LOCAL = ''; Save-Config; Say "  {g}Portada: AUTO{/}"
    } elseif (Test-Path -LiteralPath $raw -PathType Leaf) {
        $script:COVER_LOCAL = (Resolve-Path -LiteralPath $raw).Path; Save-Config
        Say "  {g}✔ $COVER_LOCAL{/}"
        if (-not $HAS_MUTAGEN) { Say "  {y}⚠ Requiere Python + mutagen.{/}" }
    } else { Say "  {r}Archivo no encontrado.{/}" }
    Start-Sleep -Seconds 1
}

function Show-LyricsMenu {
    while ($true) {
        Clear-Host
        Say "{c}══ Configuracion de Letras ══{/}`n"
        Say "  OtterSplash usa la API abierta de LRCLIB (no requiere API Key)."
        Say "  Puede usar el servidor oficial o su servidor local."
        Say ""
        $st = if ($FETCH_LYRICS) { '{g}ACTIVO{/}' } else { '{r}INACTIVO{/}' }
        $md = if ($LYRICS_MODE -eq 'embed') { 'Incrustar en tags' } else { 'Archivo .lrc/.txt separado' }
        $en = if ($HAS_SYNCED) { 'LRCLIB + Multi-Web (Musixmatch, NetEase, Megalobiz)' } else { 'solo LRCLIB (syncedlyrics no instalado)' }
        Say "  {b}Estado:{/}        $st"
        Say "  {b}Modo:{/}          $LYRICS_MODE ($md)"
        Say "  {b}Servidor API:{/}  {m}$LRCLIB_HOST{/}"
        Say "  {b}Motores:{/}       $en"
        Say "  {b}Proveedores:{/}   $LYRICS_PROVIDERS"
        Say "  {b}Sync:{/}          $LYRICS_SYNC_LEVEL (line=linea, word=palabra)"
        if (-not $HAS_LYRICS) { Say "  {y}⚠ Requiere Python + mutagen + requests.{/}" }
        Say ""
        Say "  {c}1){/} Activar / Desactivar busqueda de letras"
        Say "  {c}2){/} Modo: Incrustar en el archivo de audio (ID3/FLAC/M4A/Opus)"
        Say "  {c}3){/} Modo: Guardar como archivo .lrc / .txt separado"
        Say "  {c}4){/} Conectar a Servidor Oficial (https://lrclib.net)"
        Say "  {c}5){/} Conectar a Servidor Local (http://localhost:3300)"
        Say "  {c}6){/} Ingresar URL de servidor personalizada"
        Say "  {c}7){/} Auto-alineacion con audio: " -NoNewline
        if ($LYRICS_AUTO_ALIGN) { Say "{g}ON{/}" } else { Say "{r}OFF{/}" }
        if (-not $HAS_LIBROSA) { Say "  {y}  (requiere librosa, no instalado){/}" } else { Say "" }
        Say "  {c}8){/} Instalar librosa en el venv (para auto-alineacion)"
        Say "  {c}9){/} Actualizar texto plano a letra sincronizada: " -NoNewline
        if ($LYRICS_UPGRADE_PLAIN) { Say "{g}ON{/}" } else { Say "{r}OFF{/}" }
        Say "  {c}10){/} Cambiar proveedores (all / lrclib+multiweb / lrclib)"
        Say "  {c}11){/} Nivel de sincronizacion: " -NoNewline
        if ($LYRICS_SYNC_LEVEL -eq 'word') { Say "{g}palabra{/} (requiere librosa)" } else { Say "{g}linea{/}" }
        Say "  {c}0){/} Volver"
        Say ""
        $l = Ask "  Opcion"
        switch ($l) {
            '1' {
                $script:FETCH_LYRICS = -not $FETCH_LYRICS; Save-Config
                if ($FETCH_LYRICS) { Say "  {g}Letras ACTIVADAS.{/}" } else { Say "  {y}Letras DESACTIVADAS.{/}" }
                Start-Sleep -Seconds 1
            }
            '2' { $script:LYRICS_MODE = 'embed'; Save-Config; Say "  {g}Modo: Incrustar.{/}"; Start-Sleep -Seconds 1 }
            '3' { $script:LYRICS_MODE = 'file'; Save-Config; Say "  {g}Modo: Archivo separado.{/}"; Start-Sleep -Seconds 1 }
            '4' { $script:LRCLIB_HOST = 'https://lrclib.net'; Save-Config; Say "  {g}Servidor: Oficial{/}"; Start-Sleep -Seconds 1 }
            '5' { $script:LRCLIB_HOST = 'http://localhost:3300'; Save-Config; Say "  {g}Servidor: Local{/}"; Start-Sleep -Seconds 1 }
            '6' {
                $custom = Ask "  URL del servidor API (ej. http://127.0.0.1:3300)"
                if ($custom -match '^https?://') { $script:LRCLIB_HOST = $custom.TrimEnd('/'); Save-Config; Say "  {g}Servidor actualizado.{/}" }
                elseif ($custom) { Say "  {r}La URL debe empezar por http:// o https://{/}" }
                Start-Sleep -Seconds 1
            }
            '7' {
                $script:LYRICS_AUTO_ALIGN = -not $LYRICS_AUTO_ALIGN; Save-Config
                if ($LYRICS_AUTO_ALIGN) { Say "  {g}Auto-alineacion ACTIVADA.{/}" } else { Say "  {y}Auto-alineacion DESACTIVADA.{/}" }
                Start-Sleep -Seconds 1
            }
            '8' {
                if ($PY_EXE) {
                    $script:HAS_LIBROSA = Install-AlignmentDeps -Force
                } else { Say "  {r}Python no disponible.{/}" }
                Start-Sleep -Seconds 1
            }
            '9' {
                $script:LYRICS_UPGRADE_PLAIN = -not $LYRICS_UPGRADE_PLAIN; Save-Config
                if ($LYRICS_UPGRADE_PLAIN) { Say "  {g}Se reemplazaran letras de texto plano por sincronizadas.{/}" }
                else { Say "  {y}Se conservaran las letras existentes.{/}" }
                Start-Sleep -Seconds 1
            }
            '10' {
                switch ($LYRICS_PROVIDERS) {
                    'all' { $script:LYRICS_PROVIDERS = 'lrclib,multiweb' }
                    'lrclib,multiweb' { $script:LYRICS_PROVIDERS = 'lrclib' }
                    default { $script:LYRICS_PROVIDERS = 'all' }
                }
                Save-Config
                Say "  {g}Proveedores: $LYRICS_PROVIDERS{/}"
                Start-Sleep -Seconds 1
            }
            '11' {
                if ($LYRICS_SYNC_LEVEL -eq 'word') { $script:LYRICS_SYNC_LEVEL = 'line' }
                else { $script:LYRICS_SYNC_LEVEL = 'word' }
                Save-Config
                if ($LYRICS_SYNC_LEVEL -eq 'word' -and -not $HAS_LIBROSA) {
                    Say "  {y}Nivel palabra activado; instale librosa (opcion 8) para alinear palabras.{/}"
                } else {
                    Say "  {g}Nivel de sincronizacion: $LYRICS_SYNC_LEVEL{/}"
                }
                Start-Sleep -Seconds 1
            }
            { $_ -eq '0' -or $_ -eq '' } { return }
            default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
        }
    }
}

function Show-GuideMenu {
    Clear-Host
    Say "{c}══ Guia de calidad ══{/}`n"
    Say "  {b}MP3 320 kbps{/}       -- Muy compatible."
    Say "  {b}M4A AAC 256/320{/}    -- Buena relacion calidad/tamano."
    Say "  {b}FLAC 16/44.1{/}       -- Lossless tipo CD."
    Say "  {b}FLAC 24/96{/}         -- Hi-Res lossless."
    Say "  {b}Opus 160{/}           -- Eficiente, buena calidad."
    Say "  {b}WAV PCM 16-bit{/}     -- Sin compresion."
    Say "  {b}Original{/}           -- Formato fuente (mejor calidad posible)."
    Say ""; Say "  {y}La calidad real esta limitada por la fuente.{/}"
    Say "  {y}Letras de lrclib.net (gratis, sin key).{/}"
    Say "  {y}Multi-Web: Musixmatch, NetEase, Megalobiz, Genius.{/}"
    Say ""; Read-Host "  Enter para volver..." | Out-Null
}

# ─── Menu: Descarga ────────────────────────────────────────────────────────
function Invoke-DownloadMenu {
    $seguir = $true
    while ($seguir) {
        Clear-Host
        Say "{c}══ Nueva descarga ══{/}`n"
        Say "  Pegue la URL; detecta automaticamente cancion, playlist o album."
        Say ""
        $url = Ask "  URL"
        if (-not $url) { return }

        # Validacion basica de URL (no empezar con guion, no estar vacia)
        if ($url -match '^-') {
            Say "  {r}✘ La URL no puede empezar por guion (-).{/}"; Start-Sleep -Seconds 2; continue
        }

        Say ""; Say "  {y}🔎 Analizando URL...{/}"
        try {
            if (-not (Get-UrlInfo $url)) {
                Say "  {r}✘ No se pudo analizar la URL.{/}"; Start-Sleep -Seconds 2; continue
            }
        } catch {
            Say "  {r}✘ Error al analizar la URL: $_{/}"; Start-Sleep -Seconds 2; continue
        }

        $typeMode = $DET_TYPE
        Say "  {g}✔ Detectado:{/} {b}$(Get-TypeLabel $typeMode){/}"
        if ($DET_TITLE) { Say "  {b}Nombre:{/} $DET_TITLE" }
        if ($DET_COUNT) { Say "  {b}Elementos:{/} $DET_COUNT" }

        Say ""; Say "  {y}📂 Elija la carpeta de destino...{/}"
        $dest = Select-DestFolder
        if (-not $dest) {
            Say "  {y}⚠ Seleccion cancelada.{/}"; Start-Sleep -Seconds 2; continue
        }
        $script:LAST_DOWNLOAD_FOLDER = $dest
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Save-Config

        $destNorm = $dest.TrimEnd('\') + '\'
        $destT = $destNorm.Replace('%', '%%')
        $archive = $destNorm + '.ottersplash_archive'

        switch ($typeMode) {
            'song' {
                $plFlag = '--no-playlist'
                $outTpl = $destT + '%(artist,uploader,creator)s - %(title)s.%(ext)s'
            }
            'playlist' {
                $plFlag = '--yes-playlist'
                $outTpl = $destT + '%(playlist_title)s/%(playlist_index)03d - %(title)s.%(ext)s'
            }
            'album' {
                $plFlag = '--yes-playlist'
                if ($ALBUM_LAYOUT -eq 'single') {
                    $outTpl = $destT + '%(artist,uploader,creator)s - %(title)s.%(ext)s'
                } else {
                    $outTpl = $destT + '%(album,playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s'
                }
            }
        }

        $flags = @(
            '--ignore-errors', '--continue', '--no-overwrites', '--no-mtime',
            '--retries', '10', '--fragment-retries', '10', '--extractor-retries', '5',
            '--retry-sleep', 'http:exp=1:20',
            '--socket-timeout', '30',
            '--sleep-requests', '1', '--sleep-interval', '1', '--max-sleep-interval', '3',
            '-x', '--audio-format', $AFMT, '--audio-quality', $AQ,
            '--embed-metadata', '--add-metadata',
            '--parse-metadata', '%(title)s:%(meta_title)s',
            '--parse-metadata', '%(artist,uploader)s:%(meta_artist)s',
            '--parse-metadata', '%(album)s:%(meta_album)s',
            '--parse-metadata', '%(release_year,upload_date>%Y)s:%(meta_date)s',
            '--parse-metadata', '%(genre)s:%(meta_genre)s',
            '--parse-metadata', '%(track_number,playlist_index)s:%(meta_track)s',
            '--match-filter', (Get-DurationMatchFilter),
            '--embed-thumbnail', '--convert-thumbnails', 'jpg',
            '--download-archive', $archive,
            '--windows-filenames',
            '--no-warnings',
            '--config-locations', (Join-Path $SCRIPT_DIR 'otter.conf')
        )
        # Las letras NO se toman de los subtítulos de YouTube: la fase de
        # letras (py_core lyrics) busca letra sincronizada en todas las
        # plataformas e incrusta esa. Descargar los captions automáticos
        # haría que la pista se viera como "ya tiene letras" con texto basura.
        if ($PP_VALUE) { $flags += @('--postprocessor-args', $PP_VALUE) }
        if ($AFMT -eq 'mp3') { $flags += @('--postprocessor-args', 'ffmpeg:-id3v2_version 3 -write_id3v1 1') }
        if ($COOKIES_BROWSER) { $flags += @('--cookies-from-browser', $COOKIES_BROWSER) }
        elseif ($COOKIES_FILE) { $flags += @('--cookies', $COOKIES_FILE) }
        if ($OTTERRIP_PROXY) { $flags += @('--proxy', $OTTERRIP_PROXY) }

        Say ""; Say "{g}  ══ Descargando ══{/}"
        Say "  Perfil:   {b}$PROFILE_NAME{/}"
        Say "  Duracion: {b}>$($DUR_MIN)s y menor o igual $($DUR_MAX)s{/}"
        Say "  Destino:  {c}$dest{/}"
        if ($FETCH_LYRICS) { Say "  Letras:   {m}Activas [$LRCLIB_HOST] ($LYRICS_MODE){/}" }

        $since = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 5
        $status = 0
        $session = [IO.Path]::GetTempFileName()

        if ($PARALLEL_JOBS -gt 1 -and $typeMode -ne 'song') {
            Say "  Modo:     {m}PARALELO — $PARALLEL_JOBS workers{/}"
            Say ""; Say "  {y}⟳ Obteniendo lista de elementos...{/}"

            $itemUrls = @(& $YTDLP_BIN --flat-playlist --print '%(url)s' --ignore-errors --quiet --no-warnings $url 2>$null | Where-Object { $_ -and "$_".Trim() })
            $total = $itemUrls.Count

            if ($total -eq 0) {
                Remove-Item -LiteralPath $session -Force -ErrorAction SilentlyContinue
                Say "  {y}⚠ Sin elementos.{/}"; Start-Sleep -Seconds 2; continue
            }
            Say "  {c}$total elemento(s) en cola{/}`n"

            $safeTitle = (ConvertTo-SafeName $DET_TITLE).Replace('%', '%%')
            if ($safeTitle) {
                $wOutTpl = $destT + $safeTitle + '/%(artist,uploader,creator)s - %(title)s.%(ext)s'
            } else {
                $wOutTpl = $destT + '%(artist,uploader,creator)s - %(title)s.%(ext)s'
            }
            # --progress incluso con --quiet: la barra avanza DENTRO de cada
            # cancion, no solo al terminarla.
            $wBase = @('--no-playlist') + $flags + @(
                '--print-to-file', 'after_move:filepath', $session,
                '--progress', '--newline', '--progress-delta', '0.5',
                '-o', $wOutTpl
            )

            $active = New-Object System.Collections.ArrayList
            $next = 0; $done = 0; $ok = 0; $err = 0

            Initialize-DownloadBar -Total $total
            try {
                while ($next -lt $total -or $active.Count -gt 0) {
                    while ($next -lt $total -and $active.Count -lt $PARALLEL_JOBS) {
                        [void]$active.Add((Start-Worker -WArgs ($wBase + $itemUrls[$next]) -Index $next))
                        $next++
                    }

                    # Avance de las pistas EN CURSO (ultimo % de cada log).
                    $speed = ''; $eta = ''
                    foreach ($w in $active) {
                        if ($w.Proc.HasExited) { continue }
                        $tail = Get-FileTailText -Path $w.Out -MaxBytes 4096
                        if (-not $tail) { continue }
                        $pct = Get-ProgressPercentFromText -Text $tail
                        if ($pct -ge 0) {
                            $script:DLState.Active[$w.Index] = $pct
                            $se = Get-SpeedEtaFromText -Text $tail
                            if ($se.Speed) { $speed = $se.Speed }
                            if ($se.Eta) { $eta = $se.Eta }
                        }
                    }
                    Update-DownloadBar -Done $done -Ok $ok -Err $err -Speed $speed -Eta $eta -Stage 'descargando'
                    Update-AggregateProgress -Parallel
                    Draw-DownloadBar
                    Start-Sleep -Milliseconds 300

                    for ($k = $active.Count - 1; $k -ge 0; $k--) {
                        $w = $active[$k]
                        if (-not $w.Proc.HasExited) { continue }
                        if ((Get-ProcessExitCode -Process $w.Proc) -eq 0) { $ok++ }
                        else {
                            $err++
                            $msg = ''
                            if (Test-Path -LiteralPath $w.Err) {
                                $msg = (Get-FileTailText -Path $w.Err -MaxBytes 2048) -replace '\s+', ' '
                            }
                            if ($msg.Length -gt 110) { $msg = $msg.Substring(0, 110) + '…' }
                            Write-BarMessage -Text ("  ✘ #$($w.Index + 1): $msg") -Color 'Red'
                        }
                        Remove-Item -LiteralPath $w.Out, $w.Err -Force -ErrorAction SilentlyContinue
                        [void]$script:DLState.Active.Remove($w.Index)
                        $active.RemoveAt($k); $done++
                    }
                }
                Update-DownloadBar -Done $done -Pct 100
                Draw-DownloadBar -Force
            } finally {
                foreach ($w in $active) {
                    try { if (-not $w.Proc.HasExited) { & taskkill /PID $w.Proc.Id /T /F 2>&1 | Out-Null } } catch {}
                    Remove-Item -LiteralPath $w.Out, $w.Err -Force -ErrorAction SilentlyContinue
                }
                Complete-DownloadBar
            }
            $status = if ($err -gt 0) { 1 } else { 0 }
        } else {
            Say "  Modo:     {c}Secuencial{/}"
            if ($typeMode -eq 'album') { Say "  Album:    {m}$(Get-AlbumLayoutLabel){/}" }
            Say "  {y}Los elementos con error se omiten.{/}"
            Say ""
            $cmd = $flags + @($plFlag, '--print-to-file', 'after_move:filepath', $session, '--progress', '--newline', '--progress-delta', '0.5', '-o', $outTpl)
            $totalHint = 1
            if ($typeMode -ne 'song' -and $DET_COUNT -match '^\d+$' -and [int]$DET_COUNT -gt 0) {
                $totalHint = [int]$DET_COUNT
            }
            Say "  {d}Comando yt-dlp: $YTDLP_BIN $($cmd -join ' ') $url{/}"
            $status = Invoke-YtDlpWithProgress -YtDlpBin $YTDLP_BIN -Arguments $cmd -Url $url -TotalHint $totalHint
        }

        Say ""; Say "  {y}⚙{/}  Limpiando nombres y etiquetas..."
        $cleanOk = $false
        if ($PY_EXE) {
            $cleanRc = Invoke-PyCore @('clean-names', $dest, '--manifest', $session, '--only-manifest')
            if ($cleanRc -eq 0) { $cleanOk = $true }
        }
        if ($cleanOk) {
            Say "  {g}✔ Nombres limpios: Artista feat. Colaborador - Cancion{/}"
        } else {
            $cleaned = Clean-FileNames -Folder $dest
            if ($cleaned -gt 0) { Say "  {g}✔ $cleaned archivo(s) renombrado(s).{/}" }
            else { Say "  {g}✔ Nombres ya limpios.{/}" }
        }

        Say ""; Say "  {y}⚙{/}  Reparando metadatos..."
        Repair-Metadata -Dir $dest -Fmt $AFMT -Since $since -Cover $COVER_LOCAL -Session $session

        # Verificar que no haya nombres rotos por argumentos vacíos de PowerShell 5.1
        $brokenFiles = @()
        foreach ($f in (Get-ChildItem -LiteralPath $dest -File -ErrorAction SilentlyContinue)) {
            if ($f.Name -match '--replace|--config|yt-dlp:') {
                $brokenFiles += $f.FullName
            }
        }
        if ($brokenFiles.Count -gt 0) {
            Say "  {r}✘ ERROR: Se detectaron nombres de archivo rotos:{/}"
            foreach ($b in $brokenFiles) { Say "     {r}$b{/}" }
            Say "  {y}Esto indica que PowerShell 5.1 descartó un argumento vacío de yt-dlp.{/}"
            Say "  {y}Verifique que otter.conf existe junto a OtterSplash.ps1.{/}"
        }

        $newCount = 0
        if (Test-Path -LiteralPath $session) {
            $newCount = @(Get-Content -LiteralPath $session -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -and "$_".Trim() }).Count
        }
        if ($FETCH_LYRICS) {
            Say ""
            if ($newCount -gt 0) {
                Say "  {y}⚙{/}  Buscando e incrustando letras ($newCount pista(s))..."
                $lyrArgs = @(
                    'lyrics', $dest, $AFMT,
                    '--session', $session,
                    '--host', $LRCLIB_HOST,
                    '--mode', $LYRICS_MODE,
                    '--providers', $LYRICS_PROVIDERS,
                    '--sync-level', $LYRICS_SYNC_LEVEL,
                    '--embed-style', $LYRICS_EMBED_STYLE,
                    '--jobs', "$PARALLEL_JOBS",
                    '--progress',
                    '--retry-missing'
                )
                if ($LYRICS_SIDECAR) { $lyrArgs += '--sidecar' }
                if ($LYRICS_AUTO_ALIGN) { $lyrArgs += '--auto-align' }
                if ($LYRICS_UPGRADE_PLAIN) { $lyrArgs += '--upgrade-plain' }
                if ([int]$LYRICS_OFFSET_MS -ne 0) { $lyrArgs += @('--offset-ms', "$LYRICS_OFFSET_MS") }
                if ([double]$LYRICS_MIN_CONFIDENCE -gt 0) { $lyrArgs += @('--min-confidence', "$LYRICS_MIN_CONFIDENCE") }
                if ($LYRICS_LANG) { $lyrArgs += @('--lang', $LYRICS_LANG) }
                $lyrRc = Invoke-PyCore $lyrArgs
                if ($lyrRc -ne 0) {
                    Say "  {y}⚠ py_core fallo, usando metodo local.{/}"
                    Invoke-Lyrics -Dir $dest -Fmt $AFMT -SessionFile $session
                }
            } else {
                Say "  {g}✔ No hay pistas nuevas.{/}"
            }
        }
        Remove-Item -LiteralPath $session -Force -ErrorAction SilentlyContinue

        Say ""
        if ($status -eq 0) { Say "{g}  ✔ Proceso finalizado correctamente.{/}" }
        else { Say "{y}  ⚠ Proceso terminado con avisos/errores parciales.{/}" }
        Say "  Archivos en: {c}$dest{/}"
        Say ""
        Say "  {c}1){/} Descargar mas"
        Say "  {c}2){/} Volver al menu principal"
        Say "  {c}3){/} Salir"
        Say ""
        $postOp = Ask "  Opcion"
        switch ($postOp) {
            '1' { $seguir = $true }
            '3' { Say "`n  {g}¡Hasta luego!{/}`n"; exit 0 }
            default { $seguir = $false }
        }
    }
}

# ─── Menu: Cola de descargas ───────────────────────────────────────────────
function Show-QueueMenu {
    while ($true) {
        Clear-Host
        Say "{c}══ Cola de descargas ══{/}`n"
        Say "  {c}1){/} Ver cola"
        Say "  {c}2){/} Anadir URL(s) a la cola"
        Say "  {c}3){/} Procesar cola (informacion)"
        Say "  {c}4){/} Cancelar tarea(s)"
        Say "  {c}5){/} Limpiar cola completada/fallida"
        Say "  {c}0){/} Volver"
        Say ""
        $qop = Ask "  Opcion"
        switch ($qop) {
            '1' {
                [void](Invoke-PyCore @('queue','list'))
                Pause-Menu
            }
            '2' {
                $urls = Ask "  URL(s) a anadir (separadas por espacio)"
                if ($urls) {
                    $parts = @($urls -split '\s+' | Where-Object { $_.Trim() })
                    if ($parts.Count -gt 0) {
                        $coreArgs = @('queue','add') + $parts
                        $destQ = if ($LAST_DOWNLOAD_FOLDER) { $LAST_DOWNLOAD_FOLDER } elseif ($script:DOWNLOADS_DIR) { $script:DOWNLOADS_DIR } else { '' }
                        if ($destQ) { $coreArgs += @('--dest', $destQ) }
                        [void](Invoke-PyCore $coreArgs)
                    }
                }
                Pause-Menu
            }
            '3' {
                [void](Invoke-PyCore @('queue','stats'))
                Say "`n  {y}Nota:{/} El procesamiento automatico de cola se ejecuta desde el flujo de descarga."
                Pause-Menu
            }
            '4' {
                $ids = Ask "  ID(s) a cancelar (separados por espacio)"
                if ($ids) {
                    $parts = @($ids -split '\s+' | Where-Object { $_.Trim() })
                    if ($parts.Count -gt 0) {
                        [void](Invoke-PyCore (@('queue','cancel') + $parts))
                    }
                }
                Pause-Menu
            }
            '5' {
                [void](Invoke-PyCore @('queue','clear'))
                Pause-Menu
            }
            '0' { return }
            default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
        }
    }
}

# ─── Menu: Biblioteca ──────────────────────────────────────────────────────
function Show-LibraryMenu {
    while ($true) {
        Clear-Host
        Say "{c}══ Biblioteca musical ══{/}`n"
        Say "  {c}1){/} Informe de la biblioteca (tags, portadas, duplicados)"
        Say "  {c}2){/} Limpiar nombres y etiquetas de una carpeta"
        Say "  {c}0){/} Volver"
        Say ""
        $lop = Ask "  Opcion"
        switch ($lop) {
            '1' {
                $libDir = if ($LAST_DOWNLOAD_FOLDER -and (Test-Path -LiteralPath $LAST_DOWNLOAD_FOLDER)) { $LAST_DOWNLOAD_FOLDER } else { [Environment]::GetFolderPath('MyMusic') }
                $inputDir = Ask "  Carpeta a analizar (Enter=$libDir)"
                if ($inputDir) { $libDir = $inputDir }
                if (-not (Test-Path -LiteralPath $libDir)) {
                    Say "  {r}Carpeta no encontrada: $libDir{/}"
                } else {
                    [void](Invoke-PyCore @('library', 'report', $libDir))
                }
                Pause-Menu
            }
            '2' {
                $cleanDir = Ask "  Carpeta a limpiar (Enter=ultima carpeta)"
                if (-not $cleanDir) { $cleanDir = $LAST_DOWNLOAD_FOLDER }
                if (-not $cleanDir -or -not (Test-Path -LiteralPath $cleanDir)) {
                    Say "  {r}Carpeta no encontrada.{/}"
                } else {
                    Say ""; Say "  {y}Vista previa:{/}"
                    [void](Invoke-PyCore @('clean-names', $cleanDir, '--dry-run'))
                    $apply = Ask "  ¿Aplicar la limpieza? [s/N]"
                    if ($apply -match '^[sS]') {
                        [void](Invoke-PyCore @('clean-names', $cleanDir))
                        $script:LAST_DOWNLOAD_FOLDER = $cleanDir
                        Save-Config
                    } else {
                        Say "  {y}Sin cambios.{/}"
                    }
                }
                Pause-Menu
            }
            '0' { return }
            default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
        }
    }
}

# ─── Menu: Doctor ──────────────────────────────────────────────────────────
function Show-DoctorMenu {
    Clear-Host
    Say "{c}══ Diagnostico y mantenimiento ══{/}`n"
    [void](Invoke-PyCore @('doctor'))
    Pause-Menu
}

# ─── Menu: Gestor avanzado de letras ───────────────────────────────────────
function Show-LyricsManagerMenu {
    while ($true) {
        Clear-Host
        Say "{c}══ Gestor avanzado de letras ══{/}`n"
        Say "  {c}1){/} Verificar letras en carpeta"
        Say "  {c}2){/} Reparar/ajustar letras en carpeta"
        Say "  {c}3){/} Tool de letras (compare/show/shift/set)"
        Say "  {c}4){/} Ver overrides de offset"
        Say "  {c}5){/} Establecer offset para archivo"
        Say "  {c}6){/} Buscar letras faltantes en una carpeta (2 pasadas)"
        Say "  {c}0){/} Volver"
        Say ""
        $lop = Ask "  Opcion"
        switch ($lop) {
            '1' {
                $p = Ask "  Carpeta a verificar (Enter=ultima carpeta)"
                if (-not $p) { $p = $LAST_DOWNLOAD_FOLDER }
                if ($p) { [void](Invoke-PyCore @('lyrics-manage','verify', $p)) } else { Say "  {r}Ruta vacia.{/}" }
                Pause-Menu
            }
            '2' {
                $p = Ask "  Carpeta a reparar (Enter=ultima carpeta)"
                if (-not $p) { $p = $LAST_DOWNLOAD_FOLDER }
                if ($p) { [void](Invoke-PyCore @('lyrics-manage','repair', $p)) } else { Say "  {r}Ruta vacia.{/}" }
                Pause-Menu
            }
            '3' {
                $cmd = Ask "  Subcomando lyrics-tool (compare/show/shift/set)"
                if ($cmd -in @('compare','show','shift','set')) {
                    $target = Ask "  Ruta objetivo (carpeta o archivo)"
                    $extra = @()
                    if ($cmd -eq 'shift') {
                        $ms = Ask "  Offset ms (ej. 500 o -500)"
                        if ($ms) { $extra += $ms }
                    } elseif ($cmd -eq 'set') {
                        $src = Ask "  Fuente (embedded/sidecar/provider/nombre)"
                        if ($src) { $extra += $src }
                    }
                    $argsList = @('lyrics-tool', $cmd)
                    if ($target) { $argsList += $target }
                    $argsList += $extra
                    [void](Invoke-PyCore $argsList)
                } else {
                    Say "  {r}Subcomando invalido.{/}"
                }
                Pause-Menu
            }
            '4' {
                [void](Invoke-PyCore @('lyrics-overrides','list'))
                Pause-Menu
            }
            '5' {
                $f = Ask "  Archivo de audio"
                $ms = Ask "  Offset ms (+retrasa / -adelanta)"
                if ($f -and $ms) { [void](Invoke-PyCore @('lyrics-overrides','set', $f, '--offset', $ms)) }
                else { Say "  {r}Archivo y offset requeridos.{/}" }
                Pause-Menu
            }
            '6' {
                $lyrDir = Ask "  Carpeta (Enter=ultima carpeta)"
                if (-not $lyrDir) { $lyrDir = $LAST_DOWNLOAD_FOLDER }
                if (-not $lyrDir -or -not (Test-Path -LiteralPath $lyrDir)) {
                    Say "  {r}Carpeta no encontrada.{/}"
                } else {
                    $fmtArg = if ($AFMT -eq 'original') { 'mp3' } else { $AFMT }
                    $argsList = @(
                        'lyrics', $lyrDir, $fmtArg,
                        '--host', $LRCLIB_HOST,
                        '--mode', $LYRICS_MODE,
                        '--providers', $LYRICS_PROVIDERS,
                        '--jobs', "$PARALLEL_JOBS",
                        '--progress',
                        '--retry-missing',
                        '--auto-align'
                    )
                    if ($LYRICS_SIDECAR) { $argsList += '--sidecar' }
                    if ($LYRICS_UPGRADE_PLAIN) { $argsList += '--upgrade-plain' }
                    [void](Invoke-PyCore $argsList)
                }
                Pause-Menu
            }
            '0' { return }
            default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
        }
    }
}

# ─── Menu: Conversor ───────────────────────────────────────────────────────
function Show-ConvertMenu {
    Clear-Host
    Say "{c}══ Conversor de audio ══{/}`n"
    Say "  Convierte archivos de audio locales a otro formato."
    Say "  {c}1){/} Convertir un archivo"
    Say "  {c}2){/} Convertir carpeta"
    Say "  {c}0){/} Volver"
    Say ""
    $cop = Ask "  Opcion"
    switch ($cop) {
        '1' {
            $src = Ask "  Archivo origen"
            $dst = Ask "  Carpeta destino (Enter=misma carpeta)"
            $to  = Ask "  Formato destino (mp3/m4a/flac/opus/wav) [mp3]"
            if (-not $to) { $to = 'mp3' }
            if ($src) {
                if (-not $dst) { $dst = Split-Path -Parent $src }
                $argsList = @('convert', $src, '--to', $to, '--dest', $dst)
                [void](Invoke-PyCore $argsList)
            }
            Pause-Menu
        }
        '2' {
            $src = Ask "  Carpeta origen"
            $dst = Ask "  Carpeta destino (Enter=misma carpeta)"
            $to  = Ask "  Formato destino (mp3/m4a/flac/opus/wav) [mp3]"
            if (-not $to) { $to = 'mp3' }
            if ($src) {
                if (-not $dst) { $dst = $src }
                $argsList = @('convert', $src, '--to', $to, '--dest', $dst)
                [void](Invoke-PyCore $argsList)
            }
            Pause-Menu
        }
        '0' { return }
        default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
    }
}

# ─── Menu: Cookies ─────────────────────────────────────────────────────────
function Show-CookiesMenu {
    Clear-Host
    Say "{c}══ Configurar Cookies (YouTube / Anti-Bot) ══{/}`n"
    Say "  Navegador actual: $COOKIES_BROWSER"
    Say "  Archivo actual:   $COOKIES_FILE"
    Say ""
    Say "  {c}1){/} Usar cookies desde navegador"
    Say "  {c}2){/} Usar archivo cookies.txt"
    Say "  {c}3){/} Desactivar cookies"
    Say "  {c}0){/} Volver"
    Say ""
    $cop = Ask "  Opcion"
    switch ($cop) {
        '1' {
            $nav = Ask "  Navegador (firefox, chrome, chromium, brave, edge, opera, vivaldi)"
            if ($nav -match '^[a-zA-Z0-9_.:+-]+$') {
                $script:COOKIES_BROWSER = $nav
                $script:COOKIES_FILE = ''
                Save-Config
                Say "  {g}✔ Cookies desde navegador: $COOKIES_BROWSER{/}"
            } else { Say "  {r}Nombre de navegador invalido.{/}" }
            Pause-Menu
        }
        '2' {
            $raw = Ask "  Ruta al archivo cookies.txt"
            $raw = $raw.Trim('"')
            if ($raw -and (Test-Path -LiteralPath $raw -PathType Leaf)) {
                $script:COOKIES_FILE = $raw
                $script:COOKIES_BROWSER = ''
                Save-Config
                Say "  {g}✔ Archivo de cookies: $COOKIES_FILE{/}"
            } else { Say "  {r}Archivo no encontrado.{/}" }
            Pause-Menu
        }
        '3' {
            $script:COOKIES_BROWSER = ''
            $script:COOKIES_FILE = ''
            Save-Config
            Say "  {g}✔ Cookies desactivadas.{/}"
            Pause-Menu
        }
        '0' { return }
        default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
    }
}

# ─── Menu: Historial ───────────────────────────────────────────────────────
function Show-HistoryMenu {
    Clear-Host
    Say "{c}══ Historial de descargas ══{/}`n"
    Say "  {c}1){/} Ver historial (50)"
    Say "  {c}2){/} Ver historial (todo)"
    Say "  {c}3){/} Limpiar historial"
    Say "  {c}0){/} Volver"
    Say ""
    $hop = Ask "  Opcion"
    switch ($hop) {
        '1' { [void](Invoke-PyCore @('state-db','history','list','--max','50')); Pause-Menu }
        '2' { [void](Invoke-PyCore @('state-db','history','list','--max','99999')); Pause-Menu }
        '3' { [void](Invoke-PyCore @('state-db','history','clear','--mode','all')); Pause-Menu }
        '0' { return }
        default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
    }
}

# ─── Menu: Proxy ───────────────────────────────────────────────────────────
function Show-ProxyMenu {
    Clear-Host
    Say "{c}══ Proxy de red ══{/}`n"
    Say "  Proxy usado por yt-dlp para todas las peticiones."
    Say "  Formatos: http:// · https:// · socks4:// · socks5://"
    Say ""
    Say "  Actual: {b}$OTTERRIP_PROXY{/}"
    $proxyInput = Ask "  URL del proxy (Enter=desactivar)"
    if (-not $proxyInput) {
        $script:OTTERRIP_PROXY = ''
        Save-Config
        Say "  {g}✔ Proxy desactivado.{/}"
    } elseif ($proxyInput -match '^[a-zA-Z][a-zA-Z0-9+.-]*://[^ ]+$') {
        $script:OTTERRIP_PROXY = $proxyInput
        Save-Config
        Say "  {g}✔ Proxy: $OTTERRIP_PROXY{/}"
    } else {
        Say "  {r}Proxy invalido.{/}"
    }
    Pause-Menu
}

# ─── Menu: Playlists ───────────────────────────────────────────────────────
function Show-PlaylistMenu {
    Clear-Host
    Say "{c}══ Gestor de playlists ══{/}`n"
    Say "  {c}1){/} Exportar playlist a M3U"
    Say "  {c}2){/} Sincronizar playlist con carpeta"
    Say "  {c}3){/} Listar archivos de audio en carpeta"
    Say "  {c}0){/} Volver"
    Say ""
    $pop = Ask "  Opcion"
    switch ($pop) {
        '1' {
            $plUrl = Ask "  URL de la playlist"
            $plDest = Ask "  Carpeta destino (Enter=ultima carpeta)"
            if (-not $plDest) { $plDest = $LAST_DOWNLOAD_FOLDER }
            if ($plUrl -and $plDest) { [void](Invoke-PyCore @('playlist','export', $plUrl, '--dest', $plDest)) }
            Pause-Menu
        }
        '2' {
            $plUrl = Ask "  URL de la playlist"
            $plDest = Ask "  Carpeta local (Enter=ultima carpeta)"
            if (-not $plDest) { $plDest = $LAST_DOWNLOAD_FOLDER }
            if ($plUrl -and $plDest) { [void](Invoke-PyCore @('playlist','sync', $plUrl, '--dest', $plDest)) }
            Pause-Menu
        }
        '3' {
            $plDest = Ask "  Carpeta (Enter=ultima carpeta)"
            if (-not $plDest) { $plDest = $LAST_DOWNLOAD_FOLDER }
            if ($plDest) { [void](Invoke-PyCore @('playlist','list', '--dest', $plDest)) }
            Pause-Menu
        }
        '0' { return }
        default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
    }
}

# ─── Menu: Organizar ───────────────────────────────────────────────────────
function Show-OrganizeMenu {
    Clear-Host
    Say "{c}══ Organizar biblioteca ══{/}`n"
    Say "  {c}1){/} Organizar con plantilla (aplicar)"
    Say "  {c}2){/} Simular organizacion (dry-run)"
    Say "  {c}0){/} Volver"
    Say ""
    $oop = Ask "  Opcion"
    if ($oop -notin @('1','2')) { return }
    $orgPath = Ask "  Carpeta a organizar (Enter=ultima carpeta)"
    if (-not $orgPath) { $orgPath = $LAST_DOWNLOAD_FOLDER }
    if (-not $orgPath) { Say "  {r}Ruta vacia.{/}"; Pause-Menu; return }
    Say "  Plantillas: 1) {artist}/{album}/{track} - {title}  2) {artist}/{title}"
    Say "             3) {album}/{track} - {title}  4) {year}/{artist}/{album}/{track} - {title}  5) personalizada"
    $tplOp = Ask "  Plantilla [1]"
    if (-not $tplOp) { $tplOp = '1' }
    $tpl = '{artist}/{album}/{track} - {title}'
    switch ($tplOp) {
        '1' { $tpl = '{artist}/{album}/{track} - {title}' }
        '2' { $tpl = '{artist}/{title}' }
        '3' { $tpl = '{album}/{track} - {title}' }
        '4' { $tpl = '{year}/{artist}/{album}/{track} - {title}' }
        '5' { $tpl = Ask "  Plantilla personalizada" }
        default { $tpl = '{artist}/{album}/{track} - {title}' }
    }
    $argsList = @('organize', $orgPath, '--template', $tpl)
    if ($oop -eq '1') { $argsList += '--apply' } else { $argsList += '--dry-run' }
    [void](Invoke-PyCore $argsList)
    Pause-Menu
}

# ─── Menu: Suscripciones ───────────────────────────────────────────────────
function Show-SubscriptionsMenu {
    Clear-Host
    Say "{c}══ Suscripciones a playlists ══{/}`n"
    Say "  {c}1){/} Anadir suscripcion"
    Say "  {c}2){/} Ver suscripciones"
    Say "  {c}3){/} Eliminar suscripcion"
    Say "  {c}4){/} Verificar suscripciones (check --download)"
    Say "  {c}5){/} Configurar timer automatico"
    Say "  {c}0){/} Volver"
    Say ""
    $sop = Ask "  Opcion"
    switch ($sop) {
        '1' {
            $subUrl = Ask "  URL de la playlist"
            $subInterval = Ask "  Intervalo en segundos [86400]"
            if (-not $subInterval) { $subInterval = '86400' }
            if ($subUrl) { [void](Invoke-PyCore @('subscriptions','add', $subUrl, '--interval', $subInterval)) }
            Pause-Menu
        }
        '2' { [void](Invoke-PyCore @('subscriptions','list')); Pause-Menu }
        '3' {
            $subId = Ask "  URL o ID de suscripcion a eliminar"
            if ($subId) { [void](Invoke-PyCore @('subscriptions','remove', $subId)) }
            Pause-Menu
        }
        '4' { [void](Invoke-PyCore @('subscriptions','check','--download')); Pause-Menu }
        '5' {
            $tEnable = Ask "  ¿Habilitar timer? (s/N)"
            if ($tEnable -match '^[sS]') { [void](Invoke-PyCore @('subscriptions','timer','--enable')) }
            else { [void](Invoke-PyCore @('subscriptions','timer','--disable')) }
            Pause-Menu
        }
        '0' { return }
        default { Say "  {r}Opcion invalida.{/}"; Start-Sleep -Seconds 1 }
    }
}

# ─── Menu: Restablecer valores ─────────────────────────────────────────────
function Show-ResetDefaultsMenu {
    Clear-Host
    Say "{c}══ Restablecer valores predeterminados ══{/}`n"
    Say "  Esto restaurara valores de la sesion actual (no borra historial ni archivos)."
    Say ""
    $r = Ask "  ¿Restablecer? [s/N]"
    if ($r -match '^[sS]') {
        $script:AFMT          = 'mp3'
        $script:AQ            = '320K'
        $script:PP_VALUE      = ''
        $script:PROFILE_NAME  = 'MP3 320 kbps'
        $script:QUALITY_CHOICE = 1
        $script:COVER_LOCAL   = ''
        $script:DUR_MIN       = 60
        $script:DUR_MAX       = 480
        $script:ALBUM_LAYOUT  = 'single'
        $script:FETCH_LYRICS  = $true
        $script:LYRICS_MODE   = 'embed'
        $script:LRCLIB_HOST   = 'https://lrclib.net'
        $script:LYRICS_LANG   = ''
        $script:LYRICS_PROVIDERS = 'all'
        $script:LYRICS_PREFER_SYNCED = $true
        $script:LYRICS_AUTO_ALIGN = $true
        $script:LYRICS_UPGRADE_PLAIN = $false
        $script:LYRICS_SYNC_LEVEL = 'line'
        $script:LYRICS_SIDECAR = $true
        $script:LYRICS_EMBED_STYLE = 'lrc'
        $script:LYRICS_MIN_CONFIDENCE = 0
        $script:LYRICS_OFFSET_MS = 0
        $script:PARALLEL_JOBS = 3
        $script:LAST_DOWNLOAD_FOLDER = 'Music'
        $script:MAX_RETRY_PASSES = 1
        $script:NORMALIZE_VOLUME = $false
        $script:NORMALIZE_MODE = 'replaygain'
        $script:KEEP_VIDEO_THUMBNAIL = $false
        $script:OTTERRIP_PROXY = ''
        $script:OTTERRIP_NOTIFY = $true
        $script:OTTERRIP_CHECK_UPDATES = $true
        $script:COOKIES_BROWSER = ''
        $script:COOKIES_FILE = ''
        Save-Config
        Say "  {g}✔ Valores restablecidos.{/}"
    } else {
        Say "  {y}Sin cambios.{/}"
    }
    Pause-Menu
}

# ─── Helper pausa ──────────────────────────────────────────────────────────
function Pause-Menu {
    Say ""
    Read-Host "  Enter para volver..." | Out-Null
}

# ─── Limpieza al salir ─────────────────────────────────────────────────────
function Cleanup {
    foreach ($childPid in $CHILD_PIDS) {
        try { & taskkill /PID $childPid /T /F 2>&1 | Out-Null } catch {}
    }
    if ($WORK_DIR -and (Test-Path -LiteralPath $WORK_DIR) -and -not $WORK_DONE -and $VERBOSITY -lt 2) {
        Remove-Item -Recurse -Force -LiteralPath $WORK_DIR -ErrorAction SilentlyContinue
    }
    if ($script:TRANSCRIPT_STARTED) {
        try { Stop-Transcript | Out-Null } catch {}
    }
}

# ─── Entrada principal ─────────────────────────────────────────────────────
function Main {
    # Asegurar directorios de runtime
    @($CONFIG_DIR, $DATA_DIR, $CACHE_DIR, $STATE_DIR, $SESSIONS_DIR, $DOWNLOADS_DIR, $BIN_DIR, $LOG_DIR) | ForEach-Object {
        if (-not (Test-Path $_)) { New-Item -ItemType Directory -Path $_ -Force | Out-Null }
    }

    # Iniciar log
    Start-AppLog

    # Cargar configuracion
    Load-Config
    $script:PARALLEL_JOBS = Normalize-Jobs $PARALLEL_JOBS

    # Modo diagnostico
    if ($script:DIAG_MODE) {
        Show-Diagnostico
        return
    }

    # Auto-reparacion del backend Python (si falta lib\otterrip_core)
    if (-not (Ensure-Backend)) {
        Say "  {y}⚠{/} Backend Python no disponible (lib\otterrip_core)."
        Say "  {y}  Las descargas con yt-dlp funcionan; letras/metadatos/cola no.{/}"
    }

    # Instalar dependencias
    Install-Deps

    # Iniciar menu principal
    Show-MainMenu
}

function Show-Diagnostico {
    Clear-Host
    Say "{c}══ OtterSplash v$OTTERRIP_VERSION - Diagnostico ══{/}`n"
    Say ""

    Say "  {b}PowerShell:{/} $($PSVersionTable.PSVersion)"
    Say "  {b}Politica de ejecucion:{/} $(Get-ExecutionPolicy)"
    Say "  {b}Windows:{/} $([System.Environment]::OSVersion.VersionString)"
    Say ""

    # Internet
    $netOK = $false
    try {
        $r = Invoke-WebRequest -Uri 'https://www.google.com' -TimeoutSec 8 -UseBasicParsing -ErrorAction Stop
        if ($r.StatusCode -eq 200) { $netOK = $true }
    } catch {}
    if ($netOK) { $netTxt = "{g}OK{/}" } else { $netTxt = "{r}FALLO{/}" }
    Say "  {b}Internet:{/} $netTxt"

    # yt-dlp
    $ytOK = Test-Cmd yt-dlp
    if ($ytOK) { $ytTxt = "{g}" + (& yt-dlp --version 2>$null) + "{/}" } else { $ytTxt = "{r}No encontrado{/}" }
    Say "  {b}yt-dlp:{/} $ytTxt"
    $confFile = Join-Path $SCRIPT_DIR 'otter.conf'
    if (Test-Path -LiteralPath $confFile) {
        Say "  {b}Config yt-dlp:{/} {g}$confFile{/}"
        Say "  {b}Contenido de otter.conf:{/}"
        Get-Content -LiteralPath $confFile -Encoding UTF8 | ForEach-Object { Say "    {d}$_{/}" }
    } else {
        Say "  {b}Config yt-dlp:{/} {r}NO ENCONTRADO: $confFile{/}"
    }

    # ffmpeg
    $ffOK = Test-Cmd ffmpeg
    if ($ffOK) { $ffTxt = "{g}OK{/}" } else { $ffTxt = "{r}No encontrado{/}" }
    Say "  {b}ffmpeg:{/} $ffTxt"

    # Python (en modo diagnostico no pasa por Install-Deps: se comprueba
    # directamente el venv y los imports para que el reporte sea real).
    $pyOK = Find-Python
    if ($pyOK) {
        $venvPy = Join-Path $VENV_DIR 'Scripts\python.exe'
        if (Test-Path -LiteralPath $venvPy) {
            $script:PY_EXE = $venvPy
            $script:PY_ARGS = @()
        }
    }
    if ($pyOK) { $pyTxt = "{g}Encontrado{/} ($PY_EXE)" } else { $pyTxt = "{r}No encontrado{/}" }
    Say "  {b}Python:{/} $pyTxt"
    if ($pyOK) {
        if (Test-Mutagen) { $mutTxt = "{g}OK{/}" } else { $mutTxt = "{r}FALTO{/}" }
        Say "  {b}mutagen:{/} $mutTxt"
        if (Test-PyImport 'import requests') { $reqTxt = "{g}OK{/}" } else { $reqTxt = "{r}FALTO{/}" }
        Say "  {b}requests:{/} $reqTxt"
        if (Test-PyImport 'import syncedlyrics') { $synTxt = "{g}OK{/}" } else { $synTxt = "{r}FALTO{/}" }
        Say "  {b}syncedlyrics:{/} $synTxt"
        if (Test-PyImport 'import librosa') { $libTxt = "{g}OK{/}" } else { $libTxt = "{r}No instalado{/}" }
        Say "  {b}librosa:{/} $libTxt"
    }

    # Escritura
    $writeOK = $false
    try {
        $p = Join-Path $env:LOCALAPPDATA 'OtterSplash\diag_test'
        New-Item -ItemType Directory -Path $p -Force | Out-Null
        Remove-Item -Path $p -Recurse -Force | Out-Null
        $writeOK = $true
    } catch {}
    if ($writeOK) { $wrtTxt = "{g}OK{/}" } else { $wrtTxt = "{r}FALLO{/}" }
    Say "  {b}Escritura en LOCALAPPDATA:{/} $wrtTxt"

    Say ""
    Say "  {b}Ruta actual:{/} $(Get-Location)"
    Say "  {b}Directorio del script:{/} $SCRIPT_DIR"
    Say "  {b}Lib dir:{/} $LIB_DIR (existe: $(Test-Path $LIB_DIR))"
    Say "  {b}Barra de progreso:{/} $PROGRESS_LIB (existe: $(Test-Path $PROGRESS_LIB))"
    Say "  {b}Venv Python:{/} $VENV_DIR"
    Say ""
    Read-Host "  Enter para volver..." | Out-Null
}

# Ejecutar con manejo global de errores
try {
    Main
} catch {
    $errMsg = $_.Exception.Message
    $errDetails = ""
    if ($_.InvocationInfo) {
        $errDetails = "Linea $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line)"
        if ($_.InvocationInfo.PositionMessage) {
            $errDetails += "`n$($_.InvocationInfo.PositionMessage)"
        }
    }
    Write-AppLog 'ERROR' "Excepcion no controlada: $errMsg"
    Write-AppLog 'ERROR' $errDetails
    Show-FatalError -Message $errMsg -Details $errDetails
    # Forzar espera adicional para que el usuario pueda leer el error
    try { $null = Read-Host "Presione Enter para cerrar..." } catch { Start-Sleep -Seconds 10 }
    exit 1
} finally {
    Cleanup
}
