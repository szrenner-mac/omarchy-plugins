# SPDX-License-Identifier: MIT
# shellcheck shell=bash

uh_state_dir() {
  if [[ -n ${UPDATE_HEALTH_STATE_DIR:-} ]]; then
    printf '%s\n' "$UPDATE_HEALTH_STATE_DIR"
    return 0
  fi
  if [[ -z ${HOME:-} ]]; then
    echo "update-health: HOME is not set" >&2
    return 1
  fi
  printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-plugins/update-health"
}

uh_plugins_dir() {
  if [[ -n ${UPDATE_HEALTH_PLUGINS_DIR:-} ]]; then
    printf '%s\n' "$UPDATE_HEALTH_PLUGINS_DIR"
    return 0
  fi
  printf '%s\n' "${HOME:-}/.config/omarchy/plugins"
}

uh_now() {
  if [[ -n ${UPDATE_HEALTH_NOW:-} ]]; then
    printf '%s\n' "$UPDATE_HEALTH_NOW"
  else
    date -u +%Y-%m-%dT%H:%M:%SZ
  fi
}

uh_report_id() {
  local now=$1
  local id=${now//:/-}
  id=${id//+/}
  printf '%s\n' "$id"
}

uh_probe() {
  local env_name=$1
  shift
  local value=${!env_name-}
  if [[ -n ${value:-} ]]; then
    printf '%s\n' "$value"
    return 0
  fi
  if [[ $# -eq 0 ]]; then
    return 1
  fi
  if ! command -v "$1" >/dev/null 2>&1; then
    return 1
  fi
  "$@" 2>/dev/null || return 1
}

uh_owning_package() {
  local path=$1
  local line pkg
  if [[ -n ${UPDATE_HEALTH_PACKAGE_OWNERS+x} ]]; then
    [[ -f ${UPDATE_HEALTH_PACKAGE_OWNERS:-} ]] || return 1
    pkg=$(awk -F '\t' -v p="$path" '$1 == p { print $2; exit }' "$UPDATE_HEALTH_PACKAGE_OWNERS")
    [[ -n $pkg ]] || return 1
    printf '%s\n' "$pkg"
    return 0
  fi
  command -v pacman >/dev/null 2>&1 || return 1
  line=$(pacman -Qo -- "$path" 2>/dev/null | head -n 1 || true)
  if [[ $line =~ is\ owned\ by\ ([^[:space:]]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

uh_git_pin() {
  local dir=$1
  if [[ ! -e $dir/.git ]]; then
    jq -n '{revision:null, pin:"none", branch:null, dirty:false, package:null, note:"copied, not a git checkout"}'
    return 0
  fi
  if ! command -v git >/dev/null 2>&1; then
    jq -n '{revision:null, pin:"unknown", branch:null, dirty:false, package:null, note:"git is not on PATH"}'
    return 0
  fi
  local revision branch dirty=false note=""
  revision=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || true)
  if [[ -z $revision ]]; then
    jq -n '{revision:null, pin:"detached-missing", branch:null, dirty:false, package:null, note:"git metadata is present but HEAD cannot be resolved"}'
    return 0
  fi
  if branch=$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null); then
    note="tracks branch $branch. omarchy plugin add does this; it is not a warning unless the checkout is dirty."
    if [[ -n $(git -C "$dir" status --porcelain 2>/dev/null || true) ]]; then
      dirty=true
    fi
    jq -n --arg revision "$revision" --arg branch "$branch" --arg note "$note" --argjson dirty "$dirty" \
      '{revision:$revision, pin:"unpinned", branch:$branch, dirty:$dirty, package:null, note:$note}'
  else
    if [[ -n $(git -C "$dir" status --porcelain 2>/dev/null || true) ]]; then
      dirty=true
    fi
    jq -n --arg revision "$revision" --argjson dirty "$dirty" \
      '{revision:$revision, pin:"pinned", branch:null, dirty:$dirty, package:null, note:"detached HEAD"}'
  fi
}

uh_install_source() {
  local dir=$1
  local target package note
  if [[ -L $dir ]]; then
    if [[ ! -e $dir ]]; then
      jq -n '{revision:null, pin:"package-managed", branch:null, dirty:false, package:null, note:"symlink target is missing"}'
      return 0
    fi
    target=$(readlink -f -- "$dir" 2>/dev/null || readlink -- "$dir")
    package=$(uh_owning_package "$target" || uh_owning_package "$dir" || true)
    if [[ -n $package ]]; then
      note="shipped by package $package"
    elif [[ -n ${UPDATE_HEALTH_PACKAGE_OWNERS+x} ]] || command -v pacman >/dev/null 2>&1; then
      note="package-managed symlink; pacman -Qo did not name an owner"
    else
      note="package-managed symlink; pacman is not on PATH"
    fi
    jq -n --arg note "$note" --arg package "$package" \
      '{revision:null, pin:"package-managed", branch:null, dirty:false, package:(if $package == "" then null else $package end), note:$note}'
    return 0
  fi
  uh_git_pin "$dir"
}

uh_plugin_health() {
  local validation=$1 pin=$2 dirty=$3 load_error=$4
  if [[ $validation == broken || -n $load_error ]]; then
    printf '%s\n' broken
  elif [[ $dirty == true || $pin == detached-missing ]]; then
    printf '%s\n' warn
  else
    printf '%s\n' ok
  fi
}

uh_collect_plugins() {
  local root=$1
  local journal_json=$2
  local tmp dir id directory check gitinfo health load_error
  tmp=$(mktemp)
  : >"$tmp"
  if [[ -d $root ]]; then
    for dir in "$root"/*; do
      [[ -d $dir || -L $dir ]] || continue
      [[ $(basename -- "$dir") == .* ]] && continue
      directory=$(basename -- "$dir")
      id=$(jq -r '.id // empty' "$dir/manifest.json" 2>/dev/null || true)
      [[ -n $id ]] || id=$directory
      check=$(uh_check_plugin_dir "$dir")
      gitinfo=$(uh_install_source "$dir")
      load_error=$(jq -r --arg id "$id" '[.errors[] | select(.pluginId == $id) | .message] | first // ""' <<<"$journal_json")
      health=$(uh_plugin_health \
        "$(jq -r '.status' <<<"$check")" \
        "$(jq -r '.pin' <<<"$gitinfo")" \
        "$(jq -r '.dirty' <<<"$gitinfo")" \
        "$load_error")
      jq -nc \
        --arg id "$id" \
        --arg directory "$directory" \
        --arg path "$dir" \
        --argjson check "$check" \
        --argjson git "$gitinfo" \
        --arg health "$health" \
        --arg load "$load_error" \
        '{
          id: $id,
          directory: $directory,
          path: $path,
          health: $health,
          validation: $check.status,
          validationDetail: $check.detail,
          schemaVersion: $check.schemaVersion,
          entryPresent: $check.entryPresent,
          gitRevision: $git.revision,
          pin: $git.pin,
          branch: $git.branch,
          dirty: $git.dirty,
          package: $git.package,
          pinNote: (
            if $directory != $id and $id != "" then
              $git.note + " Directory name " + $directory + " differs from the manifest id."
            else
              $git.note
            end
          ),
          shellLoadError: (if $load == "" then null else $load end)
        }' >>"$tmp"
    done
  fi
  # Shell load errors for ids we did not scan as directories.
  if [[ -n $journal_json ]]; then
    while IFS= read -r id; do
      [[ -n $id ]] || continue
      if [[ -s $tmp ]] && jq -s -e --arg id "$id" 'any(.[]; .id == $id)' "$tmp" >/dev/null 2>&1; then
        continue
      fi
      load_error=$(jq -r --arg id "$id" '[.errors[] | select(.pluginId == $id) | .message] | join("; ")' <<<"$journal_json")
      jq -nc --arg id "$id" --arg load "$load_error" \
        '{id:$id, path:null, health:"broken", validation:"broken", validationDetail:"shell reported a load error and the directory was not scanned", schemaVersion:null, entryPresent:false, gitRevision:null, pin:"unknown", branch:null, dirty:false, pinNote:"", shellLoadError:$load}' >>"$tmp"
    done < <(jq -r '.errors[].pluginId' <<<"$journal_json" | sort -u)
  fi
  if [[ ! -s $tmp ]]; then
    echo '[]'
  else
    jq -s '.' "$tmp"
  fi
  rm -f "$tmp"
}

uh_failed_units() {
  local file=${1:-}
  local line name health tmp
  tmp=$(mktemp)
  : >"$tmp"
  if [[ -n $file ]]; then
    [[ -f $file ]] || { echo '[]'; rm -f "$tmp"; return 0; }
    while IFS= read -r line || [[ -n $line ]]; do
      name=${line%% *}
      [[ -n $name && $name != "#" ]] || continue
      if [[ $name == *omarchy* || $name == *hyprland* ]]; then
        health=broken
      else
        health=warn
      fi
      jq -nc --arg name "$name" --arg health "$health" '{name:$name, health:$health}' >>"$tmp"
    done <"$file" || true
  fi
  if [[ ! -s $tmp ]]; then
    echo '[]'
  else
    jq -s '.' "$tmp"
  fi
  rm -f "$tmp"
}

uh_changelog() {
  local git_dir=${1:-}
  local previous=${2:-}
  local current=${3:-}
  local tmp
  if [[ -z $git_dir || -z $previous || -z $current || ! -d $git_dir ]]; then
    jq -n '{available:false, summary:"No git checkout to diff. A package install has no commit log; the pacman lines are the version change.", commits:[]}'
    return 0
  fi
  if ! command -v git >/dev/null 2>&1; then
    jq -n '{available:false, summary:"git is not on PATH", commits:[]}'
    return 0
  fi
  tmp=$(mktemp)
  git -C "$git_dir" log --oneline "${previous}..${current}" 2>/dev/null | head -n 30 >"$tmp" || true
  jq -Rs '
    split("\n") | map(select(length > 0))
    | {available: true, summary: ("\(length) commit(s) between the previous report and this checkout (showing up to 30)."), commits: .}
  ' <"$tmp"
  rm -f "$tmp"
}

# hyprctl prints "Hyprland 0.57.2 built from branch ...". Keep the version only.
uh_short_hyprland() {
  local raw=$1
  if [[ $raw =~ ([0-9]+\.[0-9]+\.[0-9]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  printf '%s\n' "$raw"
}

# uh_format_version <label> <before> <after> <first 0|1> <shorten-hyprland 0|1>
uh_format_version() {
  local label=$1 before=$2 after=$3 first=$4 shorten=$5
  local left=$before right=$after
  if [[ $shorten == 1 ]]; then
    left=$(uh_short_hyprland "$before")
    right=$(uh_short_hyprland "$after")
  fi
  [[ -n $right ]] || right=unknown
  if [[ $first == 1 ]]; then
    printf '%s: %s (first report, no baseline)\n' "$label" "$right"
    return 0
  fi
  [[ -n $left ]] || left=unknown
  if [[ $left == "$right" && $right != unknown ]]; then
    printf '%s: unchanged (%s)\n' "$label" "$right"
  else
    printf '%s: %s -> %s\n' "$label" "$left" "$right"
  fi
}

uh_render_markdown() {
  local json=$1
  {
    echo "# Update health report"
    echo
    jq -r '
      "- Generated: \(.generatedAt)",
      "- Trigger: \(.trigger)",
      "- Status: \(.summary.status) (ok \(.summary.ok), warn \(.summary.warn), broken \(.summary.broken))",
      ""
    ' "$json"
    echo "## Versions"
    echo
    jq -r '.versionLines[]? | "- \(.)"' "$json"
    echo
    echo "## Changelog"
    echo
    jq -r '.changelog.summary' "$json"
    echo
    jq -r '.changelog.commits[]? | "- \(.)"' "$json"
    echo
    echo "## Packages"
    echo
    jq -r '.packageNote' "$json"
    echo
    jq -r '.packages[]? | "- \(.action) \(.name) \(.from // "-") -> \(.to // "-") [\(.source)]"' "$json"
    echo
    echo "## Shell plugins"
    echo
    jq -r '.plugins[]? | "- \(.id): \(.health) (validation \(.validation), pin \(.pin)\(if .package then ", package " + .package else "" end), git \(.gitRevision // "none"))\(if .shellLoadError then " load error: " + .shellLoadError else "" end)\(if (.validationDetail // "") != "" then " — " + .validationDetail else "" end)\(if (.pinNote // "") != "" then " — " + .pinNote else "" end)"' "$json"
    echo
    echo "## Failed user units"
    echo
    jq -r 'if (.failedUnits | length) == 0 then "- none recorded" else .failedUnits[] | "- \(.name) (\(.health))" end' "$json"
    echo
    echo "## Notes"
    echo
    jq -r '.notes[]? | "- \(.)"' "$json"
    echo
    echo "## Suggested commands"
    echo
    echo "This report does not run these. It does not disable plugins and it does not call sudo."
    echo
    jq -r '.hints[]? | "For \(.id):", (.commands[] | "    \(.)"), ""' "$json"
    jq -r '.rollback | "Rollback, if a snapshot exists:", (.commands[] | "    \(.)"), "", .note' "$json"
    echo
  }
}

uh_record() {
  local trigger=${1:-manual}
  local state now id previous_json since="" notes='[]'
  local omarchy kernel hyprland omarchy_git=""
  local pacman_log foreign journal_file units_file
  local packages_json journal_json plugins_json units_json changelog_json
  local before='null' git_dir=""

  state=$(uh_state_dir)
  now=$(uh_now)
  id=$(uh_report_id "$now")
  mkdir -p -- "$state/reports" "$state/summaries"
  chmod 700 "$state" "$state/reports" "$state/summaries" || true

  if [[ -f $state/latest.json ]]; then
    previous_json=$(cat "$state/latest.json")
    before=$(jq -c '.after' <<<"$previous_json")
    since=$(jq -r '.generatedAt // empty' <<<"$previous_json")
    if [[ -n $since ]]; then
      since=$(uh_epoch "$since")
    fi
  fi

  omarchy=$(uh_probe UPDATE_HEALTH_OMARCHY_VERSION omarchy-version || uh_probe UPDATE_HEALTH_OMARCHY_VERSION omarchy version || true)
  kernel=$(uh_probe UPDATE_HEALTH_KERNEL uname -r || true)
  hyprland=$(uh_probe UPDATE_HEALTH_HYPRLAND hyprctl version || true)
  hyprland=$(uh_short_hyprland "${hyprland%%$'\n'*}")
  if [[ -z $omarchy ]]; then
    notes=$(jq -n --argjson notes "$notes" '$notes + ["Omarchy version was not available (omarchy-version / omarchy version)."]')
    omarchy=null
  fi
  if [[ -z $kernel ]]; then
    notes=$(jq -n --argjson notes "$notes" '$notes + ["Kernel version was not available (uname)."]')
  fi
  if [[ -z $hyprland ]]; then
    notes=$(jq -n --argjson notes "$notes" '$notes + ["Hyprland version was not available (hyprctl)."]')
  fi

  if [[ -n ${UPDATE_HEALTH_OMARCHY_GIT:-} ]]; then
    omarchy_git=$UPDATE_HEALTH_OMARCHY_GIT
  elif [[ -n ${OMARCHY_PATH:-} && ${OMARCHY_PATH} != /usr/share/omarchy ]] && git -C "$OMARCHY_PATH" rev-parse --short HEAD >/dev/null 2>&1; then
    omarchy_git=$(git -C "$OMARCHY_PATH" rev-parse --short HEAD 2>/dev/null || true)
    git_dir=$OMARCHY_PATH
  fi
  if [[ -n ${UPDATE_HEALTH_OMARCHY_GIT_DIR:-} ]]; then
    git_dir=$UPDATE_HEALTH_OMARCHY_GIT_DIR
    if [[ -z $omarchy_git ]]; then
      omarchy_git=$(git -C "$git_dir" rev-parse --short HEAD 2>/dev/null || true)
    fi
  fi

  pacman_log=${UPDATE_HEALTH_PACMAN_LOG:-/var/log/pacman.log}
  foreign=${UPDATE_HEALTH_FOREIGN_PKGS:-}
  if [[ -z $foreign && -z ${UPDATE_HEALTH_FOREIGN_PKGS+x} ]] && command -v pacman >/dev/null 2>&1; then
    foreign=$(mktemp)
    pacman -Qqm >"$foreign" 2>/dev/null || : >"$foreign"
  elif [[ -z $foreign && -z ${UPDATE_HEALTH_FOREIGN_PKGS+x} ]]; then
    notes=$(jq -n --argjson notes "$notes" '$notes + ["Foreign/AUR package list was not checked (pacman is not on PATH)."]')
  fi
  if [[ ! -f $pacman_log ]]; then
    notes=$(jq -n --argjson notes "$notes" '$notes + ["pacman log was not found, so package upgrades were not listed."]')
  fi
  packages_json=$(uh_parse_pacman_log "$pacman_log" "$since" "$foreign")
  if [[ -n ${foreign:-} && ${UPDATE_HEALTH_FOREIGN_PKGS:-} != "$foreign" && -f ${foreign:-} ]]; then
    rm -f "$foreign"
  fi

  if [[ -n ${UPDATE_HEALTH_JOURNAL:-} ]]; then
    journal_file=$UPDATE_HEALTH_JOURNAL
    journal_json=$(uh_parse_journal "$journal_file")
  elif command -v journalctl >/dev/null 2>&1; then
    journal_file=$(mktemp)
    if journalctl -t omarchy-shell -n 400 --no-pager -o cat >"$journal_file" 2>/dev/null; then
      journal_json=$(uh_parse_journal "$journal_file")
    else
      journal_json=$(jq -n '{available:false, errors:[], notes:[]}')
      notes=$(jq -n --argjson notes "$notes" '$notes + ["Shell journal was not readable (journalctl -t omarchy-shell failed; this tool does not use sudo)."]')
    fi
    rm -f "$journal_file"
  else
    journal_json=$(jq -n '{available:false, errors:[], notes:[]}')
    notes=$(jq -n --argjson notes "$notes" '$notes + ["journalctl is not on PATH, so shell load warnings were not read."]')
  fi
  notes=$(jq -n --argjson notes "$notes" --argjson extra "$(jq -c '.notes' <<<"$journal_json")" '$notes + $extra')

  plugins_json=$(uh_collect_plugins "$(uh_plugins_dir)" "$journal_json")

  if [[ -n ${UPDATE_HEALTH_FAILED_UNITS:-} ]]; then
    units_json=$(uh_failed_units "$UPDATE_HEALTH_FAILED_UNITS")
  elif command -v systemctl >/dev/null 2>&1; then
    units_file=$(mktemp)
    if systemctl --user --failed --no-legend --plain --no-pager >"$units_file" 2>/dev/null; then
      units_json=$(uh_failed_units "$units_file")
    else
      units_json='[]'
      notes=$(jq -n --argjson notes "$notes" '$notes + ["systemctl --user --failed failed, so user units were not listed."]')
    fi
    rm -f "$units_file"
  else
    units_json='[]'
    notes=$(jq -n --argjson notes "$notes" '$notes + ["systemctl is not on PATH, so user units were not listed."]')
  fi

  local prev_git=""
  prev_git=$(jq -r '.omarchyGit // empty' <<<"$before" 2>/dev/null || true)
  changelog_json=$(uh_changelog "$git_dir" "$prev_git" "$omarchy_git")

  local package_note="Package lines come from the pacman log. The post-update hook runs after system package upgrades and before omarchy-update-aur-pkgs, so AUR upgrades from this same omarchy update are not in the log yet. Run update-health record after the update finishes to include them, or wait for the next report."

  local first=0 b_o="" b_k="" b_h="" line_o line_k line_h version_lines
  if [[ $before != null ]]; then
    b_o=$(jq -r '.omarchyVersion // ""' <<<"$before")
    b_k=$(jq -r '.kernel // ""' <<<"$before")
    b_h=$(jq -r '.hyprland // ""' <<<"$before")
  else
    first=1
  fi
  [[ $omarchy == null ]] && omarchy=""
  [[ $kernel == null ]] && kernel=""
  [[ $hyprland == null ]] && hyprland=""
  line_o=$(uh_format_version Omarchy "$b_o" "$omarchy" "$first" 0)
  line_k=$(uh_format_version Kernel "$b_k" "$kernel" "$first" 0)
  line_h=$(uh_format_version Hyprland "$b_h" "$hyprland" "$first" 1)
  version_lines=$(jq -n --arg o "$line_o" --arg k "$line_k" --arg h "$line_h" '[$o, $k, $h]')

  local report
  report=$(jq -n \
    --arg generatedAt "$now" \
    --arg trigger "$trigger" \
    --arg id "$id" \
    --arg omarchy "$omarchy" \
    --arg kernel "$kernel" \
    --arg hyprland "$hyprland" \
    --arg omarchyGit "$omarchy_git" \
    --argjson before "$before" \
    --argjson packages "$packages_json" \
    --argjson plugins "$plugins_json" \
    --argjson units "$units_json" \
    --argjson notes "$notes" \
    --argjson changelog "$changelog_json" \
    --arg packageNote "$package_note" \
    --argjson versionLines "$version_lines" \
    --argjson journalAvailable "$(jq '.available' <<<"$journal_json")" \
    '{
      reportSchema: 1,
      id: $id,
      generatedAt: $generatedAt,
      trigger: $trigger,
      before: (if $before == null then null else $before end),
      after: {
        omarchyVersion: (if $omarchy == "" or $omarchy == "null" then null else $omarchy end),
        kernel: (if $kernel == "" then null else $kernel end),
        hyprland: (if $hyprland == "" then null else $hyprland end),
        omarchyGit: (if $omarchyGit == "" then null else $omarchyGit end)
      },
      packages: $packages.packages,
      packageWindow: $packages.window,
      packageTruncated: $packages.truncated,
      packageNote: $packageNote,
      versionLines: $versionLines,
      plugins: $plugins,
      failedUnits: $units,
      notes: $notes,
      changelog: $changelog,
      shellJournalRead: $journalAvailable,
      rollback: {
        commands: ["omarchy snapshot list", "omarchy snapshot boot <number>", "omarchy snapshot restore <number>"],
        note: "Suggestions only. snapshot boot and restore ask for privileges themselves. This report never runs them and never calls sudo."
      }
    }')

  # jq's hints construction above is invalid because hints is inside the object
  # while using a stream. Rebuild hints after.
  report=$(jq '
    .hints = [
      .plugins[] | select(.health == "broken") | {
        id: .id,
        commands: ["omarchy plugin disable \(.id)", "omarchy plugin remove \(.id)"]
      }
    ]
    | .summary = (
        . as $r
        | {
            ok: ([$r.plugins[] | select(.health == "ok")] | length),
            warn: (
              ([$r.plugins[] | select(.health == "warn")] | length)
              + ([$r.failedUnits[] | select(.health == "warn")] | length)
              + ($r.notes | length)
            ),
            broken: (
              ([$r.plugins[] | select(.health == "broken")] | length)
              + ([$r.failedUnits[] | select(.health == "broken")] | length)
            )
          }
        | .status = (if .broken > 0 then "broken" elif .warn > 0 then "warn" else "ok" end)
      )
  ' <<<"$report")

  local json_path=$state/reports/$id.json
  local md_path=$state/reports/$id.md
  printf '%s\n' "$report" >"$json_path"
  uh_render_markdown "$json_path" >"$md_path"
  chmod 600 "$json_path" "$md_path" || true
  cp -a -- "$json_path" "$state/latest.json"
  cp -a -- "$md_path" "$state/latest.md"
  chmod 600 "$state/latest.json" "$state/latest.md" || true

  uh_prune "$state" "${UPDATE_HEALTH_KEEP:-20}"
  echo "Wrote $md_path"
  echo "Wrote $json_path"
}

uh_prune() {
  local state=$1
  local keep=$2
  local -a files=()
  local file
  [[ $keep =~ ^[0-9]+$ ]] || keep=20
  if (( keep < 1 )); then
    keep=1
  fi
  while IFS= read -r file; do
    [[ -n $file ]] || continue
    files+=("$file")
  done < <(find "$state/reports" -maxdepth 1 -type f -name '*.json' | sort)
  local total=${#files[@]}
  local drop=$((total - keep))
  local i path
  if (( drop <= 0 )); then
    return 0
  fi
  for ((i = 0; i < drop; i++)); do
    path=${files[$i]}
    rm -f -- "$path" "${path%.json}.md"
  done
}

uh_status() {
  local state json_mode=${1:-}
  state=$(uh_state_dir)
  if [[ ! -f $state/latest.json ]]; then
    if [[ $json_mode == --json ]]; then
      jq -n '{ok:0, warn:0, broken:0, status:"unknown", count:0, tooltip:"Update health: no report yet", versions:[], attention:[], generatedAt:null, reportPath:null, excerpt:"No report yet. The post-update hook writes one, or run: update-health record", hints:[]}'
    else
      echo "no report yet"
    fi
    return 0
  fi
  if [[ $json_mode == --json ]]; then
    local excerpt
    excerpt=$(head -n 80 "$state/latest.md")
    jq --arg path "$state/latest.md" --arg excerpt "$excerpt" '
      . as $r | ($r.summary) as $s
      | {
          ok: $s.ok,
          warn: $s.warn,
          broken: $s.broken,
          status: $s.status,
          count: (if $s.broken > 0 then $s.broken elif $s.warn > 0 then $s.warn else 0 end),
          tooltip: "\($s.status): ok \($s.ok), warn \($s.warn), broken \($s.broken)",
          versions: ($r.versionLines // []),
          attention: (
            [ $r.plugins[]? | select(.health == "warn" or .health == "broken")
              | "\(.health)  \(.id)"
                + (if (.validationDetail // "") != "" then " — " + .validationDetail
                   elif (.shellLoadError // "") != "" then " — " + .shellLoadError
                   else "" end) ]
            + [ $r.failedUnits[]? | select(.health == "warn" or .health == "broken")
              | "\(.health)  \(.name)" ]
          ),
          generatedAt: $r.generatedAt,
          reportPath: $path,
          excerpt: $excerpt,
          hints: ([ $r.hints[]?.commands[]? ] + [ $r.rollback.commands[]? ])
        }
    ' "$state/latest.json"
  else
    jq -r '"\(.summary.status): ok \(.summary.ok) warn \(.summary.warn) broken \(.summary.broken)"' "$state/latest.json"
  fi
}

# Exact request body sent to the xAI API. Nothing else is added.
uh_grok_system_prompt() {
  printf '%s\n' "Summarize this Omarchy update health report in plain language. Only use facts from the report. Do not invent commands, package versions, or plugin ids. Do not suggest running sudo. If the report lists suggested commands, you may repeat those commands and no others."
}

uh_summarize() {
  local state report body payload response summary model url
  state=$(uh_state_dir)
  if [[ ! -f $state/latest.md ]]; then
    echo "No report to summarize. Run update-health record first." >&2
    return 1
  fi
  if [[ -z ${XAI_API_KEY:-} ]]; then
    echo "XAI_API_KEY is not set. Summarize with Grok stays off until you export that variable yourself." >&2
    return 1
  fi
  model=${UPDATE_HEALTH_XAI_MODEL:-grok-4}
  url=${UPDATE_HEALTH_XAI_URL:-https://api.x.ai/v1/chat/completions}
  report=$(cat "$state/latest.md")
  if (( ${#report} > 100000 )); then
    report=${report:0:100000}
    report+=$'\n\n[truncated to 100000 characters]'
  fi
  body=$(jq -n \
    --arg model "$model" \
    --arg system "$(uh_grok_system_prompt)" \
    --arg user "$report" \
    '{model:$model, messages:[{role:"system", content:$system},{role:"user", content:$user}]}')
  payload=$(mktemp)
  chmod 600 "$payload"
  printf '%s\n' "$body" >"$payload"
  local curl_bin=${UPDATE_HEALTH_CURL:-curl}
  if ! command -v "$curl_bin" >/dev/null 2>&1; then
    rm -f "$payload"
    echo "curl is not available, so the report was not sent." >&2
    return 1
  fi
  response=$("$curl_bin" --silent --show-error --max-time 60 \
    -H "Authorization: Bearer ${XAI_API_KEY}" \
    -H "Content-Type: application/json" \
    --data-binary @"$payload" \
    "$url" 2>"$payload.err") || {
    echo "xAI request failed. The API key was not written to the report." >&2
    if [[ -s $payload.err ]]; then
      # Do not echo a line that might repeat the Authorization header.
      grep -v -i 'authorization' "$payload.err" >&2 || true
    fi
    rm -f "$payload" "$payload.err"
    return 1
  }
  rm -f "$payload" "$payload.err"
  summary=$(jq -r '.choices[0].message.content // empty' <<<"$response" || true)
  if [[ -z $summary ]]; then
    echo "xAI response had no summary text." >&2
    return 1
  fi
  local id
  id=$(jq -r '.id' "$state/latest.json")
  mkdir -p -- "$state/summaries"
  printf '%s\n' "$summary" >"$state/summaries/$id.md"
  chmod 600 "$state/summaries/$id.md" || true
  printf '%s\n' "$summary"
  echo "Wrote $state/summaries/$id.md" >&2
}
