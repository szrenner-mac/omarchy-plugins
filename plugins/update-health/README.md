# Update health

After `omarchy update`, this plugin writes a report of what changed and whether installed shell plugins still look loadable. A bar widget then shows **ok / warn / broken** counts and opens a panel with the latest report.

Id: `zrenner.update-health`.

It is read-only. It does not install or remove packages, does not disable plugins, and does not call sudo. The panel only **suggests** commands.

## What gets recorded

The hook is a normal Omarchy post-update hook. `omarchy update` runs `omarchy-hook post-update` after system package upgrades, migrations, and service restarts, and **before** AUR builds (`omarchy-update-aur-pkgs`) and the boot check. That order is from `bin/omarchy-update` on [omacom/omarchy](https://github.com/omacom/omarchy) branch `quattro` (8 December 2026). AUR upgrades from the same update are not in the pacman log yet. Run `update-health record` after the update finishes, or wait for the next report, to include them.

Each report compares the current machine with the previous report when one exists.

| Field | How it is read |
| --- | --- |
| Omarchy version | `omarchy-version`, then `omarchy version`. On a dev checkout that command prints `dev (<short hash>)`. |
| Changelog | `git log` between the previous report's checkout hash and the current one, only when `OMARCHY_PATH` is a git checkout (not `/usr/share/omarchy`). A package install has no commit log; the pacman line for `omarchy` is the version change. Up to 30 commits. |
| Packages | `[ALPM] upgraded`, `downgraded`, `installed`, and `removed` lines in the pacman log. With a previous report, lines after that report's time. Otherwise, the last 15 minutes of the newest line. Names listed by `pacman -Qqm` are marked `aur`; the rest are `pacman`. Capped at 400 lines. |
| Kernel | `uname -r` |
| Hyprland | the first line of `hyprctl version` |
| Shell plugins | each directory in `~/.config/omarchy/plugins`. The manifest id is what counts; the directory name may differ. A symlink is resolved and the target is checked: missing target or an invalid manifest is broken, and a valid one is `package-managed` (owning package from `pacman -Qo` when that names one). Schema version must be the JSON number 1 and the entry file must exist. A branch checkout from `omarchy plugin add` is recorded as unpinned and still counts as ok. A dirty checkout, or git metadata whose HEAD cannot be resolved, is a warning. |
| Load errors | `journalctl -t omarchy-shell` (the shell is started with `systemd-cat -t omarchy-shell`). `omarchy plugin list` does not include load errors. The shell `console.warn`s `Plugin widget <id> failed: ...` from `shell/shell.qml`. `PluginRegistry:` warnings are notes. If journalctl cannot read the log, the report says so and does not retry with sudo. |
| Failed user units | `systemctl --user --failed`. Units whose names contain `omarchy` or `hyprland` count as broken. Others count as warnings. |

Missing tools are listed under notes. They do not abort the report.

### Counts

- **broken**: a plugin whose target is missing, whose manifest is invalid, or which has a shell load error, plus a failed user unit named like omarchy or hyprland
- **warn**: a dirty git checkout, a checkout whose HEAD cannot be resolved, any other failed user unit, and each note about a check that could not be run
- **ok**: a plugin that validates and has no load error, including a package-managed symlink and a clean branch checkout

The first report has no earlier snapshot. Version lines say `first report, no baseline` instead of `unknown ->`. That is not a warning.

Status is broken if any item is broken, otherwise warn if any item is a warning, otherwise ok.

## Reports

Written under `${XDG_STATE_HOME:-~/.local/state}/omarchy-plugins/update-health/`:

- `reports/<timestamp>.md` and `.json`
- `latest.md` and `latest.json`
- `summaries/<timestamp>.md` only after you ask for a Grok summary

The directory is mode `0700` and the files are mode `0600`. The last 20 reports are kept. Set `UPDATE_HEALTH_KEEP` to another positive integer.

## Install

From the collection root:

```bash
./omarchy-plugins install update-health
```

This copies the plugin to `~/.config/omarchy/plugins/zrenner.update-health/` and the hook to `~/.config/omarchy/hooks/post-update.d/zrenner-update-health` (same directory and `0755` mode as `omarchy hook install post-update`). It does not run the hook and does not enable the widget.

```bash
omarchy plugin enable zrenner.update-health
```

The widget's `defaultSection` is `right`. Click it to open the panel. `omarchy-shell shell summon zrenner.update-health` calls the widget's `open()` / `close()`, which is how Omarchy summons a bar widget that implements those functions.

You can record without waiting for an update:

```bash
~/.config/omarchy/plugins/zrenner.update-health/bin/update-health record
~/.config/omarchy/plugins/zrenner.update-health/bin/update-health status
```

## Panel

The bar mark is one nerd-font heartbeat at the bar's icon size. It uses the theme foreground when the report is ok, `Color.warning` when the worst item is a warning, and the bar's urgent color when anything is broken. A single count is drawn beside it only when that count is above zero. The tooltip and the popup carry the full counts.

The popup is a `PopupCard`. Its text scrolls inside a clipped box no taller than about 70% of the screen, with the border around that box. The top of the scroll is the status, the counts, the version lines, and only the warn and broken items. The full report markdown follows. Buttons open the markdown file and, when `XAI_API_KEY` is set, ask for the Grok summary.

Suggested commands, printed in the report and not executed:

```bash
omarchy plugin disable <id>
omarchy plugin remove <id>
omarchy snapshot list
omarchy snapshot boot <number>
omarchy snapshot restore <number>
```

`omarchy snapshot boot` and `omarchy snapshot restore` ask for privileges themselves. This plugin never runs them.

## Summarize with Grok

Off unless you export `XAI_API_KEY` yourself. `record` never calls the API. The panel button and `update-health summarize` do, and only then.

The request is `POST` to `https://api.x.ai/v1/chat/completions` (override with `UPDATE_HEALTH_XAI_URL`). The body is only:

```json
{
  "model": "grok-4",
  "messages": [
    {
      "role": "system",
      "content": "Summarize this Omarchy update health report in plain language. Only use facts from the report. Do not invent commands, package versions, or plugin ids. Do not suggest running sudo. If the report lists suggested commands, you may repeat those commands and no others."
    },
    {
      "role": "user",
      "content": "<the latest report markdown>"
    }
  ]
}
```

`model` defaults to `grok-4` (`UPDATE_HEALTH_XAI_MODEL` overrides it). The user message is the report file and nothing else. If the report is longer than 100000 characters, it is cut and a final line `[truncated to 100000 characters]` is added. The API key is sent only as the `Authorization: Bearer` header. It is not written into the report, the summary file, or the JSON body. The summary is saved under `summaries/` and printed to stdout.

## Remove

```bash
./omarchy-plugins remove update-health
```

That moves the plugin directory and the hook aside to timestamped backups when the hook still has the line `# omarchy-plugins-hook: zrenner.update-health`. A hook you replaced and stripped that line from is left in place. Reports under `~/.local/state` are not deleted.

## Not verified on a desktop

CI checks the collector, the pacman parser, manifest checks, report files, the Grok request body (with a fake curl), and hook install/remove. It does not start `omarchy-shell`, so the QML popup has not been shown on a real bar.
