# Contributing

Thanks for looking. This repository is a collection of Omarchy shell plugins plus an installer that copies them into the directory Omarchy already scans. Please keep it that way.

## Ground rules

- A plugin is `plugins/<name>/` with `manifest.json` at the top of that directory, the QML (or other entry file) the manifest names, `README.md`, `install.sh`, and `uninstall.sh`.
- `install.sh` and `uninstall.sh` should keep calling `./omarchy-plugins`. Do not grow a second copy of the install logic, and do not call sudo.
- The manifest has to pass the same rules as `omarchy plugin validate`: `schemaVersion` 1 as a number, a non-reserved id, relative entry points that exist, no symlinks. `./omarchy-plugins validate <name>` runs those checks.
- Do not start an id with `omarchy.` or `change.me.`. The first is reserved upstream. The installer refuses the second.
- `moduleName` on a bar widget should be the manifest id.
- Do not claim in the README that a plugin does something the code does not do. If a behavior depends on a running Omarchy shell and CI cannot show it, say that.
- New plugins need a row in the root README table and a line in `CHANGELOG.md`.

`templates/shell-plugin/` is the directory to copy. Its scripts refuse to run until the copy lives under `plugins/`.

## Checks

From a clean Ubuntu-like machine, with `shellcheck`, `bats`, and `jq` installed:

```bash
make check
```

That is shellcheck on the installer, the validator, and the plugin scripts, then `bats tests`.

`OMARCHY_CONFIG_DIR` and `OMARCHY_PLUGINS_ROOT` exist so tests can point at a temporary home and a fixture collection. Leave them unset when you are installing for yourself.

## Pull requests

- One plugin, or one installer change, per pull request when you can.
- Say which Omarchy extension point the change uses (shell plugin manifest, hook, menu JSONC, theme, dotfile). If it needs a mechanism Omarchy does not have, do not invent one; describe the gap in the pull request instead.
- Fill in the pull request template, including how you ran `make check`.

## Reporting problems

Use the bug report template for installer or plugin defects. Security reports go through [SECURITY.md](SECURITY.md), not a public issue.

Behave the way [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) describes.
