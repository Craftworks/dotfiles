#!/usr/bin/env bats
# Runs install.sh as a separate process against a throwaway HOME. The only
# inputs are arguments, stdin, that HOME, SHELL and PATH (with fake commands on
# it); assertions are on exit status, messages, links and the profile file.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir "$TEST_HOME" "$FAKE_BIN" "$BATS_TEST_TMPDIR/tmp"
  PROFILE="$TEST_HOME/.dotfiles-profile"

  # No test may reach the network.
  fake_command curl 'exit 7'
  fake_command wget 'exit 4'
  # Nor the developer's Terminal.app; the installer only prints the command.
  fake_command osascript "touch '$BATS_TEST_TMPDIR/osascript-ran'"
  fake_os Darwin
}

fake_command() {
  printf '#!/bin/sh\n%s\n' "$2" >"$FAKE_BIN/$1"
  chmod +x "$FAKE_BIN/$1"
}

# fake_os Darwin|Linux [machine] — what uname reports to the installer; the
# machine is arm64 on Darwin and x86_64 on Linux unless given.
fake_os() {
  local machine=x86_64
  [ "$1" = Darwin ] && machine=arm64
  [ -z "${2:-}" ] || machine="$2"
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

# A plug.vim that "matches" the pin, so the vim-plug step downloads nothing.
fake_plug_vim() {
  local sha
  sha="$(sed -n "s/^VIM_PLUG_SHA256='\(.*\)'$/\1/p" "$REPO/install-pins.env")"
  mkdir -p "$TEST_HOME/.local/share/nvim/site/autoload"
  touch "$TEST_HOME/.local/share/nvim/site/autoload/plug.vim"
  fake_command sha256sum "echo '$sha  -'"
}

# install_answering <profile> — env -i keeps the developer's HOME, XDG
# directories and PATH out of the run.
install_answering() {
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" <<<"$1"
}

# install_named <setting>... — a run that names settings; stdin is empty, so
# any prompt would make it fail.
install_named() {
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" "$@" </dev/null
}

# install_named_answering <profile> <setting>... — a run that names settings and
# is expected to ask for the profile.
install_named_answering() {
  local answer="$1"
  shift
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" "$@" <<<"$answer"
}

# Plain [ ] and grep throughout: on bash 3.2 a failing [[ ]] in the middle of
# a test does not fail it.
assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

assert_output_lacks() {
  if grep -qF -- "$1" <<<"$output"; then
    printf 'unexpected in output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  fi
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
.lscolors
.zprofile
.zshenv
.zshrc'

PORTABLE_LINUX_DOTFILES='.bash_aliases
.bash_aliases-linux
.bash_profile
.bashrc
.bashrc-linux
.lscolors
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
  assert_output_contains 're-run ./install.sh with no arguments and choose portable or local'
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

@test "naming one setting links only its files and keeps the profile file" {
  echo portable >"$PROFILE"

  run install_named zsh

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo portable) "$PROFILE"
  assert_output_contains 'installed settings: zsh'
  assert_output_contains 'ensure Neovim — skipped (nvim not named)'
  assert_output_contains 'vim-plug and Neovim plugins — skipped (nvim not named)'
}

@test "order and repeats of names do not matter" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_named nvim zsh nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: zsh nvim'
  diff <(printf '%s\n' .config/nvim/init.vim .local/bin/nvim .local/bin/vi .lscolors .zprofile .zshenv .zshrc) <(home_links)
}

@test "nvim on portable installs Neovim and init.vim without plugins" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'vim-plug — skipped (profile portable)'
  diff <(printf '%s\n' .config/nvim/init.vim .local/bin/nvim .local/bin/vi) <(home_links)
}

@test "bash and git on local link their own files, without Neovim or vim-plug" {
  echo local >"$PROFILE"

  run install_named git bash

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: bash git'
  assert_output_contains 'vim-plug and Neovim plugins — skipped (nvim not named)'
  diff <(printf '%s\n' .bash_aliases .bash_aliases-darwin .bash_profile .bashrc .bashrc-darwin \
    .git-completion.bash .git-prompt.sh .gitconfig) <(home_links)
}

