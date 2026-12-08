# Plugins

Each subdirectory here is one Omarchy **shell plugin**: a `manifest.json` plus the QML entry point it names. That is the same shape `omarchy plugin validate` checks for a plugin that lives at `~/.config/omarchy/plugins/<id>/`.

The collection repository is not itself a plugin. `omarchy plugin add <this-repo>` clones the whole repository and looks for `manifest.json` at the root, which is not how this tree is laid out. Use `./omarchy-plugins install <name>` from the repository root.

| Directory | Manifest id | Kind |
| --- | --- | --- |
| `bar-label` | `zrenner.bar-label` | `bar-widget` |
| `update-health` | `zrenner.update-health` | `bar-widget`, plus a `post-update` hook |

`templates/shell-plugin` is a copy-me starting point. It is not listed here and the installer will not install its placeholder id.
