Set-StrictMode -Version Latest

if (-not ('TrayGdi' -as [type])) {
    Add-Type -Language CSharp @"
using System;
using System.Runtime.InteropServices;
public static class TrayGdi {
    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr handle);
}
"@
}

function New-TrayDotIconSet {
    <#
    .SYNOPSIS
    Creates green (active), orange (paused/dry-run), and crimson (disabled) 16x16 tray icons.
    #>
    return @{
        active   = New-SingleDotIcon ([System.Drawing.Color]::FromArgb(34, 197, 94))
        paused   = New-SingleDotIcon ([System.Drawing.Color]::FromArgb(245, 158, 11))
        disabled = New-SingleDotIcon ([System.Drawing.Color]::FromArgb(220, 38, 38))
    }
}

function New-SingleDotIcon {
    param([System.Drawing.Color]$Color)
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $brush = New-Object System.Drawing.SolidBrush $Color
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(40, 40, 40)), 1
    $g.FillEllipse($brush, 2, 2, 12, 12)
    $g.DrawEllipse($pen, 2, 2, 12, 12)
    $hIcon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hIcon).Clone()
    [void][TrayGdi]::DestroyIcon($hIcon)
    $pen.Dispose(); $brush.Dispose(); $g.Dispose(); $bmp.Dispose()
    return $icon
}

function Get-TrayStateView {
    <#
    .SYNOPSIS
    Resolves current tray icon and status label from config.json and pause.json.
    #>
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][string]$StateDir,
        [Parameter(Mandatory)][hashtable]$Icons
    )
    $cfg = Get-AgySleepConfig -RepoRoot $RepoRoot
    $ps = Get-PauseStatus -State (Read-PauseState -StateDir $StateDir)
    if ($ps.Expired) {
        Clear-PauseState -StateDir $StateDir
        if ([bool]$cfg.enabled -and (Get-Command 'Set-PowerButtonSleepAction' -ErrorAction SilentlyContinue)) {
            try { Set-PowerButtonSleepAction -Enabled $true | Out-Null } catch {}
        }
    }
    if (-not [bool]$cfg.enabled) {
        return @{ Icon = $Icons.disabled; Label = 'Disabled (config.json)' }
    }
    if ($ps.IsPaused) {
        return @{ Icon = $Icons.paused; Label = $ps.Label }
    }
    if ([bool]$cfg.dryRun) {
        return @{ Icon = $Icons.paused; Label = "Dry-Run ($($cfg.idleMinutes)m)" }
    }
    return @{ Icon = $Icons.active; Label = "Active ($($cfg.idleMinutes)m)" }
}

Export-ModuleMember -Function New-TrayDotIconSet, Get-TrayStateView
