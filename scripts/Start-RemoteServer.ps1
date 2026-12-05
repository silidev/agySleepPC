param(
    [int]$PortOverride = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')
Import-Module (Join-Path $PSScriptRoot 'NativeSensors.psm1')
Import-Module (Join-Path $PSScriptRoot 'AgyState.psm1')
Import-Module (Join-Path $PSScriptRoot 'RemoteRouter.psm1')

$repoRoot = Split-Path -Parent $PSScriptRoot
$stateDir = Get-AgySleepStateDir
$config = Get-AgySleepConfig -RepoRoot $repoRoot

if (-not [bool]$config.remoteEnabled) {
    Write-AgySleepLog -Message '[REMOTE] remoteEnabled is false; server exiting.' -StateDir $stateDir -MaxLines $config.logMaxLines
    exit 0
}

$mutex = New-Object System.Threading.Mutex($false, 'Local\agySleepPC_RemoteServerMutex')
$acquired = $false
try {
    $acquired = $mutex.WaitOne(0)
} catch [System.Threading.AbandonedMutexException] {
    $acquired = $true
}
if (-not $acquired) {
    exit 0
}

$port = if ($PortOverride -gt 0) { $PortOverride } else { [int]$config.remotePort }
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $port)

function Send-HttpResponse {
    param(
        [Parameter(Mandatory)][System.Net.Sockets.NetworkStream]$Stream,
        [Parameter(Mandatory)][PSCustomObject]$Response
    )
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($Response.BodyJson)
    $headerText = "HTTP/1.1 $($Response.StatusCode) $($Response.StatusText)`r`n" +
        "Content-Type: application/json; charset=utf-8`r`n" +
        "Content-Length: $($bodyBytes.Length)`r`n" +
        "Connection: close`r`n`r`n"
    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($headerText)
    $Stream.Write($headerBytes, 0, $headerBytes.Length)
    $Stream.Write($bodyBytes, 0, $bodyBytes.Length)
    $Stream.Flush()
}

try {
    $listener.Start()
    Write-AgySleepLog -Message "[REMOTE] Listening on TCP port $port." -StateDir $stateDir -MaxLines $config.logMaxLines

    while ($true) {
        if (-not $listener.Pending()) {
            Start-Sleep -Milliseconds 150
            continue
        }

        $client = $listener.AcceptTcpClient()
        $action = 'none'
        try {
            $client.ReceiveTimeout = 3000
            $client.SendTimeout = 3000
            $stream = $client.GetStream()
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII, $false, 1024, $true)
            $reqLine = $reader.ReadLine()
            if (-not $reqLine) { continue }

            $parts = $reqLine.Split(' ')
            if ($parts.Length -lt 2) { continue }
            $method = $parts[0]
            $rawTarget = $parts[1]

            $headers = @{}
            while ($true) {
                $line = $reader.ReadLine()
                if ([string]::IsNullOrEmpty($line)) { break }
                $colon = $line.IndexOf(':')
                if ($colon -gt 0) {
                    $headers[$line.Substring(0, $colon).Trim()] = $line.Substring($colon + 1).Trim()
                }
            }

            $cfg = Get-AgySleepConfig -RepoRoot $repoRoot
            $idleMin = Get-UserIdleMinutes
            $activeAgy = @(Invoke-WithStateLock -ScriptBlock {
                $st = Read-AgyState -StateDir $stateDir
                Get-ActiveAgyConversations -State $st -StaleMinutes $cfg.antigravityStaleMinutes
            } | Where-Object { $_ })

            $res = Resolve-RemoteRequest `
                -Method $method `
                -RawTarget $rawTarget `
                -Headers $headers `
                -ExpectedToken ([string]$cfg.remoteToken) `
                -ActiveAgyIds $activeAgy `
                -IdleMinutes $idleMin `
                -AutoDryRun ([bool]$cfg.dryRun)

            Send-HttpResponse -Stream $stream -Response $res
            $action = $res.Action
            $safePath = ($rawTarget -split '\?')[0]
            Write-AgySleepLog -Message "[REMOTE] $method $safePath -> $($res.StatusCode) action=$action" -StateDir $stateDir -MaxLines $cfg.logMaxLines
        } catch {
            Write-AgySleepLog -Message "[REMOTE] Request error: $($_.Exception.Message)" -StateDir $stateDir -MaxLines $config.logMaxLines
        } finally {
            $client.Close()
        }

        if ($action -eq 'sleep') {
            Start-Sleep -Milliseconds 400
            $sleepStatePath = Join-Path $stateDir 'sleep-state.json'
            $payload = @{ lastSleepAttemptUtc = ([datetime]::UtcNow.ToString('o')) } | ConvertTo-Json
            Set-Content -LiteralPath $sleepStatePath -Value $payload -Encoding UTF8
            Write-AgySleepLog -Message '[REMOTE] Entering S3 standby.' -StateDir $stateDir -MaxLines $config.logMaxLines
            $ok = Invoke-SystemStandby
            Write-AgySleepLog -Message "[REMOTE] SetSuspendState returned $ok." -StateDir $stateDir -MaxLines $config.logMaxLines
        }
    }
} finally {
    try { $listener.Stop() } catch {}
    if ($acquired) { try { $mutex.ReleaseMutex() } catch {} }
    $mutex.Dispose()
}
