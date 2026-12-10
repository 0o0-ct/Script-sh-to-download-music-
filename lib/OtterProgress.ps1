# ═════════════════════════════════════════════════════════════════════════════
#  OtterProgress.ps1 — barra de progreso fija para las descargas de OtterSplash
#
#  Dibuja UNA sola línea que se redibuja en el sitio ( \r ) y avanza con el
#  progreso real de yt-dlp: porcentaje de la pista en curso + elementos
#  terminados de la playlist/álbum.  Funciona en PowerShell 5.1 y 7+.
#
#  Se usa desde OtterSplash.ps1 (dot-sourcing) y se puede probar por separado:
#      . .\lib\OtterProgress.ps1
# ═════════════════════════════════════════════════════════════════════════════

#Requires -Version 5.1

if (-not (Get-Command ConvertTo-QuotedArg -ErrorAction SilentlyContinue)) {
    function ConvertTo-QuotedArg([string]$a) {
        if ($a -eq '') { return '""' }
        if ($a -notmatch '[\s"]') { return $a }
        $a = $a -replace '(\\*)"', '$1$1\"'
        $a = $a -replace '(\\+)$', '$1$1'
        return '"' + $a + '"'
    }
}

$script:DLState = $null

function Get-ProcessExitCode {
    <#
      PowerShell 5.1 no rellena Process.ExitCode para procesos lanzados con
      Start-Process sin -Wait.  Se consulta el código real con
      GetExitCodeProcess sobre el handle que ya conserva Start-Worker.
    #>
    param($Process)
    try {
        if (-not ('OtterSplash.ProcessNative' -as [type])) {
            Add-Type -Namespace OtterSplash -Name ProcessNative -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetExitCodeProcess(IntPtr hProcess, out uint lpExitCode);
'@
        }
        $code = [uint32]0
        if ([OtterSplash.ProcessNative]::GetExitCodeProcess($Process.Handle, [ref]$code)) {
            return [int]$code
        }
    } catch {}
    return -1
}

function Get-ConsoleWidth {
    param([int]$Default = 99)
    try {
        $w = [Console]::WindowWidth
        if ($w -ge 40) { return ($w - 1) }
    } catch {}
    return $Default
}

function Initialize-DownloadBar {
    param([int]$Total = 0, [string]$Label = 'Descargando')
    $script:DLState = @{
        Total    = [math]::Max(0, $Total)
        Done     = 0
        Ok       = 0
        Err      = 0
        Skip     = 0
        Pct      = 0
        LastPct  = 0
        Speed    = ''
        Eta      = ''
        Stage    = ''
        Title    = ''
        Active   = @{}
        Label    = $Label
        Drawn    = $false
        LastDraw = [DateTime]::MinValue
        MinMs    = 120
    }
}

function Update-DownloadBar {
    param(
        [int]$Done = -1,
        [int]$Total = -1,
        [int]$Ok = -1,
        [int]$Err = -1,
        [int]$Skip = -1,
        [int]$Pct = -1,
        [string]$Speed = '',
        [string]$Eta = '',
        [string]$Stage = ''
    )
    if ($null -eq $script:DLState) { return }
    $s = $script:DLState
    if ($Total -gt 0 -and $Total -ne $s.Total) {
        $s.Total = $Total
        $s.LastPct = 0
    }
    if ($Done -ge 0) { $s.Done = $Done }
    if ($Ok -ge 0) { $s.Ok = $Ok }
    if ($Err -ge 0) { $s.Err = $Err }
    if ($Skip -ge 0) { $s.Skip = $Skip }
    if ($Pct -ge 0) {
        $p = [math]::Min(100, [math]::Max([int]$s.LastPct, $Pct))
        $s.Pct = [int]$p
        $s.LastPct = [int]$p
    }
    if ($Speed) { $s.Speed = $Speed }
    if ($Eta) { $s.Eta = $Eta }
    if ($Stage) { $s.Stage = $Stage }
}

