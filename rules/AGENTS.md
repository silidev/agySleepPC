# agySleepPC (Automatic Standby)

- Automatic PC standby (idle timeout, Antigravity cooldown, load thresholds, pause/resume, or disabling auto-standby) is managed by the `agySleepPC` plugin/project, not Windows power plans.
- To change timeouts or thresholds (`idleMinutes`, `antigravityIdleMinutes`, `wakeGraceMinutes`, load limits) or permanently disable auto-standby (`"enabled": false`), edit `config.json` in the `agySleepPC` directory (see `README.md` / `AGENTS.md`).
- To pause or resume auto-standby temporarily, run `scripts/Set-AutoSleepPause.ps1` (`pause <duration>`, `resume`, `status`).
