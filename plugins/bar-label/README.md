# bar-label

A bar widget for the Omarchy shell. It shows a short string on the bar. The default text is `label`. It does not run a command, open a window, or read the network.

Omarchy loads `BarWidget.qml` because `manifest.json` declares `kinds: ["bar-widget"]` and `entryPoints.barWidget`. The widget reads its `text` and `tooltip` values from the shell.json layout entry through `BarWidget.setting()`. When `text` is absent, the label is `label`.

This directory is one plugin inside the collection. `omarchy plugin add` expects a git repository with `manifest.json` at the repository root, so install it with the collection installer, which copies this directory to `~/.config/omarchy/plugins/zrenner.bar-label/`.

## Install

From the collection root:

```bash
./omarchy-plugins install bar-label
```

Or:

```bash
./plugins/bar-label/install.sh
```

The copy does not enable the widget. On a machine running Omarchy, review the installed files, then:

```bash
omarchy plugin enable zrenner.bar-label
```

`defaultSection` is `right`, so an enable with no placement flag lands it on the right of the bar. To put it somewhere else:

```bash
omarchy plugin enable zrenner.bar-label --section left
```

`./omarchy-plugins install bar-label --enable` does that enable step only when `omarchy` and `omarchy-shell` are on `PATH` and the shell accepts a rescan. It backs up `~/.config/omarchy/shell.json` first when that file already exists.

## Change the text

`omarchy plugin enable` writes a layout entry. Settings live on that entry, not under a `config` object. After it is on the bar, the entry can carry:

```json
{ "id": "zrenner.bar-label", "text": "focus", "tooltip": "Current focus" }
```

Edit `~/.config/omarchy/shell.json`. Upstream's `omarchy bar` command can also set an inline widget option; this repository does not wrap that command, and this plugin does not edit `shell.json` itself.

The manifest also sets `barWidget.defaults.text` and a `schema` entry for `text`, matching the manifest example in Omarchy's shell docs. This repository does not check whether a given Omarchy build draws a settings form from `schema`.

## Remove

```bash
./omarchy-plugins remove bar-label
```

That moves `~/.config/omarchy/plugins/zrenner.bar-label` to a timestamped backup next to it. It does not delete the backup, and it does not rewrite `shell.json` by hand. When `omarchy-shell` is running it asks the shell to disable the plugin. If the shell is not running, disable it later:

```bash
omarchy plugin disable zrenner.bar-label
```