function Format-DownloadBar {
    if ($null -eq $script:DLState) { return '' }
    $s = $script:DLState
    $pct = [int]$s.Pct
    $width = 24
    $filled = [int][math]::Floor($pct * $width / 100)
    if ($filled -gt $width) { $filled = $width }
    if ($filled -lt 0) { $filled = 0 }
    $bar = ('█' * $filled) + ('░' * ($width - $filled))
    $text = "  [{0}] {1,3}%  {2}/{3}  ✔{4} ✘{5}" -f $bar, $pct, $s.Done, $s.Total, $s.Ok, $s.Err
    if ($s.Skip -gt 0) { $text += " ⤼$($s.Skip)" }
    if ($s.Stage) { $text += "  $($s.Stage)" }
    if ($s.Speed) { $text += "  $($s.Speed)" }
    if ($s.Eta) { $text += "  ETA $($s.Eta)" }
    return $text
}

function Draw-DownloadBar {
    param([switch]$Force)
    if ($null -eq $script:DLState) { return }
    $s = $script:DLState
    $now = [DateTime]::UtcNow
    if (-not $Force -and ($now - $s.LastDraw).TotalMilliseconds -lt $s.MinMs) { return }
    $s.LastDraw = $now
    $line = Format-DownloadBar
    $max = Get-ConsoleWidth
    if ($line.Length -gt $max) {
        $line = $line.Substring(0, $max)
    } else {
        $line += (' ' * ($max - $line.Length))
    }
    Write-Host "`r$line" -NoNewline
    $s.Drawn = $true
}

function Write-BarMessage {
    param([string]$Text = '', [string]$Color = '')
    $active = ($null -ne $script:DLState) -and $script:DLState.Drawn
    if ($active) {
        $max = Get-ConsoleWidth
        Write-Host ("`r" + (' ' * $max) + "`r") -NoNewline
    }
    if ($Color) { Write-Host $Text -ForegroundColor $Color } else { Write-Host $Text }
    if ($active) { Draw-DownloadBar -Force }
}

function Complete-DownloadBar {
    if ($null -eq $script:DLState) { return }
    if ($script:DLState.Drawn) {
        Draw-DownloadBar -Force
        Write-Host ''
        $script:DLState.Drawn = $false
    }
}

function Get-ProgressPercentFromText {
    param([string]$Text)
    if (-not $Text) { return -1 }
    $found = [regex]::Matches($Text, '(?<![\d.])(\d{1,3}(?:\.\d+)?)\s*%')
    if ($found.Count -eq 0) { return -1 }
    $value = [double]$found[$found.Count - 1].Groups[1].Value
    if ($value -lt 0) { $value = 0 }
    if ($value -gt 100) { $value = 100 }
    return [int][math]::Round($value)
}

function Get-SpeedEtaFromText {
    param([string]$Text)
    $result = @{ Speed = ''; Eta = '' }
    if (-not $Text) { return $result }
    $found = [regex]::Matches($Text, '(?:at|@)\s+([^\s]+/s)')
    if ($found.Count -gt 0) { $result.Speed = $found[$found.Count - 1].Groups[1].Value }
    $found = [regex]::Matches($Text, 'ETA\s+([0-9:]+)')
    if ($found.Count -gt 0) { $result.Eta = $found[$found.Count - 1].Groups[1].Value }
    return $result
}

function Update-AggregateProgress {
    param([switch]$Parallel)
    $s = $script:DLState
    if ($null -eq $s -or $s.Total -le 0) { return }
    if ($Parallel) {
        $sum = 0
        foreach ($v in $s.Active.Values) { $sum += [math]::Min(100, [int]$v) }
        $pct = [int][math]::Floor((($s.Done * 100) + $sum) / $s.Total)
    } else {
        $cur = 0
        if ($s.Active.ContainsKey(0)) { $cur = [int]$s.Active[0] }
        $pct = [int][math]::Floor((($s.Done * 100) + $cur) / $s.Total)
    }
    if ($pct -gt 100) { $pct = 100 }
    if ($pct -lt 0) { $pct = 0 }
    Update-DownloadBar -Pct $pct
}

