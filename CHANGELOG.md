# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
