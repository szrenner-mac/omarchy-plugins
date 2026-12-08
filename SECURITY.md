# Security

## Reporting

Please do not file a public issue for a vulnerability. Open a private security advisory: https://github.com/szrenner-mac/omarchy-plugins/security/advisories/new

Include what you ran, what you expected, and what happened. You do not need to write a proof-of-concept exploit.

## What this project runs

`./omarchy-plugins` copies files into `~/.config/omarchy/plugins/<id>/`. It does not execute plugin QML, and it does not call sudo.

Enabling a plugin is different. Omarchy runs third-party shell plugins unsandboxed inside `omarchy-shell`, with the same file and process access as your user. Only enable plugins whose source you have read. `--enable` is off unless you pass it.

A receipt file records which directory this installer wrote. `remove` will not move a plugin directory that lacks that receipt. `--replace` will, and it keeps a backup. Read the prompt.

## Supported versions

| Version | Supported |
| --- | --- |
| 0.2.x | yes |
| 0.1.x | yes |
