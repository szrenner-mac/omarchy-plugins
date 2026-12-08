# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Copy plugins/<name>/hooks/<event>/<file> into
# ~/.config/omarchy/hooks/<event>.d/<file>, which is where `omarchy hook install`
# and `omarchy-hook` look. Files must carry a marker line naming the plugin id.

hook_marker() {
  printf '%s\n' "# omarchy-plugins-hook: $1"
}

valid_hook_event() {
  local event=$1
  [[ -n $event && $event != */* && $event != "." && $event != ".." && $event != .* ]]
}

valid_hook_name() {
  local name=$1
  [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && $name != *..* ]]
}

plugin_hook_sources() {
  local src=$1
  local event_dir event script
  [[ -d $src/hooks ]] || return 0
  for event_dir in "$src/hooks"/*; do
    [[ -d $event_dir ]] || continue
    event=$(basename -- "$event_dir")
    valid_hook_event "$event" || fail "invalid hook event '$event'"
    for script in "$event_dir"/*; do
      [[ -e $script ]] || continue
      [[ -L $script ]] && fail "hook scripts cannot be symlinks: $script"
      [[ -f $script ]] || continue
      valid_hook_name "$(basename -- "$script")" || fail "invalid hook file name: $script"
      printf '%s\t%s\n' "$event" "$script"
    done
  done
}

install_hooks() {
  local src=$1
  local installed_dir=$2
  local id=$3
  local already_confirmed=$4
  local replace=${5:-0}
  local marker event script name dest hooks_json='[]' hash changed=0 backup listing
  local -a pending=()

  listing=$(plugin_hook_sources "$src")
  while IFS=$'\t' read -r event script || [[ -n ${event:-} ]]; do
    [[ -n ${event:-} ]] || continue
    if ! grep -qxF -- "$(hook_marker "$id")" "$script"; then
      fail "hook $script is missing the marker: $(hook_marker "$id")"
    fi
    name=$(basename -- "$script")
    dest="$(config_dir)/hooks/${event}.d/${name}"
    if [[ -e $dest && ! -f $dest ]]; then
      fail "hook destination is not a file: $dest"
    fi
    if [[ -f $dest ]] && cmp -s -- "$script" "$dest"; then
      hash=$(sha256sum "$script" | awk '{print $1}')
      hooks_json=$(jq -c --arg event "$event" --arg name "$name" --arg sha256 "$hash" \
        '. + [{event:$event, name:$name, sha256:$sha256}]' <<<"$hooks_json")
      continue
    fi
    if [[ -f $dest ]] && ! grep -qxF -- "$(hook_marker "$id")" "$dest" && (( replace == 0 )); then
      fail "refusing to replace $dest (it is not this plugin's hook). Pass --replace to move it aside"
    fi
    pending+=("$event"$'\t'"$script")
    changed=1
  done <<<"$listing" || true

  if (( changed )) && (( already_confirmed == 0 )); then
    confirm "Install or update hook scripts for $id into $(config_dir)/hooks?"
  fi

  local pair
  for pair in "${pending[@]}"; do
    [[ -n $pair ]] || continue
    event=${pair%%$'\t'*}
    script=${pair#*$'\t'}
    name=$(basename -- "$script")
    dest="$(config_dir)/hooks/${event}.d/${name}"
    mkdir -p -- "$(dirname -- "$dest")"
    if [[ -f $dest ]]; then
      backup=$(next_backup_path "$(dirname -- "$dest")/.${name}.bak.$(date -u +%Y%m%dT%H%M%SZ)")
      mv -- "$dest" "$backup"
      echo "Backed up hook $dest to $backup"
    fi
    cp -a -- "$script" "$dest"
    chmod 755 -- "$dest"
    hash=$(sha256sum "$dest" | awk '{print $1}')
    hooks_json=$(jq -c --arg event "$event" --arg name "$name" --arg sha256 "$hash" \
      '. + [{event:$event, name:$name, sha256:$sha256}]' <<<"$hooks_json")
    echo "Installed $event hook: $dest"
  done

  if [[ -f $installed_dir/$RECEIPT_NAME ]]; then
    local updated
    updated=$(jq --argjson hooks "$hooks_json" '.hooks = $hooks' "$installed_dir/$RECEIPT_NAME")
    printf '%s\n' "$updated" >"$installed_dir/$RECEIPT_NAME"
  fi
}

remove_hooks() {
  local id=$1
  local receipt=$2
  local event name dest backup
  [[ -f $receipt ]] || return 0
  if ! jq -e '.hooks | type == "array"' "$receipt" >/dev/null 2>&1; then
    return 0
  fi
  while IFS=$'\t' read -r event name; do
    [[ -n $event && -n $name ]] || continue
    valid_hook_event "$event" || continue
    valid_hook_name "$name" || continue
    dest="$(config_dir)/hooks/${event}.d/${name}"
    if [[ ! -e $dest ]]; then
      continue
    fi
    if [[ ! -f $dest ]]; then
      echo "omarchy-plugins: leaving non-file hook path $dest" >&2
      continue
    fi
    if ! grep -qxF -- "$(hook_marker "$id")" "$dest"; then
      echo "omarchy-plugins: leaving $dest (missing hook marker for $id)" >&2
      continue
    fi
    backup=$(next_backup_path "$(dirname -- "$dest")/.${name}.bak.$(date -u +%Y%m%dT%H%M%SZ)")
    mv -- "$dest" "$backup"
    echo "Removed hook $name. Backup at: $backup"
  done < <(jq -r '.hooks[] | "\(.event)\t\(.name)"' "$receipt") || true
}
