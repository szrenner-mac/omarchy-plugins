#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  export PATH="/usr/bin:/bin"
  export LC_ALL=C
  unset OMARCHY_CONFIG_DIR OMARCHY_PLUGINS_ROOT OMARCHY_PATH XAI_API_KEY
  export UPDATE_HEALTH_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export UPDATE_HEALTH_PACMAN_LOG="$REPO_ROOT/tests/fixtures/pacman.log"
  export UPDATE_HEALTH_FOREIGN_PKGS="$REPO_ROOT/tests/fixtures/foreign-pkgs.txt"
  export UPDATE_HEALTH_PLUGINS_DIR="$BATS_TEST_TMPDIR/plugins"
  export UPDATE_HEALTH_OMARCHY_VERSION="4.0.3-1"
  export UPDATE_HEALTH_KERNEL="6.12.1-arch1-1"
  export UPDATE_HEALTH_HYPRLAND="Hyprland 0.46.0"
  export UPDATE_HEALTH_JOURNAL="$BATS_TEST_TMPDIR/journal.log"
  export UPDATE_HEALTH_FAILED_UNITS="$BATS_TEST_TMPDIR/units.txt"
  export UPDATE_HEALTH_NOW="2026-12-08T10:30:00Z"
  export UPDATE_HEALTH_KEEP=20
  unset UPDATE_HEALTH_OMARCHY_GIT UPDATE_HEALTH_OMARCHY_GIT_DIR UPDATE_HEALTH_CURL
  mkdir -p "$UPDATE_HEALTH_PLUGINS_DIR"
  printf '%s\n' 'Plugin widget example.broken failed: BarWidget.qml:1 Unexpected token' >"$UPDATE_HEALTH_JOURNAL"
  printf '%s\n' 'app-sync.service loaded failed failed App sync' >"$UPDATE_HEALTH_FAILED_UNITS"
  CLI="$REPO_ROOT/plugins/update-health/bin/update-health"
}

@test "pacman log parser keeps the update and marks AUR packages" {
  # shellcheck disable=SC1091
  source "$REPO_ROOT/plugins/update-health/lib/pacman.sh"
  local since parsed
  since=$(date -u -d '2026-12-08T09:00:00Z' +%s)
  parsed=$(uh_parse_pacman_log "$UPDATE_HEALTH_PACMAN_LOG" "$since" "$UPDATE_HEALTH_FOREIGN_PKGS")
  [[ $(jq -r '.window' <<<"$parsed") == since-previous ]]
  [[ $(jq -r '.packages | map(select(.name == "oldpkg")) | length' <<<"$parsed") == 0 ]]
  [[ $(jq -r '.packages | map(select(.name == "omarchy")) | .[0].from' <<<"$parsed") == "4.0.2-1" ]]
  [[ $(jq -r '.packages | map(select(.name == "omarchy")) | .[0].to' <<<"$parsed") == "4.0.3-1" ]]
  [[ $(jq -r '.packages | map(select(.name == "yay")) | .[0].source' <<<"$parsed") == aur ]]
  [[ $(jq -r '.packages | map(select(.name == "hyprland")) | .[0].source' <<<"$parsed") == pacman ]]
  [[ $(jq -r '.packages | map(select(.name == "extra-thing")) | .[0].action' <<<"$parsed") == installed ]]
  [[ $(jq -r '.packages | map(select(.name == "retired-thing")) | .[0].action' <<<"$parsed") == removed ]]
}

@test "manifest check accepts the example plugin and rejects fixtures" {
  # shellcheck disable=SC1091
  source "$REPO_ROOT/plugins/update-health/lib/plugins.sh"
  local ok bad missing reserved
  ok=$(uh_check_plugin_dir "$REPO_ROOT/plugins/bar-label")
  [[ $(jq -r .status <<<"$ok") == ok ]]
  [[ $(jq -r .entryPresent <<<"$ok") == true ]]
  bad=$(uh_check_plugin_dir "$REPO_ROOT/tests/fixtures/string-schema")
  [[ $(jq -r .status <<<"$bad") == broken ]]
  [[ $(jq -r .detail <<<"$bad") == *schemaVersion* ]]
  missing=$(uh_check_plugin_dir "$REPO_ROOT/tests/fixtures/missing-entry")
  [[ $(jq -r .status <<<"$missing") == broken ]]
  [[ $(jq -r .entryPresent <<<"$missing") == false ]]
  reserved=$(uh_check_plugin_dir "$REPO_ROOT/tests/fixtures/reserved-id")
  [[ $(jq -r .status <<<"$reserved") == broken ]]
  [[ $(jq -r .detail <<<"$reserved") == *reserved* ]]
}

