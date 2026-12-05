param(
    [string]$TaskName = 'agySleepPC'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')

$repoRoot = Split-Path -Parent $PSScriptRoot
$config = Get-AgySleepConfig -RepoRoot $repoRoot
$intervalMinutes = [math]::Max(1, [int]$config.checkIntervalMinutes)

$vbsPath = Join-Path $PSScriptRoot 'Run-Hidden.vbs'
$wscriptPath = Join-Path $env:WINDIR 'System32\wscript.exe'
$userId = "$env:USERDOMAIN\$env:USERNAME"

$action = New-ScheduledTaskAction -Execute $wscriptPath -Argument "`"$vbsPath`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $intervalMinutes)
$principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 2)

Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $action `
    -Trigger $trigger `
    -Principal $principal `
    -Settings $settings `
    -Description 'Checks user idle time, Antigravity activity, and system load to trigger Windows standby.' `
    -Force | Out-Null

Write-Output "Registered scheduled task '$TaskName' (every $intervalMinutes min) for $userId."
