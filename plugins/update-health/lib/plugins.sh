# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Decide whether an installed shell plugin still matches the Omarchy manifest
# contract (schemaVersion 1, entry points present). A plugin directory may be a
# symlink to a package-owned tree; validate the target. The directory name does
# not have to equal the manifest id.

uh_check_plugin_dir() {
  local plugin_dir=$1
  local manifest detail="" schema="" entry_present=false
  local id ep ep_json pair kind entry_point

  if [[ -L $plugin_dir && ! -e $plugin_dir ]]; then
    jq -n --arg detail "symlink target is missing" '{status:"broken", detail:$detail, schemaVersion:null, entryPresent:false}'
    return 0
  fi
  if [[ ! -d $plugin_dir ]]; then
    jq -n --arg detail "plugin directory not found" '{status:"broken", detail:$detail, schemaVersion:null, entryPresent:false}'
    return 0
  fi
  manifest=$plugin_dir/manifest.json
  if [[ ! -f $manifest ]]; then
    jq -n --arg detail "missing manifest.json" '{status:"broken", detail:$detail, schemaVersion:null, entryPresent:false}'
    return 0
  fi
  if ! jq -e . "$manifest" >/dev/null 2>&1; then
    jq -n --arg detail "manifest.json is not valid JSON" '{status:"broken", detail:$detail, schemaVersion:null, entryPresent:false}'
    return 0
  fi
  if ! jq -e '.schemaVersion == 1' "$manifest" >/dev/null 2>&1; then
    schema=$(jq -c '.schemaVersion // null' "$manifest")
    jq -n --arg detail "unsupported or missing schemaVersion (expected JSON number 1)" --argjson schema "$schema" \
      '{status:"broken", detail:$detail, schemaVersion:$schema, entryPresent:false}'
    return 0
  fi
  local field
  for field in id name version kinds entryPoints; do
    if ! jq -e --arg f "$field" 'has($f)' "$manifest" >/dev/null 2>&1; then
      jq -n --arg detail "manifest missing required field '$field'" \
        '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
      return 0
    fi
  done
  id=$(jq -r '.id // ""' "$manifest")
  if [[ -z $id || ! $id =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ || $id == *..* || $id == omarchy.* ]]; then
    jq -n --arg detail "invalid or reserved plugin id '$id'" \
      '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
    return 0
  fi
  if ! jq -e '(.kinds | type) == "array" and (.kinds | length) > 0' "$manifest" >/dev/null 2>&1; then
    jq -n --arg detail "kinds must be a non-empty array" \
      '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
    return 0
  fi
  if ! jq -e '(.entryPoints | type) == "object"' "$manifest" >/dev/null 2>&1; then
    jq -n --arg detail "entryPoints must be an object" \
      '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
    return 0
  fi

  entry_present=true
  while IFS= read -r ep_json || [[ -n ${ep_json:-} ]]; do
    [[ -n ${ep_json:-} ]] || continue
    ep=$(jq -r '.' <<<"$ep_json")
    if [[ -z $ep || $ep == /* || $ep == *..* || $ep == *$'\n'* || ! -f $plugin_dir/$ep ]]; then
      entry_present=false
      detail="entry point missing or unsafe: ${ep:-<empty>}"
      break
    fi
  done < <(jq -c '.entryPoints | to_entries[] | .value' "$manifest") || true

  if [[ $entry_present == false ]]; then
    jq -n --arg detail "$detail" '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
    return 0
  fi

  for pair in "bar:bar" "bar-widget:barWidget" "menu:menu" "overlay:overlay" "panel:panel" "service:service"; do
    kind=${pair%%:*}
    entry_point=${pair##*:}
    if ! jq -e --arg kind "$kind" '(.kinds | index($kind)) != null' "$manifest" >/dev/null 2>&1; then
      continue
    fi
    if ! jq -e --arg ep "$entry_point" '.entryPoints | has($ep)' "$manifest" >/dev/null 2>&1; then
      jq -n --arg detail "kind '$kind' requires entryPoints.$entry_point" \
        '{status:"broken", detail:$detail, schemaVersion:1, entryPresent:false}'
      return 0
    fi
  done

  jq -n '{status:"ok", detail:"", schemaVersion:1, entryPresent:true}'
}

# Journal lines produced by omarchy-shell (systemd-cat -t omarchy-shell).
# listPlugins does not include load errors; the shell console.warns them.
uh_parse_journal() {
  local file=$1
  local tmp line id message
  if [[ -z $file || ! -f $file ]]; then
    jq -n '{available:false, errors:[], notes:[]}'
    return 0
  fi
  tmp=$(mktemp)
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line:0:300}
    if [[ $line =~ Plugin\ widget\ ([^[:space:]]+)\ failed:\ (.*) ]]; then
      id=${BASH_REMATCH[1]}
      message=${BASH_REMATCH[2]}
      jq -nc --arg id "$id" --arg message "$message" '{pluginId:$id, message:$message}' >>"$tmp"
    elif [[ $line == *"PluginRegistry:"* ]]; then
      jq -nc --arg message "$line" '{pluginId:"", message:$message}' >>"$tmp"
    fi
  done <"$file" || true
  jq -s '{available:true, errors: map(select(.pluginId != "")), notes: map(select(.pluginId == "") | .message)}' "$tmp"
  rm -f -- "$tmp"
}