@test "record writes markdown and json and does not call Grok or keep the API key" {
  mkdir -p "$UPDATE_HEALTH_PLUGINS_DIR/bar-label"
  cp "$REPO_ROOT/plugins/bar-label/manifest.json" "$UPDATE_HEALTH_PLUGINS_DIR/bar-label/manifest.json"
  cp "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$UPDATE_HEALTH_PLUGINS_DIR/bar-label/BarWidget.qml"
  local called="$BATS_TEST_TMPDIR/curl-called"
  cat >"$BATS_TEST_TMPDIR/curl" <<'EOF'
#!/bin/bash
echo called >"$UPDATE_HEALTH_CURL_MARK"
exit 99
EOF
  chmod 755 "$BATS_TEST_TMPDIR/curl"
  export UPDATE_HEALTH_CURL="$BATS_TEST_TMPDIR/curl"
  export UPDATE_HEALTH_CURL_MARK="$called"
  export XAI_API_KEY="super-secret-key"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [ ! -e "$called" ]
  [ -f "$UPDATE_HEALTH_STATE_DIR/latest.json" ]
  [ -f "$UPDATE_HEALTH_STATE_DIR/latest.md" ]
  ! grep -q 'super-secret-key' "$UPDATE_HEALTH_STATE_DIR/latest.json"
  ! grep -q 'super-secret-key' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  [[ $(jq -r .trigger "$UPDATE_HEALTH_STATE_DIR/latest.json") == test ]]
  [[ $(jq -r '.packages | map(select(.name == "omarchy")) | .[0].to' "$UPDATE_HEALTH_STATE_DIR/latest.json") == 4.0.3-1 ]]
  [[ $(jq -r '.plugins | map(select(.id == "zrenner.bar-label")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == ok ]]
  [[ $(jq -r '.failedUnits[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == warn ]]
  grep -q 'does not call sudo' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  grep -q 'omarchy snapshot list' "$UPDATE_HEALTH_STATE_DIR/latest.md"
}

@test "a shell load error marks that plugin broken and suggests disable, not a command that was run" {
  mkdir -p "$UPDATE_HEALTH_PLUGINS_DIR/example.broken"
  cp "$REPO_ROOT/plugins/bar-label/manifest.json" "$UPDATE_HEALTH_PLUGINS_DIR/example.broken/manifest.json"
  cp "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$UPDATE_HEALTH_PLUGINS_DIR/example.broken/BarWidget.qml"
  jq '.id = "example.broken"' "$UPDATE_HEALTH_PLUGINS_DIR/example.broken/manifest.json" >"$BATS_TEST_TMPDIR/manifest.json"
  mv "$BATS_TEST_TMPDIR/manifest.json" "$UPDATE_HEALTH_PLUGINS_DIR/example.broken/manifest.json"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.id == "example.broken")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == broken ]]
  [[ $(jq -r '.summary.status' "$UPDATE_HEALTH_STATE_DIR/latest.json") == broken ]]
  [[ $(jq -r '.hints[0].commands[0]' "$UPDATE_HEALTH_STATE_DIR/latest.json") == "omarchy plugin disable example.broken" ]]
  grep -q 'Unexpected token' "$UPDATE_HEALTH_STATE_DIR/latest.md"
}

@test "a clean branch checkout is ok and a dirty one is a warning" {
  local dir="$UPDATE_HEALTH_PLUGINS_DIR/floating"
  mkdir -p "$dir"
  cp "$REPO_ROOT/plugins/bar-label/manifest.json" "$dir/manifest.json"
  cp "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$dir/BarWidget.qml"
  jq '.id = "example.floating"' "$dir/manifest.json" >"$BATS_TEST_TMPDIR/manifest.json"
  mv "$BATS_TEST_TMPDIR/manifest.json" "$dir/manifest.json"
  git -C "$dir" init -q
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
  git -C "$dir" add manifest.json BarWidget.qml
  git -C "$dir" commit -q -m "init"
  : >"$UPDATE_HEALTH_JOURNAL"
  : >"$UPDATE_HEALTH_FAILED_UNITS"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.id == "example.floating")) | .[0].pin' "$UPDATE_HEALTH_STATE_DIR/latest.json") == unpinned ]]
  [[ $(jq -r '.plugins | map(select(.id == "example.floating")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == ok ]]
  echo 'dirty' >>"$dir/BarWidget.qml"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.id == "example.floating")) | .[0].dirty' "$UPDATE_HEALTH_STATE_DIR/latest.json") == true ]]
  [[ $(jq -r '.plugins | map(select(.id == "example.floating")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == warn ]]
}

@test "git metadata whose HEAD cannot be resolved is a warning" {
  local dir="$UPDATE_HEALTH_PLUGINS_DIR/broken-git"
  mkdir -p "$dir"
  cp "$REPO_ROOT/tests/fixtures/package-plugin/manifest.json" "$dir/manifest.json"
  cp "$REPO_ROOT/tests/fixtures/package-plugin/Widget.qml" "$dir/Widget.qml"
  printf '%s\n' 'gitdir: /tmp/update-health-missing-gitdir' >"$dir/.git"
  : >"$UPDATE_HEALTH_JOURNAL"
  : >"$UPDATE_HEALTH_FAILED_UNITS"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.id == "superwhisper.panel")) | .[0].pin' "$UPDATE_HEALTH_STATE_DIR/latest.json") == detached-missing ]]
  [[ $(jq -r '.plugins | map(select(.id == "superwhisper.panel")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == warn ]]
}

@test "package symlink plugins are validated at the target" {
  local real="$BATS_TEST_TMPDIR/package-plugin"
  local resolved owners
  cp -a "$REPO_ROOT/tests/fixtures/package-plugin" "$real"
  ln -s "$real" "$UPDATE_HEALTH_PLUGINS_DIR/superwhisper-panel"
  ln -s "$real/Widget.qml" "$real/also-widget.qml"
  resolved=$(readlink -f "$UPDATE_HEALTH_PLUGINS_DIR/superwhisper-panel")
  owners="$BATS_TEST_TMPDIR/owners.tsv"
  printf '%s\t%s\n' "$resolved" "omarchy-meeting-recorder" >"$owners"
  export UPDATE_HEALTH_PACKAGE_OWNERS="$owners"
  : >"$UPDATE_HEALTH_JOURNAL"
  : >"$UPDATE_HEALTH_FAILED_UNITS"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.directory == "superwhisper-panel")) | .[0].id' "$UPDATE_HEALTH_STATE_DIR/latest.json") == superwhisper.panel ]]
  [[ $(jq -r '.plugins | map(select(.id == "superwhisper.panel")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == ok ]]
  [[ $(jq -r '.plugins | map(select(.id == "superwhisper.panel")) | .[0].pin' "$UPDATE_HEALTH_STATE_DIR/latest.json") == package-managed ]]
  [[ $(jq -r '.plugins | map(select(.id == "superwhisper.panel")) | .[0].package' "$UPDATE_HEALTH_STATE_DIR/latest.json") == omarchy-meeting-recorder ]]
  [[ $(jq -r '.summary.status' "$UPDATE_HEALTH_STATE_DIR/latest.json") == ok ]]
  rm -f "$real/also-widget.qml"
  ln -s /no/such/update-health-target "$UPDATE_HEALTH_PLUGINS_DIR/jankeesvw.meeting-recorder"
  ln -s "$REPO_ROOT/tests/fixtures/string-schema" "$UPDATE_HEALTH_PLUGINS_DIR/bad-schema"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r '.plugins | map(select(.directory == "jankeesvw.meeting-recorder")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == broken ]]
  [[ $(jq -r '.plugins | map(select(.directory == "jankeesvw.meeting-recorder")) | .[0].validationDetail' "$UPDATE_HEALTH_STATE_DIR/latest.json") == "symlink target is missing" ]]
  [[ $(jq -r '.plugins | map(select(.directory == "bad-schema")) | .[0].health' "$UPDATE_HEALTH_STATE_DIR/latest.json") == broken ]]
  [[ $(jq -r '.plugins | map(select(.directory == "bad-schema")) | .[0].validationDetail' "$UPDATE_HEALTH_STATE_DIR/latest.json") == *schemaVersion* ]]
}

@test "the first report says there is no baseline and stays ok" {
  mkdir -p "$UPDATE_HEALTH_PLUGINS_DIR/bar-label"
  cp "$REPO_ROOT/plugins/bar-label/manifest.json" "$UPDATE_HEALTH_PLUGINS_DIR/bar-label/manifest.json"
  cp "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$UPDATE_HEALTH_PLUGINS_DIR/bar-label/BarWidget.qml"
  : >"$UPDATE_HEALTH_JOURNAL"
  : >"$UPDATE_HEALTH_FAILED_UNITS"
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  [[ $(jq -r .summary.status "$UPDATE_HEALTH_STATE_DIR/latest.json") == ok ]]
  grep -q '4.0.3-1 (first report, no baseline)' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  grep -q '6.12.1-arch1-1 (first report, no baseline)' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  grep -q '0.46.0 (first report, no baseline)' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  ! grep -q 'unknown ->' "$UPDATE_HEALTH_STATE_DIR/latest.md"
}

@test "the second report uses the first as its before snapshot and drops older packages" {
  export UPDATE_HEALTH_NOW="2026-12-08T09:00:00Z"
  run "$CLI" record --trigger first
  [ "$status" -eq 0 ]
  export UPDATE_HEALTH_NOW="2026-12-08T10:30:00Z"
  export UPDATE_HEALTH_OMARCHY_VERSION="4.0.4-1"
  run "$CLI" record --trigger second
  [ "$status" -eq 0 ]
  [[ $(jq -r .before.omarchyVersion "$UPDATE_HEALTH_STATE_DIR/latest.json") == 4.0.3-1 ]]
  [[ $(jq -r .after.omarchyVersion "$UPDATE_HEALTH_STATE_DIR/latest.json") == 4.0.4-1 ]]
  [[ $(jq -r '.packages | map(select(.name == "oldpkg")) | length' "$UPDATE_HEALTH_STATE_DIR/latest.json") == 0 ]]
  [[ $(jq -r '.packages | map(select(.name == "omarchy")) | length' "$UPDATE_HEALTH_STATE_DIR/latest.json") == 1 ]]
  grep -q 'Omarchy: 4.0.3-1 -> 4.0.4-1' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  grep -q 'Kernel: unchanged (6.12.1-arch1-1)' "$UPDATE_HEALTH_STATE_DIR/latest.md"
  grep -q 'Hyprland: unchanged (0.46.0)' "$UPDATE_HEALTH_STATE_DIR/latest.md"
}

@test "hyprland version parsing drops the build string" {
  # shellcheck disable=SC1091
  source "$REPO_ROOT/plugins/update-health/lib/report.sh"
  [ "$(uh_short_hyprland 'Hyprland 0.57.2 built from branch main (Date: 2026)')" = "0.57.2" ]
  [ "$(uh_short_hyprland 'Hyprland 0.46.0')" = "0.46.0" ]
  [ "$(uh_short_hyprland '0.57.2')" = "0.57.2" ]
  [ "$(uh_format_version Hyprland 'Hyprland 0.57.2 built from branch main' '0.57.2' 0 1)" = "Hyprland: unchanged (0.57.2)" ]
  [ "$(uh_format_version Omarchy '4.6.0-1' '4.6.0-1' 0 0)" = "Omarchy: unchanged (4.6.0-1)" ]
  [ "$(uh_format_version Omarchy '' '4.6.0-1' 1 0)" = "Omarchy: 4.6.0-1 (first report, no baseline)" ]
  [ "$(uh_format_version Kernel '6.12.1-arch1-1' '6.12.2-arch1-1' 0 0)" = "Kernel: 6.12.1-arch1-1 -> 6.12.2-arch1-1" ]
}

@test "reports are pruned to the last N" {
  export UPDATE_HEALTH_KEEP=2
  local stamp
  for stamp in 2026-12-08T10:00:00Z 2026-12-08T11:00:00Z 2026-12-08T12:00:00Z; do
    export UPDATE_HEALTH_NOW="$stamp"
    run "$CLI" record --trigger prune
    [ "$status" -eq 0 ]
  done
  local count
  count=$(find "$UPDATE_HEALTH_STATE_DIR/reports" -name '*.json' | wc -l)
  [ "$count" -eq 2 ]
  [ -f "$UPDATE_HEALTH_STATE_DIR/latest.json" ]
  [[ $(jq -r .generatedAt "$UPDATE_HEALTH_STATE_DIR/latest.json") == 2026-12-08T12:00:00Z ]]
}

@test "summarize is off without a key and sends only the report when a key is set" {
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  local called="$BATS_TEST_TMPDIR/curl-called"
  local body="$BATS_TEST_TMPDIR/body.json"
  cat >"$BATS_TEST_TMPDIR/curl" <<EOF
#!/bin/bash
echo called >"$called"
out=""
while [[ \$# -gt 0 ]]; do
  case "\$1" in
    --data-binary)
      shift
      if [[ \$1 == @* ]]; then cat "\${1#@}" >"$body"; fi
      ;;
  esac
  shift || true
done
printf '%s\n' '{"choices":[{"message":{"content":"Plain summary."}}]}'
EOF
  chmod 755 "$BATS_TEST_TMPDIR/curl"
  export UPDATE_HEALTH_CURL="$BATS_TEST_TMPDIR/curl"
  run "$CLI" summarize
  [ "$status" -ne 0 ]
  [[ "$output" == *XAI_API_KEY* ]]
  [ ! -e "$called" ]
  export XAI_API_KEY="super-secret-key"
  run "$CLI" summarize
  [ "$status" -eq 0 ]
  [[ "$output" == *"Plain summary."* ]]
  [ -f "$body" ]
  grep -q 'omarchy' "$body"
  ! grep -q 'super-secret-key' "$body"
  [[ $(jq -r .model "$body") == grok-4 ]]
  [[ $(jq -r '.messages | length' "$body") == 2 ]]
  [[ $(jq -r '.messages[1].content' "$body") == *"Update health report"* ]]
}

@test "status json reflects the latest report" {
  run "$CLI" record --trigger test
  [ "$status" -eq 0 ]
  run "$CLI" status --json
  [ "$status" -eq 0 ]
  [[ $(jq -r .status <<<"$output") == "$(jq -r .summary.status "$UPDATE_HEALTH_STATE_DIR/latest.json")" ]]
  [[ $(jq -r .reportPath <<<"$output") == "$UPDATE_HEALTH_STATE_DIR/latest.md" ]]
}

@test "the post-update hook records a report and exits 0 when the collector is missing" {
  export UPDATE_HEALTH_PLUGIN_DIR="$REPO_ROOT/plugins/update-health"
  run "$REPO_ROOT/plugins/update-health/hooks/post-update/zrenner-update-health"
  [ "$status" -eq 0 ]
  [[ $(jq -r .trigger "$UPDATE_HEALTH_STATE_DIR/latest.json") == post-update ]]
  unset UPDATE_HEALTH_PLUGIN_DIR
  export HOME="$BATS_TEST_TMPDIR/empty-home"
  mkdir -p "$HOME"
  run "$REPO_ROOT/plugins/update-health/hooks/post-update/zrenner-update-health"
  [ "$status" -eq 0 ]
  [[ "$output" == *"collector not found"* ]]
}

@test "install and remove place the hook without running it" {
  unset UPDATE_HEALTH_STATE_DIR
  run "$REPO_ROOT/omarchy-plugins" install update-health --yes
  [ "$status" -eq 0 ]
  [ -x "$HOME/.config/omarchy/hooks/post-update.d/zrenner-update-health" ]
  grep -qxF '# omarchy-plugins-hook: zrenner.update-health' \
    "$HOME/.config/omarchy/hooks/post-update.d/zrenner-update-health"
  [ ! -d "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-plugins/update-health" ]
  local backups
  backups=$(find "$HOME/.config/omarchy/hooks" -name '.zrenner-update-health.bak.*' | wc -l)
  [ "$backups" -eq 0 ]
  run "$REPO_ROOT/omarchy-plugins" install update-health
  [ "$status" -eq 0 ]
  [[ "$output" == *"Already installed"* ]]
  run "$REPO_ROOT/omarchy-plugins" remove update-health --yes
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/omarchy/hooks/post-update.d/zrenner-update-health" ]
  [ -n "$(find "$HOME/.config/omarchy/hooks" -name '.zrenner-update-health.bak.*')" ]
}

@test "remove leaves a hook that lost its marker" {
  run "$REPO_ROOT/omarchy-plugins" install update-health --yes
  [ "$status" -eq 0 ]
  printf '%s\n' '#!/bin/bash' 'echo user hook' >"$HOME/.config/omarchy/hooks/post-update.d/zrenner-update-health"
  run "$REPO_ROOT/omarchy-plugins" remove update-health --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"missing hook marker"* ]]
  grep -q 'user hook' "$HOME/.config/omarchy/hooks/post-update.d/zrenner-update-health"
}

@test "plugin scripts do not invoke sudo" {
  local file
  local files=(
    "$REPO_ROOT/plugins/update-health/bin/update-health"
    "$REPO_ROOT/plugins/update-health/lib/pacman.sh"
    "$REPO_ROOT/plugins/update-health/lib/plugins.sh"
    "$REPO_ROOT/plugins/update-health/lib/report.sh"
    "$REPO_ROOT/plugins/update-health/hooks/post-update/zrenner-update-health"
  )
  for file in "${files[@]}"; do
    if grep -v -E '^[[:space:]]*#' "$file" | grep -E '(^|[[:space:];|&])sudo[[:space:]]'; then
      echo "sudo in $file"
      return 1
    fi
  done
}
