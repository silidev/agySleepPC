param(
    [string]$TaskName = 'agySleepPC'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$localVbsPath = Join-Path (Join-Path $env:LOCALAPPDATA 'agySleepPC') 'Run-Hidden.vbs'
if (Test-Path -LiteralPath $localVbsPath) {
    Remove-Item -LiteralPath $localVbsPath -Force
}

$existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($null -eq $existing) {
    Write-Output "Scheduled task '$TaskName' is not installed."
    exit 0
}

Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
Write-Output "Removed scheduled task '$TaskName'."
