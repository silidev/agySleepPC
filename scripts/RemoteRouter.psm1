Set-StrictMode -Version Latest

function Compare-SecretToken {
    <#
    .SYNOPSIS
    Constant-time comparison for API tokens; rejects empty or placeholder tokens.
    #>
    param(
        [string]$Provided = '',
        [string]$Expected = ''
    )
    if ([string]::IsNullOrWhiteSpace($Expected) -or $Expected.StartsWith('CHANGE-ME')) {
        return $false
    }
    if ([string]::IsNullOrWhiteSpace($Provided)) {
        return $false
    }
    $a = [System.Text.Encoding]::UTF8.GetBytes($Provided)
    $b = [System.Text.Encoding]::UTF8.GetBytes($Expected)
    $diff = $a.Length -bxor $b.Length
    $len = [math]::Min($a.Length, $b.Length)
    for ($i = 0; $i -lt $len; $i++) {
        $diff = $diff -bor ($a[$i] -bxor $b[$i])
    }
    return ($diff -eq 0)
}

function ConvertFrom-QueryString {
    <#
    .SYNOPSIS
    Parses a raw URL query string (without leading '?') into a case-insensitive hashtable.
    #>
    param([string]$Query = '')
    $map = @{}
    if ([string]::IsNullOrWhiteSpace($Query)) { return $map }
    foreach ($pair in $Query.Split('&')) {
        if (-not $pair) { continue }
        $idx = $pair.IndexOf('=')
        if ($idx -lt 0) {
            $k = [System.Uri]::UnescapeDataString($pair.Replace('+', ' '))
            $map[$k] = ''
        } else {
            $k = [System.Uri]::UnescapeDataString($pair.Substring(0, $idx).Replace('+', ' '))
            $v = [System.Uri]::UnescapeDataString($pair.Substring($idx + 1).Replace('+', ' '))
            $map[$k] = $v
        }
    }
    return $map
}

function New-RemoteResponse {
    param(
        [int]$StatusCode,
        [string]$StatusText,
        [string]$Action,
        [hashtable]$Body
    )
    return [PSCustomObject]@{
        StatusCode = $StatusCode
        StatusText = $StatusText
        Action     = $Action
        BodyJson   = ($Body | ConvertTo-Json -Compress)
    }
}

function Resolve-RemoteRequest {
    <#
    .SYNOPSIS
    Pure router for local HTTP remote-standby requests (/status and /sleep).
    #>
    param(
        [Parameter(Mandatory)][string]$Method,
        [Parameter(Mandatory)][string]$RawTarget,
        [hashtable]$Headers = @{},
        [string]$ExpectedToken = '',
        [string[]]$ActiveAgyIds = @(),
        [double]$IdleMinutes = 0.0,
        [bool]$AutoDryRun = $true
    )
    $qIdx = $RawTarget.IndexOf('?')
    $path = if ($qIdx -ge 0) { $RawTarget.Substring(0, $qIdx) } else { $RawTarget }
    $queryStr = if ($qIdx -ge 0) { $RawTarget.Substring($qIdx + 1) } else { '' }
    $query = ConvertFrom-QueryString -Query $queryStr

    $headerToken = ''
    foreach ($k in $Headers.Keys) {
        if ($k.ToLowerInvariant() -eq 'x-auth-token') {
            $headerToken = [string]$Headers[$k]
            break
        }
    }
    $queryToken = if ($query.ContainsKey('token')) { [string]$query['token'] } else { '' }
    $providedToken = if ($headerToken) { $headerToken } else { $queryToken }

    if (-not (Compare-SecretToken -Provided $providedToken -Expected $ExpectedToken)) {
        return New-RemoteResponse 401 'Unauthorized' 'none' @{ ok = $false; error = 'unauthorized' }
    }

    $agyList = @($ActiveAgyIds | Where-Object { $_ })
    $upperMethod = $Method.ToUpperInvariant()

    if ($path -eq '/status' -and $upperMethod -eq 'GET') {
        return New-RemoteResponse 200 'OK' 'none' @{
            ok             = $true
            activeAgyCount = $agyList.Count
            idleMinutes    = [math]::Round($IdleMinutes, 1)
            autoDryRun     = $AutoDryRun
        }
    }

    if ($path -eq '/sleep') {
        if ($upperMethod -ne 'POST') {
            return New-RemoteResponse 405 'Method Not Allowed' 'none' @{ ok = $false; error = 'method-not-allowed' }
        }
        $isSafe = $query.ContainsKey('safe') -and ($query['safe'] -in @('1', 'true'))
        $isDryRun = $query.ContainsKey('dryRun') -and ($query['dryRun'] -in @('1', 'true'))

        if ($isSafe -and $agyList.Count -gt 0) {
            return New-RemoteResponse 409 'Conflict' 'none' @{
                ok             = $false
                blocked        = $true
                reason         = 'antigravity-active'
                activeAgyCount = $agyList.Count
            }
        }
        if ($isDryRun) {
            return New-RemoteResponse 200 'OK' 'dry-run-sleep' @{
                ok      = $true
                dryRun  = $true
                message = 'DRY-RUN: would enter standby'
            }
        }
        return New-RemoteResponse 200 'OK' 'sleep' @{
            ok      = $true
            message = 'Entering standby...'
        }
    }

    return New-RemoteResponse 404 'Not Found' 'none' @{ ok = $false; error = 'not-found' }
}

Export-ModuleMember -Function Compare-SecretToken, ConvertFrom-QueryString, Resolve-RemoteRequest
