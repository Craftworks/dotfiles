#!/usr/bin/env bats
# Runs install.sh as install.bats does: the links of every tool in ~/.local/bin.
# Those the installer made for an older version move to the pin, and anything
# else in their place is refused.

setup() {
  load installer-helpers
  setup_throwaway_home
}

# A moved pin: the links the installer made for an older version follow it.

@test "nvim and vi links to an older version move to the pin without asking" {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_link nvim "$NVIM_BIN"
  assert_link vi "$NVIM_BIN"
  assert_output_contains "neovim — link moved: $TEST_HOME/.local/bin/nvim -> $NVIM_BIN (was $TEST_HOME/.local/nvim/v0.0.1/bin/nvim)"
  assert_output_contains "vi — link moved: $TEST_HOME/.local/bin/vi -> $NVIM_BIN (was $TEST_HOME/.local/nvim/v0.0.1/bin/nvim)"
  [ -x "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim" ]
}

@test "nvim and vi links move even when the older version is gone" {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim
  rm -r "$TEST_HOME/.local/nvim/v0.0.1"

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_link nvim "$NVIM_BIN"
  assert_link vi "$NVIM_BIN"
}

@test "a tmux link to an older version moves to the pin on Linux" {
  fake_os Linux
  fake_tmux_release linux_x86_64
  old_link tmux .local/tmux/0.0.1/tmux

  run install_named tmux

  [ "$status" -eq 0 ]
  assert_link tmux "$TMUX_DIR/tmux"
  assert_output_contains "tmux — link moved: $TEST_HOME/.local/bin/tmux -> $TMUX_DIR/tmux (was $TEST_HOME/.local/tmux/0.0.1/tmux)"
  [ -x "$TEST_HOME/.local/tmux/0.0.1/tmux" ]
}

@test "a lazygit link to an older version moves to the pin" {
  fake_lazygit_release darwin_arm64
  old_link lazygit .local/lazygit/0.0.1/lazygit

  run install_named lazygit

  [ "$status" -eq 0 ]
  assert_link lazygit "$LAZYGIT_DIR/lazygit"
  assert_output_contains "lazygit — link moved: $TEST_HOME/.local/bin/lazygit -> $LAZYGIT_DIR/lazygit (was $TEST_HOME/.local/lazygit/0.0.1/lazygit)"
  [ -x "$TEST_HOME/.local/lazygit/0.0.1/lazygit" ]
}

@test "tmux and lazygit links move even when the older version is gone" {
  fake_server_releases
  echo server >"$PROFILE"
  old_link tmux .local/tmux/0.0.1/tmux
  old_link lazygit .local/lazygit/0.0.1/lazygit
  rm -r "$TEST_HOME/.local/tmux" "$TEST_HOME/.local/lazygit"

  run install_named tmux lazygit

  [ "$status" -eq 0 ]
  assert_link tmux "$TMUX_DIR/tmux"
  assert_link lazygit "$LAZYGIT_DIR/lazygit"
}

@test "a failed download leaves the links to the older version working" {
  local name old
  fake_os Linux
  fake_command git "echo 'git version 2.39.5'"
  echo server >"$PROFILE"
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim
  old_link tmux .local/tmux/0.0.1/tmux
  old_link lazygit .local/lazygit/0.0.1/lazygit

  for name in nvim tmux lazygit; do
    run install_named "$name"

    [ "$status" -ne 0 ]
    assert_output_contains 'download failed (curl exit=7'
  done
  assert_link nvim "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  assert_link vi "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  assert_link tmux "$TEST_HOME/.local/tmux/0.0.1/tmux"
  assert_link lazygit "$TEST_HOME/.local/lazygit/0.0.1/lazygit"
  for name in nvim vi tmux lazygit; do
    [ "$("$TEST_HOME/.local/bin/$name")" = old ]
  done
}

@test "a download that fails its checksum leaves the link to the older version" {
  fake_lazygit_release darwin_arm64
  old_link lazygit .local/lazygit/0.0.1/lazygit
  echo tampered >>"$ARCHIVE"

  run install_named lazygit

  [ "$status" -ne 0 ]
  assert_output_contains 'sha256 mismatch'
  assert_link lazygit "$TEST_HOME/.local/lazygit/0.0.1/lazygit"
}

# assert_refused <name> <setting> <message> — with a regular file, and then with
# links that only look like the installer's, at ~/.local/bin/<name>, a run of
# the setting stops with the message and touches nothing there.
assert_refused() {
  local link="$TEST_HOME/.local/bin/$1" root="$TEST_HOME/.local/$2" file="$2" target
  [ "$2" != nvim ] || file=bin/nvim
  mkdir -p "$TEST_HOME/.local/bin"
  rm -f "$link"
  echo mine >"$link"
  run install_named "$2"
  [ "$status" -ne 0 ]
  assert_output_contains "$3"
  diff <(echo mine) "$link"

  # Elsewhere, another file of a version, one level too deep, no version, a
  # leftover work directory, and a relative link.
  for target in "/opt/$2" "$root/0.0.1/other" "$root/a/b/$file" "$root/$file" \
    "$root/.download.x/$file" "../$2/0.0.1/$file"; do
    ln -sfn "$target" "$link"
    run install_named "$2"
    [ "$status" -ne 0 ]
    assert_output_contains "$3"
    assert_link "$1" "$target"
  done
}

@test "anything else at nvim stops the run and is left alone" {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  assert_refused nvim nvim 'move it away and re-run'
}

@test "anything else at vi stops a run without a terminal and is left alone" {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  assert_refused vi nvim 'not replacing without confirmation'
}

@test "anything else at tmux on Linux stops the run and is left alone" {
  fake_os Linux
  fake_tmux_release linux_x86_64
  assert_refused tmux tmux 'move it away and re-run'
}

@test "anything else at lazygit stops the run and is left alone" {
  fake_lazygit_release darwin_arm64
  assert_refused lazygit lazygit 'move it away and re-run'
}

@test "a link that cannot be moved stays on the older version" {
  local broken
  echo portable >"$PROFILE"
  fake_pinned_nvim
  old_link nvim .local/nvim/v0.0.1/bin/nvim

  # As BSD ln -f does when it fails halfway: the old name is gone, no new link.
  # Then a rename that fails.
  for broken in ln mv; do
    rm -f "$FAKE_BIN/ln"
    fake_command "$broken" 'for last; do :; done
[ '"$broken"' = mv ] || rm -f "$last"
exit 1'
    run install_named nvim

    [ "$status" -ne 0 ]
    assert_output_contains "could not link $TEST_HOME/.local/bin/nvim"
    assert_link nvim "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
    diff <(echo nvim) <(ls "$TEST_HOME/.local/bin")
  done
}

@test "a link to a directory is not the installer's, even at a version's path" {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  mkdir -p "$TEST_HOME/.local/bin" "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  ln -s "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim" "$TEST_HOME/.local/bin/nvim"

  run install_named nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'move it away and re-run'
  assert_link nvim "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  [ -z "$(ls -A "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim")" ]
}
