Set-StrictMode -Version Latest

function Get-AgySleepStateDir {
    <#
    .SYNOPSIS
    Returns the local machine state directory (%LOCALAPPDATA%\agySleepPC) and creates it if missing.
    #>
    param(
        [string]$OverrideDir = ''
    )
    $dir = if ($OverrideDir) { $OverrideDir } else { Join-Path $env:LOCALAPPDATA 'agySleepPC' }
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    return $dir
}

function Get-AgySleepDefaults {
    return [ordered]@{
        enabled                 = $true
        dryRun                  = $true
        idleMinutes             = 15.0
        wakeGraceMinutes        = 15.0
        antigravityIdleMinutes  = 15.0
        checkIntervalMinutes    = 2
        sampleCount             = 3
        sampleIntervalSeconds   = 2
        maxCpuPercent           = 15.0
        maxDiskMBPerSec         = 5.0
        maxNetworkKBPerSec      = 500.0
        maxGpuPercent           = 25.0
        maxAudioPeak            = 0.01
        keepAwakeProcesses      = @('ffmpeg', 'HandBrakeCLI', 'robocopy', '7z', 'rclone')
        antigravityStaleMinutes = 180.0
        logMaxLines             = 2000
        remoteEnabled           = $false
        remotePort              = 8765
        remoteToken             = ''
    }
}

function Get-AgySleepConfig {
    <#
    .SYNOPSIS
    Loads config.json (falling back to config.example.json) and fills missing keys with defaults.
    #>
    param(
        [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
    )
    $defaults = Get-AgySleepDefaults
    $configPath = Join-Path $RepoRoot 'config.json'
    if (-not (Test-Path -LiteralPath $configPath)) {
        $configPath = Join-Path $RepoRoot 'config.example.json'
    }

    $loaded = $null
    if (Test-Path -LiteralPath $configPath) {
        $raw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
        if ($raw.Trim()) {
            $loaded = $raw | ConvertFrom-Json
        }
    }

    $merged = [ordered]@{}
    foreach ($key in $defaults.Keys) {
        $hasKey = $null -ne $loaded -and ($loaded.PSObject.Properties.Name -contains $key)
        $merged[$key] = if ($hasKey) { $loaded.$key } else { $defaults[$key] }
    }
    $merged['keepAwakeProcesses'] = @($merged['keepAwakeProcesses'] | Where-Object { $_ })
    return [PSCustomObject]$merged
}

function Write-AgySleepLog {
    <#
    .SYNOPSIS
    Appends a timestamped single-line log entry and trims the log file to MaxLines.
    #>
    param(
        [Parameter(Mandatory)][string]$Message,
        [string]$StateDir = (Get-AgySleepStateDir),
        [int]$MaxLines = 2000
    )
    $logPath = Join-Path $StateDir 'agySleepPC.log'
    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Add-Content -LiteralPath $logPath -Value "$stamp $Message" -Encoding UTF8

    if ($MaxLines -gt 0 -and (Test-Path -LiteralPath $logPath)) {
        $lines = @(Get-Content -LiteralPath $logPath -Encoding UTF8)
        if ($lines.Count -gt $MaxLines) {
            $keep = $lines[($lines.Count - $MaxLines)..($lines.Count - 1)]
            Set-Content -LiteralPath $logPath -Value $keep -Encoding UTF8
        }
    }
}

function Invoke-WithStateLock {
    <#
    .SYNOPSIS
    Executes a scriptblock while holding a named local Mutex to serialize state file updates.
    #>
    param(
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [int]$TimeoutMs = 2500
    )
    $mutex = New-Object System.Threading.Mutex($false, 'Local\agySleepPC_StateMutex')
    $acquired = $false
    try {
        try {
            $acquired = $mutex.WaitOne($TimeoutMs)
        } catch [System.Threading.AbandonedMutexException] {
            $acquired = $true
        }
        if (-not $acquired) {
            throw "Timed out waiting for agySleepPC state mutex after ${TimeoutMs}ms."
        }
        return & $ScriptBlock
    } finally {
        if ($acquired) {
            try { $mutex.ReleaseMutex() } catch {}
        }
        $mutex.Dispose()
    }
}

function Set-AgySleepTimeouts {
    <#
    .SYNOPSIS
    Updates idleMinutes, antigravityIdleMinutes, and wakeGraceMinutes together while preserving all other config.json keys.
    #>
    param(
        [Parameter(Mandatory)][double]$Minutes,
        [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
    )
    if ($Minutes -lt 1 -or $Minutes -gt 1440 -or [double]::IsNaN($Minutes) -or [double]::IsInfinity($Minutes)) {
        throw "Timeout minutes must be between 1 and 1440 (got $Minutes)."
    }
    $val = if ($Minutes -eq [math]::Floor($Minutes)) { [int]$Minutes } else { $Minutes }
    return Invoke-WithStateLock -ScriptBlock {
        $configPath = Join-Path $RepoRoot 'config.json'
        $readPath = if (Test-Path -LiteralPath $configPath) { $configPath } else { Join-Path $RepoRoot 'config.example.json' }
        $data = [ordered]@{}
        if (Test-Path -LiteralPath $readPath) {
            $raw = Get-Content -LiteralPath $readPath -Raw -Encoding UTF8
            if ($raw.Trim()) {
                $obj = $raw | ConvertFrom-Json
                foreach ($prop in $obj.PSObject.Properties) { $data[$prop.Name] = $prop.Value }
            }
        }
        $data['idleMinutes'] = $val
        $data['antigravityIdleMinutes'] = $val
        $data['wakeGraceMinutes'] = $val
        $json = $data | ConvertTo-Json -Depth 10
        $tmpPath = "$configPath.tmp.$([guid]::NewGuid().ToString('N'))"
        [System.IO.File]::WriteAllText($tmpPath, $json, [System.Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $tmpPath -Destination $configPath -Force
        return $val
    }
}

Export-ModuleMember -Function Get-AgySleepStateDir, Get-AgySleepConfig, Set-AgySleepTimeouts, Write-AgySleepLog, Invoke-WithStateLock
