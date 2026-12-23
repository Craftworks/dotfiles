#!/usr/bin/env bats
# Runs uninstall.sh as a separate process against a throwaway HOME, mostly one
# that install.sh has just filled. Assertions are on exit status, messages and
# what is left in HOME. Answering the prompt needs a terminal and is checked by
# hand.

setup() {
  load installer-helpers
  setup_throwaway_home
}

teardown() {
  # Tests make directories read-only to make removals fail.
  chmod -R u+w "$TEST_HOME"
}

# uninstall [argument]... — with stdin at its end, so a prompt cannot be answered.
uninstall() {
  in_test_home "$REPO/uninstall.sh" "$@" </dev/null
}

# put <path under HOME> [contents] — a regular file.
put() {
  mkdir -p "$(dirname "$TEST_HOME/$1")"
  echo "${2:-mine}" >"$TEST_HOME/$1"
}

# put_version <tool> <version> — an unpacked version, as the installer leaves it.
put_version() {
  local file="$1"
  [ "$1" != nvim ] || file=bin/nvim
  put ".local/$1/$2/$file" '#!/bin/sh'
  put ".local/$1/$2/share/doc"
  chmod +x "$TEST_HOME/.local/$1/$2/$file"
}

# install_all <profile> <Darwin|Linux> — runs install.sh for every setting of
# the profile. All downloads are in place beforehand; plugins are stand-ins,
# since the fake nvim installs none.
install_all() {
  local style
  if [ "$1" = local ]; then
    fake_pinned_fonts
    for style in $FONT_STYLES; do
      place_font "$style" "pinned $style"
    done
  else
    fake_pinned_nvim
    [ "$1" = portable ] || fake_plug_vim
  fi
  fake_os "$2"
  fake_tmux 'tmux 3.7'
  fake_command git "echo 'git version 2.39.5'"
  if [ "$1" != portable ]; then
    put_version lazygit "$(pin LAZYGIT_VERSION)"
    [ "$2" = Darwin ] || put_version tmux "$(pin TMUX_VERSION)"
    put .local/share/nvim/plugged/some-plugin/changed-by-me
  fi

  run install_answering "$1"
  [ "$status" -eq 0 ]
}

# Everything in HOME but directories, relative to it.
home_files() {
  (cd "$TEST_HOME" && find . ! -type d | sed 's|^\./||' | LC_ALL=C sort)
}

# Every path in HOME with its type, target and contents.
snapshot() {
  (cd "$TEST_HOME" && find . | LC_ALL=C sort | while IFS= read -r path; do
    if [ -L "$path" ]; then
      echo "$path -> $(readlink "$path")"
    elif [ -f "$path" ]; then
      echo "$path $(cksum <"$path")"
    else
      echo "$path"
    fi
  done)
}

# assert_uninstalls_all — --force leaves no file at all.
assert_uninstalls_all() {
  run uninstall --force
  [ "$status" -eq 0 ]
  diff /dev/null <(home_files)
  [ ! -e "$NVIM_BIN" ]
  assert_output_contains "the clone is still at $REPO"
}

@test "portable on macOS is removed completely" {
  install_all portable Darwin
  assert_uninstalls_all
}

@test "portable on Linux is removed completely" {
  install_all portable Linux
  assert_uninstalls_all
}

@test "local on macOS is removed completely, fonts, plugins and lazygit included, and a second run finds nothing" {
  install_all local Darwin
  assert_uninstalls_all
  [ ! -e "$TEST_HOME/.local/share/nvim/plugged" ]

  run uninstall --force
  [ "$status" -eq 0 ]
  assert_output_contains 'nothing to remove'
}

@test "local on Linux is removed completely" {
  install_all local Linux
  rm -r "$FONT_DIR"
  assert_uninstalls_all
}

@test "server on Linux is removed completely: tmux and its versions included" {
  install_all server Linux
  assert_uninstalls_all
}

# assert_unchanged <snapshot> — HOME is as it was.
assert_unchanged() {
  diff <(echo "$1") <(snapshot)
}

@test "naming zsh removes only the zsh links and keeps the profile file" {
  install_all portable Darwin
  local before
  before="$(home_files)"

  run uninstall --force zsh

  [ "$status" -eq 0 ]
  diff <(grep -vxE '\.(zshenv|zprofile|zshrc|lscolors)' <<<"$before") <(home_files)
  diff <(echo portable) "$PROFILE"
}

