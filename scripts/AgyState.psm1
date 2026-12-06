Set-StrictMode -Version Latest

Import-Module (Join-Path $PSScriptRoot 'AgyStateStore.psm1')

function Update-AgyStateFromHook {
    <#
    .SYNOPSIS
    Pure state transition for PreInvocation and Stop hooks, with optional ListConversations reconciliation.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [Parameter(Mandatory)][ValidateSet('PreInvocation', 'Stop')][string]$EventName,
        [Parameter(Mandatory)][string]$ConversationId,
        [bool]$FullyIdle = $true,
        [int]$TrackedPid = 0,
        [datetime]$NowUtc = (Get-Date).ToUniversalTime(),
        [object]$RunningFromApi = $null
    )
    $nowIso = $NowUtc.ToString('o')
    $active = Convert-ToHashtable -InputObject $State.activeConversations
    $syncOk = [bool]$State.lastSyncOk
    $syncUtc = $State.lastSyncUtc

    if ($EventName -eq 'PreInvocation') {
        $active[$ConversationId] = [PSCustomObject]@{
            updatedUtc        = $nowIso
            pid               = $TrackedPid
            waitingBackground = $false
        }
    } elseif ($EventName -eq 'Stop') {
        if (-not $FullyIdle) {
            $active[$ConversationId] = [PSCustomObject]@{
                updatedUtc        = $nowIso
                pid               = $TrackedPid
                waitingBackground = $true
            }
        } elseif ($active.ContainsKey($ConversationId)) {
            $active.Remove($ConversationId)
        }

        if ($null -ne $RunningFromApi) {
            $syncOk = $true
            $syncUtc = $nowIso
            $apiIds = @($RunningFromApi | Where-Object { $_ })
            if ($FullyIdle) { $apiIds = @($apiIds | Where-Object { $_ -ne $ConversationId }) }

            $reconciled = @{}
            foreach ($id in $apiIds) {
                $reconciled[$id] = [PSCustomObject]@{
                    updatedUtc        = $nowIso
                    pid               = $TrackedPid
                    waitingBackground = $false
                }
            }
            foreach ($key in @($active.Keys)) {
                $entry = $active[$key]
                $isBg = ($entry.PSObject.Properties.Name -contains 'waitingBackground') -and [bool]$entry.waitingBackground
                if ($isBg -and -not $reconciled.ContainsKey($key)) {
                    $reconciled[$key] = $entry
                }
            }
            $active = $reconciled
        } else {
            $syncOk = $false
        }
    }

    return [PSCustomObject]@{
        activeConversations = $active
        lastSyncUtc         = $syncUtc
        lastSyncOk          = $syncOk
        lastActivityUtc     = $nowIso
    }
}

function Get-ActiveAgyConversations {
    <#
    .SYNOPSIS
    Returns active conversation IDs after pruning dead-PID and stale entries.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [double]$StaleMinutes = 180.0,
        [datetime]$NowUtc = (Get-Date).ToUniversalTime(),
        [scriptblock]$ProcessExistsCheck = {
            param([int]$ProcessId)
            return $null -ne (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)
        }
    )
    $active = Convert-ToHashtable -InputObject $State.activeConversations
    $result = @()

    foreach ($id in $active.Keys) {
        $entry = $active[$id]
        if ($null -eq $entry) { continue }

        $entryPid = 0
        if ($entry.PSObject.Properties.Name -contains 'pid' -and $null -ne $entry.pid) {
            $entryPid = [int]$entry.pid
        }
        if ($entryPid -gt 0 -and -not (& $ProcessExistsCheck $entryPid)) { continue }

        if ($entry.PSObject.Properties.Name -contains 'updatedUtc' -and $entry.updatedUtc) {
            try {
                $updated = [datetime]::Parse($entry.updatedUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
                if (($NowUtc - $updated).TotalMinutes -gt $StaleMinutes) { continue }
            } catch {
                continue
            }
        }
        $result += $id
    }

    return @($result)
}

Export-ModuleMember -Function New-EmptyAgyState, Convert-ToHashtable, Read-AgyState, Write-AgyState, Get-MinutesSinceAgyActivity, Update-AgyStateFromHook, Get-ActiveAgyConversations
