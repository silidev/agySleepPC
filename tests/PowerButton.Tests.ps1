Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\PowerButton.psm1')

function Test-ResolveWithShim {
    $offCmds = @(Resolve-PowerButtonCommand -Enabled $false -ShimPath 'C:\shims\powerbutton.cmd')
    Assert-Equals 1 $offCmds.Count 'Test-ShimOff:Count' $script:TestFile
    Assert-Equals 'cmd.exe' $offCmds[0].FilePath 'Test-ShimOff:FilePath' $script:TestFile
    Assert-Equals '/c "C:\shims\powerbutton.cmd" off' $offCmds[0].Arguments 'Test-ShimOff:Args' $script:TestFile

    $onCmds = @(Resolve-PowerButtonCommand -Enabled $true -ShimPath 'C:\shims\powerbutton.cmd')
    Assert-Equals 1 $onCmds.Count 'Test-ShimOn:Count' $script:TestFile
    Assert-Equals '/c "C:\shims\powerbutton.cmd" on' $onCmds[0].Arguments 'Test-ShimOn:Args' $script:TestFile
}

function Test-SetPowerButtonRunner {
    $calls = [System.Collections.Generic.List[string]]::new()
    $runner = {
        param($file, $cmdArgs)
        $calls.Add("$file|$cmdArgs")
    }

    $resOff = Set-PowerButtonSleepAction -Enabled $false -ShimPath 'C:\shims\powerbutton.cmd' -Runner $runner
    Assert-Equals $false $resOff 'Test-RunnerOff:Return' $script:TestFile
    Assert-Equals 1 $calls.Count 'Test-RunnerOff:CallCount' $script:TestFile
    Assert-Equals 'cmd.exe|/c "C:\shims\powerbutton.cmd" off' $calls[0] 'Test-RunnerOff:Call' $script:TestFile

    $calls.Clear()
    $resOn = Set-PowerButtonSleepAction -Enabled $true -ShimPath 'C:\shims\powerbutton.cmd' -Runner $runner
    Assert-Equals $true $resOn 'Test-RunnerOn:Return' $script:TestFile
    Assert-Equals 1 $calls.Count 'Test-RunnerOn:CallCount' $script:TestFile
    Assert-Equals 'cmd.exe|/c "C:\shims\powerbutton.cmd" on' $calls[0] 'Test-RunnerOn:Call' $script:TestFile
}

Test-ResolveWithShim
Test-SetPowerButtonRunner
Write-Output 'PowerButton.Tests.ps1: all 11 assertions passed.'
