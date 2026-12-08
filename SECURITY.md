# Security

## Reporting

Please do not file a public issue for a vulnerability. Once this repository is on GitHub, open a private security advisory. Until then, contact Stefan Zrenner privately and wait for a reply before you describe the problem in public.

Include what you ran, what you expected, and what happened. You do not need to write a proof-of-concept exploit.

## What this project runs

`./omarchy-plugins` copies files into `~/.config/omarchy/plugins/<id>/`. It does not execute plugin QML, and it does not call sudo.

Enabling a plugin is different. Omarchy runs third-party shell plugins unsandboxed inside `omarchy-shell`, with the same file and process access as your user. Only enable plugins whose source you have read. `--enable` is off unless you pass it.

A receipt file records which directory this installer wrote. `remove` will not move a plugin directory that lacks that receipt. `--replace` will, and it keeps a backup. Read the prompt.

## Supported versions

| Version | Supported |
| --- | --- |
| 0.1.x | yes |

There are no older releases.
