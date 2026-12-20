# agySleepPC

Windows auto-standby watcher and LAN remote-sleep listener. Automatically puts the PC into S3 standby when the user is idle, Antigravity is idle, and system load is low — and lets you trigger standby from Android (e.g. *HTTP Shortcuts*) with one tap.

![agySleepPC Windows system tray context menu with sleep timeout and pause presets](docs/screenshot-tray.png)

## In Testing

- Automatically disable the Windows power button sleep action when auto-sleep is paused/disabled (and re-enable it when auto-sleep resumes), with `*` indicators in the tray menu.
- Tray **Sleep timeout** submenu (`5`/`10`/`15`/`20`/`30`/`45`/`60 min`, `Custom...`, and `ⓘ Explanation...`) that sets `idleMinutes`, `antigravityIdleMinutes`, and `wakeGraceMinutes` together.

## Motivation

Windows' built-in sleep timer only looks at mouse and keyboard idle time, so it can either put the PC to sleep while Antigravity is still running a long task or stay awake needlessly when nothing is happening. `agySleepPC` combines user idle checks with Antigravity conversation tracking and system load guards, and adds a tray pause toggle plus a 1-tap LAN remote-sleep endpoint.

## Features

- **Auto-Standby Watcher:** Checks user input idle time (`GetLastInputInfo`), wake-grace cooldown (`Power-Troubleshooter`), Antigravity activity, and system load every `checkIntervalMinutes`.
- **Antigravity Plugin (`hooks.json`):** Tracks active conversations (`PreInvocation` / `Stop`, synced with `ListConversations` + local fallback and dead-PID pruning) using zero LLM tokens.
- **System Activity Guards (no admin rights):** Averages CPU, disk I/O, network I/O, GPU utilization, Core Audio master render peak, and a `keepAwakeProcesses` blocklist.
- **Tray Icon & CLI Pause Controls:** System tray icon (green = active, orange = paused/dry-run, red = disabled) with right-click pause presets (`1h`, `2h`, `4h`, `tomorrow`, `indefinite`), plus a CLI script.
- **Remote Standby HTTP Server:** Optional lightweight LAN endpoint for instant or Antigravity-safe standby from mobile devices, with a ready-to-import *HTTP Shortcuts* JSON generator.

## Quick Setup

1. Copy `config.example.json` to `config.json` (gitignored) and customize thresholds. Set `"dryRun": false` once satisfied with log output.
2. Install the hidden Scheduled Task for auto-standby:
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-Task.ps1
   ```
3. *(Optional)* Install and start the Windows System Tray icon:
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-Tray.ps1 -StartNow
   ```
4. *(Optional)* Register this folder in Antigravity `plugins.json` so `hooks.json` tracks running conversations.
5. *(Optional)* For Android 1-tap standby: set `"remoteEnabled": true` and a random `"remoteToken"` in `config.json`, then run in an **Administrator** PowerShell:
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-RemoteServer.ps1 -StartNow
   ```
   This creates the autostart shortcut, opens TCP `remotePort` for **Private** networks, generates `http-shortcuts-import.json` (gitignored), and starts the listener. Import `http-shortcuts-import.json` in *HTTP Shortcuts* (Settings → Import/Export → Import from File).

## Configuration (`config.json`)

| Key | Default | Meaning |
| --- | --- | --- |
| `enabled` | `true` | Set `false` to pause automatic standby anytime |
| `dryRun` | `true` | Log decisions without sleeping; set `false` for real S3 standby |
| `idleMinutes` | `15` | Required minutes without mouse/keyboard input |
| `wakeGraceMinutes` | `15` | Cooldown after waking from standby |
| `antigravityIdleMinutes` | `15` | Cooldown after Antigravity finishes a turn (protects Remote sessions) |
| `checkIntervalMinutes` | `2` | Scheduled Task interval |
| `maxCpuPercent` / `maxGpuPercent` | `15` / `25` | Max average CPU / GPU % |
| `maxDiskMBPerSec` / `maxNetworkKBPerSec` | `5` / `500` | Max average disk MB/s / network KB/s |
| `maxAudioPeak` | `0.01` | Core Audio render peak threshold (protects playback) |
| `keepAwakeProcesses` | `ffmpeg`, ... | Process names (no `.exe`) that block auto-standby |
| `remoteEnabled` / `remotePort` / `remoteToken` | `false` / `8765` / `""` | Local HTTP server settings (`token` via `?token=` or `X-Auth-Token`) |

## Remote HTTP Endpoints

- `GET /status?token=...` — returns `{ ok, activeAgyCount, idleMinutes, autoDryRun }`.
- `POST /sleep?token=...` — puts PC into S3 standby immediately (supports `&dryRun=1`).
- `POST /sleep?safe=1&token=...` — enters standby only if Antigravity has no active conversations (returns `409 Conflict` otherwise).

## Logs, Tests & Uninstall

- **Pause via CLI:** `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Set-AutoSleepPause.ps1 -Action pause -Duration 2h` (`resume` / `status`; durations: `30m`, `1h`, `2h`, `4h`, `tomorrow`, `indefinite`).
- **Runtime files (`%LOCALAPPDATA%\agySleepPC\`):** `agySleepPC.log`, `agy-state.json`, `sleep-state.json`, `pause.json`.
- **Run tests:** `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1`
- **Live sensor check:** `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-SleepCheck.ps1 -ForceSample`
- **Uninstall:** run `.\scripts\Uninstall-Task.ps1`, `.\scripts\Uninstall-Tray.ps1`, and `.\scripts\Uninstall-RemoteServer.ps1`.

## Tested Environment

Tested on Windows 10 Pro (build 19045) with Windows PowerShell 5.1.

## More Antigravity Tools

This project is part of [agyTools](https://github.com/silidev/agyTools) — a collection of tools and plugins for Google Antigravity. Check out the full list there for more utilities.
- Searchable web catalog: [silidev.github.io](https://silidev.github.io/#antigravity)
