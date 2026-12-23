#!/usr/bin/env bats
# Runs install.sh as install.bats does: Neovide, the question about it, and its
# config. The macOS tools that open the disk image and read the app's version
# are fakes, and the app goes to throwaway directories.

setup() {
  load installer-helpers
  setup_throwaway_home
  echo local >"$PROFILE"
  USER_APPLICATIONS="$TEST_HOME/Applications"
  CONFIG="$TEST_HOME/.config/neovide/config.toml"
  EXPECTED_LINE="neovim-bin = \"$TEST_HOME/.local/bin/nvim\""

  # The disk image is an archive with the app in it, which attach unpacks at the
  # mount point. That is in a new directory of each run, which the installer
  # removes itself, so detach has nothing to do.
  # shellcheck disable=SC2016 # expanded when the fake runs
  fake_command hdiutil '[ "$1" = attach ] || exit 0
for image in "$@"; do :; done
while [ "$1" != -mountpoint ]; do shift; done
tar -xf "$image" -C "$2"'
  # shellcheck disable=SC2016
  fake_command ditto 'cp -R "$1" "$2"'
  # defaults read <plist without .plist> CFBundleShortVersionString
  # shellcheck disable=SC2016
  fake_command defaults '[ "$1 $3" = "read CFBundleShortVersionString" ] && cat "$2.plist"'
}

# put_app <directory> <version> — a Neovide.app there; its Info.plist holds only
# the version, which is what the fake defaults prints.
put_app() {
  mkdir -p "$1/Neovide.app/Contents"
  echo "$2" >"$1/Neovide.app/Contents/Info.plist"
}

# serve_neovide [arm64|x86_64] — the pinned disk image for this architecture is
# there to download.
serve_neovide() {
  local arch="${1:-arm64}" name=aarch64 image="$BATS_TEST_TMPDIR/Neovide.dmg"
  [ "$arch" = arm64 ] || name="$arch"
  put_app "$BATS_TEST_TMPDIR/image" 0.17.4
  tar -cf "$image" -C "$BATS_TEST_TMPDIR/image" Neovide.app
  serve "/$(pin NEOVIDE_VERSION)/Neovide-$name-apple-darwin.dmg" "$image"
  match_pin "$image" "NEOVIDE_SHA256_macos_$arch"
}

# assert_app_only_in <directory> — a whole app is in this one of the two
# directories, and nothing else is in either, hidden files included.
assert_app_only_in() {
  local dir
  for dir in "$APPLICATIONS" "$USER_APPLICATIONS"; do
    [ "$dir" != "$1" ] || continue
    [ -z "$(ls -A "$dir" 2>/dev/null)" ]
  done
  diff <(echo Neovide.app) <(ls -A "$1")
  diff <(echo 0.17.4) "$1/Neovide.app/Contents/Info.plist"
}

assert_no_app() {
  [ ! -e "$APPLICATIONS/Neovide.app" ]
  [ ! -e "$USER_APPLICATIONS/Neovide.app" ]
}

@test "naming neovide installs the pinned app without a question and writes its config" {
  serve_neovide

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_app_only_in "$APPLICATIONS"
  assert_output_lacks '[y/N]'
  assert_output_contains 'installed settings: neovide'
  diff <(added_block) "$CONFIG"
  # Neither the download nor the mount point is left.
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
  [ -z "$(home_links)" ]
}

@test "an Intel Mac gets the x86_64 app" {
  fake_os Darwin x86_64
  serve_neovide x86_64

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_app_only_in "$APPLICATIONS"
}

@test "an account that cannot write to /Applications gets the app in ~/Applications" {
  [ "$(id -u)" -ne 0 ] || skip 'root can write to any directory'
  serve_neovide
  chmod 555 "$APPLICATIONS"

  run install_named neovide
  chmod 755 "$APPLICATIONS"

  [ "$status" -eq 0 ]
  assert_app_only_in "$USER_APPLICATIONS"
}

# assert_existing_app_kept <directory> — an app there is used as it is.
assert_existing_app_kept() {
  put_app "$1" 0.17.0

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_output_contains "$1/Neovide.app is already there"
  assert_output_lacks 'warning:'
  diff <(echo 0.17.0) "$1/Neovide.app/Contents/Info.plist"
  [ ! -e "$CURL_LOG" ]
  diff <(added_block) "$CONFIG"
}

@test "an app in /Applications is neither replaced nor downloaded, and the config is written" {
  assert_existing_app_kept "$APPLICATIONS"
  [ ! -e "$USER_APPLICATIONS" ]
}