@test "the file that bash and zsh share stays until the last of them is removed" {
  local first last
  for first in bash zsh; do
    last=zsh
    [ "$first" = bash ] || last=bash
    install_all portable Darwin

    run uninstall --force "$first"
    [ "$status" -eq 0 ]
    assert_output_contains "$TEST_HOME/.git-files.sh — the $last setting uses it too"
    [ "$(readlink "$TEST_HOME/.git-files.sh")" = "$REPO/.git-files.sh" ]

    run uninstall --force "$last"
    [ "$status" -eq 0 ]
    [ ! -L "$TEST_HOME/.git-files.sh" ]
  done
}

@test "naming bash and zsh together removes the file they share" {
  install_all portable Darwin

  run uninstall --force zsh bash

  [ "$status" -eq 0 ]
  assert_output_lacks 'uses it too'
  [ ! -L "$TEST_HOME/.git-files.sh" ]
}

@test "naming nvim removes Neovim, plugins and fonts, and nothing else" {
  install_all local Darwin

  run uninstall --force nvim

  [ "$status" -eq 0 ]
  assert_output_lacks 'will be left'
  diff <(printf '%s\n' .bash_aliases .bash_aliases-darwin .bash_profile .bashrc .bashrc-darwin \
    .dotfiles-profile .git-files.sh .gitconfig .local/bin/lazygit \
    .local/bin/tmux-project ".local/lazygit/$(pin LAZYGIT_VERSION)/lazygit" \
    ".local/lazygit/$(pin LAZYGIT_VERSION)/share/doc" .lscolors .tmux.conf .zprofile .zshenv .zshrc \
    'Library/Application Support/lazygit/config.yml' | LC_ALL=C sort) <(home_files)
}

@test "a setting that is not installed is not an error, whatever the profile" {
  echo portable >"$PROFILE"

  run uninstall --force tmux git

  [ "$status" -eq 0 ]
  assert_output_contains 'nothing to remove'
  diff <(echo portable) "$PROFILE"
}

@test "links of another profile than the saved one are removed too" {
  install_all local Linux
  echo portable >"$PROFILE"

  run uninstall --force bash tmux git

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .config/lazygit/config.yml .config/nvim/init.vim .git-files.sh .local/bin/lazygit \
    .local/bin/nvim .local/bin/vi .lscolors .zprofile .zshenv .zshrc) <(home_links)
}

@test "an unknown setting or option stops the run and changes nothing" {
  install_all portable Darwin
  local before bad
  before="$(snapshot)"

  for bad in vim --purge -x; do
    run uninstall --force zsh "$bad"
    [ "$status" -ne 0 ]
    assert_output_contains "'$bad'"
    assert_output_contains './uninstall.sh --help'
    assert_unchanged "$before"
  done
}

@test "--help and -h print the usage and change nothing" {
  install_all portable Darwin
  local before flag
  before="$(snapshot)"

  for flag in --help -h; do
    run uninstall --force "$flag"
    [ "$status" -eq 0 ]
    assert_output_contains 'Usage: ./uninstall.sh'
    assert_output_contains 'bash zsh tmux lazygit git nvim neovide'
    assert_unchanged "$before"
  done
}

@test "a dry run prints the list and changes nothing, even with --force" {
  install_all portable Darwin
  local before
  before="$(snapshot)"

  run uninstall --dry-run
  [ "$status" -eq 0 ]
  assert_output_contains "$TEST_HOME/.zshrc -> $REPO/.zshrc"
  assert_output_contains "$TEST_HOME/.local/nvim/$(pin NVIM_VERSION)"
  assert_output_contains "$PROFILE"
  assert_unchanged "$before"

  run uninstall -f -n
  [ "$status" -eq 0 ]
  assert_unchanged "$before"
}

@test "without --force and without a terminal nothing changes and the run fails" {
  install_all portable Darwin
  local before
  before="$(snapshot)"

  run uninstall
  [ "$status" -ne 0 ]
  assert_output_contains 'add --force'
  assert_unchanged "$before"

  # Closed rather than empty, and a "y" that no terminal sent.
  run in_test_home "$REPO/uninstall.sh" <&-
  [ "$status" -ne 0 ]
  assert_unchanged "$before"
  run in_test_home "$REPO/uninstall.sh" <<<y
  [ "$status" -ne 0 ]
  assert_unchanged "$before"
}