@test "screen is rejected as an unknown setting" {
  fake_os Linux
  echo server >"$PROFILE"

  run install_named screen

  [ "$status" -ne 0 ]
  assert_output_contains "'screen' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
  diff <(echo server) "$PROFILE"
}

@test "cursor is rejected as an unknown setting" {
  echo local >"$PROFILE"

  run install_named cursor

  [ "$status" -ne 0 ]
  assert_output_contains "'cursor' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
  diff <(echo local) "$PROFILE"
}

@test "--help and -h list the settings and change nothing" {
  local flag setting
  for flag in --help -h; do
    run install_named zsh "$flag"

    [ "$status" -eq 0 ]
    for setting in bash zsh tmux lazygit git nvim; do
      grep -qE "^  $setting " <<<"$output"
    done
    [ -z "$(ls -A "$TEST_HOME")" ]
  done
}

@test "an unknown name stops the run even when other names are valid" {
  echo portable >"$PROFILE"

  run install_named zsh vim

  [ "$status" -ne 0 ]
  assert_output_contains "'vim' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
}

@test "a name the profile does not include stops the run even when others are included" {
  echo portable >"$PROFILE"

  run install_named zsh tmux

  [ "$status" -ne 0 ]
  assert_output_contains "'tmux' is not included in profile portable"
  assert_output_contains 'run ./install.sh with no arguments'
  [ -z "$(home_links)" ]
  diff <(echo portable) "$PROFILE"
}

@test "naming a setting without a profile file asks for the profile and installs only that setting" {
  run install_named_answering portable zsh

  [ "$status" -eq 0 ]
  assert_output_contains 'Select profile:'
  assert_output_contains 'installed settings: zsh'
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo portable) "$PROFILE"
}

@test "the profile file is written after the Neovim step and kept when links conflict" {
  fake_pinned_nvim
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_named_answering portable zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
  diff <(echo portable) "$PROFILE"
}