@test "an app in ~/Applications is neither replaced nor downloaded, and the config is written" {
  assert_existing_app_kept "$USER_APPLICATIONS"
  [ -z "$(ls -A "$APPLICATIONS")" ]
}

@test "an app older than 0.16.0 gets a warning, and the run succeeds" {
  put_app "$APPLICATIONS" 0.15.2

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_output_contains 'neovide — warning:'
  assert_output_contains '0.15.2'
  assert_output_contains '0.16.0'
  assert_output_contains 'IME'
  assert_output_contains "delete $APPLICATIONS/Neovide.app and run ./install.sh neovide"
  diff <(added_block) "$CONFIG"
}

@test "0.16.0 and later get no warning" {
  local version
  for version in 0.16.0 0.17.4 1.0.0; do
    put_app "$APPLICATIONS" "$version"
    run install_named neovide
    [ "$status" -eq 0 ]
    assert_output_lacks 'warning:'
  done
}

# assert_version_unreadable — a run fails for that, and does not call the app old.
assert_version_unreadable() {
  run install_named neovide
  [ "$status" -ne 0 ]
  assert_output_contains "cannot read the version of $APPLICATIONS/Neovide.app"
  assert_output_lacks 'warning:'
  [ ! -e "$CURL_LOG" ]
}

@test "an app whose version is no number fails the run" {
  put_app "$APPLICATIONS" 'no number'
  assert_version_unreadable
}

@test "an app without a version fails the run" {
  mkdir "$APPLICATIONS/Neovide.app"
  assert_version_unreadable
}

@test "a download that does not match its pin stops the run and installs nothing" {
  serve_neovide
  echo tampered >>"$BATS_TEST_TMPDIR/Neovide.dmg"

  run install_named neovide

  [ "$status" -ne 0 ]
  assert_output_contains 'sha256 mismatch'
  assert_no_app
  [ ! -e "$CONFIG" ]
}

@test "a disk image that cannot be mounted, or holds no app, installs nothing" {
  serve_neovide
  local hdiutil
  for hdiutil in 'exit 1' 'exit 0'; do
    fake_command hdiutil "$hdiutil"
    run install_named neovide
    [ "$status" -ne 0 ]
    assert_output_contains 'stopped at the neovide step'
    assert_no_app
  done
}

@test "a run stopped while the image is being mounted unmounts it" {
  serve_neovide
  # shellcheck disable=SC2016 # expanded when the fake runs
  fake_command hdiutil 'echo "$1" >>"'"$BATS_TEST_TMPDIR"'/hdiutil-calls"
[ "$1" != attach ] || kill -TERM $PPID'

  run install_named neovide

  [ "$status" -ne 0 ]
  grep -qx detach "$BATS_TEST_TMPDIR/hdiutil-calls"
  assert_no_app
}

@test "a copy that fails or is killed leaves no app, and the next run installs it" {
  serve_neovide
  local end
  # shellcheck disable=SC2016 # expanded when the fake runs
  for end in 'exit 1' 'kill -9 $PPID'; do
    fake_command ditto 'mkdir -p "$2/Contents"; '"$end"
    run install_named neovide
    [ "$status" -ne 0 ]
    assert_no_app
  done

  # shellcheck disable=SC2016
  fake_command ditto 'cp -R "$1" "$2"'
  run install_named neovide
  [ "$status" -eq 0 ]
  diff <(echo 0.17.4) "$APPLICATIONS/Neovide.app/Contents/Info.plist"
}

@test "neovide is refused on Linux and on portable, and nothing is changed" {
  echo portable >"$PROFILE"
  run install_named neovide
  [ "$status" -ne 0 ]
  assert_output_contains "'neovide' is not included in profile portable"
  assert_output_contains 'Nothing was changed'

  fake_os Linux
  echo local >"$PROFILE"
  run install_named zsh neovide
  [ "$status" -ne 0 ]
  assert_output_contains "'neovide' is not available on linux"
  assert_output_contains 'Nothing was changed'

  assert_no_app
  diff <(echo .dotfiles-profile) <(ls -A "$TEST_HOME")
}

