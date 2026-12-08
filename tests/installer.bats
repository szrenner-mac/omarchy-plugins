#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  export PATH="/usr/bin:/bin"
  export LC_ALL=C
  unset OMARCHY_CONFIG_DIR
  unset OMARCHY_PLUGINS_ROOT
  PLUGIN_ROOT="$HOME/.config/omarchy/plugins"
  ID=zrenner.bar-label
}

cli() {
  "$REPO_ROOT/omarchy-plugins" "$@"
}

installed() {
  printf '%s\n' "$PLUGIN_ROOT/$ID"
}

receipt() {
  printf '%s\n' "$(installed)/.omarchy-plugins-receipt.json"
}

@test "list includes bar-label and not the template id" {
  run cli list
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\t'"$ID"$'\t'* ]]
  [[ "$output" != *"change.me.template"* ]]
}

@test "validate accepts bar-label and the template" {
  run cli validate bar-label
  [ "$status" -eq 0 ]
  run cli validate "$REPO_ROOT/templates/shell-plugin"
  [ "$status" -eq 0 ]
}

@test "validate rejects a reserved id" {
  run cli validate "$REPO_ROOT/tests/fixtures/reserved-id"
  [ "$status" -ne 0 ]
  [[ "$output" == *"reserved omarchy.* namespace"* ]]
}

@test "validate rejects a missing entry point" {
  run cli validate "$REPO_ROOT/tests/fixtures/missing-entry"
  [ "$status" -ne 0 ]
  [[ "$output" == *"entry point file not found"* ]]
}

@test "validate rejects schemaVersion as a string" {
  run cli validate "$REPO_ROOT/tests/fixtures/string-schema"
  [ "$status" -ne 0 ]
  [[ "$output" == *"schemaVersion"* ]]
}

@test "validate rejects a symlink inside the plugin directory" {
  local dir="$BATS_TEST_TMPDIR/symlink-plugin"
  mkdir -p "$dir"
  cp "$REPO_ROOT/plugins/bar-label/manifest.json" "$dir/manifest.json"
  cp "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$dir/BarWidget.qml"
  ln -s /etc/hostname "$dir/escape"
  run cli validate "$dir"
  [ "$status" -ne 0 ]
  [[ "$output" == *"symlinks are not allowed"* ]]
}

@test "install without --yes does not write when there is no terminal" {
  run cli install bar-label
  [ "$status" -ne 0 ]
  [[ "$output" == *"pass --yes"* ]]
  [ ! -e "$(installed)" ]
}

@test "install is idempotent and the second run needs no --yes" {
  run cli install bar-label --yes
  [ "$status" -eq 0 ]
  [ -f "$(installed)/manifest.json" ]
  [ -f "$(installed)/BarWidget.qml" ]
  [ -f "$(receipt)" ]
  cmp -s "$REPO_ROOT/plugins/bar-label/manifest.json" "$(installed)/manifest.json"
  cmp -s "$REPO_ROOT/plugins/bar-label/BarWidget.qml" "$(installed)/BarWidget.qml"
  run jq -r .id "$(receipt)"
  [ "$output" = "$ID" ]
  local backups
  backups=$(find "$PLUGIN_ROOT" -maxdepth 1 -name ".${ID}.bak.*" | wc -l)
  [ "$backups" -eq 0 ]
  run cli install bar-label
  [ "$status" -eq 0 ]
  [[ "$output" == *"Already installed: $ID"* ]]
  backups=$(find "$PLUGIN_ROOT" -maxdepth 1 -name ".${ID}.bak.*" | wc -l)
  [ "$backups" -eq 0 ]
}

@test "install refuses a directory it did not write" {
  mkdir -p "$(installed)"
  echo foreign >"$(installed)/keep"
  run cli install bar-label --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"was not installed by omarchy-plugins"* ]]
  [ "$(cat "$(installed)/keep")" = "foreign" ]
}

@test "install --replace backs up a foreign directory" {
  mkdir -p "$(installed)"
  echo foreign >"$(installed)/keep"
  run cli install bar-label --replace --yes
  [ "$status" -eq 0 ]
  [ -f "$(installed)/manifest.json" ]
  [ ! -f "$(installed)/keep" ]
  local saved
  saved=$(find "$PLUGIN_ROOT" -maxdepth 1 -type d -name ".${ID}.bak.*")
  [ -n "$saved" ]
  [ "$(cat "$saved/keep")" = "foreign" ]
}

@test "a changed receipt hash backs up the previous install" {
  run cli install bar-label --yes
  [ "$status" -eq 0 ]
  jq '.sourceHash = "stale"' "$(receipt)" >"$BATS_TEST_TMPDIR/receipt.json"
  mv "$BATS_TEST_TMPDIR/receipt.json" "$(receipt)"
  echo edited >"$(installed)/edited"
  run cli install bar-label --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"Backed up previous $ID"* ]]
  [ ! -f "$(installed)/edited" ]
  local saved
  saved=$(find "$PLUGIN_ROOT" -maxdepth 1 -type d -name ".${ID}.bak.*")
  [ -f "$saved/edited" ]
  run jq -r .sourceHash "$(receipt)"
  [ "$output" != "stale" ]
}

