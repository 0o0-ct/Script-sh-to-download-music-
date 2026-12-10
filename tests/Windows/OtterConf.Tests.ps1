#Requires -Version 5.1
# Valida las reglas de limpieza de titulos de otter.conf usando el mismo
# parser de yt-dlp que se usa en produccion. Se omite si no hay Python+yt-dlp.
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$ConfPath = Join-Path $ProjectRoot 'otter.conf'

function Find-TestPython {
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $candidates = @(
            @('py', '-3'),
            @('python', ''),
            @('python3', '')
        )
        foreach ($candidate in $candidates) {
            $exeName = $candidate[0]
            $baseArgs = @()
            if ($candidate[1]) { $baseArgs += $candidate[1] }
            $cmd = Get-Command $exeName -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $cmd -or -not $cmd.Source) { continue }
            $out = & $cmd.Source @baseArgs -c "import yt_dlp, sys; sys.stdout.write(yt_dlp.version.__version__)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $out) {
                return [pscustomobject]@{ Exe = $cmd.Source; Prefix = $baseArgs }
            }
        }
    } catch {
        return $null
    } finally {
        $ErrorActionPreference = $prevEap
    }
    return $null
}

$script:PyInfo = Find-TestPython
$script:ConfResults = $null

if ($script:PyInfo) {
    $probeFile = Join-Path ([IO.Path]::GetTempPath()) ('otter_conf_probe_' + [guid]::NewGuid().ToString('N') + '.py')
    $titlesFile = Join-Path ([IO.Path]::GetTempPath()) ('otter_conf_titles_' + [guid]::NewGuid().ToString('N') + '.json')
    $resultFile = Join-Path ([IO.Path]::GetTempPath()) ('otter_conf_result_' + [guid]::NewGuid().ToString('N') + '.json')
    $probe = @'
import io
import json
import sys

import yt_dlp
from yt_dlp.postprocessor.metadataparser import MetadataParserPP

conf_path, titles_path, result_path = sys.argv[1], sys.argv[2], sys.argv[3]
with io.open(titles_path, 'r', encoding='utf-8-sig') as fh:
    titles = json.load(fh)

opts = yt_dlp.parse_options(['--config-locations', conf_path]).options
actions = opts.parse_metadata['pre_process']
ydl = yt_dlp.YoutubeDL({'quiet': True})
parser = MetadataParserPP(ydl, actions)

result = {}
for title in titles:
    info = parser.run({'title': title})[1]
    result[title] = info['title']
with io.open(result_path, 'w', encoding='utf-8') as fh:
    json.dump(result, fh, ensure_ascii=False)
'@
    $titles = @(
        'Bebe Rexha - I Got You [Official Music Video]',
        'Song Official Music Video',
        'Song Official Video',
        'Song Official Music',
        'Song (Official Music Video)',
        'Song [Official Video]',
        'Song (Lyrics)',
        'Song [HD]',
        'Song [4K]',
        'Cancion (Audio Oficial)',
        'Song - Audio Oficial',
        'Song Official Audio',
        'Song Video Oficial',
        'Song (En Vivo)',
        'Song Live at Wembley',
        'Dance Music',
        'Video Killed The Radio Star',
        'Audio Slave',
        'Dance Music (Live at Wembley)',
        'Song [Remix]',
        'Song (Acoustic)',
        'Artist - Song (Official Video) [HD]',
        'Song Official Lyric Video',
        'Song Music Video',
        'Song [Official Audio]',
        'Song (Official)',
        'Song (Official Audio) [HD]',
        'Song HQ'
    )
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        [IO.File]::WriteAllText($probeFile, $probe, (New-Object System.Text.UTF8Encoding($false)))
        [IO.File]::WriteAllText($titlesFile, (ConvertTo-Json -InputObject $titles -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
        $pyExe = $script:PyInfo.Exe
        $pyPrefix = $script:PyInfo.Prefix
        & $pyExe @pyPrefix $probeFile $ConfPath $titlesFile $resultFile 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $resultFile -PathType Leaf)) {
            $script:ConfResults = Get-Content -LiteralPath $resultFile -Raw -Encoding UTF8 | ConvertFrom-Json
        }
    } catch {
        $script:ConfResults = $null
    } finally {
        $ErrorActionPreference = $prevEap
        Remove-Item -LiteralPath $probeFile, $titlesFile, $resultFile -Force -ErrorAction SilentlyContinue
    }
}

$hasResults = $null -ne $script:ConfResults

Describe 'otter.conf limpieza de titulos' {
    It 'quita ruido de YouTube y conserva titulos legitimos' -Skip:(-not $hasResults) {
        $cases = @(
            @{ Title = 'Bebe Rexha - I Got You [Official Music Video]'; Expected = 'Bebe Rexha - I Got You' },
            @{ Title = 'Song Official Music Video'; Expected = 'Song' },
            @{ Title = 'Song Official Video'; Expected = 'Song' },
            @{ Title = 'Song Official Music'; Expected = 'Song Official Music' },
            @{ Title = 'Song (Official Music Video)'; Expected = 'Song' },
            @{ Title = 'Song [Official Video]'; Expected = 'Song' },
            @{ Title = 'Song (Lyrics)'; Expected = 'Song' },
            @{ Title = 'Song [HD]'; Expected = 'Song' },
            @{ Title = 'Song [4K]'; Expected = 'Song' },
            @{ Title = 'Cancion (Audio Oficial)'; Expected = 'Cancion' },
            @{ Title = 'Song - Audio Oficial'; Expected = 'Song' },
            @{ Title = 'Song Official Audio'; Expected = 'Song' },
            @{ Title = 'Song Video Oficial'; Expected = 'Song' },
            @{ Title = 'Song (En Vivo)'; Expected = 'Song (En Vivo)' },
            @{ Title = 'Song Live at Wembley'; Expected = 'Song Live at Wembley' },
            @{ Title = 'Dance Music'; Expected = 'Dance Music' },
            @{ Title = 'Video Killed The Radio Star'; Expected = 'Video Killed The Radio Star' },
            @{ Title = 'Audio Slave'; Expected = 'Audio Slave' },
            @{ Title = 'Dance Music (Live at Wembley)'; Expected = 'Dance Music (Live at Wembley)' },
            @{ Title = 'Song [Remix]'; Expected = 'Song [Remix]' },
            @{ Title = 'Song (Acoustic)'; Expected = 'Song (Acoustic)' },
            @{ Title = 'Artist - Song (Official Video) [HD]'; Expected = 'Artist - Song' },
            @{ Title = 'Song Official Lyric Video'; Expected = 'Song' },
            @{ Title = 'Song Music Video'; Expected = 'Song' },
            @{ Title = 'Song [Official Audio]'; Expected = 'Song' },
            @{ Title = 'Song (Official)'; Expected = 'Song' },
            @{ Title = 'Song (Official Audio) [HD]'; Expected = 'Song' },
            @{ Title = 'Song HQ'; Expected = 'Song' }
        )
        $failures = @()
        foreach ($case in $cases) {
            $actual = $script:ConfResults.($case.Title)
            if ("$actual" -ne "$($case.Expected)") {
                $failures += "'$($case.Title)' -> '$actual' (esperado '$($case.Expected)')"
            }
        }
        if ($failures.Count -gt 0) {
            throw ("Casos fallidos:`n" + ($failures -join "`n"))
        }
    }
}
