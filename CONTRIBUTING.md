# Contributing

Thanks for helping. This project is small on purpose, so a few rules keep it that way.

## New presets

A preset is one file in `presets/`. Please include in your PR:

- which subscriptions you have (e.g. ChatGPT Plus, Claude Max);
- the output of `./install.sh --dry-run --preset yourname`;
- one real routed task per route, with the `route | provider | model` line Hermes printed.

Use model IDs exactly as `hermes model` shows them. Don't add models nobody has tested.

## Code

- `install.sh` / `uninstall.sh`: bash, no dependencies beyond `hermes` and `python3`. Every change
  to the user's config goes through `hermes config set`; never edit `config.yaml` by hand.
- `tools/agents-watch.py`: Python standard library only, read-only database access.
- Run `bash -n install.sh uninstall.sh` and `python3 -m py_compile tools/agents-watch.py` before
  pushing. CI also runs shellcheck.

## Bugs

Open an issue with your Hermes version (`hermes --version`), OS, the command you ran and its output.
Remove anything private first: emails, tokens, chat titles.
