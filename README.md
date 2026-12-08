# omarchy-plugins

[![CI](https://github.com/szrenner-mac/omarchy-plugins/actions/workflows/ci.yml/badge.svg)](https://github.com/szrenner-mac/omarchy-plugins/actions/workflows/ci.yml)

A collection of [Omarchy](https://omarchy.org) shell plugins. Omarchy is DHH's Arch Linux and Hyprland setup. Its shell plugins are QML directories with a `manifest.json`, loaded by `omarchy-shell`. This repository follows that contract. It is not affiliated with Omarchy, Basecamp, or plugins.omarchy.org.

Today the collection contains two plugins:

| Directory | Id | Kind | What it does |
| --- | --- | --- | --- |
| [`plugins/bar-label`](plugins/bar-label/) | `zrenner.bar-label` | `bar-widget` | Shows a short text label on the bar. Default text: `label`. Does nothing else. |
| [`plugins/update-health`](plugins/update-health/) | `zrenner.update-health` | `bar-widget` | After `omarchy update`, records a read-only health report and shows ok / warn / broken on the bar. |

`omarchy plugin add` installs a git repository that has `manifest.json` at its root. This repository is a collection, so that command does not install `bar-label`. Use the installer below. Details of the upstream mechanisms are in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Requirements

- bash, jq, tar, sha256sum, and find (GNU coreutils)
- A user account. The installer refuses to run as root and does not call sudo
- Omarchy, only if you want the widget to appear. The installer copies files without it. `--enable` needs the `omarchy` command and a running `omarchy-shell`

The manifest checks match `omarchy plugin validate` from [omacom/omarchy](https://github.com/omacom/omarchy) branch `quattro` as read on 8 December 2026 (`schemaVersion` 1). That tree's `version` file is `4.0.0.alpha`. The manual in the same tree also mentions installs from before 4.6. Treat `schemaVersion` 1 as the line this repo targets.

## Install

```bash
git clone https://github.com/szrenner-mac/omarchy-plugins.git
cd omarchy-plugins
./omarchy-plugins install bar-label
```

From the plugin directory:

```bash
./plugins/bar-label/install.sh
```

Pass `--yes` when stdin is not a terminal (scripts, CI). Without it, the installer asks before it writes and refuses when there is no terminal.

The command copies `plugins/bar-label` to `~/.config/omarchy/plugins/zrenner.bar-label/` and writes a receipt file there. It does not execute the QML. Running it again, with no changes in `plugins/bar-label`, does nothing, including leaving any edits in the installed copy alone.

It does not enable the widget. On Omarchy, read the installed files, then:

```bash
omarchy plugin enable zrenner.bar-label
```

The manifest's `defaultSection` is `right`. To choose a section yourself, pass it to upstream, for example `omarchy plugin enable zrenner.bar-label --section left`.

`./omarchy-plugins install bar-label --enable` calls that enable with no placement flags after a rescan. It needs `omarchy` and `omarchy-shell`. If `~/.config/omarchy/shell.json` already exists, it is copied to `shell.json.bak.<UTC timestamp>` first. If enable fails, the files stay installed and the command exits non-zero.

To change the words on the bar, set `text` on the layout entry (see [`plugins/bar-label/README.md`](plugins/bar-label/README.md)).

## Uninstall

```bash
./omarchy-plugins remove bar-label
```

or `./plugins/bar-label/uninstall.sh`.

This moves `~/.config/omarchy/plugins/zrenner.bar-label` to `~/.config/omarchy/plugins/.zrenner.bar-label.bak.<UTC timestamp>`. It does not delete that backup. It only removes a directory that contains this installer's receipt. A directory you installed with `omarchy plugin add`, or created by hand, is left alone; use `omarchy plugin remove zrenner.bar-label` for those.

Remove does not rewrite `shell.json` itself. If the shell is running it asks the shell to disable the plugin. If it is not, run `omarchy plugin disable zrenner.bar-label` so the bar drops the entry.

A second remove, when the plugin is not installed, succeeds.

## Commands

```bash
./omarchy-plugins list
./omarchy-plugins validate bar-label
./omarchy-plugins validate templates/shell-plugin
./omarchy-plugins install bar-label [--enable] [--replace] [--yes]
./omarchy-plugins remove bar-label [--yes]
```

`--replace` is only for a destination that this installer did not write. An update of a plugin this installer wrote is automatic: the previous directory is moved to a backup, then the new files are copied.

## Update health

```bash
./omarchy-plugins install update-health
```

That copies the plugin and installs a `post-update` hook at `~/.config/omarchy/hooks/post-update.d/zrenner-update-health`. The hook only writes a report. It does not enable the bar widget. On Omarchy:

```bash
omarchy plugin enable zrenner.update-health
```

Details, including what the report contains and the optional Grok summary, are in [`plugins/update-health/README.md`](plugins/update-health/README.md).

## Screenshots

None yet. `bar-label` has not been captured on a running Omarchy desktop. Images can go in [`docs/screenshots`](docs/screenshots/README.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Copy [`templates/shell-plugin`](templates/shell-plugin/) to `plugins/<name>/`, change the placeholder id (`change.me.*` is refused), and open a pull request. The conduct and security notes are [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) and [SECURITY.md](SECURITY.md).

```bash
make check
```

runs shellcheck and the bats tests.

## License

[MIT](LICENSE). Copyright Stefan Zrenner, 2026.