# local_machine — macOS (or Linux, after fake_os), with everything but Neovide in place or ready to link,
# so that a run with no arguments succeeds without a download.
local_machine() {
  local style tool
  fake_pinned_fonts
  for style in $FONT_STYLES; do
    place_font "$style" "pinned $style"
  done
  fake_tmux 'tmux 3.7'
  fake_command git "echo 'git version 2.39.5'"
  for tool in "lazygit/$(pin LAZYGIT_VERSION)/lazygit" "tmux/$(pin TMUX_VERSION)/tmux"; do
    mkdir -p "$TEST_HOME/.local/${tool%/*}"
    printf '#!/bin/sh\n' >"$TEST_HOME/.local/$tool"
    chmod +x "$TEST_HOME/.local/$tool"
  done
}

QUESTION='Install Neovide'

@test "with no arguments and no app, y installs it, asked once and before anything changes" {
  local_machine
  serve_neovide

  run install_answering local y

  [ "$status" -eq 0 ]
  [ "$(grep -cF "$QUESTION" <<<"$output")" -eq 1 ]
  # Step 3 is the first that changes anything.
  [ "$(grep -nF "$QUESTION" <<<"$output" | cut -d: -f1)" -lt "$(grep -nF 'step 3/5' <<<"$output" | head -n 1 | cut -d: -f1)" ]
  assert_app_only_in "$APPLICATIONS"
  diff <(added_block) "$CONFIG"
  assert_output_contains 'installed settings: bash zsh tmux lazygit git nvim neovide'
}

# assert_declined <answer>... — the run asks, succeeds, touches nothing of
# Neovide and shows how to install it later.
assert_declined() {
  local_machine
  mkdir -p "$(dirname "$CONFIG")"
  echo '[font]' >"$CONFIG"

  run install_answering local "$@"

  [ "$status" -eq 0 ]
  assert_output_contains "$QUESTION"
  assert_output_contains 'to install it later, run ./install.sh neovide'
  assert_output_contains 'complete — profile=local os=darwin'
  assert_no_app
  [ ! -e "$CURL_LOG" ]
  diff <(echo '[font]') "$CONFIG"
}

@test "n declines Neovide" {
  assert_declined n
}

@test "Enter alone declines Neovide" {
  assert_declined ''
}

@test "the end of input declines Neovide" {
  assert_declined
}

@test "the answer is not saved: the next run asks again" {
  assert_declined n
  run install_answering local n
  [ "$status" -eq 0 ]
  assert_output_contains "$QUESTION"
}

@test "with no arguments and an app in either place, nothing is asked and the config is written" {
  local_machine
  put_app "$USER_APPLICATIONS" 0.17.0

  run install_answering local

  [ "$status" -eq 0 ]
  assert_output_lacks "$QUESTION"
  diff <(added_block) "$CONFIG"
  [ ! -e "$CURL_LOG" ]
  [ -z "$(ls -A "$APPLICATIONS")" ]
}

@test "with no arguments and an app in /Applications, nothing is asked" {
  local_machine
  put_app "$APPLICATIONS" 0.17.0

  run install_answering local

  [ "$status" -eq 0 ]
  assert_output_lacks "$QUESTION"
}

@test "naming neovide without a saved profile asks only for the profile" {
  mv "$PROFILE" "$BATS_TEST_TMPDIR/profile"
  serve_neovide

  run in_test_home "$REPO/install.sh" neovide <<<local

  [ "$status" -eq 0 ]
  assert_output_contains 'Select profile:'
  assert_output_lacks "$QUESTION"
  assert_app_only_in "$APPLICATIONS"
  diff <(echo local) "$PROFILE"
}

@test "when Neovide fails, the other steps and their warnings are still reported" {
  local_machine
  fake_tmux 'tmux 3.0'
  fake_command git "echo 'git version 2.31.8'"

  # No image is served, so the download fails.
  run install_answering local y

  [ "$status" -ne 0 ]
  assert_output_contains 'stopped at the neovide step'
  assert_output_contains 'installed settings: bash zsh tmux lazygit git nvim'
  assert_output_lacks 'nvim neovide'
  assert_output_contains 'lazygit — warning:'
  assert_output_contains 'brew upgrade tmux'
  assert_output_lacks 'complete —'
}

@test "nothing is asked on portable, on Linux or when other settings are named" {
  local_machine
  run install_answering portable
  [ "$status" -eq 0 ]
  assert_output_lacks "$QUESTION"

  echo local >"$PROFILE"
  run install_named zsh
  [ "$status" -eq 0 ]
  assert_output_lacks "$QUESTION"

  fake_os Linux
  run install_answering local
  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: bash zsh tmux lazygit git nvim'
  assert_output_lacks "$QUESTION"
  assert_output_lacks 'neovide —'
}

