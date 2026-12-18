param(
    [switch]$ForceSample,
    [switch]$DryRunOverride
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')
Import-Module (Join-Path $PSScriptRoot 'NativeSensors.psm1')
Import-Module (Join-Path $PSScriptRoot 'SystemMetrics.psm1')
Import-Module (Join-Path $PSScriptRoot 'AgyState.psm1')
Import-Module (Join-Path $PSScriptRoot 'PauseState.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerButton.psm1')
Import-Module (Join-Path $PSScriptRoot 'SleepDecision.psm1')

$repoRoot = Split-Path -Parent $PSScriptRoot
$config = Get-AgySleepConfig -RepoRoot $repoRoot
$stateDir = Get-AgySleepStateDir

try {
    $pauseRaw = Read-PauseState -StateDir $stateDir
    $pauseStatus = Get-PauseStatus -State $pauseRaw
    if ($pauseStatus.Expired) {
        Clear-PauseState -StateDir $stateDir
        if ([bool]$config.enabled) {
            try {
                Set-PowerButtonSleepAction -Enabled $true | Out-Null
                Write-AgySleepLog -Message '[POWERBUTTON] Pause expired; power button sleep re-enabled.' -StateDir $stateDir -MaxLines $config.logMaxLines
            } catch {
                Write-AgySleepLog -Message "[POWERBUTTON] Failed to re-enable on pause expiry: $($_.Exception.Message)" -StateDir $stateDir -MaxLines $config.logMaxLines
            }
        }
    }

    if ((-not [bool]$config.enabled -or [bool]$pauseStatus.IsPaused) -and -not $ForceSample) {
        $skipDecision = Test-ShouldSleep -Config $config -IdleMinutes 0 -ActiveAgyIds @() -PauseStatus $pauseStatus
        Write-AgySleepLog -Message "[CHECK] sleep=False reason=$($skipDecision.Reason) ($($skipDecision.Details))" -StateDir $stateDir -MaxLines $config.logMaxLines
        exit 0
    }

    $idleMin = Get-UserIdleMinutes
    $lastWakeUtc = Get-LastWakeTimeUtc -StateDir $stateDir
    $minSinceWake = if ($null -ne $lastWakeUtc) { ([datetime]::UtcNow - $lastWakeUtc).TotalMinutes } else { $null }

    $agySnapshot = Invoke-WithStateLock -ScriptBlock {
        $st = Read-AgyState -StateDir $stateDir
        return [PSCustomObject]@{
            Active   = @(Get-ActiveAgyConversations -State $st -StaleMinutes $config.antigravityStaleMinutes | Where-Object { $_ })
            MinSince = Get-MinutesSinceAgyActivity -State $st
        }
    }
    $activeAgy = @($agySnapshot.Active | Where-Object { $_ })
    $minSinceAgy = $agySnapshot.MinSince

    $preBlocked = (-not [bool]$config.enabled) -or
        [bool]$pauseStatus.IsPaused -or
        ($null -ne $minSinceWake -and $minSinceWake -lt [double]$config.wakeGraceMinutes) -or
        ($idleMin -lt [double]$config.idleMinutes) -or
        ($activeAgy.Count -gt 0) -or
        ($null -ne $minSinceAgy -and $minSinceAgy -lt [double]$config.antigravityIdleMinutes)

    if ($preBlocked -and -not $ForceSample) {
        $decision = Test-ShouldSleep -Config $config -IdleMinutes $idleMin -MinutesSinceWake $minSinceWake -ActiveAgyIds $activeAgy -PauseStatus $pauseStatus -MinutesSinceAgyActivity $minSinceAgy
        Write-AgySleepLog -Message "[CHECK] sleep=False reason=$($decision.Reason) ($($decision.Details))" -StateDir $stateDir -MaxLines $config.logMaxLines
        exit 0
    }

    $metrics = Get-SystemMetricsSnapshot -Config $config
    $decision = Test-ShouldSleep -Config $config -IdleMinutes $idleMin -MinutesSinceWake $minSinceWake -ActiveAgyIds $activeAgy -Metrics $metrics -PauseStatus $pauseStatus -MinutesSinceAgyActivity $minSinceAgy

    $wakeText = if ($null -ne $minSinceWake) { "$([math]::Round($minSinceWake, 1))m" } else { 'n/a' }
    $agyIdleText = if ($null -ne $minSinceAgy) { "$([math]::Round($minSinceAgy, 1))m" } else { 'n/a' }
    $blockingProcs = @($metrics.BlockingProcesses | Where-Object { $_ })
    $procsText = if ($blockingProcs.Count -gt 0) { $blockingProcs -join ',' } else { 'none' }
    $summary = "[CHECK] sleep=$($decision.ShouldSleep) reason=$($decision.Reason) idle=$([math]::Round($idleMin, 1))m wake=$wakeText agy=$($activeAgy.Count) agyIdle=$agyIdleText cpu=$($metrics.CpuPercent)% disk=$($metrics.DiskMBPerSec)MB/s net=$($metrics.NetworkKBPerSec)KB/s gpu=$($metrics.GpuPercent)% audio=$($metrics.AudioPeak) procs=$procsText"
    Write-AgySleepLog -Message $summary -StateDir $stateDir -MaxLines $config.logMaxLines

    if ($decision.ShouldSleep) {
        if ([bool]$config.dryRun -or $DryRunOverride) {
            Write-AgySleepLog -Message '[DRY-RUN] Conditions met; standby skipped because dryRun is enabled.' -StateDir $stateDir -MaxLines $config.logMaxLines
        } else {
            $sleepStatePath = Join-Path $stateDir 'sleep-state.json'
            $sleepPayload = @{ lastSleepAttemptUtc = ([datetime]::UtcNow.ToString('o')) } | ConvertTo-Json
            Set-Content -LiteralPath $sleepStatePath -Value $sleepPayload -Encoding UTF8
            Write-AgySleepLog -Message '[SLEEP] Conditions met; entering S3 standby.' -StateDir $stateDir -MaxLines $config.logMaxLines
            $ok = Invoke-SystemStandby
            Write-AgySleepLog -Message "[WAKE] SetSuspendState returned $ok." -StateDir $stateDir -MaxLines $config.logMaxLines
        }
    }
} catch {
    Write-AgySleepLog -Message "[ERROR] $($_.Exception.Message)" -StateDir $stateDir -MaxLines $config.logMaxLines
    throw
}
