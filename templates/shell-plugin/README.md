# Shell plugin template

Copy this directory to `plugins/<name>/` and edit it before installing. The installer refuses the placeholder id `change.me.template`.

```bash
cp -a templates/shell-plugin plugins/my-widget
```

Then change, in both `manifest.json` and `BarWidget.qml`:

- `id` and `moduleName` — the same id, not under the reserved `omarchy.*` prefix
- `name`, `description`, `author`, and `version`
- the text the widget shows

`install.sh` and `uninstall.sh` take the plugin name from the directory name. After the copy they call `./omarchy-plugins install <name>` and `remove <name>`. Run `./omarchy-plugins validate <name>` before opening a pull request.

This template is a `bar-widget` because that is the smallest Omarchy shell plugin kind: one QML `Item` the bar can place. Other kinds (`panel`, `overlay`, `menu`, `service`, `bar`) use the same `manifest.json` shape with a different `kinds` entry and a matching `entryPoints` key. See `docs/ARCHITECTURE.md`.

Do not add symlinks inside the plugin directory. `omarchy plugin validate` rejects them, and so does `./omarchy-plugins validate`.
