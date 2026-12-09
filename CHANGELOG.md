# Changelog

## 1.0.1

- Windows support: `install.sh` and `uninstall.sh` now work in Git Bash.
  - The repo path is passed to `python3` as a native `C:/...` path; the MSYS `/c/...` form made
    every preset read fail with `FileNotFoundError`, so the installer stopped at preflight.
  - The Hermes home falls back to `%LOCALAPPDATA%\hermes` when `~/.hermes` does not exist, and a
    `HERMES_HOME` holding backslashes is normalised, so backups, `SOUL.md` and the skill land in
    the real profile.
- `tools/agents-watch.py` uses the same home resolution, so the viewer finds `state.db` on Windows
  without `HERMES_HOME` set.

## 1.0.0

- First release.
- `balanced` (ChatGPT + Claude) and `chatgpt-only` presets with `fast` / `dev` / `deep` routes.
- `install.sh`: preflight checks, backups, dry run, idempotent re-runs, optional main model,
  fallback and side-job settings.
- `uninstall.sh` with full restore from a backup.
- Routing rules for the main model and the `dev-delegation-contract` skill.
- `tools/agents-watch.py`: read-only viewer in the terminal or the browser, with a demo mode.