@test "a Neovim failure in a first named run leaves the profile file unwritten" {
  run install_named_answering portable zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains "not done: $PROFILE, dotfile links, vim-plug"
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "an unknown name is rejected before the profile prompt" {
  run install_named_answering portable vim

  [ "$status" -ne 0 ]
  assert_output_contains "'vim' is not a setting name"
  ! grep -qF 'Select profile:' <<<"$output" || false
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "a name the chosen profile does not include changes nothing, profile file included" {
  run install_named_answering portable zsh tmux

  [ "$status" -ne 0 ]
  assert_output_contains "'tmux' is not included in profile portable"
  assert_output_contains 're-run and choose a profile that includes it. Nothing was changed'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "choosing server on a non-Linux OS in a first named run changes nothing" {
  run install_named_answering server tmux

  [ "$status" -ne 0 ]
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  assert_output_contains 're-run and choose portable or local. Nothing was changed'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "a run that names settings after the first one does not prompt" {
  run install_named_answering portable zsh
  [ "$status" -eq 0 ]

  run install_named bash

  [ "$status" -eq 0 ]
  ! grep -qF 'Select profile:' <<<"$output" || false
  assert_output_contains 'using saved profile=portable'
}

@test "a profile prompt with no input left stops the run and changes nothing" {
  run install_named zsh

  [ "$status" -ne 0 ]
  assert_output_contains 'no profile was entered'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "an invalid profile file stops the run and is not overwritten" {
  echo laptop >"$PROFILE"

  run install_named zsh

  [ "$status" -ne 0 ]
  assert_output_contains 'must contain one line: portable, local, or server (got: laptop)'
  assert_output_contains 'Nothing was changed'
  diff <(echo laptop) "$PROFILE"
  [ -z "$(home_links)" ]
}

@test "a saved server profile on a non-Linux OS stops the run" {
  echo server >"$PROFILE"

  run install_named tmux nvim

  [ "$status" -ne 0 ]
  assert_output_contains "cannot install 'tmux nvim'"
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  assert_output_contains 'run ./install.sh with no arguments and choose portable or local'
  assert_output_contains 'Nothing was changed'
  diff <(echo server) "$PROFILE"
  [ -z "$(home_links)" ]
}

@test "a conflict in a setting that was not named does not block the run" {
  echo portable >"$PROFILE"
  echo 'my own bashrc' >"$TEST_HOME/.bashrc"

  run install_named zsh

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo 'my own bashrc') "$TEST_HOME/.bashrc"
}

@test "a conflict in a named setting stops the run before any link" {
  echo portable >"$PROFILE"
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_named bash zsh

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  [ -z "$(home_links)" ]
}

@test "a Neovim failure in a named run links nothing and keeps the profile file" {
  echo local >"$PROFILE"

  run install_named zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'not done: dotfile links, vim-plug'
  [ -z "$(home_links)" ]
  diff <(echo local) "$PROFILE"
}

# install_in_env <login shell> <extra PATH dir or ''> <setting>... — a named run
# where what the developer's shell would provide is chosen by the test.
install_in_env() {
  local shell="$1" dir="$2"
  shift 2
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" SHELL="$shell" \
    PATH="${dir:+$dir:}$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" "$@" </dev/null
}

@test "nvim without a shell setting asks to install bash or zsh for PATH" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_in_env /bin/zsh '' nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'run ./install.sh bash or ./install.sh zsh (login shell: zsh), then open a new shell'
}

@test "the PATH advice offers only the shell settings the profile includes" {
  fake_os Linux
  echo server >"$PROFILE"
  fake_pinned_nvim
  # server also runs vim-plug; the fake nvim accepts PlugInstall.
  fake_plug_vim

  run install_in_env /bin/zsh '' nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'run ./install.sh bash (login shell: zsh), then open a new shell'
}

@test "a linked setting for the login shell only needs a new shell" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_in_env /bin/zsh '' nvim zsh

  [ "$status" -eq 0 ]
  assert_output_contains 'open a new shell to start the pinned Neovim'
  assert_output_lacks './install.sh bash'
}

@test "a setting for another shell does not count for the login shell" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_in_env /bin/zsh '' nvim bash

  [ "$status" -eq 0 ]
  assert_output_contains 'run ./install.sh bash or ./install.sh zsh'
}

@test "no PATH advice when nvim and vi already start the pinned Neovim" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_in_env /bin/zsh "$TEST_HOME/.local/bin" nvim

  [ "$status" -eq 0 ]
  assert_output_lacks 'dotfiles install: PATH'
}

@test "server installs plugins with PlugInstall! so that a moved pin is applied" {
  fake_os Linux
  echo server >"$PROFILE"
  fake_pinned_nvim
  fake_plug_vim
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >>"$HOME/nvim-args"\n' >"$NVIM_BIN"

  run install_named nvim

  [ "$status" -eq 0 ]
  grep -qxF '+PlugInstall! --sync' "$TEST_HOME/nvim-args"
}

@test "a plugin check failure stops the run and shows the plugins it names" {
  fake_os Linux
  echo server >"$PROFILE"
  fake_pinned_nvim
  fake_plug_vim
  # Stands in for Neovim running the check and finding a plugin off its pin.
  cat >"$NVIM_BIN" <<'NVIM'
#!/bin/sh
case "$*" in
  *check-plugins.vim*) echo 'not at pinned commit: some-plugin'; exit 2 ;;
esac
NVIM

  run install_named nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'not at pinned commit: some-plugin'
  assert_output_contains 'stopped at step 5/5'
}

FONT_STYLES='Regular Bold Italic BoldItalic'

font_file() {
  printf 'MesloLGSNerdFontMono-%s.ttf' "$1"
}

pin() {
  sed -n "s/^$1='\(.*\)'$/\1/p" "$REPO/install-pins.env"
}