# The config, with an app that is already there.

# The comment and the line the script adds.
added_block() {
  printf '%s\n' \
    '# Added by dotfiles (install-neovide.sh) so Neovide starts the pinned Neovim.' \
    '# To opt out, comment out the next line; it will then not be added again.' \
    "$EXPECTED_LINE"
}

@test "without a config file, one naming the pinned Neovim is created" {
  put_app "$APPLICATIONS" 0.17.4
  run install_named neovide

  [ "$status" -eq 0 ]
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
  put_app "$APPLICATIONS" 0.17.4
  write_config "$EXPECTED_LINE" '[font]' 'size = 14'

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_config_unchanged
}

@test "an active neovim-bin with another value is kept and both values are printed" {
  put_app "$APPLICATIONS" 0.17.4
  write_config 'neovim-bin = "/opt/homebrew/bin/nvim" # mine'

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_config_unchanged
  assert_output_contains 'current:  "/opt/homebrew/bin/nvim"'
  assert_output_contains "expected: \"$TEST_HOME/.local/bin/nvim\""
}

@test "a commented-out neovim-bin opts out" {
  put_app "$APPLICATIONS" 0.17.4
  write_config '# neovim-bin = "/usr/local/bin/nvim"' '[font]' 'size = 14'

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_config_unchanged
}

@test "a config without neovim-bin gets it above the first table, the rest unchanged" {
  put_app "$APPLICATIONS" 0.17.4
  write_config '[font]' 'size = 14'

  run install_named neovide

  [ "$status" -eq 0 ]
  diff <(added_block; echo; cat "$BATS_TEST_TMPDIR/before") "$CONFIG"
}

@test "re-running leaves the config it wrote unchanged" {
  put_app "$APPLICATIONS" 0.17.4
  run install_named neovide
  [ "$status" -eq 0 ]
  cp "$CONFIG" "$BATS_TEST_TMPDIR/before"

  run install_named neovide

  [ "$status" -eq 0 ]
  assert_config_unchanged
}

@test "XDG_CONFIG_HOME is ignored" {
  put_app "$APPLICATIONS" 0.17.4
  mkdir "$BATS_TEST_TMPDIR/xdg"

  run in_test_home XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg" "$REPO/install.sh" neovide </dev/null

  [ "$status" -eq 0 ]
  [ -f "$CONFIG" ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/xdg")" ]
}

@test "a symlinked config is not touched and the line to add is printed" {
  put_app "$APPLICATIONS" 0.17.4
  local target="$BATS_TEST_TMPDIR/elsewhere.toml"
  echo '[font]' >"$target"
  mkdir -p "$(dirname "$CONFIG")"
  ln -s "$target" "$CONFIG"

  run install_named neovide

  [ "$status" -eq 0 ]
  [ "$(readlink "$CONFIG")" = "$target" ]
  diff <(echo '[font]') "$target"
  assert_output_contains "$EXPECTED_LINE"
}

# assert_write_failure <cause> — the run failed because of the config.
assert_write_failure() {
  [ "$status" -ne 0 ]
  assert_output_contains "stopped: could not write $CONFIG"
  assert_output_contains "$1"
  assert_output_contains 're-run ./install.sh neovide'
}

@test "an unwritable config directory stops the run and keeps the config" {
  put_app "$APPLICATIONS" 0.17.4
  write_config '[font]'
  chmod 500 "$(dirname "$CONFIG")"

  run install_named neovide
  chmod 700 "$(dirname "$CONFIG")"

  assert_write_failure 'Permission denied'
  assert_config_unchanged
}

@test "a config directory that cannot be created stops the run" {
  put_app "$APPLICATIONS" 0.17.4
  touch "$TEST_HOME/.config"

  run install_named neovide

  assert_write_failure 'Not a directory'
}

@test "an unreadable config stops the run and is not replaced" {
  put_app "$APPLICATIONS" 0.17.4
  write_config '# neovim-bin = "/mine"'
  chmod 000 "$CONFIG"

  run install_named neovide
  chmod 644 "$CONFIG"

  assert_write_failure 'not a readable file'
  assert_config_unchanged
}

@test "a config path that is a directory stops the run" {
  put_app "$APPLICATIONS" 0.17.4
  mkdir -p "$CONFIG"

  run install_named neovide

  assert_write_failure 'not a readable file'
  [ -z "$(ls -A "$CONFIG")" ]
}
