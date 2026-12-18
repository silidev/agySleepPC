Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Import-Module (Join-Path $PSScriptRoot 'Config.psm1')
Import-Module (Join-Path $PSScriptRoot 'PauseState.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerButton.psm1')
Import-Module (Join-Path $PSScriptRoot 'TrayAssets.psm1')

$mutex = New-Object System.Threading.Mutex($false, 'Local\agySleepPC_TrayMutex')
$acquired = $false
try { $acquired = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $acquired = $true }
if (-not $acquired) { exit 0 }

$repoRoot = Split-Path -Parent $PSScriptRoot
$stateDir = Get-AgySleepStateDir
$icons = New-TrayDotIconSet

$notify = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$statusItem = New-Object System.Windows.Forms.ToolStripMenuItem 'Status: ...'
$statusItem.Enabled = $false

function Update-TrayUi {
    $view = Get-TrayStateView -RepoRoot $repoRoot -StateDir $stateDir -Icons $icons
    $notify.Icon = $view.Icon
    $statusItem.Text = "Status: $($view.Label)"
    $tip = "agySleepPC: $($view.Label)"
    $notify.Text = if ($tip.Length -gt 63) { $tip.Substring(0, 63) } else { $tip }
}

function Invoke-PauseDuration {
    param([string]$Mode)
    $cfg = Get-AgySleepConfig -RepoRoot $repoRoot
    if ($Mode -eq 'resume') {
        Clear-PauseState -StateDir $stateDir
        try { Set-PowerButtonSleepAction -Enabled $true | Out-Null } catch {
            Write-AgySleepLog -Message "[POWERBUTTON] Failed to enable: $($_.Exception.Message)" -StateDir $stateDir -MaxLines $cfg.logMaxLines
        }
        Write-AgySleepLog -Message '[PAUSE] Resumed via tray; power button sleep enabled.' -StateDir $stateDir -MaxLines $cfg.logMaxLines
    } elseif ($Mode -eq 'indefinite') {
        Set-PauseIndefinite -StateDir $stateDir -Reason 'tray' | Out-Null
        try { Set-PowerButtonSleepAction -Enabled $false | Out-Null } catch {
            Write-AgySleepLog -Message "[POWERBUTTON] Failed to disable: $($_.Exception.Message)" -StateDir $stateDir -MaxLines $cfg.logMaxLines
        }
        Write-AgySleepLog -Message '[PAUSE] Paused indefinitely via tray; power button sleep disabled.' -StateDir $stateDir -MaxLines $cfg.logMaxLines
    } else {
        $until = if ($Mode -eq 'tomorrow') {
            (Get-Date).Date.AddDays(1).AddHours(8).ToUniversalTime()
        } else {
            (Get-Date).ToUniversalTime().AddHours([int]$Mode)
        }
        Set-PauseUntil -StateDir $stateDir -UntilUtc $until -Reason "tray:$Mode" | Out-Null
        try { Set-PowerButtonSleepAction -Enabled $false | Out-Null } catch {
            Write-AgySleepLog -Message "[POWERBUTTON] Failed to disable: $($_.Exception.Message)" -StateDir $stateDir -MaxLines $cfg.logMaxLines
        }
        Write-AgySleepLog -Message "[PAUSE] Paused until $($until.ToLocalTime().ToString('HH:mm')) via tray; power button sleep disabled." -StateDir $stateDir -MaxLines $cfg.logMaxLines
    }
    Update-TrayUi
}

function Add-MenuAction {
    param([string]$Text, [scriptblock]$OnClick)
    $item = New-Object System.Windows.Forms.ToolStripMenuItem $Text
    $item.Add_Click($OnClick)
    [void]$menu.Items.Add($item)
}

[void]$menu.Items.Add($statusItem)
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
Add-MenuAction 'Pause 1 hour *' { Invoke-PauseDuration '1' }
Add-MenuAction 'Pause 2 hours *' { Invoke-PauseDuration '2' }
Add-MenuAction 'Pause 4 hours *' { Invoke-PauseDuration '4' }
Add-MenuAction 'Pause until tomorrow (08:00) *' { Invoke-PauseDuration 'tomorrow' }
Add-MenuAction 'Disable indefinitely *' { Invoke-PauseDuration 'indefinite' }
Add-MenuAction 'Resume auto-sleep' { Invoke-PauseDuration 'resume' }
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
Add-MenuAction 'Open log file' {
    $p = Join-Path $stateDir 'agySleepPC.log'
    if (Test-Path -LiteralPath $p) { Start-Process notepad.exe -ArgumentList "`"$p`"" }
}
Add-MenuAction 'Open config.json' {
    $p = Join-Path $repoRoot 'config.json'
    if (Test-Path -LiteralPath $p) { Start-Process notepad.exe -ArgumentList "`"$p`"" }
}
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
Add-MenuAction 'Exit tray icon' { $timer.Stop(); $notify.Visible = $false; [System.Windows.Forms.Application]::Exit() }
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$legendItem = New-Object System.Windows.Forms.ToolStripMenuItem '* = Power button disabled'
$legendItem.Enabled = $false
[void]$menu.Items.Add($legendItem)

$notify.ContextMenuStrip = $menu
$notify.Add_MouseClick({
    param($s, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        Update-TrayUi
        $notify.ShowBalloonTip(2500, 'agySleepPC', $statusItem.Text, [System.Windows.Forms.ToolTipIcon]::Info)
    }
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 15000
$timer.Add_Tick({ Update-TrayUi })

try {
    Update-TrayUi
    $notify.Visible = $true
    $timer.Start()
    [System.Windows.Forms.Application]::Run()
} finally {
    $timer.Dispose()
    $notify.Visible = $false
    $notify.Dispose()
    $menu.Dispose()
    foreach ($ic in $icons.Values) { $ic.Dispose() }
    if ($acquired) { try { $mutex.ReleaseMutex() } catch {} }
    $mutex.Dispose()
}
