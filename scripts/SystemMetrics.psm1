Set-StrictMode -Version Latest

function Get-LastWakeTimeUtc {
    <#
    .SYNOPSIS
    Returns the most recent wake or sleep-attempt timestamp in UTC, or $null if unavailable.
    #>
    param(
        [Parameter(Mandatory)][string]$StateDir
    )
    $candidates = @()

    try {
        $ev = Get-WinEvent -FilterHashtable @{
            LogName      = 'System'
            ProviderName = 'Microsoft-Windows-Power-Troubleshooter'
            Id           = 1
        } -MaxEvents 1 -ErrorAction Stop
        if ($ev -and $ev.TimeCreated) {
            $candidates += $ev.TimeCreated.ToUniversalTime()
        }
    } catch {}

    $sleepStatePath = Join-Path $StateDir 'sleep-state.json'
    if (Test-Path -LiteralPath $sleepStatePath) {
        try {
            $raw = Get-Content -LiteralPath $sleepStatePath -Raw -Encoding UTF8
            $obj = $raw | ConvertFrom-Json
            if ($obj -and ($obj.PSObject.Properties.Name -contains 'lastSleepAttemptUtc') -and $obj.lastSleepAttemptUtc) {
                $candidates += [datetime]::Parse($obj.lastSleepAttemptUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
            }
        } catch {}
    }

    if ($candidates.Count -eq 0) { return $null }
    return ($candidates | Sort-Object -Descending | Select-Object -First 1)
}

function Get-RunningBlocklistProcesses {
    <#
    .SYNOPSIS
    Returns distinct running process names matching the configured keep-awake list.
    #>
    param(
        [string[]]$Names = @()
    )
    $clean = @($Names | Where-Object { $_ -and $_.Trim() } | ForEach-Object { $_.Trim().ToLowerInvariant() })
    if ($clean.Count -eq 0) { return @() }

    $running = @(Get-Process -ErrorAction SilentlyContinue)
    $matches = @()
    foreach ($proc in $running) {
        $pn = $proc.ProcessName.ToLowerInvariant()
        if ($clean -contains $pn) {
            $matches += $proc.ProcessName
        }
    }
    return @($matches | Select-Object -Unique)
}

function Read-SingleSystemSample {
    $cpuObj = Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $cpu = if ($cpuObj) { [double]$cpuObj.PercentProcessorTime } else { 0.0 }

    $diskObj = Get-CimInstance -ClassName Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $diskMB = if ($diskObj) { [double]$diskObj.DiskBytesPersec / 1MB } else { 0.0 }

    $netObjs = @(Get-CimInstance -ClassName Win32_PerfFormattedData_Tcpip_NetworkInterface -ErrorAction SilentlyContinue)
    $netBytes = 0.0
    foreach ($n in $netObjs) { $netBytes += [double]$n.BytesTotalPersec }
    $netKB = $netBytes / 1024.0

    $gpuObjs = @(Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction SilentlyContinue)
    $gpu = 0.0
    foreach ($g in $gpuObjs) { $gpu += [double]$g.UtilizationPercentage }

    $audio = Get-MasterAudioPeak

    return [PSCustomObject]@{
        Cpu   = $cpu
        Disk  = $diskMB
        Net   = $netKB
        Gpu   = $gpu
        Audio = $audio
    }
}

function Get-SystemMetricsSnapshot {
    <#
    .SYNOPSIS
    Samples CPU, disk, network, GPU, audio peak, and keep-awake processes over a short window.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$Config
    )
    $count = [math]::Max(1, [int]$Config.sampleCount)
    $interval = [math]::Max(0, [int]$Config.sampleIntervalSeconds)

    $samples = @()
    for ($i = 0; $i -lt $count; $i++) {
        if ($i -gt 0 -and $interval -gt 0) {
            Start-Sleep -Seconds $interval
        }
        $samples += Read-SingleSystemSample
    }

    $avgCpu = ($samples | Measure-Object -Property Cpu -Average).Average
    $avgDisk = ($samples | Measure-Object -Property Disk -Average).Average
    $avgNet = ($samples | Measure-Object -Property Net -Average).Average
    $avgGpu = ($samples | Measure-Object -Property Gpu -Average).Average
    $maxAudio = ($samples | Measure-Object -Property Audio -Maximum).Maximum
    $blocking = @(Get-RunningBlocklistProcesses -Names $Config.keepAwakeProcesses)

    return [PSCustomObject]@{
        CpuPercent        = [math]::Round([double]$avgCpu, 1)
        DiskMBPerSec      = [math]::Round([double]$avgDisk, 2)
        NetworkKBPerSec   = [math]::Round([double]$avgNet, 1)
        GpuPercent        = [math]::Round([double]$avgGpu, 1)
        AudioPeak         = [math]::Round([double]$maxAudio, 4)
        BlockingProcesses = $blocking
    }
}

Export-ModuleMember -Function Get-LastWakeTimeUtc, Get-RunningBlocklistProcesses, Get-SystemMetricsSnapshot
