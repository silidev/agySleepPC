param(
    [string]$StartupDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$customStartup = Join-Path ([Environment]::GetFolderPath('Startup')) 'afterDecryption\started-by-script'
$targetStartup = if ($StartupDir) {
    $StartupDir
} elseif (Test-Path -LiteralPath $customStartup) {
    $customStartup
} else {
    [Environment]::GetFolderPath('Startup')
}

$lnkPath = Join-Path $targetStartup 'agySleepPC-Remote.lnk'
if (Test-Path -LiteralPath $lnkPath) {
    Remove-Item -LiteralPath $lnkPath -Force
    Write-Output "Removed autostart shortcut: $lnkPath"
}

$procs = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'Start-RemoteServer\.ps1' })
foreach ($p in $procs) {
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    Write-Output "Stopped remote server PID $($p.ProcessId)."
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($id)
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Get-NetFirewallRule -DisplayName 'agySleepPC Remote HTTP' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    Write-Output 'Removed firewall rule (if present).'
}
