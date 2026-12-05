Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')

function Test-ExportHttpShortcutsSchema {
    $tmpPath = Join-Path $env:TEMP ("agySleepPC-export-{0}.json" -f [guid]::NewGuid().ToString('N'))
    $exportScript = Join-Path $script:RepoRoot 'scripts\Export-HttpShortcuts.ps1'
    try {
        & $exportScript -HostIp '192.168.178.29' -OutputPath $tmpPath | Out-Null
        $data = Get-Content -LiteralPath $tmpPath -Raw -Encoding UTF8 | ConvertFrom-Json

        Assert-Equals 90 $data.version 'Test-ExportHttpShortcutsSchema:Version' $script:TestFile
        Assert-Equals 90 $data.compatibilityVersion 'Test-ExportHttpShortcutsSchema:CompatibilityVersion' $script:TestFile

        $cats = @($data.categories)
        Assert-Equals 1 $cats.Count 'Test-ExportHttpShortcutsSchema:CategoryCount' $script:TestFile
        Assert-Equals 'linear_list' $cats[0].layoutType 'Test-ExportHttpShortcutsSchema:LayoutType' $script:TestFile

        $shortcuts = @($cats[0].shortcuts)
        Assert-Equals 2 $shortcuts.Count 'Test-ExportHttpShortcutsSchema:ShortcutCount' $script:TestFile

        for ($i = 0; $i -lt $shortcuts.Count; $i++) {
            $sc = $shortcuts[$i]
            Assert-Equals 'http' $sc.executionType "Test-ExportHttpShortcutsSchema:ExecutionType[$i]" $script:TestFile
            Assert-Equals 'POST' $sc.method "Test-ExportHttpShortcutsSchema:Method[$i]" $script:TestFile
            Assert-Equals 'toast' $sc.responseHandling.uiType "Test-ExportHttpShortcutsSchema:UiType[$i]" $script:TestFile
            $hasRespId = $sc.responseHandling.PSObject.Properties.Name -contains 'id'
            Assert-Equals $false $hasRespId "Test-ExportHttpShortcutsSchema:NoResponseId[$i]" $script:TestFile
        }
    } finally {
        if (Test-Path -LiteralPath $tmpPath) {
            Remove-Item -LiteralPath $tmpPath -Force
        }
    }
    Write-Output 'ExportHttpShortcuts.Tests.ps1: all 12 assertions passed.'
}

Test-ExportHttpShortcutsSchema
