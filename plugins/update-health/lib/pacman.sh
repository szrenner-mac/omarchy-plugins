# SPDX-License-Identifier: MIT
# shellcheck shell=bash
# Parse pacman.log ALPM lines into JSON. Read-only.

uh_epoch() {
  local raw=$1
  date -u -d "$raw" +%s 2>/dev/null || true
}

uh_package_source() {
  local name=$1
  local foreign=${2:-}
  if [[ -z $foreign ]]; then
    printf '%s\n' unknown
    return 0
  fi
  if [[ -f $foreign ]] && grep -qx -- "$name" "$foreign"; then
    printf '%s\n' aur
  else
    printf '%s\n' pacman
  fi
}

# uh_parse_pacman_log <log> <since-epoch-or-empty> <foreign-file-or-empty>
# Prints {"packages":[...],"truncated":bool,"unparsed":n,"window":"..."}.
uh_parse_pacman_log() {
  local file=$1
  local since=${2:-}
  local foreign=${3:-}
  local tmp max=0 count=0 unparsed=0
  local line ts action name rest epoch from to source window

  if [[ ! -f $file ]]; then
    jq -n '{packages: [], truncated: false, unparsed: 0, window: "missing-log"}'
    return 0
  fi

  tmp=$(mktemp)

  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^\[([^\]]+)\]\ \[ALPM\]\ (upgraded|downgraded|installed|removed)\ ([^[:space:]]+)\ \((.*)\)$ ]] || continue
    ts=${BASH_REMATCH[1]}
    action=${BASH_REMATCH[2]}
    name=${BASH_REMATCH[3]}
    rest=${BASH_REMATCH[4]}
    epoch=$(uh_epoch "$ts")
    if [[ -z $epoch ]]; then
      unparsed=$((unparsed + 1))
      continue
    fi
    from=""
    to=""
    case $action in
      upgraded | downgraded)
        if [[ $rest =~ ^(.+)\ -\>\ (.+)$ ]]; then
          from=${BASH_REMATCH[1]}
          to=${BASH_REMATCH[2]}
        else
          to=$rest
        fi
        ;;
      installed)
        to=$rest
        ;;
      removed)
        from=$rest
        ;;
    esac
    if [[ -n $epoch && $epoch -gt $max ]]; then
      max=$epoch
    fi
    source=$(uh_package_source "$name" "$foreign")
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$epoch" "$ts" "$action" "$name" "$from" "$to" "$source" >>"$tmp"
  done <"$file" || true

  if [[ -n $since ]]; then
    window=since-previous
  elif [[ $max -gt 0 ]]; then
    window=latest-15m
    since=$((max - 900))
  else
    window=empty
    since=0
  fi

  local filtered
  filtered=$(mktemp)

  while IFS= read -r line || [[ -n $line ]]; do
    [[ -n $line ]] || continue
    epoch=${line%%$'\t'*}
    if [[ -n $since && $epoch -le $since && $window == since-previous ]]; then
      continue
    fi
    if [[ $window == latest-15m && $epoch -lt $since ]]; then
      continue
    fi
    count=$((count + 1))
    if (( count > 400 )); then
      continue
    fi
    printf '%s\n' "$line" >>"$filtered"
  done <"$tmp" || true

  local truncated=false
  if (( count > 400 )); then
    truncated=true
  fi

  jq -R -s --argjson truncated "$truncated" --argjson unparsed "$unparsed" --arg window "$window" '
    split("\n")
    | map(select(length > 0) | split("\t"))
    | map({
        loggedAt: .[1],
        action: .[2],
        name: .[3],
        from: (if .[4] == "" then null else .[4] end),
        to: (if .[5] == "" then null else .[5] end),
        source: .[6]
      })
    | {packages: ., truncated: $truncated, unparsed: $unparsed, window: $window}
  ' <"$filtered"
  rm -f -- "$tmp" "$filtered"
}
