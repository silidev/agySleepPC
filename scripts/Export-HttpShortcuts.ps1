param(
    [string]$HostIp = '',
    [string]$OutputPath = '',
    [string]$HostLabel = $env:COMPUTERNAME
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')

function Get-PreferredLanIp {
    $eth = Get-NetIPAddress -InterfaceAlias 'Ethernet' -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } |
        Select-Object -First 1
    if ($eth) { return $eth.IPAddress }

    $any = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } |
        Sort-Object InterfaceMetric |
        Select-Object -First 1
    if ($any) { return $any.IPAddress }
    throw 'Could not determine a local LAN IPv4 address. Pass -HostIp explicitly.'
}

function New-HttpShortcutItem {
    param(
        [string]$Name,
        [string]$Url,
        [string]$Description
    )
    return [ordered]@{
        id               = [guid]::NewGuid().ToString()
        executionType    = 'http'
        name             = $Name
        description      = $Description
        method           = 'POST'
        url              = $Url
        iconName         = 'flat_color_computer'
        bodyContent      = ''
        headers          = @()
        responseHandling = [ordered]@{
            uiType        = 'toast'
            successOutput = 'response'
            failureOutput = 'detailed'
        }
        launcherShortcut = $false
    }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$config = Get-AgySleepConfig -RepoRoot $repoRoot
$token = [string]$config.remoteToken
if ([string]::IsNullOrWhiteSpace($token) -or $token.StartsWith('CHANGE-ME')) {
    throw 'remoteToken in config.json is missing or still a placeholder.'
}

$ip = if ($HostIp) { $HostIp } else { Get-PreferredLanIp }
$port = [int]$config.remotePort
$outFile = if ($OutputPath) { $OutputPath } else { Join-Path $repoRoot 'http-shortcuts-import.json' }
$escapedToken = [System.Uri]::EscapeDataString($token)

$shortcuts = @(
    (New-HttpShortcutItem `
        -Name "$HostLabel Standby (Sofort)" `
        -Url "http://${ip}:${port}/sleep?token=$escapedToken" `
        -Description "Put $HostLabel into S3 standby immediately."),
    (New-HttpShortcutItem `
        -Name "$HostLabel Standby (Safe)" `
        -Url "http://${ip}:${port}/sleep?safe=1&token=$escapedToken" `
        -Description "Put $HostLabel into S3 standby unless Antigravity is active.")
)

$exportObj = [ordered]@{
    version              = 90
    compatibilityVersion = 90
    variables            = @()
    categories           = @(
        [ordered]@{
            id         = [guid]::NewGuid().ToString()
            name       = 'agySleepPC'
            layoutType = 'linear_list'
            shortcuts  = $shortcuts
        }
    )
}

Set-Content -LiteralPath $outFile -Value ($exportObj | ConvertTo-Json -Depth 8) -Encoding UTF8
Write-Output "Exported HTTP Shortcuts JSON to $outFile (target ${ip}:${port})."
