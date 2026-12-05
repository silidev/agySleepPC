Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\PauseState.psm1')

$script:Now = [datetime]::Parse('2026-12-05T20:00:00Z').ToUniversalTime()

function Test-PauseStatusEvaluation {
    $sDefault = Get-PauseStatus -State (New-EmptyPauseState) -NowUtc $script:Now
    Assert-Equals $false $sDefault.IsPaused 'Test-Default:IsPaused' $script:TestFile
    Assert-Equals 'Active' $sDefault.Label 'Test-Default:Label' $script:TestFile

    $sIndef = Get-PauseStatus -State ([PSCustomObject]@{ paused = $true; indefinite = $true; untilUtc = $null; reason = 'tray' }) -NowUtc $script:Now
    Assert-Equals $true $sIndef.IsPaused 'Test-Indefinite:IsPaused' $script:TestFile
    Assert-Equals $true $sIndef.Indefinite 'Test-Indefinite:Indefinite' $script:TestFile
    Assert-Equals 'Paused (indefinite)' $sIndef.Label 'Test-Indefinite:Label' $script:TestFile

    $futureIso = $script:Now.AddHours(2).ToString('o')
    $sTimed = Get-PauseStatus -State ([PSCustomObject]@{ paused = $true; indefinite = $false; untilUtc = $futureIso; reason = 'cli' }) -NowUtc $script:Now
    Assert-Equals $true $sTimed.IsPaused 'Test-TimedActive:IsPaused' $script:TestFile
    Assert-Equals $false $sTimed.Expired 'Test-TimedActive:Expired' $script:TestFile

    $pastIso = $script:Now.AddMinutes(-5).ToString('o')
    $sExp = Get-PauseStatus -State ([PSCustomObject]@{ paused = $true; indefinite = $false; untilUtc = $pastIso; reason = 'cli' }) -NowUtc $script:Now
    Assert-Equals $false $sExp.IsPaused 'Test-TimedExpired:IsPaused' $script:TestFile
    Assert-Equals $true $sExp.Expired 'Test-TimedExpired:Expired' $script:TestFile
    Assert-Equals 'Active' $sExp.Label 'Test-TimedExpired:Label' $script:TestFile
}

function Test-PausePersistenceRoundTrip {
    $tmpDir = Join-Path $env:TEMP ("agySleepPC-pause-{0}" -f [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
    try {
        $missing = Read-PauseState -StateDir $tmpDir
        Assert-Equals $false $missing.paused 'Test-RoundTrip:InitialPaused' $script:TestFile

        Set-PauseUntil -StateDir $tmpDir -UntilUtc $script:Now.AddHours(1) -Reason 'test' | Out-Null
        $loaded = Read-PauseState -StateDir $tmpDir
        Assert-Equals $true $loaded.paused 'Test-RoundTrip:WrittenPaused' $script:TestFile
        Assert-Equals 'test' $loaded.reason 'Test-RoundTrip:WrittenReason' $script:TestFile

        Clear-PauseState -StateDir $tmpDir
        $afterClear = Read-PauseState -StateDir $tmpDir
        Assert-Equals $false $afterClear.paused 'Test-RoundTrip:ClearedPaused' $script:TestFile
    } finally {
        if (Test-Path -LiteralPath $tmpDir) {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force
        }
    }
}

Test-PauseStatusEvaluation
Test-PausePersistenceRoundTrip
Write-Output 'PauseState.Tests.ps1: all 12 assertions passed.'
