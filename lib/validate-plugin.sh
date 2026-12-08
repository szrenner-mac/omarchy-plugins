# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Sourced by omarchy-plugins.
#
# Mirrors the checks in basecamp/omarchy bin/omarchy-plugin-validate as read
# on 2026-12-08. That script is the CLI twin of shell/services/PluginRegistry.qml:
# schemaVersion must be the JSON number 1, required fields must be present,
# entry points must be safe relative paths that exist, every kind that needs
# an entry point must declare one, the id must not use the reserved omarchy.*
# namespace, and the folder must not contain symlinks (the .git directory is
# ignored, matching upstream).

validate_plugin_dir() {
  local plugin_dir=$1
  local manifest=$plugin_dir/manifest.json
  local field id ep ep_json pair kind entry_point link

  if [[ -z $plugin_dir || ! -d $plugin_dir ]]; then
    echo "omarchy-plugins: plugin folder not found: ${plugin_dir:-<none>}" >&2
    return 1
  fi
  if [[ ! -f $manifest ]]; then
    echo "omarchy-plugins: missing manifest.json in $plugin_dir" >&2
    return 1
  fi
  if ! jq -e . "$manifest" >/dev/null 2>&1; then
    echo "omarchy-plugins: manifest.json is not valid JSON: $manifest" >&2
    return 1
  fi
  if ! jq -e '.schemaVersion == 1' "$manifest" >/dev/null 2>&1; then
    echo "omarchy-plugins: unsupported or missing schemaVersion (expected JSON number 1) in $manifest" >&2
    return 1
  fi

  for field in id name version kinds entryPoints; do
    if ! jq -e --arg f "$field" 'has($f)' "$manifest" >/dev/null 2>&1; then
      echo "omarchy-plugins: manifest missing required field '$field'" >&2
      return 1
    fi
  done

  id=$(jq -r '.id // ""' "$manifest")
  if [[ -z $id ]]; then
    echo "omarchy-plugins: manifest 'id' is empty" >&2
    return 1
  fi
  if [[ ! $id =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ || $id == *..* ]]; then
    echo "omarchy-plugins: invalid plugin id '$id'" >&2
    return 1
  fi
  if [[ $id == omarchy.* ]]; then
    echo "omarchy-plugins: plugin id '$id' uses the reserved omarchy.* namespace" >&2
    return 1
  fi

  if ! jq -e '(.kinds | type) == "array" and (.kinds | length) > 0' "$manifest" >/dev/null 2>&1; then
    echo "omarchy-plugins: 'kinds' must be a non-empty array" >&2
    return 1
  fi
  if ! jq -e '(.entryPoints | type) == "object"' "$manifest" >/dev/null 2>&1; then
    echo "omarchy-plugins: 'entryPoints' must be an object" >&2
    return 1
  fi
  if ! jq -e '
    if ((.barWidget? | type) == "object" and (.barWidget | has("defaultSection"))) then
      .barWidget.defaultSection as $section
      | ($section | type) == "string"
        and (["left", "centerBegin", "center", "centerEnd", "tray", "right"] | index($section)) != null
    else
      true
    end
  ' "$manifest" >/dev/null 2>&1; then
    echo "omarchy-plugins: 'barWidget.defaultSection' must be left, centerBegin, center, centerEnd, tray, or right" >&2
    return 1
  fi

  while IFS= read -r ep_json; do
    [[ -n $ep_json ]] || continue
    ep=$(jq -r '.' <<<"$ep_json")
    if [[ -z $ep ]]; then
      echo "omarchy-plugins: entry point path is empty" >&2
      return 1
    fi
    if [[ $ep == *$'\n'* ]]; then
      echo "omarchy-plugins: entry point may not contain a newline" >&2
      return 1
    fi
    if [[ $ep == /* ]]; then
      echo "omarchy-plugins: entry point must be a relative path: '$ep'" >&2
      return 1
    fi
    if [[ $ep == *..* ]]; then
      echo "omarchy-plugins: entry point may not contain '..': '$ep'" >&2
      return 1
    fi
    if [[ ! -f $plugin_dir/$ep ]]; then
      echo "omarchy-plugins: entry point file not found: '$ep'" >&2
      return 1
    fi
  done < <(jq -c '.entryPoints | to_entries[] | .value' "$manifest")

  for pair in \
    "bar:bar" \
    "bar-widget:barWidget" \
    "menu:menu" \
    "overlay:overlay" \
    "panel:panel" \
    "service:service"; do
    kind=${pair%%:*}
    entry_point=${pair##*:}
    if ! jq -e --arg kind "$kind" '(.kinds | index($kind)) != null' "$manifest" >/dev/null 2>&1; then
      continue
    fi
    if ! jq -e --arg ep "$entry_point" '.entryPoints | has($ep)' "$manifest" >/dev/null 2>&1; then
      echo "omarchy-plugins: kind '$kind' requires an 'entryPoints.$entry_point' to load" >&2
      return 1
    fi
  done

  link=$(find "$plugin_dir" -name .git -prune -o -type l -print -quit 2>/dev/null || true)
  if [[ -n $link ]]; then
    echo "omarchy-plugins: symlinks are not allowed inside a plugin folder: $link" >&2
    return 1
  fi
}
