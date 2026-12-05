Set-StrictMode -Version Latest

function New-EmptyPauseState {
    return [PSCustomObject]@{
        paused     = $false
        indefinite = $false
        untilUtc   = $null
        reason     = ''
    }
}

function Read-PauseState {
    <#
    .SYNOPSIS
    Reads pause.json from StateDir, returning an active (unpaused) state when missing or invalid.
    #>
    param([Parameter(Mandatory)][string]$StateDir)
    $path = Join-Path $StateDir 'pause.json'
    if (-not (Test-Path -LiteralPath $path)) { return New-EmptyPauseState }
    try {
        $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        if (-not $raw.Trim()) { return New-EmptyPauseState }
        $p = $raw | ConvertFrom-Json
        return [PSCustomObject]@{
            paused     = [bool]$p.paused
            indefinite = [bool]$p.indefinite
            untilUtc   = $p.untilUtc
            reason     = if ($p.PSObject.Properties.Name -contains 'reason') { [string]$p.reason } else { '' }
        }
    } catch {
        return New-EmptyPauseState
    }
}

function Write-PauseState {
    <#
    .SYNOPSIS
    Atomically writes pause.json via a temporary file in StateDir.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [Parameter(Mandatory)][string]$StateDir
    )
    $path = Join-Path $StateDir 'pause.json'
    $tmp = Join-Path $StateDir ("pause.{0}.tmp" -f [guid]::NewGuid().ToString('N'))
    Set-Content -LiteralPath $tmp -Value ($State | ConvertTo-Json -Depth 4) -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

function Clear-PauseState {
    <#
    .SYNOPSIS
    Removes pause.json if present so auto-sleep resumes immediately.
    #>
    param([Parameter(Mandatory)][string]$StateDir)
    $path = Join-Path $StateDir 'pause.json'
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Force
    }
}

function Set-PauseIndefinite {
    param(
        [Parameter(Mandatory)][string]$StateDir,
        [string]$Reason = 'manual'
    )
    $st = [PSCustomObject]@{
        paused     = $true
        indefinite = $true
        untilUtc   = $null
        reason     = $Reason
    }
    Write-PauseState -State $st -StateDir $StateDir
    return $st
}

function Set-PauseUntil {
    param(
        [Parameter(Mandatory)][string]$StateDir,
        [Parameter(Mandatory)][datetime]$UntilUtc,
        [string]$Reason = 'manual'
    )
    $st = [PSCustomObject]@{
        paused     = $true
        indefinite = $false
        untilUtc   = $UntilUtc.ToUniversalTime().ToString('o')
        reason     = $Reason
    }
    Write-PauseState -State $st -StateDir $StateDir
    return $st
}

function Get-PauseStatus {
    <#
    .SYNOPSIS
    Pure evaluator returning whether pause is currently active, expired, and a display label.
    #>
    param(
        [Parameter(Mandatory)][PSCustomObject]$State,
        [datetime]$NowUtc = (Get-Date).ToUniversalTime()
    )
    if (-not [bool]$State.paused) {
        return [PSCustomObject]@{
            IsPaused = $false; Expired = $false; Indefinite = $false
            UntilUtc = $null; Label = 'Active'; Reason = ''
        }
    }
    if ([bool]$State.indefinite) {
        return [PSCustomObject]@{
            IsPaused = $true; Expired = $false; Indefinite = $true
            UntilUtc = $null; Label = 'Paused (indefinite)'; Reason = [string]$State.reason
        }
    }
    if ($State.untilUtc) {
        try {
            $until = [datetime]::Parse([string]$State.untilUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
            if ($until -le $NowUtc) {
                return [PSCustomObject]@{
                    IsPaused = $false; Expired = $true; Indefinite = $false
                    UntilUtc = $until; Label = 'Active'; Reason = ''
                }
            }
            $localStr = $until.ToLocalTime().ToString('HH:mm')
            return [PSCustomObject]@{
                IsPaused = $true; Expired = $false; Indefinite = $false
                UntilUtc = $until; Label = "Paused until $localStr"; Reason = [string]$State.reason
            }
        } catch {}
    }
    return [PSCustomObject]@{
        IsPaused = $false; Expired = $true; Indefinite = $false
        UntilUtc = $null; Label = 'Active'; Reason = ''
    }
}

Export-ModuleMember -Function New-EmptyPauseState, Read-PauseState, Write-PauseState, Clear-PauseState, Set-PauseIndefinite, Set-PauseUntil, Get-PauseStatus
