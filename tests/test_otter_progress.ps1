# Pruebas de lib/OtterProgress.ps1
# Ejecutar:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_otter_progress.ps1
#Requires -Version 5.1

$ErrorActionPreference = 'Stop'
$script:Failed = 0

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ("$Expected" -ne "$Actual") {
        Write-Host "FAIL: $Message (esperado '$Expected', obtenido '$Actual')" -ForegroundColor Red
        $script:Failed++
    } else {
        Write-Host "ok: $Message"
    }
}

. (Join-Path $PSScriptRoot '..\lib\OtterProgress.ps1')

# -- 1. Porcentaje: se usa el ultimo valor y se acota a 0-100 ---------------
Assert-Equal 99 (Get-ProgressPercentFromText -Text 'x 12.5% y 99%') 'ultimo porcentaje'
Assert-Equal 100 (Get-ProgressPercentFromText -Text '150%') 'porcentaje acotado'
Assert-Equal (-1) (Get-ProgressPercentFromText -Text 'sin numeros') 'sin porcentaje'

# -- 2. Velocidad y ETA -----------------------------------------------------
$se = Get-SpeedEtaFromText -Text '[download] 50% of 1MiB at 2.5MiB/s ETA 00:12'
Assert-Equal '2.5MiB/s' $se.Speed 'velocidad'
Assert-Equal '00:12' $se.Eta 'ETA'

# -- 3. Progreso agregado secuencial ---------------------------------------
Initialize-DownloadBar -Total 4
Update-DownloadBarFromLine -Line '[download] Downloading item 2 of 4' -Sequential
Assert-Equal 1 $script:DLState.Done 'item 2 de 4 -> 1 terminado'
Update-DownloadBarFromLine -Line '[download]  50.0% of 10MiB at 1.0MiB/s ETA 00:05' -Index 0 -Sequential
Assert-Equal 37 $script:DLState.Pct 'progreso agregado 1/4 + 50% = 37%'
Assert-Equal '1/4' ($script:DLState.Done.ToString() + '/' + $script:DLState.Total.ToString()) 'contadores 1/4'

# -- 4. Progreso agregado en paralelo --------------------------------------
Initialize-DownloadBar -Total 4
$script:DLState.Done = 1
$script:DLState.Active[10] = 50
$script:DLState.Active[11] = 100
Update-AggregateProgress -Parallel
Assert-Equal 62 $script:DLState.Pct 'paralelo (100 + 150) / 4 = 62%'

# -- 5. Formato de la barra ------------------------------------------------
Initialize-DownloadBar -Total 2
Update-DownloadBar -Done 1 -Ok 1 -Err 0 -Pct 50
$line = Format-DownloadBar
if ($line -notmatch '1/2' -or $line -notmatch '50%') {
    Write-Host "FAIL: formato de barra inesperado: $line" -ForegroundColor Red
    $script:Failed++
} else {
    Write-Host 'ok: formato de barra'
}

# -- 6. Lectura incremental de archivos ------------------------------------
$tmp = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($tmp, "linea1`nlinea2`nparcial", (New-Object Text.UTF8Encoding($false)))
    $state = @{ Offset = [long]0; Remainder = '' }
    $first = Read-FileChunk -Path $tmp -State $state
    Assert-Equal 2 $first.Count 'dos lineas completas'
    Assert-Equal 'linea1' $first[0] 'primera linea'
    Assert-Equal 'parcial' $state.Remainder 'resto parcial conservado'
    [IO.File]::AppendAllText($tmp, "siguiente`n", (New-Object Text.UTF8Encoding($false)))
    $second = @(Read-FileChunk -Path $tmp -State $state)
    Assert-Equal 1 $second.Count 'una linea nueva'
    Assert-Equal 'parcialsiguiente' $second[0] 'linea parcial completada'
} finally {
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}

# -- 7. Cola de archivo ----------------------------------------------------
$tmp = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($tmp, ('x' * 9000) + 'FINAL', (New-Object Text.UTF8Encoding($false)))
    $tail = Get-FileTailText -Path $tmp -MaxBytes 10
    Assert-Equal 'xxxxxFINAL' $tail 'cola del archivo'
} finally {
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}

# -- 8. Codigo de salida real de un proceso --------------------------------
$proc = Start-Process -FilePath $env:ComSpec -ArgumentList '/d', '/c', 'exit 5' -NoNewWindow -PassThru
$null = $proc.Handle
while (-not $proc.HasExited) { Start-Sleep -Milliseconds 20 }
Assert-Equal 5 (Get-ProcessExitCode -Process $proc) 'codigo de salida nativo'

# -- Resultado -------------------------------------------------------------
Write-Host ''
if ($script:Failed -gt 0) {
    Write-Host "$($script:Failed) prueba(s) fallaron." -ForegroundColor Red
    exit 1
}
Write-Host 'TODAS LAS PRUEBAS DE PROGRESO PASARON.' -ForegroundColor Green
Write-Host 'La barra usa caracteres Unicode; en consola cp850 se ven como ?.'
exit 0
