# Changelog

## 1.0.0

- First release.
- `balanced` (ChatGPT + Claude) and `chatgpt-only` presets with `fast` / `dev` / `deep` routes.
- `install.sh`: preflight checks, backups, dry run, idempotent re-runs, optional main model,
  fallback and side-job settings.
- `uninstall.sh` with full restore from a backup.
- Routing rules for the main model and the `dev-delegation-contract` skill.
- `tools/agents-watch.py`: read-only viewer in the terminal or the browser, with a demo mode.