@test "with stdin closed and nothing to remove the run succeeds" {
  run in_test_home "$REPO/uninstall.sh" <&-

  [ "$status" -eq 0 ]
  assert_output_contains 'nothing to remove'
}

@test "files and links to elsewhere at the installer's paths are kept and reported" {
  local path
  fake_os Linux
  put .bashrc
  put .local/bin/nvim
  put .local/nvim/notes
  put .local/tmux/3.0/README
  mkdir -p "$TEST_HOME/.config/nvim" "$TEST_HOME/elsewhere/bin"
  ln -s /other/clone/.zshrc "$TEST_HOME/.zshrc"
  ln -s "$TEST_HOME/nowhere" "$TEST_HOME/.config/nvim/init.vim"
  ln -s nvim "$TEST_HOME/.local/bin/vi"
  ln -s /opt/lazygit "$TEST_HOME/.local/bin/lazygit"
  put elsewhere/bin/nvim
  chmod +x "$TEST_HOME/elsewhere/bin/nvim"
  ln -s "$TEST_HOME/elsewhere" "$TEST_HOME/.local/nvim/linked"
  local before
  before="$(snapshot)"

  run uninstall --force

  [ "$status" -eq 0 ]
  assert_output_contains 'nothing to remove'
  for path in .bashrc .local/bin/nvim .local/nvim/notes .local/tmux/3.0 .zshrc \
    .config/nvim/init.vim .local/bin/vi .local/bin/lazygit .local/nvim/linked; do
    assert_output_contains "$TEST_HOME/$path — "
  done
  assert_output_contains 'links to /other/clone/.zshrc'
  assert_unchanged "$before"
}

@test "old versions go, and so does a link whose version is already gone" {
  fake_os Linux
  put_version nvim v0.0.1
  put_version nvim v0.0.2
  put_version tmux 0.0.1
  old_link nvim .local/nvim/v0.0.3/bin/nvim
  old_link vi .local/nvim/v0.0.3/bin/nvim
  rm -r "$TEST_HOME/.local/nvim/v0.0.3"
  old_link lazygit .local/lazygit/0.0.1/lazygit

  run uninstall --force

  [ "$status" -eq 0 ]
  diff /dev/null <(home_files)
}

@test "plugins and fonts stay when the saved profile does not install them or is not valid" {
  local saved path
  fake_pinned_fonts
  put .local/share/nvim/plugged/theirs/file
  place_font Bold 'pinned Bold'

  for saved in portable laptop ''; do
    rm -f "$PROFILE"
    [ -z "$saved" ] || echo "$saved" >"$PROFILE"

    run uninstall --force

    [ "$status" -eq 0 ]
    for path in .local/share/nvim/site/autoload/plug.vim .local/share/nvim/plugged \
      "Library/Fonts/$(font_file Bold)"; do
      [ -e "$TEST_HOME/$path" ]
      assert_output_contains "$TEST_HOME/$path — "
    done
    [ ! -e "$PROFILE" ]
  done
}

@test "a font that differs from its pin is kept, the others go" {
  install_all local Darwin
  place_font Italic 'my own build'

  run uninstall --force

  [ "$status" -eq 0 ]
  assert_output_contains "$(font_file Italic) — differs from its pin"
  diff <(echo "Library/Fonts/$(font_file Italic)") <(home_files)
}

@test "when one removal fails the others happen, the profile file stays, and a re-run finishes" {
  install_all server Linux
  local autoload="$TEST_HOME/.local/share/nvim/site/autoload"
  chmod 555 "$autoload"

  run uninstall --force

  [ "$status" -ne 0 ]
  assert_output_contains "failed to remove $autoload/plug.vim"
  diff <(printf '%s\n' .dotfiles-profile .local/share/nvim/site/autoload/plug.vim) <(home_files)

  chmod 755 "$autoload"
  assert_uninstalls_all
}

