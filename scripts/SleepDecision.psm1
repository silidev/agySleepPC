Set-StrictMode -Version Latest

function Test-ShouldSleep {
    <#
    .SYNOPSIS
    Evaluates user idle time, wake grace, Antigravity activity, and system load to decide whether to sleep.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$Config,
        [Parameter(Mandatory)][double]$IdleMinutes,
        [Nullable[double]]$MinutesSinceWake = $null,
        [string[]]$ActiveAgyIds = @(),
        [PSCustomObject]$Metrics = $null,
        [PSCustomObject]$PauseStatus = $null,
        [Nullable[double]]$MinutesSinceAgyActivity = $null
    )
    $agyList = @($ActiveAgyIds | Where-Object { $_ })

    if (-not [bool]$Config.enabled) {
        return [PSCustomObject]@{ ShouldSleep = $false; Reason = 'disabled'; Details = 'enabled=false in config' }
    }
    if ($null -ne $PauseStatus -and [bool]$PauseStatus.IsPaused) {
        return [PSCustomObject]@{ ShouldSleep = $false; Reason = 'paused'; Details = $PauseStatus.Label }
    }
    if ($null -ne $MinutesSinceWake -and $MinutesSinceWake -lt [double]$Config.wakeGraceMinutes) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'wake-grace'
            Details     = "wake=$([math]::Round($MinutesSinceWake, 1))m < $($Config.wakeGraceMinutes)m"
        }
    }
    if ($IdleMinutes -lt [double]$Config.idleMinutes) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'user-active'
            Details     = "idle=$([math]::Round($IdleMinutes, 1))m < $($Config.idleMinutes)m"
        }
    }
    if ($agyList.Count -gt 0) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'antigravity-active'
            Details     = "activeConversations=$($agyList.Count)"
        }
    }
    $agyIdleLimit = if ($Config.PSObject.Properties.Name -contains 'antigravityIdleMinutes') { [double]$Config.antigravityIdleMinutes } else { 0.0 }
    if ($null -ne $MinutesSinceAgyActivity -and $MinutesSinceAgyActivity -lt $agyIdleLimit) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'antigravity-cooldown'
            Details     = "agyIdle=$([math]::Round($MinutesSinceAgyActivity, 1))m < ${agyIdleLimit}m"
        }
    }
    if ($null -eq $Metrics) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'no-metrics'
            Details     = 'system metrics missing'
        }
    }

    $procs = @($Metrics.BlockingProcesses | Where-Object { $_ })
    if ($procs.Count -gt 0) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'process-blocked'
            Details     = "procs=$($procs -join ',')"
        }
    }
    if ([double]$Metrics.AudioPeak -gt [double]$Config.maxAudioPeak) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'audio-active'
            Details     = "audio=$($Metrics.AudioPeak) > $($Config.maxAudioPeak)"
        }
    }
    if ([double]$Metrics.CpuPercent -gt [double]$Config.maxCpuPercent) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'cpu-busy'
            Details     = "cpu=$($Metrics.CpuPercent)% > $($Config.maxCpuPercent)%"
        }
    }
    if ([double]$Metrics.DiskMBPerSec -gt [double]$Config.maxDiskMBPerSec) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'disk-busy'
            Details     = "disk=$($Metrics.DiskMBPerSec)MB/s > $($Config.maxDiskMBPerSec)MB/s"
        }
    }
    if ([double]$Metrics.NetworkKBPerSec -gt [double]$Config.maxNetworkKBPerSec) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'network-busy'
            Details     = "net=$($Metrics.NetworkKBPerSec)KB/s > $($Config.maxNetworkKBPerSec)KB/s"
        }
    }
    if ([double]$Metrics.GpuPercent -gt [double]$Config.maxGpuPercent) {
        return [PSCustomObject]@{
            ShouldSleep = $false
            Reason      = 'gpu-busy'
            Details     = "gpu=$($Metrics.GpuPercent)% > $($Config.maxGpuPercent)%"
        }
    }

    return [PSCustomObject]@{
        ShouldSleep = $true
        Reason      = 'all-idle'
        Details     = "idle=$([math]::Round($IdleMinutes, 1))m cpu=$($Metrics.CpuPercent)% disk=$($Metrics.DiskMBPerSec)MB/s net=$($Metrics.NetworkKBPerSec)KB/s gpu=$($Metrics.GpuPercent)% audio=$($Metrics.AudioPeak)"
    }
}

Export-ModuleMember -Function Test-ShouldSleep
