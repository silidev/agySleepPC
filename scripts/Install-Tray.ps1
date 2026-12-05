param(
    [string]$StartupDir = '',
    [switch]$StartNow
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$customStartup = Join-Path ([Environment]::GetFolderPath('Startup')) 'afterDecryption\started-by-script'
$targetStartup = if ($StartupDir) {
    $StartupDir
} elseif (Test-Path -LiteralPath $customStartup) {
    $customStartup
} else {
    [Environment]::GetFolderPath('Startup')
}

$lnkPath = Join-Path $targetStartup 'agySleepPC-Tray.lnk'
$vbsPath = Join-Path $PSScriptRoot 'Run-TrayHidden.vbs'
$wscriptPath = Join-Path $env:WINDIR 'System32\wscript.exe'

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($lnkPath)
$shortcut.TargetPath = $wscriptPath
$shortcut.Arguments = "`"$vbsPath`""
$shortcut.WorkingDirectory = $repoRoot
$shortcut.Description = 'agySleepPC System Tray Icon'
$shortcut.Save()
Write-Output "Created tray autostart shortcut: $lnkPath"

if ($StartNow) {
    Start-Process -FilePath $wscriptPath -ArgumentList "`"$vbsPath`""
    Write-Output 'Started agySleepPC tray icon.'
}
