Set-StrictMode -Version Latest

function Resolve-PowerButtonCommand {
    <#
    .SYNOPSIS
    Resolves the hidden command(s) to enable or disable the Windows power button sleep action.
    #>
    param(
        [Parameter(Mandatory)][bool]$Enabled,
        [string]$ShimPath = ''
    )

    $resolvedShim = $ShimPath
    if (-not $resolvedShim) {
        $cmd = Get-Command 'powerbutton.cmd' -ErrorAction SilentlyContinue
        if ($cmd) { $resolvedShim = $cmd.Source }
    }

    if ($resolvedShim) {
        $action = if ($Enabled) { 'on' } else { 'off' }
        return @(
            [PSCustomObject]@{
                FilePath  = 'cmd.exe'
                Arguments = "/c `"$resolvedShim`" $action"
            }
        )
    }

    $idx = if ($Enabled) { '1' } else { '0' }
    return @(
        [PSCustomObject]@{ FilePath = 'powercfg.exe'; Arguments = "/setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION $idx" },
        [PSCustomObject]@{ FilePath = 'powercfg.exe'; Arguments = "/setdcvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION $idx" },
        [PSCustomObject]@{ FilePath = 'powercfg.exe'; Arguments = '/setactive SCHEME_CURRENT' }
    )
}

function Invoke-HiddenCommand {
    <#
    .SYNOPSIS
    Executes a process with CreateNoWindow = $true and throws on non-zero exit code.
    #>
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$Arguments
    )

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = $Arguments
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true

    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()

    if ($proc.ExitCode -ne 0) {
        $msg = if ($stderr.Trim()) { $stderr.Trim() } else { $stdout.Trim() }
        throw "Command '$FilePath $Arguments' failed with exit code $($proc.ExitCode): $msg"
    }
}

function Set-PowerButtonSleepAction {
    <#
    .SYNOPSIS
    Enables (Sleep) or disables (Do nothing) the Windows power button action via powerbutton.cmd or powercfg.
    #>
    param(
        [Parameter(Mandatory)][bool]$Enabled,
        [string]$ShimPath = '',
        [scriptblock]$Runner = $null
    )

    $commands = @(Resolve-PowerButtonCommand -Enabled $Enabled -ShimPath $ShimPath | Where-Object { $_ })
    foreach ($cmd in $commands) {
        if ($Runner) {
            & $Runner $cmd.FilePath $cmd.Arguments
        } else {
            Invoke-HiddenCommand -FilePath $cmd.FilePath -Arguments $cmd.Arguments
        }
    }
    return $Enabled
}

Export-ModuleMember -Function Resolve-PowerButtonCommand, Set-PowerButtonSleepAction
