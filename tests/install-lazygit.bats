#!/usr/bin/env bats
# Runs install.sh as install.bats does: lazygit, its config and the check of the
# git version.

setup() {
  load installer-helpers
  setup_throwaway_home
}

# assert_pinned_lazygit <asset os_arch> <config path under HOME> — downloaded
# for that OS and architecture, unpacked to the versioned directory and linked,
# and the config linked at that path; nothing else.
assert_pinned_lazygit() {
  grep -qF "/jesseduffield/lazygit/releases/download/v$LAZYGIT_VERSION/lazygit_${LAZYGIT_VERSION}_$1.tar.gz" "$CURL_LOG"
  [ -x "$LAZYGIT_DIR/lazygit" ]
  diff <(printf '%s\n' "$2" .local/bin/lazygit | LC_ALL=C sort) <(home_links)
  assert_link lazygit "$LAZYGIT_DIR/lazygit"
  [ "$(readlink "$TEST_HOME/$2")" = "$REPO/lazygit/config.yml" ]
}

@test "lazygit on Linux x86_64 installs the pinned build and links the config under ~/.config" {
  fake_os Linux x86_64
  fake_lazygit_release linux_x86_64 server

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_pinned_lazygit linux_x86_64 .config/lazygit/config.yml
  assert_output_lacks 'warning'
}

@test "lazygit on Linux aarch64 installs the pinned arm64 build" {
  fake_os Linux aarch64
  fake_lazygit_release linux_arm64

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_pinned_lazygit linux_arm64 .config/lazygit/config.yml
}

@test "lazygit on macOS arm64 installs the pinned build and links the config under Application Support" {
  fake_lazygit_release darwin_arm64

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_pinned_lazygit darwin_arm64 'Library/Application Support/lazygit/config.yml'
}

@test "lazygit on macOS x86_64 installs the pinned x86_64 build" {
  fake_os Darwin x86_64
  fake_lazygit_release darwin_x86_64

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_pinned_lazygit darwin_x86_64 'Library/Application Support/lazygit/config.yml'
}

@test "lazygit links its config under XDG_CONFIG_HOME when that is set, as lazygit reads it" {
  fake_lazygit_release darwin_arm64

  run env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" XDG_CONFIG_HOME="$TEST_HOME/xdg" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" lazygit </dev/null

  [ "$status" -eq 0 ]
  assert_pinned_lazygit darwin_arm64 xdg/lazygit/config.yml
}

@test "lazygit with git older than 2.32 is installed anyway, with a warning, and exits 0" {
  fake_os Linux
  fake_lazygit_release linux_x86_64 server
  fake_command git "echo 'git version 2.31.8'"

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_pinned_lazygit linux_x86_64 .config/lazygit/config.yml
  assert_output_contains 'lazygit — warning:'
  assert_output_contains 'git version 2.31.8; lazygit needs git 2.32 or later and will not start'
  assert_output_contains 'complete — profile=server os=linux'
}
