#!/usr/bin/env bats
# Runs install.sh as install.bats does: the tmux program, checked on macOS and
# downloaded on Linux.

setup() {
  load installer-helpers
  setup_throwaway_home
}

@test "tmux on macOS local with tmux 3.7 links ~/.tmux.conf and tmux-project, with no advice" {
  echo local >"$PROFILE"
  fake_tmux 'tmux 3.7'

  run install_named tmux

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .local/bin/tmux-project .tmux.conf) <(home_links)
  [ "$(readlink "$TEST_HOME/.tmux.conf")" = "$REPO/.tmux.conf" ]
  assert_link tmux-project "$REPO/tmux/tmux-project"
  assert_output_lacks 'brew'
  assert_output_contains 'complete — profile=local os=darwin'
}

# The other named settings, ~/.tmux.conf and tmux-project included, are all
# linked.
assert_local_links_without_tmux_binary() {
  diff <(printf '%s\n' .bash_aliases .bash_aliases-darwin .bash_profile .bashrc .bashrc-darwin \
    .git-completion.bash .git-prompt.sh .gitconfig .local/bin/tmux-project .lscolors .tmux.conf \
    .zprofile .zshenv .zshrc) <(home_links)
}

@test "macOS tmux that reports no version: other settings installed, brew install advised, non-zero exit" {
  echo local >"$PROFILE"
  fake_tmux ''

  run install_named bash zsh tmux git

  [ "$status" -ne 0 ]
  assert_local_links_without_tmux_binary
  assert_output_contains 'brew install tmux'
  assert_output_lacks 'brew upgrade tmux'
  assert_output_lacks 'complete — profile='
}

@test "macOS without tmux on PATH advises brew install the same way" {
  echo local >"$PROFILE"
  # The system may have a tmux of its own in /usr/bin.
  local system_bin="$BATS_TEST_TMPDIR/system-bin"
  mkdir "$system_bin"
  ln -sf /usr/bin/* /bin/* "$system_bin"
  rm -f "$system_bin/tmux"

  run env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:$system_bin" "$REPO/install.sh" bash zsh tmux git </dev/null

  [ "$status" -ne 0 ]
  assert_local_links_without_tmux_binary
  assert_output_contains 'brew install tmux'
}

@test "macOS tmux 3.6: other settings installed, brew upgrade advised, non-zero exit" {
  echo local >"$PROFILE"
  fake_tmux 'tmux 3.6'

  run install_named bash zsh tmux git

  [ "$status" -ne 0 ]
  assert_local_links_without_tmux_binary
  assert_output_contains 'brew upgrade tmux'
  assert_output_lacks 'brew install tmux'
  assert_output_lacks 'complete — profile='
}

# assert_pinned_tmux <asset arch> — downloaded for that architecture, unpacked
# to the versioned directory and linked, next to ~/.tmux.conf; server gets no
# tmux-project.
assert_pinned_tmux() {
  grep -qF "/tmux/tmux-builds/releases/download/v$TMUX_VERSION/tmux-$TMUX_VERSION-linux-$1.tar.gz" "$CURL_LOG"
  [ -x "$TMUX_DIR/tmux" ]
  diff <(printf '%s\n' .local/bin/tmux .tmux.conf) <(home_links)
  assert_link tmux "$TMUX_DIR/tmux"
  [ "$(readlink "$TEST_HOME/.tmux.conf")" = "$REPO/.tmux.conf" ]
}

@test "tmux on Linux x86_64 installs the pinned x86_64 build" {
  fake_os Linux x86_64
  fake_tmux_release linux_x86_64

  run install_named tmux

  [ "$status" -eq 0 ]
  assert_pinned_tmux x86_64
}

@test "tmux on Linux aarch64 installs the pinned arm64 build" {
  fake_os Linux aarch64
  fake_tmux_release linux_arm64

  run install_named tmux

  [ "$status" -eq 0 ]
  assert_pinned_tmux arm64
}

@test "tmux on Linux reuses an unpacked pinned version and downloads nothing" {
  fake_os Linux
  fake_tmux_release linux_x86_64
  mkdir -p "$TMUX_DIR"
  cp "$RELEASE/tmux" "$TMUX_DIR/tmux"

  run install_named tmux

  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  assert_output_contains "reusing earlier unpack at $TMUX_DIR"
  assert_link tmux "$TMUX_DIR/tmux"
}

@test "tmux on Linux stops on a sha256 mismatch and places nothing" {
  fake_os Linux
  fake_tmux_release linux_x86_64
  # Still holds a working tmux, so only the checksum can refuse it.
  echo 'extra' >"$RELEASE/extra"
  (cd "$RELEASE" && tar -czf "$ARCHIVE" tmux extra)

  run install_named tmux

  [ "$status" -ne 0 ]
  assert_output_contains "sha256 mismatch for tmux-$TMUX_VERSION-linux-x86_64.tar.gz"
  assert_output_contains 'stopped at the tmux step'
  [ ! -e "$TEST_HOME/.local/tmux" ] || [ -z "$(ls -A "$TEST_HOME/.local/tmux")" ]
  [ ! -e "$TEST_HOME/.local/bin/tmux" ]
}
