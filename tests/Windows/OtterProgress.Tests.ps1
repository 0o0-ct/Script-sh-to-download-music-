#Requires -Version 5.1
# Pruebas de lib/OtterProgress.ps1 en formato Pester (equivalente a
# tests/test_otter_progress.ps1, que se conserva sin cambios).
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. (Join-Path $ProjectRoot 'lib\OtterProgress.ps1')

Describe 'OtterProgress porcentajes' {
    It 'usa el ultimo porcentaje de la linea y lo acota a 0-100' {
        if ((Get-ProgressPercentFromText -Text 'x 12.5% y 99%') -ne 99) { throw 'no uso el ultimo porcentaje' }
        if ((Get-ProgressPercentFromText -Text '150%') -ne 100) { throw 'no acoto a 100' }
        if ((Get-ProgressPercentFromText -Text 'sin numeros') -ne -1) { throw 'deberia devolver -1 sin porcentaje' }
    }

    It 'extrae velocidad y ETA' {
        $se = Get-SpeedEtaFromText -Text '[download] 50% of 1MiB at 2.5MiB/s ETA 00:12'
        if ($se.Speed -ne '2.5MiB/s') { throw "velocidad inesperada: $($se.Speed)" }
        if ($se.Eta -ne '00:12') { throw "ETA inesperada: $($se.Eta)" }
    }
}

Describe 'OtterProgress barra agregada' {
    It 'calcula el progreso secuencial' {
        Initialize-DownloadBar -Total 4
        Update-DownloadBarFromLine -Line '[download] Downloading item 2 of 4' -Sequential
        if ($script:DLState.Done -ne 1) { throw "Done inesperado: $($script:DLState.Done)" }
        Update-DownloadBarFromLine -Line '[download]  50.0% of 10MiB at 1.0MiB/s ETA 00:05' -Index 0 -Sequential
        if ($script:DLState.Pct -ne 37) { throw "Pct inesperado: $($script:DLState.Pct)" }
        if (("$($script:DLState.Done)/$($script:DLState.Total)") -ne '1/4') {
            throw "contadores inesperados: $($script:DLState.Done)/$($script:DLState.Total)"
        }
    }

    It 'calcula el progreso en paralelo' {
        Initialize-DownloadBar -Total 4
        $script:DLState.Done = 1
        $script:DLState.Active[10] = 50
        $script:DLState.Active[11] = 100
        Update-AggregateProgress -Parallel
        if ($script:DLState.Pct -ne 62) { throw "Pct inesperado: $($script:DLState.Pct)" }
    }

    It 'formatea la barra con contadores y porcentaje' {
        Initialize-DownloadBar -Total 2
        Update-DownloadBar -Done 1 -Ok 1 -Err 0 -Pct 50
        $line = Format-DownloadBar
        if ($line -notmatch '1/2' -or $line -notmatch '50%') {
            throw "formato de barra inesperado: $line"
        }
    }
}

Describe 'OtterProgress archivos y procesos' {
    It 'lee lineas nuevas conservando el resto parcial' {
        $tmp = [IO.Path]::GetTempFileName()
        try {
            [IO.File]::WriteAllText($tmp, "linea1`nlinea2`nparcial", (New-Object Text.UTF8Encoding($false)))
            $state = @{ Offset = [long]0; Remainder = '' }
            $first = @(Read-FileChunk -Path $tmp -State $state)
            if ($first.Count -ne 2) { throw "se esperaban 2 lineas, hay $($first.Count)" }
            if ($first[0] -ne 'linea1') { throw "primera linea inesperada: $($first[0])" }
            if ($state.Remainder -ne 'parcial') { throw "resto inesperado: $($state.Remainder)" }
            [IO.File]::AppendAllText($tmp, "siguiente`n", (New-Object Text.UTF8Encoding($false)))
            $second = @(Read-FileChunk -Path $tmp -State $state)
            if ($second.Count -ne 1) { throw "se esperaba 1 linea nueva, hay $($second.Count)" }
            if ($second[0] -ne 'parcialsiguiente') { throw "linea completada inesperada: $($second[0])" }
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }

    It 'lee la cola de un archivo por bytes' {
        $tmp = [IO.Path]::GetTempFileName()
        try {
            [IO.File]::WriteAllText($tmp, ('x' * 9000) + 'FINAL', (New-Object Text.UTF8Encoding($false)))
            $tail = Get-FileTailText -Path $tmp -MaxBytes 10
            if ($tail -ne 'xxxxxFINAL') { throw "cola inesperada: $tail" }
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }

    It 'obtiene el codigo de salida real de un proceso' {
        $proc = Start-Process -FilePath $env:ComSpec -ArgumentList '/d', '/c', 'exit 5' -NoNewWindow -PassThru
        $null = $proc.Handle
        while (-not $proc.HasExited) { Start-Sleep -Milliseconds 20 }
        $rc = Get-ProcessExitCode -Process $proc
        if ($rc -ne 5) { throw "codigo de salida inesperado: $rc" }
    }
}
