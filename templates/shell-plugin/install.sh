#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
name=$(basename -- "$here")
script_root=$(cd "$here/../.." && pwd)

if [[ ! -d $script_root/plugins/$name ]]; then
  echo "omarchy-plugins: '$name' is a template. Copy it to plugins/<name>/, change the manifest id, then run ./omarchy-plugins install <name>." >&2
  exit 1
fi

exec "$script_root/omarchy-plugins" install "$name" "$@"
