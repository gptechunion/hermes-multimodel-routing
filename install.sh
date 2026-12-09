#!/usr/bin/env bash
# hermes-multimodel-routing — installer
# Splits Hermes subagent work across the subscriptions you already pay for.
set -euo pipefail

# Native path (C:/... on Windows): git-bash's /c/... form is invisible to the
# native python3 and hermes binaries this script calls.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && { pwd -W 2>/dev/null || pwd; })"

# Resolve the Hermes home in a form both bash and a native python3 accept.
# Windows installs live in %LOCALAPPDATA%\hermes, not ~/.hermes.
if [[ -n "${HERMES_HOME:-}" ]]; then
  HERMES_HOME="$(cygpath -m "$HERMES_HOME" 2>/dev/null || printf '%s' "$HERMES_HOME")"
elif [[ -d "$HOME/.hermes" ]]; then
  HERMES_HOME="$HOME/.hermes"
elif [[ -n "${LOCALAPPDATA:-}" ]] && [[ -d "$(cygpath -u "$LOCALAPPDATA" 2>/dev/null || printf '%s' "$LOCALAPPDATA")/hermes" ]]; then
  HERMES_HOME="$(cygpath -m "$LOCALAPPDATA" 2>/dev/null || printf '%s' "$LOCALAPPDATA")/hermes"
else
  HERMES_HOME="$HOME/.hermes"
fi
MIN_HERMES="0.22.5"
MARK_START="<!-- hermes-multimodel-routing:start -->"
MARK_END="<!-- hermes-multimodel-routing:end -->"

PRESET="balanced"
DRY_RUN=0
SET_MAIN=0
SET_FALLBACK=0
SET_AUX=0
MAX_CHILDREN=2
MAX_ITERATIONS=40
ASSUME_YES=0

usage() {
  cat <<EOF
Usage: ./install.sh [options]

  --preset NAME        Route preset from presets/ (default: balanced)
  --set-main           Also make the preset's main model your default for new chats
  --with-fallback      Also set the preset's fallback chain for the main model
  --with-aux           Also move compression + chat titles to the preset's cheap model
  --all                Same as --set-main --with-fallback --with-aux
  --max-children N     Parallel subagents per batch (default: 2)
  --max-iterations N   Tool turns per subagent (default: 40)
  --dry-run            Show what would change, change nothing
  -y, --yes            Don't ask for confirmation
  -h, --help           This help

Available presets: $(ls "$REPO_DIR/presets" | sed 's/\.json$//' | tr '\n' ' ')
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --preset) PRESET="$2"; shift 2 ;;
    --set-main) SET_MAIN=1; shift ;;
    --with-fallback) SET_FALLBACK=1; shift ;;
    --with-aux) SET_AUX=1; shift ;;
    --all) SET_MAIN=1; SET_FALLBACK=1; SET_AUX=1; shift ;;
    --max-children) MAX_CHILDREN="$2"; shift 2 ;;
    --max-iterations) MAX_ITERATIONS="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -y|--yes) ASSUME_YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

say()  { printf '\033[1;36m▸\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

run() {
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '  [dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

# Same as run, but hides the command's own output on a real run.
runq() {
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '  [dry-run] %s\n' "$*"
  else
    "$@" >/dev/null
  fi
}

PRESET_FILE="$REPO_DIR/presets/$PRESET.json"
[[ -f "$PRESET_FILE" ]] || die "Preset '$PRESET' not found in presets/"

command -v hermes >/dev/null || die "hermes is not on PATH. Install Hermes Agent first."
command -v python3 >/dev/null || die "python3 is required."

# Read a value from the preset JSON.
pj() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))" "$PRESET_FILE" "$1"; }

# --- 1. Preflight -----------------------------------------------------------
say "Checking Hermes"
HV="$(hermes --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
[[ -n "$HV" ]] || die "Could not read the Hermes version."
python3 - "$HV" "$MIN_HERMES" <<'PY' || die "Hermes $HV is too old; need >= $MIN_HERMES (run: hermes update)."
import sys
v = lambda s: tuple(int(x) for x in s.split("."))
sys.exit(0 if v(sys.argv[1]) >= v(sys.argv[2]) else 1)
PY
ok "Hermes $HV"

STATUS="$(hermes status 2>/dev/null || true)"
missing=()
read -r -a REQUIRED <<<"$(pj "' '.join(d['requires_providers'])")"
for p in "${REQUIRED[@]}"; do
  case "$p" in
    openai-codex) grep -qiE "ChatGPT|Codex" <<<"$STATUS" || missing+=("ChatGPT subscription (hermes auth add openai-codex)") ;;
    anthropic)    grep -qiE "Anthropic" <<<"$STATUS" || missing+=("Claude subscription (log in to Claude Code, or hermes auth add anthropic)") ;;
    *)            grep -qi "$p" <<<"$STATUS" || missing+=("$p") ;;
  esac
