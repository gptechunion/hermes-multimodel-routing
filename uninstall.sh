#!/usr/bin/env bash
# hermes-multimodel-routing — uninstaller
set -euo pipefail

HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
MARK_START="<!-- hermes-multimodel-routing:start -->"
MARK_END="<!-- hermes-multimodel-routing:end -->"
RESTORE=""

usage() {
  cat <<EOF
Usage: ./uninstall.sh [--restore BACKUP_DIR]

Without options: switches delegation back to the default single-model mode,
removes the routing-rules block from SOUL.md and the dev-delegation-contract
skill. Your routes stay in config.yaml, so /delegation model_map brings them back.

  --restore DIR   Instead, copy config.yaml and SOUL.md back from a backup
                  ($HERMES_HOME/backups/multimodel-routing-*).
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --restore) RESTORE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ -n "$RESTORE" ]]; then
  [[ -f "$RESTORE/config.yaml" ]] || { echo "No config.yaml in $RESTORE" >&2; exit 1; }
  cp "$RESTORE/config.yaml" "$HERMES_HOME/config.yaml"
  [[ -f "$RESTORE/SOUL.md" ]] && cp "$RESTORE/SOUL.md" "$HERMES_HOME/SOUL.md"
  echo "✓ Restored config.yaml and SOUL.md from $RESTORE"
else
  hermes config set delegation.backend default >/dev/null
  echo "✓ Delegation back to default (one model for every subagent)"
  if [[ -f "$HERMES_HOME/SOUL.md" ]]; then
    python3 - "$HERMES_HOME/SOUL.md" "$MARK_START" "$MARK_END" <<'PY'
import re, sys
soul, start, end = sys.argv[1:]
text = open(soul, encoding="utf-8").read()
new = re.sub(r"\n*" + re.escape(start) + r".*?" + re.escape(end) + r"\n?", "\n", text, flags=re.S)
open(soul, "w", encoding="utf-8").write(new.rstrip() + "\n")
PY
    echo "✓ Routing rules removed from SOUL.md"
  fi
fi

rm -rf "$HERMES_HOME/skills/software-development/dev-delegation-contract"
echo "✓ dev-delegation-contract skill removed"
echo "  The advanced-delegation plugin is left installed (hermes plugins disable advanced-delegation to turn it off)."
echo "  Open a new chat (/new) for the change to apply."
