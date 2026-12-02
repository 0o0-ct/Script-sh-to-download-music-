# OtterRip Windows Batch Tests — Pester
#
# Basic checks for the independent bundle and the current Windows launcher.

$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$BatFile = Join-Path $ProjectRoot "download-music_v7-windows.bat"
$CurrentBatFile = Join-Path $ProjectRoot "OtterRip-Windows.bat"
$CurrentPsFile = Join-Path $ProjectRoot "OtterRip-Windows.ps1"

Describe "OtterRip Windows batch" {

    It "batch file exists" {
        if (-not (Test-Path $BatFile)) { throw "Batch file not found: $BatFile" }
    }

    It "points users to the current Windows launcher" {
        $content = Get-Content $BatFile -Raw
        if ($content -notmatch "OtterRip-Windows\.bat") { throw "Current launcher is not mentioned." }
    }

    It "current launcher files exist" {
        if (-not (Test-Path $CurrentBatFile)) { throw "Batch launcher not found: $CurrentBatFile" }
        if (-not (Test-Path $CurrentPsFile)) { throw "PowerShell launcher not found: $CurrentPsFile" }
    }

    It "configures Python to load the checked-out backend" {
        $content = Get-Content $CurrentPsFile -Raw
        if ($content -notmatch "LIB_DIR = Join-Path.*'lib'") { throw "Python path does not point to lib." }
    }

    It "contains the PowerShell marker" {
        $content = Get-Content $BatFile -Raw
        if ($content -notmatch "__OTTERRIP_PS1__") { throw "PowerShell marker not found." }
    }

    It "can extract the embedded PowerShell script" {
        $tempPs1 = Join-Path $env:TEMP "otterrip_test_extract.ps1"
        try {
            # The batch extracts to a .ps1 temp file; simulate extraction
            $content = Get-Content $BatFile -Raw
            $marker = "#__OTTERRIP_PS1__"
            if ($content -match "(?ms)$marker\r?\n(.*)") {
                $psContent = $Matches[1]
                Set-Content -Path $tempPs1 -Value $psContent -Encoding UTF8
                if (-not (Test-Path $tempPs1)) { throw "Extracted PowerShell file was not created." }
                if ((Get-Content $tempPs1 -Raw).Length -le 100) { throw "Extracted script is unexpectedly short." }
            }
            else {
                Fail "PowerShell marker not found in batch file"
            }
        }
        finally {
            if (Test-Path $tempPs1) { Remove-Item $tempPs1 -Force }
        }
    }

    It "batch file is executable" {
        $info = Get-Item $BatFile
        if ($info.Extension -ne ".bat" -or $info.Length -le 0) { throw "Invalid batch file." }
    }
}

Describe "OtterRip py_core bridge" {

    It "py_core module path exists" {
        $coreDir = Join-Path $ProjectRoot "lib"
        if (-not (Test-Path $coreDir)) { throw "Python backend directory not found: $coreDir" }
    }

    It "VERSION file exists and contains a version" {
        $versionFile = Join-Path $ProjectRoot "lib\otterrip_core\VERSION"
        if (-not (Test-Path $versionFile)) { throw "Backend VERSION file not found." }
        $version = Get-Content $versionFile -Raw
        if ($version -notmatch "\d+\.\d+\.\d+") { throw "Backend VERSION is invalid." }
    }
}