@test "install refuses a symlink at the destination" {
  mkdir -p "$PLUGIN_ROOT"
  ln -s /tmp "$(installed)"
  run cli install bar-label --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing to replace symlink"* ]]
  [ -L "$(installed)" ]
}

@test "remove moves the install to a backup and is idempotent" {
  run cli install bar-label --yes
  [ "$status" -eq 0 ]
  run cli remove bar-label --yes
  [ "$status" -eq 0 ]
  [ ! -e "$(installed)" ]
  local saved
  saved=$(find "$PLUGIN_ROOT" -maxdepth 1 -type d -name ".${ID}.bak.*")
  [ -f "$saved/manifest.json" ]
  run cli remove bar-label
  [ "$status" -eq 0 ]
  [[ "$output" == *"Not installed: $ID"* ]]
}

@test "remove refuses a directory it did not write" {
  mkdir -p "$(installed)"
  echo foreign >"$(installed)/keep"
  run cli remove bar-label --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"no .omarchy-plugins-receipt.json"* ]]
  [ "$(cat "$(installed)/keep")" = "foreign" ]
}

@test "--enable without omarchy fails before copying" {
  run cli install bar-label --enable --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"--enable needs the omarchy command"* ]]
  [ ! -e "$(installed)" ]
}

@test "--enable backs up shell.json and does not pass --yes to omarchy" {
  local bindir="$BATS_TEST_TMPDIR/bin"
  local log="$BATS_TEST_TMPDIR/omarchy.log"
  mkdir -p "$bindir" "$HOME/.config/omarchy"
  echo '{"version":1}' >"$HOME/.config/omarchy/shell.json"
  cat >"$bindir/omarchy" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$OMARCHY_LOG"
exit 0
EOF
  cat >"$bindir/omarchy-shell" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$OMARCHY_LOG"
exit 0
EOF
  chmod 755 "$bindir/omarchy" "$bindir/omarchy-shell"
  export PATH="$bindir:/usr/bin:/bin"
  export OMARCHY_LOG="$log"
  run cli install bar-label --enable --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"Enabled $ID"* ]]
  grep -q "shell rescanPlugins" "$log"
  grep -q "plugin enable $ID" "$log"
  ! grep -q -- "--yes" "$log"
  local backups
  backups=$(find "$HOME/.config/omarchy" -maxdepth 1 -name "shell.json.bak.*" | wc -l)
  [ "$backups" -eq 1 ]
  [ -f "$(installed)/manifest.json" ]
}

@test "--enable keeps the files when the shell command fails" {
  local bindir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bindir"
  cat >"$bindir/omarchy" <<'EOF'
#!/bin/bash
exit 1
EOF
  cat >"$bindir/omarchy-shell" <<'EOF'
#!/bin/bash
exit 0
EOF
  chmod 755 "$bindir/omarchy" "$bindir/omarchy-shell"
  export PATH="$bindir:/usr/bin:/bin"
  run cli install bar-label --enable --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"Files remain installed"* ]]
  [ -f "$(installed)/manifest.json" ]
}

@test "placeholder ids are not installed" {
  local root="$BATS_TEST_TMPDIR/collection"
  mkdir -p "$root/plugins"
  cp -a "$REPO_ROOT/templates/shell-plugin" "$root/plugins/shell-plugin"
  export OMARCHY_PLUGINS_ROOT="$root"
  run cli install shell-plugin --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"placeholder id"* ]]
  [ ! -e "$PLUGIN_ROOT/change.me.template" ]
}

@test "template scripts refuse to run in place" {
  run "$REPO_ROOT/templates/shell-plugin/install.sh" --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"template"* ]]
  run "$REPO_ROOT/plugins/bar-label/install.sh" --yes
  [ "$status" -eq 0 ]
  [ -f "$(installed)/BarWidget.qml" ]
}

@test "installer scripts do not invoke sudo" {
  local file
  local files=(
    "$REPO_ROOT/omarchy-plugins"
    "$REPO_ROOT/lib/validate-plugin.sh"
    "$REPO_ROOT/plugins/bar-label/install.sh"
    "$REPO_ROOT/plugins/bar-label/uninstall.sh"
    "$REPO_ROOT/templates/shell-plugin/install.sh"
    "$REPO_ROOT/templates/shell-plugin/uninstall.sh"
  )
  for file in "${files[@]}"; do
    if grep -v -E '^[[:space:]]*#' "$file" | grep -n sudo; then
      echo "sudo in $file"
      return 1
    fi
  done
}

@test "unknown command exits 2" {
  run cli not-a-command
  [ "$status" -eq 2 ]
}