# A local machine with Neovim and vim-plug in place, so the font is all there is
# to download. curl serves a Meslo.tar.xz built here from stand-in files and
# logs each call; sha256sum answers with the pinned value for exactly that
# archive and those contents.
fake_font_release() {
  local style cases=''
  FONT_DIR="$TEST_HOME/Library/Fonts"
  RELEASE="$BATS_TEST_TMPDIR/release"
  ARCHIVE="$BATS_TEST_TMPDIR/Meslo.tar.xz"
  CURL_LOG="$BATS_TEST_TMPDIR/curl-calls"
  echo local >"$PROFILE"
  fake_pinned_nvim
  fake_plug_vim

  mkdir "$RELEASE"
  for style in $FONT_STYLES; do
    echo "pinned $style" >"$RELEASE/$(font_file "$style")"
    cases="$cases 'pinned $style') sha='$(pin "MESLO_SHA256_$style")' ;;"
  done
  # The real archive holds many more faces; none of them may be installed.
  echo 'another face' >"$RELEASE/MesloLGSNerdFont-Regular.ttf"
  build_font_archive
  cp "$ARCHIVE" "$BATS_TEST_TMPDIR/pinned.tar.xz"

  fake_command sha256sum "sha=0000
case \$1 in
  */plug.vim) sha='$(pin VIM_PLUG_SHA256)' ;;
  */Meslo.tar.xz) cmp -s \"\$1\" '$BATS_TEST_TMPDIR/pinned.tar.xz' && sha='$(pin NERD_FONTS_MESLO_SHA256)' ;;
  *) case \$(cat \"\$1\") in $cases esac ;;
esac
echo \"\$sha  -\""
  fake_command curl "echo \"\$*\" >>'$CURL_LOG'
while [ \$# -gt 1 ]; do [ \"\$1\" != -o ] || cp '$ARCHIVE' \"\$2\"; shift; done
printf 200"
}

# (Re)builds the served archive from the files in RELEASE.
build_font_archive() {
  (cd "$RELEASE" && tar -cJf "$ARCHIVE" *)
}

# Exactly the four files, each with its pinned contents.
assert_pinned_fonts() {
  local style
  diff <(for style in $FONT_STYLES; do font_file "$style"; echo; done | LC_ALL=C sort) \
    <(ls -A "$FONT_DIR" | LC_ALL=C sort)
  for style in $FONT_STYLES; do
    diff <(echo "pinned $style") "$FONT_DIR/$(font_file "$style")"
  done
}

assert_terminal_command() {
  assert_output_contains "osascript -e 'tell application \"Terminal\" to set font name of default settings to \"MesloLGSNFM-Regular\"'"
}

@test "nvim on macOS local installs the four pinned font files and prints the Terminal.app command" {
  fake_font_release

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_pinned_fonts
  assert_terminal_command
  grep -qF "/releases/download/$(pin NERD_FONTS_VERSION)/Meslo.tar.xz" "$CURL_LOG"
  [ ! -e "$BATS_TEST_TMPDIR/osascript-ran" ]
}

# place_font <style> <contents> — a file already in the user's font directory.
place_font() {
  mkdir -p "$FONT_DIR"
  echo "$2" >"$FONT_DIR/$(font_file "$1")"
}

@test "fonts that already match the pins are not downloaded again, and the command is still printed" {
  fake_font_release
  local style
  for style in $FONT_STYLES; do
    place_font "$style" "pinned $style"
  done

  run install_named nvim

  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  assert_pinned_fonts
  assert_terminal_command
}

@test "a differing and a missing font file are both replaced and named" {
  fake_font_release
  place_font Regular 'a newer copy'
  place_font Italic 'pinned Italic'
  place_font BoldItalic 'pinned BoldItalic'

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_pinned_fonts
  assert_output_contains "$(font_file Regular) differs from the pin"
  assert_output_contains "$(font_file Bold) is missing"
  assert_output_lacks "$(font_file Italic)"
  assert_output_lacks "$(font_file BoldItalic)"
}

@test "a failed font download stops the run, leaving a differing file and the links" {
  fake_font_release
  place_font Regular 'a newer copy'
  fake_command curl 'exit 7'

  run install_named nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'download failed (curl exit=7'
  assert_output_contains 'stopped at the font step'
  diff <(echo 'a newer copy') "$FONT_DIR/$(font_file Regular)"
  [ "$(ls -A "$FONT_DIR")" = "$(font_file Regular)" ]
  [ "$(readlink "$TEST_HOME/.config/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
}

@test "a font archive that does not match its pin places no font" {
  fake_font_release
  # Still unpacks to the pinned files, so only the archive check can refuse it.
  echo 'extra' >"$RELEASE/extra"
  build_font_archive

  run install_named nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'sha256 mismatch for Meslo.tar.xz'
  [ ! -e "$FONT_DIR" ]
}

@test "one unpacked font file that does not match its pin places none of the four" {
  fake_font_release
  echo 'tampered' >"$RELEASE/$(font_file BoldItalic)"
  build_font_archive
  cp "$ARCHIVE" "$BATS_TEST_TMPDIR/pinned.tar.xz"

  run install_named nvim

  [ "$status" -ne 0 ]
  assert_output_contains "sha256 mismatch for $(font_file BoldItalic)"
  [ ! -e "$FONT_DIR" ]
}

# assert_no_font_step — the run downloaded nothing and said nothing about
# Terminal.app.
assert_no_font_step() {
  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  [ ! -e "$FONT_DIR" ]
  assert_output_lacks 'osascript'
}

@test "no font outside macOS local with nvim" {
  fake_font_release

  run install_named bash zsh git
  assert_no_font_step

  echo portable >"$PROFILE"
  run install_named nvim
  assert_no_font_step

  fake_os Linux
  echo local >"$PROFILE"
  run install_named nvim
  assert_no_font_step
}

# fake_tmux <what tmux -V prints, or ''> — a tmux on PATH (macOS checks it).
fake_tmux() {
  fake_command tmux "[ \"\$1\" = -V ] && [ -n '$1' ] && echo '$1'; exit 0"
}

@test "tmux on macOS local with tmux 3.7 links ~/.tmux.conf and tmux-project, with no advice" {
  echo local >"$PROFILE"
  fake_tmux 'tmux 3.7'

  run install_named tmux

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .local/bin/tmux-project .tmux.conf) <(home_links)
  [ "$(readlink "$TEST_HOME/.tmux.conf")" = "$REPO/.tmux.conf" ]
  [ "$(readlink "$TEST_HOME/.local/bin/tmux-project")" = "$REPO/tmux/tmux-project" ]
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

  run install_named bash zsh tmux git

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

# fake_release <pin key> — curl serves an archive built here from the files in
# RELEASE and logs each call; sha256sum answers with the pin <pin key> for
# exactly that archive.
fake_release() {
  CURL_LOG="$BATS_TEST_TMPDIR/curl-calls"
  ARCHIVE="$BATS_TEST_TMPDIR/release.tar.gz"
  (cd "$RELEASE" && tar -czf "$ARCHIVE" *)
  cp "$ARCHIVE" "$BATS_TEST_TMPDIR/pinned.tar.gz"

  fake_command sha256sum "sha=0000
cmp -s \"\$1\" '$BATS_TEST_TMPDIR/pinned.tar.gz' && sha='$(pin "$1")'
echo \"\$sha  -\""
  fake_command curl "echo \"\$*\" >>'$CURL_LOG'
while [ \$# -gt 1 ]; do [ \"\$1\" != -o ] || cp '$ARCHIVE' \"\$2\"; shift; done
printf 200"
}

# fake_tmux_release <pin suffix> — a Linux server where tmux is all there is to
# download; the archive, like the real one, holds only the file tmux.
fake_tmux_release() {
  TMUX_VERSION="$(pin TMUX_VERSION)"
  TMUX_DIR="$TEST_HOME/.local/tmux/$TMUX_VERSION"
  RELEASE="$BATS_TEST_TMPDIR/release"
  echo server >"$PROFILE"

  mkdir "$RELEASE"
  printf '#!/bin/sh\necho "tmux %s"\n' "$TMUX_VERSION" >"$RELEASE/tmux"
  chmod +x "$RELEASE/tmux"
  fake_release "TMUX_SHA256_$1"
}

# assert_pinned_tmux <asset arch> — downloaded for that architecture, unpacked
# to the versioned directory and linked, next to ~/.tmux.conf; server gets no
# tmux-project.
assert_pinned_tmux() {
  grep -qF "/tmux/tmux-builds/releases/download/v$TMUX_VERSION/tmux-$TMUX_VERSION-linux-$1.tar.gz" "$CURL_LOG"
  [ -x "$TMUX_DIR/tmux" ]
  diff <(printf '%s\n' .local/bin/tmux .tmux.conf) <(home_links)
  [ "$(readlink "$TEST_HOME/.local/bin/tmux")" = "$TMUX_DIR/tmux" ]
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
  [ "$(readlink "$TEST_HOME/.local/bin/tmux")" = "$TMUX_DIR/tmux" ]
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

# fake_lazygit_release <pin suffix> [profile] — lazygit is all there is to
# download (profile local unless given); the archive, like the real one, holds
# LICENSE, README.md and lazygit. git on PATH is new enough unless a test
# replaces it.
fake_lazygit_release() {
  LAZYGIT_VERSION="$(pin LAZYGIT_VERSION)"
  LAZYGIT_DIR="$TEST_HOME/.local/lazygit/$LAZYGIT_VERSION"
  RELEASE="$BATS_TEST_TMPDIR/release"
  echo "${2:-local}" >"$PROFILE"
  fake_command git "echo 'git version 2.32.0'"

  mkdir "$RELEASE"
  printf '#!/bin/sh\necho "version=%s"\n' "$LAZYGIT_VERSION" >"$RELEASE/lazygit"
  chmod +x "$RELEASE/lazygit"
  echo 'license' >"$RELEASE/LICENSE"
  echo 'readme' >"$RELEASE/README.md"
  fake_release "LAZYGIT_SHA256_$1"
}

# assert_pinned_lazygit <asset os_arch> <config path under HOME> — downloaded
# for that OS and architecture, unpacked to the versioned directory and linked,
# and the config linked at that path; nothing else.
assert_pinned_lazygit() {
  grep -qF "/jesseduffield/lazygit/releases/download/v$LAZYGIT_VERSION/lazygit_${LAZYGIT_VERSION}_$1.tar.gz" "$CURL_LOG"
  [ -x "$LAZYGIT_DIR/lazygit" ]
  diff <(printf '%s\n' "$2" .local/bin/lazygit | LC_ALL=C sort) <(home_links)
  [ "$(readlink "$TEST_HOME/.local/bin/lazygit")" = "$LAZYGIT_DIR/lazygit" ]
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

# fake_server_releases — a Linux x86_64 server with Neovim and plug.vim in
# place, where tmux and lazygit are the downloads: curl serves the archive the
# URL names and logs each call, and sha256sum answers each archive's pin and
# plug.vim's.
fake_server_releases() {
  local dir="$BATS_TEST_TMPDIR/releases"
  CURL_LOG="$BATS_TEST_TMPDIR/curl-calls"
  TMUX_DIR="$TEST_HOME/.local/tmux/$(pin TMUX_VERSION)"
  LAZYGIT_DIR="$TEST_HOME/.local/lazygit/$(pin LAZYGIT_VERSION)"
  fake_os Linux x86_64
  fake_pinned_nvim
  mkdir -p "$TEST_HOME/.local/share/nvim/site/autoload" "$dir/tmux" "$dir/lazygit"
  touch "$TEST_HOME/.local/share/nvim/site/autoload/plug.vim"
  fake_command git "echo 'git version 2.39.5'"

  printf '#!/bin/sh\necho "tmux %s"\n' "$(pin TMUX_VERSION)" >"$dir/tmux/tmux"
  printf '#!/bin/sh\necho "version=%s"\n' "$(pin LAZYGIT_VERSION)" >"$dir/lazygit/lazygit"
  chmod +x "$dir/tmux/tmux" "$dir/lazygit/lazygit"
  echo 'license' >"$dir/lazygit/LICENSE"
  echo 'readme' >"$dir/lazygit/README.md"
  (cd "$dir/tmux" && tar -czf "$dir/tmux.tar.gz" tmux)
  (cd "$dir/lazygit" && tar -czf "$dir/lazygit.tar.gz" LICENSE README.md lazygit)

  fake_command sha256sum "sha=0000
case \"\$1\" in */plug.vim) sha='$(pin VIM_PLUG_SHA256)' ;; esac
cmp -s \"\$1\" '$dir/tmux.tar.gz' && sha='$(pin TMUX_SHA256_linux_x86_64)'
cmp -s \"\$1\" '$dir/lazygit.tar.gz' && sha='$(pin LAZYGIT_SHA256_linux_x86_64)'
echo \"\$sha  -\""
  fake_command curl "echo \"\$*\" >>'$CURL_LOG'
case \"\$*\" in
  */tmux-builds/*) src='$dir/tmux.tar.gz' ;;
  */lazygit/*) src='$dir/lazygit.tar.gz' ;;
  *) exit 22 ;;
esac
while [ \$# -gt 1 ]; do [ \"\$1\" != -o ] || cp \"\$src\" \"\$2\"; shift; done
printf 200"
}

# Exactly the links of a server run on Linux: bash, tmux (no tmux-project),
# lazygit and nvim, each pointing where it should.
assert_server_install() {
  local rel
  diff <(printf '%s\n' .bash_aliases .bash_aliases-linux .bash_profile .bashrc .bashrc-linux \
    .config/lazygit/config.yml .config/nvim/init.vim .local/bin/lazygit .local/bin/nvim \
    .local/bin/tmux .local/bin/vi .tmux.conf) <(home_links)
  for rel in .bash_aliases .bash_aliases-linux .bash_profile .bashrc .bashrc-linux .tmux.conf; do
    [ "$(readlink "$TEST_HOME/$rel")" = "$REPO/$rel" ]
  done
  [ "$(readlink "$TEST_HOME/.config/lazygit/config.yml")" = "$REPO/lazygit/config.yml" ]
  [ "$(readlink "$TEST_HOME/.config/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
  [ "$(readlink "$TEST_HOME/.local/bin/nvim")" = "$NVIM_BIN" ]
  [ "$(readlink "$TEST_HOME/.local/bin/vi")" = "$NVIM_BIN" ]
  [ "$(readlink "$TEST_HOME/.local/bin/tmux")" = "$TMUX_DIR/tmux" ]
  [ "$(readlink "$TEST_HOME/.local/bin/lazygit")" = "$LAZYGIT_DIR/lazygit" ]
  diff <(echo server) "$PROFILE"
}

@test "server on Linux with no arguments installs every setting, and a re-run downloads nothing" {
  fake_server_releases

  run install_answering server

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: bash tmux lazygit nvim'
  assert_output_contains 'complete — profile=server os=linux'
  assert_output_lacks 'warning'
  [ "$(grep -c . "$CURL_LOG")" -eq 2 ]
  grep -qF "/tmux-builds/releases/download/v$(pin TMUX_VERSION)/" "$CURL_LOG"
  grep -qF "/lazygit/releases/download/v$(pin LAZYGIT_VERSION)/" "$CURL_LOG"
  assert_server_install

  rm "$CURL_LOG"
  run install_answering server

  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  assert_output_contains "tmux — reusing earlier unpack at $TMUX_DIR"
  assert_output_contains "lazygit — reusing earlier unpack at $LAZYGIT_DIR"
  assert_output_contains "link $TEST_HOME/.tmux.conf: already correct -> $REPO/.tmux.conf"
  assert_output_contains 'complete — profile=server os=linux'
  assert_server_install
}

# A moved pin: the links the installer made for an older version follow it.

# old_link <name> <target under HOME> — ~/.local/bin/<name> as a run with an
# older pin left it, with that version still unpacked.
old_link() {
  mkdir -p "$TEST_HOME/.local/bin" "$(dirname "$TEST_HOME/$2")"
  printf '#!/bin/sh\necho old\n' >"$TEST_HOME/$2"
  chmod +x "$TEST_HOME/$2"
  ln -s "$TEST_HOME/$2" "$TEST_HOME/.local/bin/$1"
}

# assert_link <name> <target>
assert_link() {
  [ "$(readlink "$TEST_HOME/.local/bin/$1")" = "$2" ] || {
    printf '%s -> %s, expected %s\n' "$1" "$(readlink "$TEST_HOME/.local/bin/$1")" "$2"
    return 1
  }
}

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
