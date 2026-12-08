$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$WindowsScript = Join-Path $ProjectRoot "OtterSplash.ps1"
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    $WindowsScript,
    [ref]$tokens,
    [ref]$parseErrors
)
if ($parseErrors.Count -gt 0) {
    throw "OtterSplash.ps1 has PowerShell parse errors."
}

$durationFunction = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq "Get-DurationMatchFilter"
}, $true)
if (-not $durationFunction) {
    throw "Get-DurationMatchFilter was not found."
}
Invoke-Expression $durationFunction.Extent.Text

Describe "OtterRip Windows download filters" {
    It "expands the configured duration limits for yt-dlp" {
        $global:DUR_MIN = 91
        $global:DUR_MAX = 481

        $actual = Get-DurationMatchFilter
        if ($actual -ne "duration > 91 & duration <= 481") {
            throw "Unexpected yt-dlp duration filter: $actual"
        }
    }
}
