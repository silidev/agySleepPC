Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\Config.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\TrayTimeoutUi.psm1')

function Test-SetAgySleepTimeoutsPreservesOtherKeys {
    $tmpDir = Join-Path $env:TEMP ("agySleepPC-cfg-{0}" -f [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
    try {
        $initial = [ordered]@{
            enabled                = $true
            dryRun                 = $false
            idleMinutes            = 15
            wakeGraceMinutes       = 10
            antigravityIdleMinutes = 20
            keepAwakeProcesses     = @('ffmpeg', '7z')
            remoteToken            = 'secret-token-123'
        }
        $cfgPath = Join-Path $tmpDir 'config.json'
        [System.IO.File]::WriteAllText($cfgPath, ($initial | ConvertTo-Json -Depth 5), [System.Text.UTF8Encoding]::new($false))

        $saved = Set-AgySleepTimeouts -Minutes 30 -RepoRoot $tmpDir
        Assert-Equals 30 $saved 'Test-SetTimeouts:ReturnedValue' $script:TestFile

        $reloaded = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        Assert-Equals 30 $reloaded.idleMinutes 'Test-SetTimeouts:idleMinutes' $script:TestFile
        Assert-Equals 30 $reloaded.antigravityIdleMinutes 'Test-SetTimeouts:antigravityIdleMinutes' $script:TestFile
        Assert-Equals 30 $reloaded.wakeGraceMinutes 'Test-SetTimeouts:wakeGraceMinutes' $script:TestFile
        Assert-Equals $false $reloaded.dryRun 'Test-SetTimeouts:PreservesDryRun' $script:TestFile
        Assert-Equals 'secret-token-123' $reloaded.remoteToken 'Test-SetTimeouts:PreservesRemoteToken' $script:TestFile
        Assert-Equals 2 @($reloaded.keepAwakeProcesses).Count 'Test-SetTimeouts:PreservesKeepAwakeCount' $script:TestFile
    } finally {
        if (Test-Path -LiteralPath $tmpDir) {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force
        }
    }
}

function Test-SetAgySleepTimeoutsRejectsInvalid {
    $threwLow = $false
    try { Set-AgySleepTimeouts -Minutes 0 -RepoRoot $env:TEMP | Out-Null } catch { $threwLow = $true }
    Assert-Equals $true $threwLow 'Test-RejectsInvalid:Zero' $script:TestFile

    $threwHigh = $false
    try { Set-AgySleepTimeouts -Minutes 1441 -RepoRoot $env:TEMP | Out-Null } catch { $threwHigh = $true }
    Assert-Equals $true $threwHigh 'Test-RejectsInvalid:AboveMax' $script:TestFile
}

function Test-SleepTimeoutMenuState {
    $unifiedCfg = [PSCustomObject]@{ idleMinutes = 15; antigravityIdleMinutes = 15; wakeGraceMinutes = 15 }
    $st1 = Get-SleepTimeoutMenuState -Config $unifiedCfg
    Assert-Equals $true $st1.IsUnified 'Test-MenuState:UnifiedFlag' $script:TestFile
    Assert-Equals 'Sleep timeout (15 min)' $st1.Label 'Test-MenuState:UnifiedLabel' $script:TestFile
    $checked15 = @($st1.Presets | Where-Object { $_.Minutes -eq 15 })[0].Checked
    $checked30 = @($st1.Presets | Where-Object { $_.Minutes -eq 30 })[0].Checked
    Assert-Equals $true $checked15 'Test-MenuState:Preset15Checked' $script:TestFile
    Assert-Equals $false $checked30 'Test-MenuState:Preset30Unchecked' $script:TestFile

    $mixedCfg = [PSCustomObject]@{ idleMinutes = 10; antigravityIdleMinutes = 15; wakeGraceMinutes = 20 }
    $st2 = Get-SleepTimeoutMenuState -Config $mixedCfg
    Assert-Equals $false $st2.IsUnified 'Test-MenuState:MixedFlag' $script:TestFile
    Assert-Equals 'Sleep timeout (10/15/20m)' $st2.Label 'Test-MenuState:MixedLabel' $script:TestFile
    $anyChecked = @($st2.Presets | Where-Object { $_.Checked }).Count
    Assert-Equals 0 $anyChecked 'Test-MenuState:MixedNoPresetChecked' $script:TestFile
}

function Test-SleepTimeoutInfoText {
    $info = Get-SleepTimeoutInfoText
    Assert-Equals $true ($info -match 'idleMinutes') 'Test-InfoText:ContainsIdleMinutes' $script:TestFile
    Assert-Equals $true ($info -match 'antigravityIdleMinutes') 'Test-InfoText:ContainsAntigravityIdleMinutes' $script:TestFile
    Assert-Equals $true ($info -match 'wakeGraceMinutes') 'Test-InfoText:ContainsWakeGraceMinutes' $script:TestFile
}

Test-SetAgySleepTimeoutsPreservesOtherKeys
Test-SetAgySleepTimeoutsRejectsInvalid
Test-SleepTimeoutMenuState
Test-SleepTimeoutInfoText
Write-Output 'TimeoutConfig.Tests.ps1: all 19 assertions passed.'
