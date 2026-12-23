#!/usr/bin/env bats
# Runs install.sh as install.bats does: Neovim, the PATH advice, the plugins and
# the font.

setup() {
  load installer-helpers
  setup_throwaway_home
}

@test "nvim on portable installs Neovim and init.vim without plugins" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_named nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'vim-plug — skipped (profile portable)'
  diff <(printf '%s\n' .config/nvim/init.vim .local/bin/nvim .local/bin/vi) <(home_links)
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

@test "fonts that already match the pins are not downloaded again, and the command is still printed" {
  fake_pinned_fonts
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
  # Nothing is served, so the download fails.
  fake_pinned_fonts
  place_font Regular 'a newer copy'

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
  match_pin "$ARCHIVE" NERD_FONTS_MESLO_SHA256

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
  fake_pinned_fonts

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
