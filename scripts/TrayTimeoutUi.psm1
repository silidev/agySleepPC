Set-StrictMode -Version Latest

function Get-SleepTimeoutPresets {
    return @(5, 10, 15, 20, 30, 45, 60)
}

function Get-SleepTimeoutInfoText {
    return @"
Diese Einstellung setzt alle drei Wartezeiten gemeinsam auf denselben Minutenwert:

• idleMinutes (Maus & Tastatur)
  So lange muss es ohne Eingabe still sein, bevor der PC schlafen darf.

• antigravityIdleMinutes (Antigravity-Cooldown)
  So lange bleibt der PC nach dem letzten Antigravity-Turn wach (schützt Remote-Sessions, bei denen Maus/Tastatur lokal still sind).

• wakeGraceMinutes (Aufwach-Schutz)
  So lange nach dem Aufwachen aus dem Standby wird der PC nicht sofort wieder schlafen gelegt.

Zusätzlich blockieren aktive Antigravity-Konversationen, hohe CPU-/GPU-/Disk-/Netzwerk-Last, Audiowiedergabe sowie Programme in keepAwakeProcesses (und eine aktive Pause) weiterhin den Standby.
"@
}

function Get-SleepTimeoutMenuState {
    <#
    .SYNOPSIS
    Computes menu title and checked state for the unified sleep timeout submenu.
    #>
    param(
        [Parameter(Mandatory)]$Config
    )
    $idle = [double]$Config.idleMinutes
    $agy = [double]$Config.antigravityIdleMinutes
    $wake = [double]$Config.wakeGraceMinutes
    $isUnified = ($idle -eq $agy) -and ($idle -eq $wake)
    $fmt = {
        param([double]$v)
        if ($v -eq [math]::Floor($v)) { return "$([int]$v)" }
        return "$v"
    }
    $label = if ($isUnified) {
        "Sleep timeout ($(& $fmt $idle) min)"
    } else {
        "Sleep timeout ($(& $fmt $idle)/$(& $fmt $agy)/$(& $fmt $wake)m)"
    }
    $presets = @(Get-SleepTimeoutPresets | ForEach-Object {
        [PSCustomObject]@{
            Minutes = [int]$_
            Checked = ($isUnified -and $idle -eq [double]$_)
        }
    })
    return [PSCustomObject]@{
        Label     = $label
        IsUnified = $isUnified
        Current   = $idle
        Presets   = $presets
    }
}

function Show-SleepTimeoutInfoDialog {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
        (Get-SleepTimeoutInfoText),
        'agySleepPC – Erklärung der Schlafzeit',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

function Show-CustomSleepTimeoutDialog {
    <#
    .SYNOPSIS
    Prompts for a custom timeout in minutes (1-1440) with a circled info button. Returns the chosen value or $null.
    #>
    param(
        [double]$CurrentMinutes = 15
    )
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'agySleepPC – Sleep timeout'
    $form.Size = New-Object System.Drawing.Size(340, 155)
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Schlafzeit in Minuten (1–1440):'
    $label.Location = New-Object System.Drawing.Point(16, 18)
    $label.AutoSize = $true

    $infoBtn = New-Object System.Windows.Forms.Button
    $infoBtn.Text = [char]0x24D8
    $infoBtn.Font = New-Object System.Drawing.Font('Segoe UI Symbol', 11)
    $infoBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $infoBtn.FlatAppearance.BorderSize = 0
    $infoBtn.ForeColor = [System.Drawing.Color]::FromArgb(37, 99, 235)
    $infoBtn.Size = New-Object System.Drawing.Size(28, 26)
    $infoBtn.Location = New-Object System.Drawing.Point(282, 13)
    $infoBtn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $toolTip = New-Object System.Windows.Forms.ToolTip
    $toolTip.SetToolTip($infoBtn, 'Genaue Erklärung zu den gesetzten Wartezeiten anzeigen')
    $infoBtn.Add_Click({ Show-SleepTimeoutInfoDialog })

    $num = New-Object System.Windows.Forms.NumericUpDown
    $num.Minimum = 1
    $num.Maximum = 1440
    $num.Value = [decimal]([math]::Max(1, [math]::Min(1440, [math]::Round($CurrentMinutes))))
    $num.Location = New-Object System.Drawing.Point(16, 46)
    $num.Width = 294

    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = 'Save'
    $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $okBtn.Location = New-Object System.Drawing.Point(148, 82)
    $okBtn.Width = 78

    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = 'Cancel'
    $cancelBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancelBtn.Location = New-Object System.Drawing.Point(232, 82)
    $cancelBtn.Width = 78

    $form.AcceptButton = $okBtn
    $form.CancelButton = $cancelBtn
    $form.Controls.AddRange(@($label, $infoBtn, $num, $okBtn, $cancelBtn))

    try {
        if ($form.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            return [double]$num.Value
        }
        return $null
    } finally {
        $toolTip.Dispose()
        $form.Dispose()
    }
}

Export-ModuleMember -Function Get-SleepTimeoutPresets, Get-SleepTimeoutInfoText, Get-SleepTimeoutMenuState, Show-SleepTimeoutInfoDialog, Show-CustomSleepTimeoutDialog
