Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\SleepDecision.psm1')

function New-BaseConfig {
    return [PSCustomObject]@{
        enabled = $true; idleMinutes = 15.0; wakeGraceMinutes = 15.0; antigravityIdleMinutes = 15.0
        maxCpuPercent = 15.0; maxDiskMBPerSec = 5.0; maxNetworkKBPerSec = 500.0
        maxGpuPercent = 25.0; maxAudioPeak = 0.01
    }
}

function New-IdleMetrics {
    return [PSCustomObject]@{
        CpuPercent = 2.0; DiskMBPerSec = 0.2; NetworkKBPerSec = 10.0
        GpuPercent = 3.0; AudioPeak = 0.0; BlockingProcesses = @()
    }
}

function Test-SleepDecisionCases {
    $cases = @(
        @{ Name = 'Disabled'; ModifyCfg = { param($c) $c.enabled = $false }; Pause = $null; Idle = 30; Wake = 60; Agy = @(); AgyIdle = $null; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'disabled' }
        @{ Name = 'Paused'; ModifyCfg = {}; Pause = ([PSCustomObject]@{ IsPaused = $true; Label = 'Paused until 23:00' }); Idle = 30; Wake = 60; Agy = @(); AgyIdle = $null; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'paused' }
        @{ Name = 'WakeGrace'; ModifyCfg = {}; Pause = $null; Idle = 30; Wake = 5; Agy = @(); AgyIdle = $null; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'wake-grace' }
        @{ Name = 'UserActive'; ModifyCfg = {}; Pause = $null; Idle = 14.9; Wake = 60; Agy = @(); AgyIdle = $null; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'user-active' }
        @{ Name = 'AgyActive'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @('c1'); AgyIdle = $null; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'antigravity-active' }
        @{ Name = 'AgyCooldown'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 5.0; ModifyM = {}; ExpectedSleep = $false; ExpectedReason = 'antigravity-cooldown' }
        @{ Name = 'ProcessBlocked'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.BlockingProcesses = @('ffmpeg') }; ExpectedSleep = $false; ExpectedReason = 'process-blocked' }
        @{ Name = 'AudioActive'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.AudioPeak = 0.05 }; ExpectedSleep = $false; ExpectedReason = 'audio-active' }
        @{ Name = 'CpuBusy'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.CpuPercent = 25.0 }; ExpectedSleep = $false; ExpectedReason = 'cpu-busy' }
        @{ Name = 'DiskBusy'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.DiskMBPerSec = 12.0 }; ExpectedSleep = $false; ExpectedReason = 'disk-busy' }
        @{ Name = 'NetworkBusy'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.NetworkKBPerSec = 900.0 }; ExpectedSleep = $false; ExpectedReason = 'network-busy' }
        @{ Name = 'GpuBusy'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = 60; Agy = @(); AgyIdle = 20.0; ModifyM = { param($m) $m.GpuPercent = 40.0 }; ExpectedSleep = $false; ExpectedReason = 'gpu-busy' }
        @{ Name = 'AllIdle'; ModifyCfg = {}; Pause = $null; Idle = 20; Wake = $null; Agy = @(); AgyIdle = 20.0; ModifyM = {}; ExpectedSleep = $true; ExpectedReason = 'all-idle' }
    )

    foreach ($tc in $cases) {
        $cfg = New-BaseConfig
        & $tc.ModifyCfg $cfg
        $m = New-IdleMetrics
        & $tc.ModifyM $m
        $res = Test-ShouldSleep -Config $cfg -IdleMinutes $tc.Idle -MinutesSinceWake $tc.Wake -ActiveAgyIds $tc.Agy -Metrics $m -PauseStatus $tc.Pause -MinutesSinceAgyActivity $tc.AgyIdle
        Assert-Equals -Expected $tc.ExpectedSleep -Actual $res.ShouldSleep -TestName "Test-$($tc.Name):ShouldSleep" -TestFile $script:TestFile
        Assert-Equals -Expected $tc.ExpectedReason -Actual $res.Reason -TestName "Test-$($tc.Name):Reason" -TestFile $script:TestFile
    }
    Write-Output "SleepDecision.Tests.ps1: all $($cases.Count) tests passed."
}

Test-SleepDecisionCases
