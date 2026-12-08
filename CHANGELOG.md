# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.2] - 2026-12-08

### Changed

- The update-health bar mark is one heartbeat icon, tinted with the theme foreground, warning, or urgent color, plus a count only when something is warn or broken.
- The report popup scrolls inside the bordered card. A short summary (status, counts, versions, and only the warn and broken items) sits above the full report.
- Hyprland versions in the report are just the version number. A version that did not change is written as `unchanged (value)`.

## [0.2.1] - 2026-12-08

### Fixed

- `update-health` follows a plugin directory symlink and checks the target. Package-managed plugins are ok when the manifest is valid, and the report names the owning package from `pacman -Qo` when it can. A directory name that differs from the manifest id is not a failure.
- A clean branch checkout from `omarchy plugin add` is ok, with a note. Only a dirty checkout, or git metadata whose HEAD cannot be resolved, is a warning.
- The first report says `first report, no baseline` for Omarchy, kernel, and Hyprland instead of `unknown ->`.

## [0.2.0] - 2026-12-08

### Added

- `update-health` (`zrenner.update-health`): a post-update hook that writes a markdown and JSON health report, and a bar widget whose popup shows ok / warn / broken counts from the latest report.
- Optional `update-health summarize`, off unless `XAI_API_KEY` is set, which sends only the report markdown to the xAI chat completions API.
- Installer support for `plugins/<name>/hooks/<event>/<file>`, copied into `~/.config/omarchy/hooks/<event>.d/` with the same backup rules as plugin directories.

## [0.1.0] - 2026-12-08

### Added

- Collection layout for Omarchy shell plugins (`plugins/<name>/` with an upstream-style `manifest.json`).
- `./omarchy-plugins` to validate, install, and remove one named plugin. Install copies files, writes a receipt, and backs up anything it replaces. It does not enable the plugin unless `--enable` is passed, and it does not run plugin code.
- Example plugin `bar-label` (`zrenner.bar-label`), a bar widget that shows a short text label.
- `templates/shell-plugin` for new plugins.
- Shellcheck and bats checks, and a GitHub Actions workflow that runs them.
- Notes on Omarchy's real extension points in `docs/ARCHITECTURE.md`.
