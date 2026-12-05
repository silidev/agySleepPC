Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\RemoteRouter.psm1')

$script:Secret = 'a1b2c3d4e5f60718293a4b5c6d7e8f90'

function Test-AuthRejection {
    $r1 = Resolve-RemoteRequest -Method 'GET' -RawTarget '/status' -ExpectedToken $script:Secret
    Assert-Equals 401 $r1.StatusCode 'Test-MissingToken:Status' $script:TestFile
    $r2 = Resolve-RemoteRequest -Method 'GET' -RawTarget '/status?token=wrong' -ExpectedToken $script:Secret
    Assert-Equals 401 $r2.StatusCode 'Test-WrongToken:Status' $script:TestFile
    $r3 = Resolve-RemoteRequest -Method 'GET' -RawTarget '/status?token=CHANGE-ME-X' -ExpectedToken 'CHANGE-ME-X'
    Assert-Equals 401 $r3.StatusCode 'Test-PlaceholderToken:Status' $script:TestFile
}

function Test-StatusAndMethods {
    $r1 = Resolve-RemoteRequest -Method 'GET' -RawTarget "/status?token=$script:Secret" -ExpectedToken $script:Secret -ActiveAgyIds @('c1') -IdleMinutes 4.2 -AutoDryRun $false
    Assert-Equals 200 $r1.StatusCode 'Test-GetStatus:Status' $script:TestFile
    $body = $r1.BodyJson | ConvertFrom-Json
    Assert-Equals 1 $body.activeAgyCount 'Test-GetStatus:AgyCount' $script:TestFile
    Assert-Equals $false $body.autoDryRun 'Test-GetStatus:AutoDryRun' $script:TestFile

    $r2 = Resolve-RemoteRequest -Method 'GET' -RawTarget "/sleep?token=$script:Secret" -ExpectedToken $script:Secret
    Assert-Equals 405 $r2.StatusCode 'Test-GetSleepRejected:Status' $script:TestFile

    $r3 = Resolve-RemoteRequest -Method 'GET' -RawTarget "/unknown?token=$script:Secret" -ExpectedToken $script:Secret
    Assert-Equals 404 $r3.StatusCode 'Test-UnknownPath:Status' $script:TestFile
}

function Test-SleepActions {
    $r1 = Resolve-RemoteRequest -Method 'POST' -RawTarget "/sleep?token=$script:Secret" -ExpectedToken $script:Secret -ActiveAgyIds @('c1')
    Assert-Equals 200 $r1.StatusCode 'Test-ImmediateSleepIgnoresAgy:Status' $script:TestFile
    Assert-Equals 'sleep' $r1.Action 'Test-ImmediateSleepIgnoresAgy:Action' $script:TestFile

    $r2 = Resolve-RemoteRequest -Method 'POST' -RawTarget "/sleep?safe=1&token=$script:Secret" -ExpectedToken $script:Secret -ActiveAgyIds @('c1')
    Assert-Equals 409 $r2.StatusCode 'Test-SafeSleepBlockedByAgy:Status' $script:TestFile
    Assert-Equals 'none' $r2.Action 'Test-SafeSleepBlockedByAgy:Action' $script:TestFile

    $r3 = Resolve-RemoteRequest -Method 'POST' -RawTarget "/sleep?safe=1&token=$script:Secret" -ExpectedToken $script:Secret -ActiveAgyIds @()
    Assert-Equals 200 $r3.StatusCode 'Test-SafeSleepAllowedWhenIdle:Status' $script:TestFile
    Assert-Equals 'sleep' $r3.Action 'Test-SafeSleepAllowedWhenIdle:Action' $script:TestFile

    $r4 = Resolve-RemoteRequest -Method 'POST' -RawTarget "/sleep?dryRun=1&token=$script:Secret" -ExpectedToken $script:Secret
    Assert-Equals 200 $r4.StatusCode 'Test-DryRunSleep:Status' $script:TestFile
    Assert-Equals 'dry-run-sleep' $r4.Action 'Test-DryRunSleep:Action' $script:TestFile

    $r5 = Resolve-RemoteRequest -Method 'POST' -RawTarget '/sleep' -Headers @{ 'X-Auth-Token' = $script:Secret } -ExpectedToken $script:Secret
    Assert-Equals 200 $r5.StatusCode 'Test-HeaderAuthSleep:Status' $script:TestFile
    Assert-Equals 'sleep' $r5.Action 'Test-HeaderAuthSleep:Action' $script:TestFile
}

Test-AuthRejection
Test-StatusAndMethods
Test-SleepActions
Write-Output 'RemoteRouter.Tests.ps1: all 11 assertions passed.'
