Set-StrictMode -Version Latest

function New-EmptyAgyState {
    return [PSCustomObject]@{
        activeConversations = @{}
        lastSyncUtc         = $null
        lastSyncOk          = $false
        lastActivityUtc     = $null
    }
}

function Convert-ToHashtable {
    param([object]$InputObject)
    $ht = @{}
    if ($null -eq $InputObject) { return $ht }
    if ($InputObject -is [hashtable]) { return $InputObject }
    foreach ($prop in $InputObject.PSObject.Properties) {
        $ht[$prop.Name] = $prop.Value
    }
    return $ht
}

function Read-AgyState {
    <#
    .SYNOPSIS
    Reads agy-state.json from StateDir, returning an empty state when missing or corrupt.
    #>
    param([Parameter(Mandatory)][string]$StateDir)
    $path = Join-Path $StateDir 'agy-state.json'
    if (-not (Test-Path -LiteralPath $path)) { return New-EmptyAgyState }
    try {
        $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        if (-not $raw.Trim()) { return New-EmptyAgyState }
        $parsed = $raw | ConvertFrom-Json
        $lastAct = if ($parsed.PSObject.Properties.Name -contains 'lastActivityUtc') { $parsed.lastActivityUtc } else { $null }
        return [PSCustomObject]@{
            activeConversations = (Convert-ToHashtable -InputObject $parsed.activeConversations)
            lastSyncUtc         = $parsed.lastSyncUtc
            lastSyncOk          = [bool]$parsed.lastSyncOk
            lastActivityUtc     = $lastAct
        }
    } catch {
        return New-EmptyAgyState
    }
}

function Write-AgyState {
    <#
    .SYNOPSIS
    Atomically writes agy-state.json via a temporary file in StateDir.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [Parameter(Mandatory)][string]$StateDir
    )
    $path = Join-Path $StateDir 'agy-state.json'
    $tmp = Join-Path $StateDir ("agy-state.{0}.tmp" -f [guid]::NewGuid().ToString('N'))
    Set-Content -LiteralPath $tmp -Value ($State | ConvertTo-Json -Depth 5) -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

function Get-MinutesSinceAgyActivity {
    <#
    .SYNOPSIS
    Returns elapsed minutes since lastActivityUtc, or $null if not recorded.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [datetime]$NowUtc = (Get-Date).ToUniversalTime()
    )
    if (-not ($State.PSObject.Properties.Name -contains 'lastActivityUtc') -or -not $State.lastActivityUtc) {
        return $null
    }
    try {
        $ts = [datetime]::Parse([string]$State.lastActivityUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
        return [math]::Max(0.0, ($NowUtc - $ts).TotalMinutes)
    } catch {
        return $null
    }
}

Export-ModuleMember -Function New-EmptyAgyState, Convert-ToHashtable, Read-AgyState, Write-AgyState, Get-MinutesSinceAgyActivity
