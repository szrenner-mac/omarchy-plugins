# Architecture

This collection follows Omarchy's existing extension points. It does not define a second plugin runtime.

**Rechecked 8 December 2026 against [omacom/omarchy](https://github.com/omacom/omarchy) branch `quattro`.** The upstream repository moved from `basecamp/omarchy` to `omacom/omarchy`. The notes below from the earlier read still match that branch except where this section says otherwise. The `version` file on `quattro` is still `4.0.0.alpha`.

What that recheck changed for this collection:

- `omarchy update` runs `omarchy-hook post-update` after system packages, migrations, and service restarts, and before `omarchy-update-aur-pkgs`. `update-health` records that timing instead of pretending the hook sees AUR builds from the same update.
- There is still no pre-update hook. The before-state is the previous report, plus old and new versions on pacman log lines.
- `omarchy plugin list --json` is `shell listPlugins`. The objects have `id`, `name`, `kinds`, `enabled`, `active`, `canDisable`, `firstParty`, and `clonedFrom`. They do not include load errors. Load failures are `console.warn("Plugin widget <id> failed: ...")` in `shell/shell.qml`, and the shell is started with `systemd-cat -t omarchy-shell`, so `journalctl -t omarchy-shell` is the log.
- A bar widget that implements `open`, `close`, and `opened` is summoned as its own panel (`isBarWidgetPanelPlugin`). Adding a separate `panel` kind switches summon onto the panel loader instead. `update-health` stays a `bar-widget` and uses `PopupCard` from `qs.Ui`.
- Rollback commands that exist: `omarchy snapshot list`, `omarchy snapshot boot <number>`, `omarchy snapshot restore <number>`. They are suggestions in the report only.
- User themes, menu JSONC, Hyprland overrides, and inline bar modules are unchanged and still not installed by this collection.

The earlier research, from the default branch of `basecamp/omarchy` on the same day, follows.

The tree's `version` file contains `4.0.0.alpha`. The same tree's manual (`manual/44-dotfiles.md`) mentions editor defaults changing for installs "before 4.6". Those two facts are both in that tree. Compatibility in this repository is the shell-plugin contract (`schemaVersion` 1), not a guess at a single marketing version.

Upstream documents also link to `github.com/omacom/omarchy`. The files cited here were read from `github.com/basecamp/omarchy`.

## What Omarchy calls a plugin

A third-party shell plugin is a directory, normally a git checkout, with `manifest.json` at its root. `omarchy plugin add <git-url>` clones that URL into `~/.config/omarchy/plugins/<id>/`, runs `omarchy plugin validate`, and does not execute anything from the plugin. The plugin stays disabled unless you pass `--enable` or confirm the enable prompt. Enabling runs the plugin, unsandboxed, inside the long-lived `omarchy-shell` process (Quickshell).

Documented in:

- `manual/46-shell-plugins.md`
- `docs/omarchy-shell.md`
- `bin/omarchy-plugin-add`
- `bin/omarchy-plugin-validate`
- `bin/omarchy-plugin-remove`
- `shell/plugins/README.md`

`omarchy plugin add` accepts a git URL only. It cannot install one subdirectory of a monorepo. Hand install, which the shell docs still describe, is: put the directory at `~/.config/omarchy/plugins/<id>/`, then `omarchy-shell shell rescanPlugins`, then `omarchy plugin enable <id>`.

`omarchy plugin remove` deletes a git checkout, unlinks a symlink, and **moves** any other directory to `~/.config/omarchy/plugins/.<id>.bak.<timestamp>` rather than deleting it.

### Manifest contract

`bin/omarchy-plugin-validate` is the check this collection copies into `lib/validate-plugin.sh`:

- `schemaVersion` is the JSON number `1`, not the string `"1"`.
- Required keys: `id`, `name`, `version`, `kinds`, `entryPoints`.
- `id` matches `^[A-Za-z0-9][A-Za-z0-9._-]*$`, contains no `..`, and does not start with `omarchy.` (that prefix is reserved for built-ins).
- `kinds` is a non-empty array. A kind that the shell knows how to load must have a matching entry point:

  | Kind | Entry point key |
  | --- | --- |
  | `bar` | `entryPoints.bar` |
  | `bar-widget` | `entryPoints.barWidget` |
  | `menu` | `entryPoints.menu` |
  | `overlay` | `entryPoints.overlay` |
  | `panel` | `entryPoints.panel` |
  | `service` | `entryPoints.service` |

- Each entry point is a relative path with no `..`, and the file exists.
- `barWidget.defaultSection`, when set, is `left`, `centerBegin`, `center`, `centerEnd`, `tray`, or `right`. Omarchy treats a manifest `center` as `centerEnd` so a new widget does not push the clock off center. Omitted sections default to `centerEnd`.
- No symlinks anywhere in the plugin directory, except inside `.git`, which is not loaded.

Entry points are QML items. A bar widget extends `BarWidget` from `qs.Ui` (`shell/Ui/BarWidget.qml`). The host sets `bar`, `settings`, `fixedEdge`, and related properties. `setting(name, fallback)` reads the inline `shell.json` layout entry. `WidgetButton` (`shell/Ui/WidgetButton.qml`) is the text/icon control built-in widgets use.

Third-party plugins get a narrower API than built-ins: no direct access to authentication services. They still share the shell's QML scene and the user account. This collection does not try to sandbox them further. The installer never runs them.

Enabled state for a third-party plugin is "present in `~/.config/omarchy/shell.json`": a `bar.layout` entry, a `plugins[]` entry, or `bar.id`. There is no deep merge. Once the user has a `shell.json`, that file is canonical.

The public catalog is [plugins.omarchy.org](https://plugins.omarchy.org). Listing there is separate from this repository.

## Other extension points

These are real Omarchy mechanisms. `update-health` uses the post-update hook. Menu rows, themes, Hyprland overrides, and inline bar modules are not installed by anything in this collection. A later plugin can use them by writing the files Omarchy already reads.

### Hooks

`omarchy hook install <event> <file>` copies a script into `~/.config/omarchy/hooks/<event>.d/` and marks it executable (`bin/omarchy-hook-install`). Every file in that directory that does not end in `.sample` runs with bash as the user. Events, from `manual/44-dotfiles.md` and the sample scripts under `config/omarchy/hooks/`:

| Event | When |
| --- | --- |
| `post-boot` | After the desktop has started |
| `post-update` | Near the end of `omarchy update` |
| `pre-refresh-pacman` | After package config is re-synced, before the package transaction |
| `theme-set` | After a theme change; theme name in `$1` |
| `font-set` | After a font change; font name in `$1` |
| `battery-low` | Battery is low; percentage in `$1` |

`omarchy update` keeps its sudo timestamp fresh across the post-update hook (`bin/omarchy-update` on `quattro`). `update-health` installs a post-update hook and does not use that authorization. No script in this repository calls sudo.

### Menu rows

User rows overlay the shipped menu through `~/.config/omarchy/extensions/omarchy-menu.jsonc` (`docs/menu.md`, `config/omarchy/extensions/omarchy-menu.jsonc`, `manual/44-dotfiles.md`). Keys are dotted ids (`personal.notes` is a child of `personal`). An `action` is a shell command the menu runs detached. Reusing a shipped id overrides only the fields you set. The file is JSON with whole-line `//` comments. A parse failure drops every user entry and leaves the shipped menu. Providers (`apps`, `fonts`, and the others named in the docs) are defined by the shell; an extension can point at one and cannot declare a new one.

### Themes

User themes live in `~/.config/omarchy/themes/<name>/` and are activated with `omarchy-theme-set` (`docs/theming.md`). A theme normally has `colors.toml`. First-party themes ship under `/usr/share/omarchy/themes/<name>/`. Templates in `default/themed/*.tpl` generate app configs; a hand-written file in the theme wins over a generated one. User templates in `~/.config/omarchy/themed/*.tpl` are processed before built-in templates. After activation, Omarchy runs the `theme-set` hook.

### Hyprland and other dotfiles

User config is `~/.config`, not `/usr/share/omarchy` (`manual/44-dotfiles.md`). Hyprland overrides that Omarchy loads on top of its defaults:

| File | Role |
| --- | --- |
| `~/.config/hypr/hyprland.lua` | Main config |
| `~/.config/hypr/bindings.lua` | Keybindings (`o.bind`, `o.rebind`) |
| `~/.config/hypr/monitors.lua` | Monitors |
| `~/.config/hypr/input.lua` | Keyboard, mouse, trackpad |
| `~/.config/hypr/looknfeel.lua` | Gaps, borders, animations |
| `~/.config/hypr/autostart.lua` | Session processes (`o.launch_on_start`) |

`~/.config/omarchy/shell.json` is the shell: bar, widgets, idle timings. `~/.config/uwsm/env.d/` holds session environment variables and is read before the desktop starts. `~/.bashrc` holds shell aliases and functions.

### Inline bar modules

`docs/omarchy-shell.md` also allows a one-off bar entry that is not a plugin directory:

```json
{ "id": "vpn", "type": "command", "exec": "~/.config/omarchy/bar/scripts/vpn-status", "interval": 5 }
```

A custom QML module is `{ "id": "gpu", "type": "qml" }` with a file at `~/.config/omarchy/bar/modules/gpu.qml`. These edit `shell.json`. This installer does not write that file except by calling `omarchy plugin enable`, which does.

## How this repository maps onto that

```
plugins/<name>/manifest.json    Omarchy shell-plugin manifest
plugins/<name>/*.qml            entry point named by the manifest
plugins/<name>/hooks/<event>/   scripts copied into ~/.config/omarchy/hooks/<event>.d/
plugins/<name>/install.sh       calls ./omarchy-plugins install <name>
plugins/<name>/uninstall.sh     calls ./omarchy-plugins remove <name>
templates/shell-plugin/         copy-me plugin; id prefix change.me. is refused
./omarchy-plugins               copies, backs up, removes; does not execute QML
lib/validate-plugin.sh          same checks as omarchy plugin validate
```

A hook script must contain the line `# omarchy-plugins-hook: <manifest id>`. Install copies it the way `omarchy hook install` does (`cp` plus mode `0755`) and backs up an existing file first. Remove moves that file aside only while the marker is still there. The installer does not run the hook.

`./omarchy-plugins install <name>`:

1. Validates `plugins/<name>` with the rules above.
2. Refuses an id that starts with `change.me.` so the template cannot be installed by accident.
3. Copies the directory to `~/.config/omarchy/plugins/<id>/`. The copy excludes symlinks because validation already rejected them.
4. Writes `.omarchy-plugins-receipt.json` in the installed copy (installer name, collection directory, id, sha256 of the source files, UTC time). The shell does not load that file; it only loads entry points from the manifest.
5. If that id is already installed with the same receipt hash, it does nothing. Local edits in the installed copy are left alone until the source hash changes.
6. If the source hash changed and the receipt is ours, it moves the old directory to `~/.config/omarchy/plugins/.<id>.bak.<UTC timestamp>` and installs the new tree.
7. If the destination exists and has no receipt, it stops, unless `--replace`, which moves that directory aside the same way. It never replaces a symlink.
8. It does not enable the plugin unless `--enable`. `--enable` requires `omarchy` and a successful `omarchy-shell shell rescanPlugins`, backs up an existing `shell.json` to `shell.json.bak.<timestamp>`, then runs `omarchy plugin enable <id>` with no extra arguments. That upstream command has no `--yes` flag; this installer does not invent placement flags.
9. Without `--enable`, a rescan is attempted when `omarchy-shell` exists and a failure is only a warning. The files are still installed.
10. Without `--yes`, any step that would change files refuses to continue when stdin or stdout is not a terminal. A no-op install does not ask.

`./omarchy-plugins remove <name>` moves a directory that carries our receipt to the same style of backup. It does not remove a directory it did not write. When `omarchy-shell` is on `PATH` it calls `omarchy-shell shell setPluginEnabled <id> false`, which is what `omarchy-plugin-remove` does for an enabled plugin. It does not parse or rewrite `shell.json` itself.

The installer refuses to run as root. It does not call sudo. Plugin code runs only if a person enables it in Omarchy afterwards.

`OMARCHY_CONFIG_DIR` overrides `~/.config/omarchy` (tests and non-default homes). `OMARCHY_PLUGINS_ROOT` overrides where `plugins/` is read from. Leave both unset for normal use. They are not a plugin API.

## What the example plugin uses

`plugins/bar-label` is a `bar-widget`. `BarWidget.qml` extends `BarWidget`, shows `setting("text", "label")` through `WidgetButton`, and sets `pressable: false`. `moduleName` is `zrenner.bar-label`, the manifest id. `defaultSection` is `right`.

CI checks the manifest rules, the copy, the backup, and the refusal paths. CI does not start `omarchy-shell`, so it does not prove the QML paints on a bar. The QML only uses types and properties present in `shell/Ui/BarWidget.qml` and `shell/Ui/WidgetButton.qml` in the tree read on 8 December 2026.

## Decisions still open

- Which plugins should land next: more bar widgets, a menu JSONC fragment, a theme, a hook, or something else.
- Whether each plugin should also be published as its own git repository so `omarchy plugin add` and plugins.omarchy.org can carry it. This monorepo cannot be that URL.
- The id prefix (`zrenner.` versus a project name).
- Which Omarchy channel to treat as the support line once `version` and the manual's "4.6" wording are reconciled upstream.
- The public git remote is https://github.com/szrenner-mac/omarchy-plugins. The project was created first as a private Origin repository.