function Read-FileChunk {
    param([string]$Path, [hashtable]$State, [int]$MaxBytes = 1048576)
    if ($null -eq $State) { return @() }
    if (-not $State.ContainsKey('Offset')) {
        $State.Offset = [long]0
        $State.Remainder = ''
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    $text = ''
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            if ($fs.Length -le $State.Offset) { return @() }
            [void]$fs.Seek($State.Offset, [IO.SeekOrigin]::Begin)
            $len = [int][math]::Min([long]$MaxBytes, ($fs.Length - $State.Offset))
            $buf = New-Object byte[] $len
            $read = $fs.Read($buf, 0, $len)
            $State.Offset += $read
            $text = [Text.Encoding]::UTF8.GetString($buf, 0, $read)
        } finally { $fs.Dispose() }
    } catch {
        return @()
    }
    $text = [string]$State.Remainder + $text
    $parts = $text -split "`r?`n"
    if ($parts.Count -le 1) {
        $State.Remainder = $text
        return @()
    }
    $State.Remainder = $parts[$parts.Count - 1]
    return @($parts[0..($parts.Count - 2)])
}

function Get-FileTailText {
    param([string]$Path, [int]$MaxBytes = 4096)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try {
        $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $len = $fs.Length
            $start = [long][math]::Max(0, $len - $MaxBytes)
            [void]$fs.Seek($start, [IO.SeekOrigin]::Begin)
            $count = [int]($len - $start)
            if ($count -le 0) { return '' }
            $buf = New-Object byte[] $count
            $read = $fs.Read($buf, 0, $count)
            return [Text.Encoding]::UTF8.GetString($buf, 0, $read)
        } finally { $fs.Dispose() }
    } catch {
        return ''
    }
}

