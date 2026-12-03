#!/usr/bin/env bats
# Runs install.sh as a separate process against a throwaway HOME. The only
# inputs are stdin, that HOME and fake commands on PATH; assertions are on
# exit status, messages, links and the profile file.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir "$TEST_HOME" "$FAKE_BIN" "$BATS_TEST_TMPDIR/tmp"
  PROFILE="$TEST_HOME/.dotfiles-profile"

  # No test may reach the network.
  fake_command curl 'exit 7'
  fake_command wget 'exit 4'
  fake_os Darwin
}

fake_command() {
  printf '#!/bin/sh\n%s\n' "$2" >"$FAKE_BIN/$1"
  chmod +x "$FAKE_BIN/$1"
}

# fake_os Darwin|Linux — what uname reports to the installer.
fake_os() {
  local machine=x86_64
  [ "$1" = Darwin ] && machine=arm64
  fake_command uname "case \"\$1\" in -m) echo $machine ;; *) echo $1 ;; esac"
}

# An nvim already unpacked at the pinned version, which the installer reuses.
fake_pinned_nvim() {
  local version
  version="$(sed -n "s/^NVIM_VERSION='\(.*\)'$/\1/p" "$REPO/install-pins.env")"
  NVIM_BIN="$TEST_HOME/.local/nvim/$version/bin/nvim"
  mkdir -p "$(dirname "$NVIM_BIN")"
  printf '#!/bin/sh\nexit 0\n' >"$NVIM_BIN"
  chmod +x "$NVIM_BIN"
}

# install_answering <profile> — env -i keeps the developer's HOME, XDG
# directories and PATH out of the run.
install_answering() {
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" <<<"$1"
}

# Plain [ ] and grep throughout: on bash 3.2 a failing [[ ]] in the middle of
# a test does not fail it.
assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

# Every symlink in HOME, relative to it.
home_links() {
  (cd "$TEST_HOME" && find . -type l | sed 's|^\./||' | LC_ALL=C sort)
}

PORTABLE_DARWIN_DOTFILES='.bash_aliases
.bash_aliases-darwin
.bash_profile
.bashrc
.bashrc-darwin
.zprofile
.zshenv
.zshrc'

PORTABLE_LINUX_DOTFILES='.bash_aliases
.bash_aliases-linux
.bash_profile
.bashrc
.bashrc-linux
.zprofile
.zshenv
.zshrc'

# assert_portable_install <dotfiles> — exactly the links of a portable run.
assert_portable_install() {
  local expected rel
  expected="$(printf '%s\n' "$1" .config/nvim/init.vim .local/bin/nvim .local/bin/vi | LC_ALL=C sort)"
  diff <(printf '%s\n' "$expected") <(home_links)

  for rel in $1; do
    [ "$(readlink "$TEST_HOME/$rel")" = "$REPO/$rel" ]
  done
  [ "$(readlink "$TEST_HOME/.config/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
  [ "$(readlink "$TEST_HOME/.local/bin/nvim")" = "$NVIM_BIN" ]
  [ "$(readlink "$TEST_HOME/.local/bin/vi")" = "$NVIM_BIN" ]

  diff <(echo portable) "$PROFILE"
}

@test "portable on macOS creates the links and writes the profile file" {
  fake_pinned_nvim

  run install_answering portable

  [ "$status" -eq 0 ]
  assert_output_contains 'vim-plug — skipped (profile portable)'
  assert_output_contains 'complete — profile=portable os=darwin'
  assert_portable_install "$PORTABLE_DARWIN_DOTFILES"
}

@test "portable on Linux links the Linux bash files" {
  fake_os Linux
  fake_pinned_nvim

  run install_answering portable

  [ "$status" -eq 0 ]
  assert_output_contains 'complete — profile=portable os=linux'
  assert_portable_install "$PORTABLE_LINUX_DOTFILES"
}

@test "re-running succeeds and reports existing links as already correct" {
  fake_pinned_nvim
  run install_answering portable
  [ "$status" -eq 0 ]

  run install_answering portable

  [ "$status" -eq 0 ]
  local rel
  for rel in $PORTABLE_DARWIN_DOTFILES; do
    assert_output_contains "link $TEST_HOME/$rel: already correct -> $REPO/$rel"
  done
  assert_output_contains "link $TEST_HOME/.config/nvim/init.vim: already correct -> $REPO/nvim/init.vim"
  assert_output_contains "neovim — link already correct: $TEST_HOME/.local/bin/nvim"
  assert_output_contains "vi — already correct: $TEST_HOME/.local/bin/vi"
  assert_portable_install "$PORTABLE_DARWIN_DOTFILES"
}

@test "a conflicting file in HOME stops the run with no dotfile linked" {
  fake_pinned_nvim
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  assert_output_contains 'aborting (no changes)'
  diff <(echo 'my own zshrc') "$TEST_HOME/.zshrc"
  # The Neovim links and the profile file are in place before the links are
  # checked, so both stay.
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
  diff <(echo portable) "$PROFILE"
}

@test "server on a non-Linux OS stops without writing the profile file" {
  fake_pinned_nvim

  run install_answering server

  [ "$status" -ne 0 ]
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "a Neovim failure leaves the profile file unwritten" {
  # No unpacked nvim, so the installer has to download and the fake curl fails.
  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains 'download failed (curl exit=7'
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "a Neovim failure leaves an existing profile file unchanged" {
  echo local >"$PROFILE"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains 'download failed (curl exit=7'
  diff <(echo local) "$PROFILE"
}
