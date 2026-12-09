<div align="center">

# hermes-multimodel-routing

**Make your Hermes agent a team lead instead of a one-person shop.**

Your ChatGPT and Claude subscriptions, working together in every chat:
a cheap model takes the chores, a solid model writes the code, a top model steps in for the hard parts.
One command to install, one command to undo.

[![Hermes](https://img.shields.io/badge/Hermes_Agent-%E2%89%A5%200.22.5-7c3aed)](https://hermes-agent.nousresearch.com/)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![CI](https://github.com/gptechunion/hermes-multimodel-routing/actions/workflows/ci.yml/badge.svg)](https://github.com/gptechunion/hermes-multimodel-routing/actions/workflows/ci.yml)

English · [Русский](README.ru.md)

<img src="assets/viewer.png" alt="Live view of which model did what" width="760">

</div>

---

## Why

Out of the box, every Hermes chat runs on the one model you picked. Ask it to look up a
file name and it burns the same expensive tokens as when it designs your database.
Your weekly limits melt, and the subscription you pay for on the side sits idle.

Hermes can already do better. It just doesn't ship that way. This project switches it on:

- **The main model plans and delegates.** It splits the work and keeps the big picture.
- **Each subtask goes to the model that fits it.** Chores go to the cheap one, clear code to the
  workhorse, architecture and nasty bugs to the expert.
- **You can see who did what.** A small live viewer shows every subagent, its model, time and tokens.

No new service, no API keys, no proxy. It's built on Hermes' own official
[`advanced-delegation`](https://hermes-agent.nousresearch.com/docs/user-guide/features/delegation)
plugin, plus a tuned set of routes and some working rules for the main model.

## How it works

```mermaid
flowchart LR
    U([You]) --> M["Main model<br/>GPT-6.2 Sol<br/><i>plans, delegates, checks</i>"]
    M -->|"routine:<br/>lookups, summaries"| F["fast<br/>GPT-6 Luna · low"]
    M -->|"clear spec:<br/>build, review"| D["dev<br/>GPT-6.2 Sol · medium"]
    M -->|"hard stuff:<br/>architecture, debugging"| P["deep<br/>Claude Opus 5.5 · medium"]
    F & D & P --> M
```

The main model only ever sees route **names and one-line descriptions**: `fast`, `dev`, `deep`.
It picks one per subtask. Providers, models and keys stay in your config.

**There's no default route on purpose.** If the main model doesn't name a route, it does the
work itself. Vague tasks never get dumped on the cheapest model.

### From a real run

One test chat, three subtasks, one route each:

| Subtask | Route | Ran on | Time | Result |
|---|---|---|---|---|
| Classify three words | `fast` | openai-codex / gpt-6-luna | 3.7 s | correct |
| Write `clamp()` + 3 pytest tests | `dev` | openai-codex / gpt-6.2-sol | 41.6 s | `3 passed` |
| Design a safe payment retry | `deep` | anthropic / claude-opus-5-5 | 10.8 s | done |

## Quick start

You need Hermes Agent **0.22.5 or newer** with at least a ChatGPT subscription connected
(`hermes auth add openai-codex`). For the `balanced` preset, connect Claude too: log in to
Claude Code, or run `hermes auth add anthropic`.

```bash
git clone https://github.com/gptechunion/hermes-multimodel-routing
cd hermes-multimodel-routing
./install.sh --dry-run --all   # see exactly what will change
./install.sh --all             # do it
```

Then open a new chat (`/new`) and give it something real. Plain questions stay on one model.
That's the point. When you want subagents for sure, say *"split this into subtasks"*.

**Windows:** run the installer from Git Bash (the shell Hermes itself uses on Windows), not from
PowerShell or `cmd`. Nothing else to do — the scripts hand native `C:/...` paths to `python3` and
`hermes`, and they find a Windows Hermes home in `%LOCALAPPDATA%\hermes` on their own.

## What the installer does

1. Checks your Hermes version and which subscriptions are connected.
2. Backs up `config.yaml` and `SOUL.md` to `~/.hermes/backups/multimodel-routing-<time>/`.
3. Installs and enables the official `advanced-delegation` plugin.
4. Writes the routes, plus safe limits: 2 subagents at a time, no nested delegation,
   40 tool turns per subagent.
5. Adds a short block of routing rules to `SOUL.md` (between markers, so it can be removed cleanly).
6. Installs the `dev-delegation-contract` skill: specs, tests and independent review for real dev work.

Optional, with flags:

| Flag | What it changes |
|---|---|
| `--set-main` | Makes the preset's main model the default for new chats |
| `--with-fallback` | If the main model hits its limit, Hermes switches to the fallback (Claude Sonnet 5.5) |
| `--with-aux` | Context compression and chat titles run on the cheap model |
| `--all` | All three |
| `--preset NAME` | Pick a preset from [`presets/`](presets) |
| `--max-children N`, `--max-iterations N` | Tune the limits |

The installer is idempotent. Run it again and you get the same result, not a duplicate.

## Presets

| Preset | Main | fast | dev | deep | Needs |
|---|---|---|---|---|---|
| **balanced** *(default)* | GPT-6.2 Sol | GPT-6 Luna | GPT-6.2 Sol | Claude Opus 5.5 | ChatGPT + Claude |
| **chatgpt-only** | GPT-6.2 Sol | GPT-6 Luna | GPT-6.2 Sol | GPT-6.2 Sol (high effort) | ChatGPT |

Why this split: the main model holds the whole conversation, so it burns the most tokens. Putting
it on ChatGPT and calling Claude only for the hard parts keeps both subscriptions going longer.
Fable-class models and `/fast` mode roughly double the cost per token, so the presets don't use them.

Your own preset is one JSON file. Copy `presets/balanced.json`, change the models, then run
`./install.sh --preset yourname`. Use model IDs exactly as `hermes model` lists them.

## Watch your agents

```bash
python3 tools/agents-watch.py            # recent chats and their subagents
python3 tools/agents-watch.py --watch    # live, in the terminal
python3 tools/agents-watch.py --serve    # live page at http://127.0.0.1:8765
python3 tools/agents-watch.py --demo     # sample data, no Hermes needed
```

```
14:21  Ship v2 of the billing service  main: gpt-6.2-sol
  ├─ [fast] gpt-6-luna           done           4s     7.0k tok  openai-codex
  ├─ [deep] claude-opus-5-5      done       4m 10s    58.0k tok  anthropic
  ├─ [dev]  gpt-6.2-sol          done       2m 00s    33.0k tok  openai-codex
  └─ [dev]  gpt-6.2-sol          running    1m 30s    21.0k tok  openai-codex
```

Read-only. The viewer opens `~/.hermes/state.db` in SQLite read-only mode, listens only on
`127.0.0.1`, and has no dependencies beyond Python's standard library.

## On, off, undo

| What | How |
|---|---|
| Turn routing off | `/delegation default` in a chat (next chat), or add `--now` for this one |
| Turn it back on | `/delegation model_map` |
| Remove rules + skill, keep routes | `./uninstall.sh` |
| Restore everything as it was | `./uninstall.sh --restore ~/.hermes/backups/multimodel-routing-<time>` |

## FAQ

**Will this cost me money?** Not by itself. Every route runs on a subscription you've
already connected. Overage is set in your ChatGPT and Claude account settings, not in Hermes.
If you never want to pay extra, check that "extra usage" is off for Claude.

**Why didn't my chat use any subagents?** The main model decides when splitting is worth it, and
for a short question it usually isn't. Ask for it directly: *"split this into subtasks"*.

**I picked a model in the chat picker. Does that break routing?** No. The model you pick becomes
the main model. Routes still apply to subagents. A small model is just a weaker team lead.

**Is the Claude subscription allowed here?** Hermes connects to it the same way it always does,
through the Claude Code login or `hermes auth`. This project doesn't touch credentials at all.

**Model IDs differ on my account.** Run `hermes model` to see your IDs, then edit the preset.
Anything your account can't reach is reported as an error for that one subtask. Hermes never
swaps it silently.

**Does it work with profiles?** Yes. Set `HERMES_HOME=~/.hermes/profiles/<name>` before running
the installer.

## Tested on

Hermes Agent 0.23.6 on macOS, `advanced-delegation` 1.2.0, ChatGPT Plus and Claude Pro.
Tested end to end in a throwaway profile: install, rerun, a live routed task, uninstall, restore.

Also tested on Windows 10 with Hermes Agent 0.23.1 in Git Bash: install, dry run, and one live
task per route (`fast` → gpt-6-luna, `dev` → gpt-6.2-sol, `deep` → claude-opus-5-5), plus the
viewer.

If it works for you on Linux, WSL or another setup, please open an issue and say so.

## Roadmap

- [ ] A Claude-first preset (needs volunteers with Haiku/Sonnet on Pro to confirm IDs)
- [ ] Per-route stats in the viewer: success rate and tokens per route over a week
- [ ] One-click install from the Hermes plugin catalog

## Contributing

Issues and PRs are welcome, especially new presets with a short note on what you tested.
See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). Not affiliated with Nous Research, OpenAI or Anthropic. "Hermes", "ChatGPT" and
"Claude" belong to their owners.
