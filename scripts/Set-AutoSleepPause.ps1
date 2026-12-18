param(
    [ValidateSet('status', 'pause', 'resume')]
    [string]$Action = 'status',
    [string]$Duration = 'indefinite'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')
Import-Module (Join-Path $PSScriptRoot 'PauseState.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerButton.psm1')

$repoRoot = Split-Path -Parent $PSScriptRoot
$config = Get-AgySleepConfig -RepoRoot $repoRoot
$stateDir = Get-AgySleepStateDir

function Resolve-PauseTargetUtc {
    param([string]$Spec)
    $s = $Spec.Trim().ToLowerInvariant()
    $nowLocal = Get-Date
    if ($s -eq 'indefinite') { return $null }
    if ($s -eq 'tomorrow') { return $nowLocal.Date.AddDays(1).AddHours(8).ToUniversalTime() }
    if ($s -match '^(\d+)m$') { return $nowLocal.ToUniversalTime().AddMinutes([int]$Matches[1]) }
    if ($s -match '^(\d+)h$') { return $nowLocal.ToUniversalTime().AddHours([int]$Matches[1]) }
    throw "Unsupported duration '$Spec'. Use 30m, 1h, 2h, 4h, tomorrow, or indefinite."
}

if ($Action -eq 'pause') {
    $until = Resolve-PauseTargetUtc -Spec $Duration
    if ($null -eq $until) {
        Set-PauseIndefinite -StateDir $stateDir -Reason 'cli' | Out-Null
        Set-PowerButtonSleepAction -Enabled $false | Out-Null
        Write-AgySleepLog -Message '[PAUSE] Auto-sleep paused indefinitely via CLI; power button sleep disabled.' -StateDir $stateDir -MaxLines $config.logMaxLines
    } else {
        Set-PauseUntil -StateDir $stateDir -UntilUtc $until -Reason "cli:$Duration" | Out-Null
        Set-PowerButtonSleepAction -Enabled $false | Out-Null
        Write-AgySleepLog -Message "[PAUSE] Auto-sleep paused until $($until.ToLocalTime().ToString('yyyy-MM-dd HH:mm')) via CLI; power button sleep disabled." -StateDir $stateDir -MaxLines $config.logMaxLines
    }
} elseif ($Action -eq 'resume') {
    Clear-PauseState -StateDir $stateDir
    Set-PowerButtonSleepAction -Enabled $true | Out-Null
    Write-AgySleepLog -Message '[PAUSE] Auto-sleep resumed via CLI; power button sleep enabled.' -StateDir $stateDir -MaxLines $config.logMaxLines
}

$raw = Read-PauseState -StateDir $stateDir
$status = Get-PauseStatus -State $raw
if ($status.Expired) {
    Clear-PauseState -StateDir $stateDir
    if ([bool]$config.enabled) {
        Set-PowerButtonSleepAction -Enabled $true | Out-Null
    }
}
Write-Output "$($status.Label) (config.enabled=$($config.enabled), config.dryRun=$($config.dryRun))"
