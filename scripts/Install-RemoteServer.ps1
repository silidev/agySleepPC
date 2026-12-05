param(
    [string]$StartupDir = '',
    [switch]$SkipFirewall,
    [switch]$StartNow
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')

function Test-IsAdministrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$config = Get-AgySleepConfig -RepoRoot $repoRoot
$port = [int]$config.remotePort

$customStartup = Join-Path ([Environment]::GetFolderPath('Startup')) 'afterDecryption\started-by-script'
$targetStartup = if ($StartupDir) {
    $StartupDir
} elseif (Test-Path -LiteralPath $customStartup) {
    $customStartup
} else {
    [Environment]::GetFolderPath('Startup')
}

$lnkPath = Join-Path $targetStartup 'agySleepPC-Remote.lnk'
$vbsPath = Join-Path $PSScriptRoot 'Run-RemoteHidden.vbs'
$wscriptPath = Join-Path $env:WINDIR 'System32\wscript.exe'

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($lnkPath)
$shortcut.TargetPath = $wscriptPath
$shortcut.Arguments = "`"$vbsPath`""
$shortcut.WorkingDirectory = $repoRoot
$shortcut.Description = 'agySleepPC Remote HTTP Standby Server'
$shortcut.Save()
Write-Output "Created autostart shortcut: $lnkPath"

$ruleName = 'agySleepPC Remote HTTP'
if (-not $SkipFirewall) {
    if (Test-IsAdministrator) {
        Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort $port -Profile Private -Action Allow | Out-Null
        Write-Output "Configured Windows Firewall rule '$ruleName' (TCP $port, Private)."
    } else {
        Write-Output "Firewall skipped (not running as Administrator). Run elevated:"
        Write-Output "  New-NetFirewallRule -DisplayName '$ruleName' -Direction Inbound -Protocol TCP -LocalPort $port -Profile Private -Action Allow"
    }
}

& (Join-Path $PSScriptRoot 'Export-HttpShortcuts.ps1')

if ($StartNow) {
    Start-Process -FilePath $wscriptPath -ArgumentList "`"$vbsPath`""
    Write-Output 'Started agySleepPC remote server.'
}
