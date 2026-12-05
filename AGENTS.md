# AGENTS.md – agySleepPC

Non-obvious technical and platform details for future maintenance:

- **Hidden Task Scheduler launch:** Windows Scheduled Tasks running `powershell.exe` directly flash a brief console window for interactive users. `Install-Task.ps1` therefore invokes `wscript.exe` on `scripts\Run-Hidden.vbs`, which runs `powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden`.
- **`Stop` hook `ListConversations` exclusion:** While a `Stop` hook executes, the stopping conversation itself can still appear as `RUN_STATE_RUNNING` in `ConversationService/ListConversations`. `Update-AgyStateFromHook` excludes the stopping `ConversationId` when `fullyIdle` is `true`, keeping any other running conversations and falling back to the hook's own tracking map if the API call fails or env vars are absent.
- **Locale-independent system metrics:** Never use `Get-Counter` localized paths (`\Processor(_Total)\...` breaks on non-English Windows). `SystemMetrics.psm1` queries `Win32_PerfFormattedData_*` CIM classes (`PercentProcessorTime`, `DiskBytesPersec`, `BytesTotalPersec`, `GPUEngine`) and Core Audio `IAudioMeterInformation::GetPeakValue`.
- **State outside Dropbox:** Runtime files (`agySleepPC.log`, `agy-state.json`, `sleep-state.json`) are stored in `%LOCALAPPDATA%\agySleepPC\` rather than the repository directory to avoid Dropbox sync conflicts across machines.
- **Wake grace tracking:** `Get-LastWakeTimeUtc` checks both `Microsoft-Windows-Power-Troubleshooter` Event ID `1` and `sleep-state.json` (`lastSleepAttemptUtc`) because wake-on-LAN or hardware wake events do not reset `GetLastInputInfo`.
- **Planned Phase 2:** Once the core watcher proves reliable in practice, a lightweight Windows tray icon + CLI (`pause 1h/2h/4h`, `resume`, `status`) is planned on top of a `pause.json` state file.
