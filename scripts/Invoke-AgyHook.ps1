Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')
Import-Module (Join-Path $PSScriptRoot 'AgyState.psm1')

function Get-AntigravityPid {
    foreach ($name in @('language_server_windows_x64', 'Antigravity')) {
        $proc = Get-Process -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($proc) { return [int]$proc.Id }
    }
    return 0
}

function Get-RunningConversationsFromApi {
    $addr = $env:ANTIGRAVITY_LS_ADDRESS
    $token = $env:ANTIGRAVITY_CSRF_TOKEN
    if (-not $addr -or -not $token) { return $null }

    $headers = @{
        'Content-Type'             = 'application/json'
        'Connect-Protocol-Version' = '1'
        'x-antigravity-csrf-token' = $token
    }
    $uri = "http://$addr/product.v1.ConversationService/ListConversations"
    $resp = Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -Body '{"pageSize":50,"includeArchived":false}' -TimeoutSec 6
    if ($null -eq $resp -or -not ($resp.PSObject.Properties.Name -contains 'conversations')) {
        return @()
    }
    $running = @()
    foreach ($conv in @($resp.conversations)) {
        if ($null -eq $conv -or $null -eq $conv.state) { continue }
        $rs = [string]$conv.state.runState
        if ($rs -eq 'RUN_STATE_RUNNING' -or $rs -eq 'RUN_STATE_CANCELLING') {
            $running += [string]$conv.id
        }
    }
    return @($running)
}

$stateDir = Get-AgySleepStateDir
try {
    $rawInput = [Console]::In.ReadToEnd()
    if (-not $rawInput -or -not $rawInput.Trim()) { return }

    $payload = $rawInput | ConvertFrom-Json
    $eventName = [string]$payload.hookEventName
    $convId = [string]$payload.conversationId
    if (-not $convId -or ($eventName -ne 'PreInvocation' -and $eventName -ne 'Stop')) {
        return
    }

    $fullyIdle = $true
    if ($payload.PSObject.Properties.Name -contains 'fullyIdle' -and $null -ne $payload.fullyIdle) {
        $fullyIdle = [bool]$payload.fullyIdle
    }

    $trackedPid = Get-AntigravityPid
    $runningFromApi = $null
    if ($eventName -eq 'Stop') {
        try {
            $runningFromApi = Get-RunningConversationsFromApi
        } catch {
            Write-AgySleepLog -Message "[HOOK] ListConversations failed (using hook fallback): $($_.Exception.Message)" -StateDir $stateDir
            $runningFromApi = $null
        }
    }

    Invoke-WithStateLock -ScriptBlock {
        $current = Read-AgyState -StateDir $stateDir
        $next = Update-AgyStateFromHook `
            -State $current `
            -EventName $eventName `
            -ConversationId $convId `
            -FullyIdle $fullyIdle `
            -TrackedPid $trackedPid `
            -RunningFromApi $runningFromApi
        Write-AgyState -State $next -StateDir $stateDir
    } | Out-Null
} catch {
    try {
        Write-AgySleepLog -Message "[HOOK] Error: $($_.Exception.Message)" -StateDir $stateDir
    } catch {}
} finally {
    Write-Output '{}'
}
