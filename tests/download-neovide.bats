#!/usr/bin/env bats
# Runs download-neovide.sh as a separate process against a throwaway HOME.
# Assertions are on exit status, messages and the Neovide config file.
#
# The fake pgrep reports Neovide running, which stops every run after the config
# step and before the mount. No test may get past that point: the script would
# remove the real /Applications/Neovide.app. So every run here exits non-zero.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  TEST_XDG="$BATS_TEST_TMPDIR/xdg"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$TEST_HOME/Downloads" "$TEST_XDG" "$FAKE_BIN" "$BATS_TEST_TMPDIR/tmp"
  CONFIG="$TEST_HOME/.config/neovide/config.toml"
  EXPECTED_LINE="neovim-bin = \"$TEST_HOME/.local/bin/nvim\""

  # An already downloaded DMG with the pinned checksum: no network.
  local sha
  sha="$(sed -n "s/^NEOVIDE_SHA256_macos_arm64='\(.*\)'$/\1/p" "$REPO/install-pins.env")"
  touch "$TEST_HOME/Downloads/Neovide-aarch64-apple-darwin.dmg"
  fake_command sha256sum "echo '$sha  -'"
  fake_command uname 'case "$1" in -m) echo arm64 ;; *) echo Darwin ;; esac'
  fake_command pgrep 'exit 0'
  fake_command curl 'exit 7'
}

fake_command() {
  printf '#!/bin/sh\n%s\n' "$2" >"$FAKE_BIN/$1"
  chmod +x "$FAKE_BIN/$1"
}

download_neovide() {
  env -i HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_XDG" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/download-neovide.sh" "$@" </dev/null
}

assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

# The run reached the mount step and stopped there, i.e. the config step
# succeeded.
assert_stopped_at_mount() {
  [ "$status" -ne 0 ]
  assert_output_contains 'Neovide is running'
}

# The comment and the line the script adds.
added_block() {
  printf '%s\n' \
    '# Added by dotfiles (download-neovide.sh) so Neovide starts the pinned Neovim.' \
    '# To opt out, comment out the next line; it will then not be added again.' \
    "$EXPECTED_LINE"
}

@test "without a config file, one naming the pinned Neovim is created" {
  run download_neovide

  assert_stopped_at_mount
  diff <(added_block) "$CONFIG"
  [ "$(ls -A "$(dirname "$CONFIG")")" = config.toml ]
}

# write_config <line>... — a config the user already has.
write_config() {
  mkdir -p "$(dirname "$CONFIG")"
  printf '%s\n' "$@" >"$CONFIG"
  cp "$CONFIG" "$BATS_TEST_TMPDIR/before"
}

assert_config_unchanged() {
  cmp "$BATS_TEST_TMPDIR/before" "$CONFIG"
}

@test "an active neovim-bin with the expected value is left as it is" {
  write_config "$EXPECTED_LINE" '[font]' 'size = 14'

  run download_neovide

  assert_stopped_at_mount
  assert_config_unchanged
}

@test "an active neovim-bin with another value is kept and both values are printed" {
  write_config 'neovim-bin = "/opt/homebrew/bin/nvim" # mine'

  run download_neovide

  assert_stopped_at_mount
  assert_config_unchanged
  assert_output_contains 'current:  "/opt/homebrew/bin/nvim"'
  assert_output_contains "expected: \"$TEST_HOME/.local/bin/nvim\""
}

@test "a commented-out neovim-bin opts out" {
  write_config '# neovim-bin = "/usr/local/bin/nvim"' '[font]' 'size = 14'

  run download_neovide

  assert_stopped_at_mount
  assert_config_unchanged
}

@test "a config without neovim-bin gets it above the first table, the rest unchanged" {
  write_config '[font]' 'size = 14'

  run download_neovide

  assert_stopped_at_mount
  diff <(added_block; echo; cat "$BATS_TEST_TMPDIR/before") "$CONFIG"
}

@test "re-running leaves the config it wrote unchanged" {
  run download_neovide
  assert_stopped_at_mount
  cp "$CONFIG" "$BATS_TEST_TMPDIR/before"

  run download_neovide

  assert_stopped_at_mount
  assert_config_unchanged
}

@test "XDG_CONFIG_HOME is ignored" {
  run download_neovide

  assert_stopped_at_mount
  [ -f "$CONFIG" ]
  [ -z "$(ls -A "$TEST_XDG")" ]
}

@test "a symlinked config is not touched and the line to add is printed" {
  local target="$BATS_TEST_TMPDIR/elsewhere.toml"
  echo '[font]' >"$target"
  mkdir -p "$(dirname "$CONFIG")"
  ln -s "$target" "$CONFIG"

  run download_neovide

  assert_stopped_at_mount
  [ "$(readlink "$CONFIG")" = "$target" ]
  diff <(echo '[font]') "$target"
  assert_output_contains "$EXPECTED_LINE"
}

# assert_write_failure <cause> — stopped by the config step, not at the mount.
assert_write_failure() {
  [ "$status" -ne 0 ]
  assert_output_contains "stopped — could not write $CONFIG"
  assert_output_contains "$1"
  assert_output_contains 're-run ./download-neovide.sh'
  ! grep -qF 'Neovide is running' <<<"$output" || false
}

@test "an unwritable config directory stops the run and keeps the config" {
  write_config '[font]'
  chmod 500 "$(dirname "$CONFIG")"

  run download_neovide
  chmod 700 "$(dirname "$CONFIG")"

  assert_write_failure 'Permission denied'
  assert_config_unchanged
}

@test "a config directory that cannot be created stops the run" {
  touch "$TEST_HOME/.config"

  run download_neovide

  assert_write_failure 'Not a directory'
}

@test "an unreadable config stops the run and is not replaced" {
  write_config '# neovim-bin = "/mine"'
  chmod 000 "$CONFIG"

  run download_neovide
  chmod 644 "$CONFIG"

  assert_write_failure 'not a readable file'
  assert_config_unchanged
}

@test "a config path that is a directory stops the run" {
  mkdir -p "$CONFIG"

  run download_neovide

  assert_write_failure 'not a readable file'
  [ -z "$(ls -A "$CONFIG")" ]
}