done
if [[ ${#missing[@]} -gt 0 ]]; then
  for m in "${missing[@]}"; do warn "Not connected: $m"; done
  die "Connect the providers above, or pick another preset (--preset chatgpt-only)."
fi
ok "Providers connected: $(pj "', '.join(d['requires_providers'])")"

# --- 2. Plan ----------------------------------------------------------------
echo
say "Preset: $PRESET — $(pj "d['summary']")"
python3 - "$PRESET_FILE" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for r in d["routes"]:
    print(f"    {r['name']:<5} → {r['provider']} / {r['model']} ({r.get('reasoning_effort','default')})")
PY
echo "    limits: $MAX_CHILDREN parallel subagents, depth 1, $MAX_ITERATIONS tool turns each"
[[ $SET_MAIN -eq 1 ]] && echo "    main model → $(pj "d['main']['provider']") / $(pj "d['main']['model']")"
[[ $SET_FALLBACK -eq 1 ]] && echo "    main fallback → $(pj "', '.join(f['model'] for f in d['fallback']) or 'none'")"
[[ $SET_AUX -eq 1 ]] && echo "    compression + titles → $(pj "d['aux']['model']")"
echo "    routing rules → SOUL.md (marked block), skill → dev-delegation-contract"
echo

if [[ $DRY_RUN -eq 0 && $ASSUME_YES -eq 0 ]]; then
  read -r -p "Apply? [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || { echo "Nothing changed."; exit 0; }
fi

# --- 3. Backup --------------------------------------------------------------
TS="$(date +%Y%m%dT%H%M%S)"
BACKUP_DIR="$HERMES_HOME/backups/multimodel-routing-$TS"
say "Backing up config.yaml and SOUL.md → $BACKUP_DIR"
run mkdir -p "$BACKUP_DIR"
[[ -f "$HERMES_HOME/config.yaml" ]] && run cp "$HERMES_HOME/config.yaml" "$BACKUP_DIR/config.yaml"
[[ -f "$HERMES_HOME/SOUL.md" ]] && run cp "$HERMES_HOME/SOUL.md" "$BACKUP_DIR/SOUL.md"

# --- 4. Plugin --------------------------------------------------------------
say "Installing the official advanced-delegation plugin"
PLUGINS="$(hermes plugins list 2>/dev/null || true)"
if grep -q "advanced-deleg" <<<"$PLUGINS"; then
  ok "already installed"
else
  run hermes plugins install advanced-delegation
fi
runq hermes plugins enable advanced-delegation || true

# --- 5. Routes + limits -----------------------------------------------------
say "Writing model routes"
ROUTES_JSON="$(python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1]))['routes'], ensure_ascii=False))" "$PRESET_FILE")"
runq hermes config set delegation.backends.model_map.options "$ROUTES_JSON"
runq hermes config set delegation.backend model_map
runq hermes config set delegation.max_concurrent_children "$MAX_CHILDREN"
runq hermes config set delegation.max_spawn_depth 1
runq hermes config set delegation.max_iterations "$MAX_ITERATIONS"
ok "routes: $(pj "', '.join(r['name'] for r in d['routes'])") — no default route, so unrouted tasks stay on the main model"

if [[ $SET_MAIN -eq 1 ]]; then
  say "Setting the main model"
  runq hermes config set model.provider "$(pj "d['main']['provider']")"
  runq hermes config set model.default "$(pj "d['main']['model']")"
  # A base_url left over from a local/custom endpoint would hijack the new provider.
  runq hermes config unset model.base_url 2>/dev/null || true
fi

if [[ $SET_FALLBACK -eq 1 ]]; then
  say "Setting the main-model fallback chain"
  runq hermes config set fallback_providers "$(python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1]))['fallback']))" "$PRESET_FILE")"
fi

if [[ $SET_AUX -eq 1 ]]; then
  say "Moving side jobs to the cheap model"
  read -r -a AUX_TASKS <<<"$(pj "' '.join(d['aux']['tasks'])")"
  for t in "${AUX_TASKS[@]}"; do
    runq hermes config set "auxiliary.$t.provider" "$(pj "d['aux']['provider']")"
    runq hermes config set "auxiliary.$t.model" "$(pj "d['aux']['model']")"
  done
fi

# --- 6. Rules + skill -------------------------------------------------------
say "Adding routing rules to SOUL.md"
SOUL="$HERMES_HOME/SOUL.md"
if [[ $DRY_RUN -eq 1 ]]; then
  echo "  [dry-run] replace/append the marked block in $SOUL"
else
  touch "$SOUL"
  python3 - "$SOUL" "$REPO_DIR/rules/routing-rules.md" "$MARK_START" "$MARK_END" <<'PY'
import re, sys
soul, rules, start, end = sys.argv[1:]
text = open(soul, encoding="utf-8").read()
block = f"{start}\n{open(rules, encoding='utf-8').read().strip()}\n{end}"
pat = re.compile(re.escape(start) + r".*?" + re.escape(end), re.S)
text = pat.sub(lambda _: block, text) if pat.search(text) else text.rstrip() + "\n\n" + block + "\n"
open(soul, "w", encoding="utf-8").write(text)
PY
fi

say "Installing the dev-delegation-contract skill"
run mkdir -p "$HERMES_HOME/skills/software-development/dev-delegation-contract"
run cp "$REPO_DIR/skills/dev-delegation-contract/SKILL.md" "$HERMES_HOME/skills/software-development/dev-delegation-contract/SKILL.md"

# --- 7. Done ----------------------------------------------------------------
echo
if [[ $DRY_RUN -eq 1 ]]; then
  ok "Dry run finished. Nothing was changed."
  exit 0
fi
hermes delegation config --show 2>/dev/null | head -12 || true
echo
ok "Done. Open a new chat (/new) — the routes apply to new sessions."
echo "   Watch your agents:   python3 $REPO_DIR/tools/agents-watch.py"
echo "   Turn off:            /delegation default     (back on: /delegation model_map)"
echo "   Uninstall:           $REPO_DIR/uninstall.sh"
echo "   Backup:              $BACKUP_DIR"