@test "a version that was only partly removed is finished by a re-run" {
  install_all portable Linux
  local version
  version="$TEST_HOME/.local/nvim/$(pin NVIM_VERSION)"
  # The program can go, the documentation cannot.
  put ".local/nvim/$(pin NVIM_VERSION)/share/doc"
  chmod 555 "$version/share"

  run uninstall --force
  [ "$status" -ne 0 ]
  diff <(echo portable) "$PROFILE"
  [ ! -e "$NVIM_BIN" ]

  chmod -R u+w "$TEST_HOME"
  assert_uninstalls_all
}

@test "overrides, editor history, lazygit's state and Homebrew's tmux are kept" {
  local path
  install_all local Darwin
  local kept='.bashrc-local
.config/lazygit/state.yml
.local/bin/tmux
.local/share/nvim/shada/main.shada
.local/state/nvim/undo/file
.tmux-project-local
.zshenv-local
.zshrc-local
Library/Application Support/lazygit/state.yml'
  while IFS= read -r path; do
    put "$path"
  done <<<"$kept"

  run uninstall --force

  [ "$status" -eq 0 ]
  diff <(echo "$kept") <(home_files)
  [ -x "$FAKE_BIN/tmux" ]
}

@test "XDG directories are used where the installer uses them" {
  mkdir -p "$TEST_HOME/xdg/nvim"
  echo local >"$PROFILE"
  ln -s "$REPO/nvim/init.vim" "$TEST_HOME/xdg/nvim/init.vim"
  put data/nvim/site/autoload/plug.vim
  put data/nvim/plugged/some-plugin/file

  run in_test_home XDG_CONFIG_HOME="$TEST_HOME/xdg" XDG_DATA_HOME="$TEST_HOME/data" \
    "$REPO/uninstall.sh" --force </dev/null

  [ "$status" -eq 0 ]
  diff /dev/null <(home_files)
}

# put_neovide <directory> — an app there, and the config that the installer writes.
put_neovide() {
  mkdir -p "$1/Neovide.app/Contents"
  echo 0.17.4 >"$1/Neovide.app/Contents/Info.plist"
  put .config/neovide/config.toml 'neovim-bin = "/somewhere/nvim"'
}

# assert_neovide_left <directory> — the last run succeeded, and left and named both.
assert_neovide_left() {
  [ "$status" -eq 0 ]
  assert_output_contains "$1/Neovide.app — "
  assert_output_contains "$TEST_HOME/.config/neovide/config.toml — "
  diff <(echo 0.17.4) "$1/Neovide.app/Contents/Info.plist"
  diff <(echo 'neovim-bin = "/somewhere/nvim"') "$TEST_HOME/.config/neovide/config.toml"
}

@test "naming neovide leaves the app and its config, and says so" {
  put_neovide "$APPLICATIONS"
  run uninstall --force neovide
  assert_neovide_left "$APPLICATIONS"
}

@test "a full uninstall leaves an app in ~/Applications and its config, and says so" {
  install_all portable Darwin
  put_neovide "$TEST_HOME/Applications"

  run uninstall --force

  assert_neovide_left "$TEST_HOME/Applications"
  diff <(printf '%s\n' .config/neovide/config.toml Applications/Neovide.app/Contents/Info.plist) <(home_files)
}

# assert_check_fails <path under HOME> — while it cannot be read, a run fails and
# keeps the path and the profile file; once it can, a re-run removes everything.
assert_check_fails() {
  chmod 000 "$TEST_HOME/$1"
  run uninstall --force
  [ "$status" -ne 0 ]
  assert_output_contains "$TEST_HOME/$1 — cannot be read"
  [ -e "$TEST_HOME/$1" ]
  [ -e "$PROFILE" ]

  # Also when there is nothing else to remove.
  run uninstall --force nvim
  [ "$status" -ne 0 ]

  chmod 755 "$TEST_HOME/$1"
  assert_uninstalls_all
}

@test "a font that cannot be read fails the run and is removed by a later one" {
  install_all local Darwin
  assert_check_fails "Library/Fonts/$(font_file Bold)"
}

@test "a versions directory that cannot be read fails the run and is removed by a later one" {
  install_all portable Darwin
  assert_check_fails .local/nvim
}

@test "a profile file that cannot be read fails the run and is removed by a later one" {
  install_all server Linux
  assert_check_fails .dotfiles-profile
}