function Invoke-YtDlpWithProgress {
    <#
      Ejecuta yt-dlp en segundo plano con la salida redirigida a archivos
      temporales y redibuja la barra fija mientras el proceso corre.
      Devuelve el código de salida de yt-dlp.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$YtDlpBin,
        [string[]]$Arguments = @(),
        [string]$Url = '',
        [int]$TotalHint = 1
    )
    Initialize-DownloadBar -Total ([math]::Max(1, $TotalHint))

    $outFile = [IO.Path]::GetTempFileName()
    $errFile = [IO.Path]::GetTempFileName()
    $outState = @{ Offset = [long]0; Remainder = '' }
    $errState = @{ Offset = [long]0; Remainder = '' }

    $argStr = (($Arguments | ForEach-Object { ConvertTo-QuotedArg $_ }) -join ' ')
    if ($Url) { $argStr += ' ' + (ConvertTo-QuotedArg $Url) }

    $proc = Start-Process -FilePath $YtDlpBin -ArgumentList $argStr -NoNewWindow -PassThru `
        -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    # Conservar el handle abierto: tras la salida ya no se puede consultar
    # el código de salida (comportamiento de PowerShell 5.1).
    $null = $proc.Handle

    $rc = 0
    try {
        while (-not $proc.HasExited) {
            foreach ($line in (Read-FileChunk -Path $outFile -State $outState)) {
                Update-DownloadBarFromLine -Line $line -Index 0 -Sequential
            }
            foreach ($line in (Read-FileChunk -Path $errFile -State $errState)) {
                $line = $line.TrimEnd()
                if (-not $line) { continue }
                $color = 'DarkGray'
                if ($line -match '^ERROR') { $color = 'Red' }
                elseif ($line -match '^WARNING') { $color = 'Yellow' }
                Write-BarMessage -Text ("  " + $line) -Color $color
            }
            Draw-DownloadBar
            Start-Sleep -Milliseconds 250
            try { $proc.Refresh() } catch {}
        }
        # Vaciar lo que quede escrito.
        foreach ($line in (Read-FileChunk -Path $outFile -State $outState)) {
            Update-DownloadBarFromLine -Line $line -Index 0 -Sequential
        }
        foreach ($line in (Read-FileChunk -Path $errFile -State $errState)) {
            $line = $line.TrimEnd()
            if ($line) { Write-BarMessage -Text ("  " + $line) -Color 'DarkGray' }
        }
        $rc = Get-ProcessExitCode -Process $proc
    } finally {
        # Si el usuario pulso Ctrl+C, el proceso puede seguir vivo; matarlo
        # con el mismo patron que el modo paralelo.
        try {
            if ($proc -and -not $proc.HasExited) {
                & taskkill /PID $proc.Id /T /F 2>&1 | Out-Null
            }
        } catch {
            if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
                Write-AppLog 'WARN' "No se pudo terminar yt-dlp (PID $($proc.Id)): $_"
            }
        }
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue
    }

    if ($null -ne $script:DLState) {
        $finalOk = [math]::Max(0, $script:DLState.Total - $script:DLState.Err - $script:DLState.Skip)
        Update-DownloadBar -Done $script:DLState.Total -Ok $finalOk -Pct 100
        $script:DLState.Stage = if ($rc -eq 0) { 'completado' } else { 'con errores' }
        Draw-DownloadBar -Force
    }
    Complete-DownloadBar
    return $rc
}

function Update-DownloadBarFromLine {
    param(
        [string]$Line,
        [int]$Index = 0,
        [switch]$Sequential
    )
    if ($null -eq $script:DLState -or -not $Line) { return }
    $Line = $Line.TrimEnd()

    if ($Sequential -and $Line -match '\[download\]\s+Downloading item\s+(\d+)\s+of\s+(\d+)') {
        $script:DLState.Total = [int]$Matches[2]
        $script:DLState.Done = [math]::Max(0, [int]$Matches[1] - 1)
        $script:DLState.Ok = [math]::Max(0, $script:DLState.Done - $script:DLState.Err - $script:DLState.Skip)
        $script:DLState.Active[$Index] = 0
        Update-AggregateProgress
        return
    }
    if ($Line -match '\[download\]\s+([\d.]+)%') {
        $script:DLState.Active[$Index] = [int][math]::Floor([double]$Matches[1])
        $se = Get-SpeedEtaFromText -Text $Line
        if ($se.Speed) { $script:DLState.Speed = $se.Speed }
        if ($se.Eta) { $script:DLState.Eta = $se.Eta }
        $script:DLState.Stage = 'descargando'
        Update-AggregateProgress
        return
    }
    if ($Line -match '^\[(ExtractAudio|Metadata|EmbedThumbnail|MoveFiles|ffmpeg)\]') {
        $stage = switch ($Matches[1]) {
            'ExtractAudio' { 'convirtiendo' }
            'Metadata' { 'metadatos' }
            'EmbedThumbnail' { 'portada' }
            'MoveFiles' { 'moviendo' }
            default { 'procesando' }
        }
        $script:DLState.Stage = $stage
        # La velocidad/ETA de la descarga ya no aplican en postproceso.
        $script:DLState.Speed = ''
        $script:DLState.Eta = ''
        Draw-DownloadBar -Force
        return
    }
    if ($Line -match '^\[download\]\s+Destination:\s+(.+)$') {
        $script:DLState.Title = [IO.Path]::GetFileName($Matches[1])
        return
    }
    if ($Line -match '^(ERROR|WARNING)') {
        $color = 'Yellow'
        if ($Line -match '^ERROR') {
            $color = 'Red'
            $script:DLState.Err++
        }
        Write-BarMessage -Text ("  " + $Line) -Color $color
        return
    }
    if ($Line -match '(?i)already been recorded|does not pass filter|has already been downloaded') {
        $script:DLState.Skip++
        return
    }
    if ($Line -match '^\[(youtube|info|generic|playlist|download)\]\s+(?!Destination)' ) {
        return
    }
    Write-BarMessage -Text ("  " + $Line) -Color 'DarkGray'
}
