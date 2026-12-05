Set-StrictMode -Version Latest

function New-EmptyAgyState {
    return [PSCustomObject]@{
        activeConversations = @{}
        lastSyncUtc         = $null
        lastSyncOk          = $false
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
        return [PSCustomObject]@{
            activeConversations = (Convert-ToHashtable -InputObject $parsed.activeConversations)
            lastSyncUtc         = $parsed.lastSyncUtc
            lastSyncOk          = [bool]$parsed.lastSyncOk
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

Export-ModuleMember -Function New-EmptyAgyState, Convert-ToHashtable, Read-AgyState, Write-AgyState
