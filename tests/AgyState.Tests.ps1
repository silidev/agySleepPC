Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestFile = $MyInvocation.MyCommand.Path
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:TestFile)
Import-Module (Join-Path $script:RepoRoot 'tests\TestHelpers.psm1')
Import-Module (Join-Path $script:RepoRoot 'scripts\AgyState.psm1')

$script:Now = [datetime]::Parse('2026-12-05T19:00:00Z').ToUniversalTime()
$script:Alive = { param($p) $true }

function Test-PreInvocationAddsConversation {
    $s1 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc $script:Now
    $ids = @(Get-ActiveAgyConversations -State $s1 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 1 $ids.Count 'Test-PreInvocationAddsConversation:Count' $script:TestFile
    Assert-Equals 'c1' $ids[0] 'Test-PreInvocationAddsConversation:Id' $script:TestFile
}

function Test-StopKeepsBackgroundActive {
    $s0 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc $script:Now
    $s1 = Update-AgyStateFromHook -State $s0 -EventName 'Stop' -ConversationId 'c1' -FullyIdle $false -TrackedPid 100 -NowUtc $script:Now -RunningFromApi $null
    $ids = @(Get-ActiveAgyConversations -State $s1 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 1 $ids.Count 'Test-StopKeepsBackgroundActive:Count' $script:TestFile
}

function Test-StopClearsWhenFullyIdle {
    $s0 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc $script:Now
    $s1 = Update-AgyStateFromHook -State $s0 -EventName 'Stop' -ConversationId 'c1' -FullyIdle $true -TrackedPid 100 -NowUtc $script:Now -RunningFromApi $null
    $ids = @(Get-ActiveAgyConversations -State $s1 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 0 $ids.Count 'Test-StopClearsWhenFullyIdle:Count' $script:TestFile
}

function Test-StopSyncsWithApiExcludingSelf {
    $s0 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc $script:Now
    $s1 = Update-AgyStateFromHook -State $s0 -EventName 'Stop' -ConversationId 'c1' -FullyIdle $true -TrackedPid 100 -NowUtc $script:Now -RunningFromApi @('c1', 'c2')
    $ids = @(Get-ActiveAgyConversations -State $s1 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 1 $ids.Count 'Test-StopSyncsWithApiExcludingSelf:Count' $script:TestFile
    Assert-Equals 'c2' $ids[0] 'Test-StopSyncsWithApiExcludingSelf:Id' $script:TestFile
    Assert-Equals $true $s1.lastSyncOk 'Test-StopSyncsWithApiExcludingSelf:SyncOk' $script:TestFile
}

function Test-ApiFailureFallsBackToHookSet {
    $s0 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc $script:Now
    $s1 = Update-AgyStateFromHook -State $s0 -EventName 'PreInvocation' -ConversationId 'c2' -TrackedPid 100 -NowUtc $script:Now
    $s2 = Update-AgyStateFromHook -State $s1 -EventName 'Stop' -ConversationId 'c1' -FullyIdle $true -TrackedPid 100 -NowUtc $script:Now -RunningFromApi $null
    $ids = @(Get-ActiveAgyConversations -State $s2 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 1 $ids.Count 'Test-ApiFailureFallsBackToHookSet:Count' $script:TestFile
    Assert-Equals 'c2' $ids[0] 'Test-ApiFailureFallsBackToHookSet:Id' $script:TestFile
    Assert-Equals $false $s2.lastSyncOk 'Test-ApiFailureFallsBackToHookSet:SyncOk' $script:TestFile
}

function Test-DeadPidAndStalePruning {
    $s0 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 99999 -NowUtc $script:Now
    $deadIds = @(Get-ActiveAgyConversations -State $s0 -NowUtc $script:Now -ProcessExistsCheck { param($p) $false })
    Assert-Equals 0 $deadIds.Count 'Test-DeadPidIsPruned:Count' $script:TestFile

    $sOld = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc ($script:Now.AddMinutes(-200))
    $staleIds = @(Get-ActiveAgyConversations -State $sOld -StaleMinutes 180 -NowUtc $script:Now -ProcessExistsCheck $script:Alive)
    Assert-Equals 0 $staleIds.Count 'Test-StaleEntryIsPruned:Count' $script:TestFile
}

function Test-LastActivityMinutesTracking {
    $emptyMin = Get-MinutesSinceAgyActivity -State (New-EmptyAgyState) -NowUtc $script:Now
    Assert-Equals $true ($null -eq $emptyMin) 'Test-ActivityTracking:EmptyIsNull' $script:TestFile

    $s1 = Update-AgyStateFromHook -State (New-EmptyAgyState) -EventName 'PreInvocation' -ConversationId 'c1' -TrackedPid 100 -NowUtc ($script:Now.AddMinutes(-12))
    $s2 = Update-AgyStateFromHook -State $s1 -EventName 'Stop' -ConversationId 'c1' -FullyIdle $true -TrackedPid 100 -NowUtc ($script:Now.AddMinutes(-10)) -RunningFromApi $null
    $elapsed = Get-MinutesSinceAgyActivity -State $s2 -NowUtc $script:Now
    Assert-Equals 10.0 ([math]::Round($elapsed, 1)) 'Test-ActivityTracking:ElapsedAfterStop' $script:TestFile
}

Test-PreInvocationAddsConversation
Test-StopKeepsBackgroundActive
Test-StopClearsWhenFullyIdle
Test-StopSyncsWithApiExcludingSelf
Test-ApiFailureFallsBackToHookSet
Test-DeadPidAndStalePruning
Test-LastActivityMinutesTracking
Write-Output 'AgyState.Tests.ps1: all 7 tests passed.'
