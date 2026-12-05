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

$lnkPath = Join-Path $targetStartup 'agySleepPC-Tray.lnk'
if (Test-Path -LiteralPath $lnkPath) {
    Remove-Item -LiteralPath $lnkPath -Force
    Write-Output "Removed tray autostart shortcut: $lnkPath"
}

$procs = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'Start-TrayIcon\.ps1' })
foreach ($p in $procs) {
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    Write-Output "Stopped tray process PID $($p.ProcessId)."
}
