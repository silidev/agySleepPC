# agySleepPC

Windows auto-standby watcher that puts the PC into S3 standby when the user is idle, Antigravity has no active conversations or background tasks, and system load is low.

## Features

- **User idle detection** via `user32.dll!GetLastInputInfo`
- **Antigravity activity tracking** via a zero-token plugin hook (`PreInvocation` / `Stop` + `ListConversations` sync with automatic fallback and dead-PID pruning)
- **System activity checks** (no admin rights required, locale-independent):
  - CPU, physical disk I/O, network I/O, and GPU engine utilization
  - Core Audio master render peak (protects media playback)
  - Configurable keep-awake process list (`ffmpeg`, `robocopy`, `7z`, `rclone`, etc.)
  - Post-wake grace period (`Microsoft-Windows-Power-Troubleshooter` + local timestamp)
- **Safe defaults:** ships with `"dryRun": true` so you can verify logs before enabling real standby.

## Requirements

- Windows 10 or Windows 11 with PowerShell 5.1+
- Optional: Antigravity (for the conversation activity plugin)

## Installation

1. Copy `config.example.json` to `config.json` and adjust thresholds (keep `"dryRun": true` while testing).
2. Register the hidden Windows Scheduled Task:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-Task.ps1
```

3. *(Optional)* Register this directory in Antigravity `plugins.json` so `hooks.json` tracks active conversations.

## Configuration (`config.json`)

- `enabled`: Set to `false` to pause/disable auto-standby anytime.
- `dryRun`: Set to `false` once verified in logs to allow real S3 standby.
- `idleMinutes`: Minimum user inactivity in minutes (default: `15`).
- `wakeGraceMinutes`: Cooldown after waking from standby (default: `15`).
- `checkIntervalMinutes`: Scheduled Task interval (default: `2`).
- `maxCpuPercent`, `maxDiskMBPerSec`, `maxNetworkKBPerSec`, `maxGpuPercent`, `maxAudioPeak`: Load thresholds averaged over `sampleCount` samples.
- `keepAwakeProcesses`: Process names (without `.exe`) that prevent standby.

## Logs & State

Runtime logs and state live locally in `%LOCALAPPDATA%\agySleepPC\`:

- `agySleepPC.log` — decision log (`sleep=True/False`, `reason`, sensor values)
- `agy-state.json` — active Antigravity conversations tracked by the hook
- `sleep-state.json` — timestamp of the last triggered standby

## Verification & Tests

Run unit tests:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

Run a one-off sensor check immediately (forces sampling even while you are active):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-SleepCheck.ps1 -ForceSample
```

## Uninstall

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-Task.ps1
```
