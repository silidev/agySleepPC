Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$testFiles = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.Tests.ps1' | Sort-Object Name)
if ($testFiles.Count -eq 0) {
    throw "No *.Tests.ps1 files found in $PSScriptRoot"
}

$failed = 0
foreach ($file in $testFiles) {
    try {
        & $file.FullName
    } catch {
        $failed++
        Write-Error $_.Exception.Message
    }
}

if ($failed -gt 0) {
    exit 1
}

Write-Output "All test suites passed ($($testFiles.Count)/$($testFiles.Count))."
