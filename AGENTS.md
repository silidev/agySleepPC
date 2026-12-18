# AGENTS.md – agySleepPC

Architecture, module map, and non-obvious platform constraints for agents maintaining this repository:

## Module & Script Map

- `scripts/Config.psm1`: Loads `config.json` (fallback `config.example.json`), provides `Set-AgySleepTimeouts` (atomic UTF-8 no-BOM write updating `idleMinutes`, `antigravityIdleMinutes`, and `wakeGraceMinutes` together while preserving all other keys), writes trimmed logs to `%LOCALAPPDATA%\agySleepPC\agySleepPC.log`, and provides `Invoke-WithStateLock` (`Local\agySleepPC_StateMutex`).
- `scripts/NativeSensors.psm1`: P/Invoke + COM (`user32.dll!GetLastInputInfo`, `IAudioMeterInformation::GetPeakValue`, `powrprof.dll!SetSuspendState`).
- `scripts/SystemMetrics.psm1`: Wake-grace lookup (`Power-Troubleshooter` Event ID 1 + `sleep-state.json`) and locale-independent `Win32_PerfFormattedData_*` CIM sampling.
- `scripts/AgyStateStore.psm1` & `scripts/AgyState.psm1`: Atomic `agy-state.json` persistence, pure `Update-AgyStateFromHook`, and `Get-ActiveAgyConversations` (dead-PID + stale pruning).
- `scripts/SleepDecision.psm1`: Pure `Test-ShouldSleep` evaluator (all thresholds + reason codes).
- `scripts/Invoke-AgyHook.ps1`: Antigravity `PreInvocation`/`Stop` handler; always emits `{}` on stdout.
- `scripts/Invoke-SleepCheck.ps1`: Scheduled watcher (fast-path skips 6s CIM sampling when pre-checks block).
- `scripts/RemoteRouter.psm1` & `scripts/Start-RemoteServer.ps1`: Pure HTTP router + `TcpListener` server (`Local\agySleepPC_RemoteServerMutex`).
- `scripts/PauseState.psm1`, `scripts/PowerButton.psm1`, `scripts/Set-AutoSleepPause.ps1`, `scripts/TrayTimeoutUi.psm1` & `scripts/Start-TrayIcon.ps1`: Timed/indefinite `pause.json` state, power-button sleep toggling (`powerbutton.cmd` shim / `powercfg` fallback), CLI control, unified sleep-timeout submenu/custom dialog with `ⓘ` explanation, and WinForms `NotifyIcon` (`Local\agySleepPC_TrayMutex`).
- `scripts/Export-HttpShortcuts.ps1`, `Install-*.ps1`, `Uninstall-*.ps1`, `Run-*.vbs`: Setup, hidden `wscript.exe` wrappers, and Android JSON exporter.
- `rules/AGENTS.md`: Auto-loaded plugin rule directing agents to `agySleepPC` (`config.json` / `Set-AutoSleepPause.ps1`) for standby settings or pausing.

## Non-Obvious Constraints & Quirks

- **PowerShell 5.1 StrictMode array unrolling:** Returning `@()` from a function or scriptblock unrolls to `$null` (and 1 element unrolls to a scalar string), which has no `.Count` under `Set-StrictMode -Version Latest`. Always wrap collections in `@(... | Where-Object { $_ })` before checking `.Count`.
- **Hidden launch via `wscript.exe`:** Scheduled Tasks and Startup links running `powershell.exe` directly flash a console window in interactive sessions. `Run-Hidden.vbs` and `Run-RemoteHidden.vbs` launch PowerShell with window style `0`. `Install-Task.ps1` writes the scheduled-task `Run-Hidden.vbs` wrapper to `%LOCALAPPDATA%\agySleepPC\Run-Hidden.vbs` (on `C:`) with a `FileExists` guard so ticks while `L:` is still encrypted exit silently without a Windows Script Host error dialog.
- **`Stop` hook `ListConversations` nuances:** `ConversationService/ListConversations` typically takes ~3–4 s on Windows (`-TimeoutSec 6`, `hooks.json` `Stop` timeout `10`) and can still report the stopping conversation as `RUN_STATE_RUNNING`. `Update-AgyStateFromHook` excludes the stopping `ConversationId` when `fullyIdle` is `true`, falling back to the hook's own tracking map if the API fails.
- **Antigravity Remote cooldown (`lastActivityUtc` / `antigravityIdleMinutes`):** Remote sessions leave local `GetLastInputInfo` idle indefinitely, so `Update-AgyStateFromHook` stamps `lastActivityUtc` on every `PreInvocation` and `Stop`. `Test-ShouldSleep` blocks sleep (`antigravity-cooldown`) until `antigravityIdleMinutes` (default `15`) has elapsed after the last Antigravity activity.
- **Locale-independent counters:** Never use `Get-Counter` localized paths (`\Processor(_Total)\...` fails on non-English Windows); use `Win32_PerfFormattedData_*` CIM classes.
- **`TcpListener` instead of `HttpListener`:** `System.Net.HttpListener` on non-localhost IPs requires elevated `netsh http add urlacl`. `TcpListener` binds `[IPAddress]::Any` as a standard user; only the Windows Firewall inbound rule (Private profile) needs elevation.
- **HTTP response before suspend:** `Start-RemoteServer.ps1` flushes/closes the client TCP socket and waits `400 ms` before calling `Invoke-SystemStandby` so Android receives the response toast before S3 sleep cuts the network.
- **Secrets & state separation:** `config.json` and `http-shortcuts-import.json` contain `remoteToken` and are gitignored. Runtime logs/state (`agySleepPC.log`, `agy-state.json`, `sleep-state.json`, `pause.json`) stay in `%LOCALAPPDATA%\agySleepPC\` outside Dropbox to prevent multi-PC sync conflicts. Never log tokens.
- **HTTP Shortcuts schema version:** `Export-HttpShortcuts.ps1` must emit `version: 90` / `compatibilityVersion: 90` with UUID IDs (older versions such as `2` trigger legacy migrators expecting integer IDs).
- **WinForms `NotifyIcon.Text` limit:** Windows `NotifyIcon.Text` throws if >= 64 characters; `Start-TrayIcon.ps1` clamps tooltip strings to 63 chars and cleans up GDI icon handles via `DestroyIcon`.
