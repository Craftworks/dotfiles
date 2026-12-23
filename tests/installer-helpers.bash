# shellcheck shell=bash
# Shared by the tests of install.sh (install.bats and install-*.bats) and by
# uninstall.bats: the throwaway HOME, runs of the installer, what it finds in
# HOME and on PATH, and the assertions on its links. Load it, and call
# setup_throwaway_home from setup. It brings helpers.bash with it.

load helpers

setup_throwaway_home() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  # Stands in for /Applications.
  APPLICATIONS="$BATS_TEST_TMPDIR/applications"
  mkdir "$TEST_HOME" "$FAKE_BIN" "$BATS_TEST_TMPDIR/tmp" "$APPLICATIONS"
  PROFILE="$TEST_HOME/.dotfiles-profile"

  # No test may reach the network.
  fake_download
  fake_command wget 'exit 4'
  # Nor the developer's Terminal.app; the installer only prints the command.
  fake_command osascript "touch '$BATS_TEST_TMPDIR/osascript-ran'"
  fake_os Darwin
}

# fake_download — the only curl that serves files and the only sha256sum, with
# nothing registered. They answer from what serve and match_pin register, in any
# order. curl appends the arguments of each call to CURL_LOG, a file that does
# not exist before the first call.
#
# A URL that is not registered fails with curl's exit status 7, and so does one
# registered with two files; contents that are not registered match no pin. A
# test may replace curl with one that fails.
fake_download() {
  CURL_LOG="$BATS_TEST_TMPDIR/curl-calls"
  SERVED="$BATS_TEST_TMPDIR/served" # lines of <part of URL><tab><file>
  PINNED="$BATS_TEST_TMPDIR/pinned" # contents, each in a file named by its checksum
  : >"$SERVED"
  mkdir "$PINNED"

  # shellcheck disable=SC2016 # expanded when the fake runs
  fake_command curl "log='$CURL_LOG' served='$SERVED'"'
echo "$*" >>"$log"
while [ $# -gt 1 ]; do [ "$1" != -o ] || out="$2"; shift; done
file=""
while IFS="	" read -r part candidate; do
  case "$1" in *"$part"*) ;; *) continue ;; esac
  [ "${file:-$candidate}" = "$candidate" ] || exit 7
  file="$candidate"
done <"$served"
[ -n "$file" ] || exit 7
cp "$file" "$out" && printf 200'
  # shellcheck disable=SC2016
  fake_command sha256sum "pinned='$PINNED'"'
sha=0000
for contents in "$pinned"/*; do
  ! cmp -s "$1" "$contents" || sha="${contents##*/}"
done
echo "$sha  -"'
}

# serve <part of URL> <file> — a download whose URL contains that part gets the
# file (an absolute path), as the file is when it is downloaded.
serve() {
  printf '%s\t%s\n' "$1" "$2" >>"$SERVED"
}

# match_pin <file> <pin key> — the contents that the file has now, and no
# others, get the checksum of that key in install-pins.env. Change the file
# afterwards to get a mismatch. Fails if the key is not there.
match_pin() {
  local sha
  sha="$(pin "$2")"
  [ -n "$sha" ] || {
    printf 'match_pin: no pin %s\n' "$2"
    return 1
  }
  cp "$1" "$PINNED/$sha"
}

# An nvim already unpacked at the pinned version, which the installer reuses.
fake_pinned_nvim() {
  local version
  version="$(pin NVIM_VERSION)"
  NVIM_BIN="$TEST_HOME/.local/nvim/$version/bin/nvim"
  mkdir -p "$(dirname "$NVIM_BIN")"
  printf '#!/bin/sh\nexit 0\n' >"$NVIM_BIN"
  chmod +x "$NVIM_BIN"
}

# A plug.vim in place that matches its pin, so the vim-plug step downloads
# nothing.
fake_plug_vim() {
  local plug_vim="$TEST_HOME/.local/share/nvim/site/autoload/plug.vim"
  mkdir -p "$(dirname "$plug_vim")"
  echo 'pinned plug.vim' >"$plug_vim"
  match_pin "$plug_vim" VIM_PLUG_SHA256
}

# in_test_home [<name>=<value>]... <script> [<argument>]... — runs install.sh or
# uninstall.sh with the throwaway HOME and APPLICATIONS. env -i keeps the
# developer's HOME, XDG directories and PATH out of the run. Every run of the two
# scripts that may look for Neovide goes through here, so that none reaches the
# real /Applications.
in_test_home() {
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" PATH="$FAKE_BIN:/usr/bin:/bin" \
    DOTFILES_APPLICATIONS_DIR="$APPLICATIONS" "$@"
}

# install_answering <line>... — a run with no arguments and these lines as stdin:
# the profile, and on macOS local the answer about Neovide. With no such line
# the input ends there, which declines it.
install_answering() {
  in_test_home "$REPO/install.sh" < <(printf '%s\n' "$@")
}

# install_named <setting>... — a run that names settings; stdin is empty, so
# a prompt for the profile would make it fail.
install_named() {
  in_test_home "$REPO/install.sh" "$@" </dev/null
}

# Every symlink in HOME, relative to it.
home_links() {
  (cd "$TEST_HOME" && find . -type l | sed 's|^\./||' | LC_ALL=C sort)
}

FONT_STYLES='Regular Bold Italic BoldItalic'

font_file() {
  printf 'MesloLGSNerdFontMono-%s.ttf' "$1"
}

# fake_pinned_fonts — a local machine with Neovim and vim-plug in place, where
# the contents "pinned <style>" match the pin of that font file. No font is
# placed (place_font does that) and none is served. Sets FONT_DIR, the user's
# font directory, and RELEASE, a directory with the four matching files.
fake_pinned_fonts() {
  local style
  FONT_DIR="$TEST_HOME/Library/Fonts"
  RELEASE="$BATS_TEST_TMPDIR/font-release"
  echo local >"$PROFILE"
  fake_pinned_nvim
  fake_plug_vim

  mkdir "$RELEASE"
  for style in $FONT_STYLES; do
    echo "pinned $style" >"$RELEASE/$(font_file "$style")"
    match_pin "$RELEASE/$(font_file "$style")" "MESLO_SHA256_$style"
  done
}

# fake_font_release — fake_pinned_fonts, and the font's URL gives ARCHIVE, a
# Meslo.tar.xz built from RELEASE that matches its pin.
fake_font_release() {
  fake_pinned_fonts
  ARCHIVE="$BATS_TEST_TMPDIR/Meslo.tar.xz"
  # The real archive holds many more faces; none of them may be installed.
  echo 'another face' >"$RELEASE/MesloLGSNerdFont-Regular.ttf"
  build_font_archive
  serve /Meslo.tar.xz "$ARCHIVE"
  match_pin "$ARCHIVE" NERD_FONTS_MESLO_SHA256
}

# (Re)builds ARCHIVE from the files in RELEASE; which contents match the pin
# stays as it was.
build_font_archive() {
  (cd "$RELEASE" && tar -cJf "$ARCHIVE" -- *)
}

# place_font <style> <contents> — a file already in the user's font directory.
place_font() {
  mkdir -p "$FONT_DIR"
  echo "$2" >"$FONT_DIR/$(font_file "$1")"
}

# fake_tmux <what tmux -V prints, or ''> — a tmux on PATH (macOS checks it).
fake_tmux() {
  fake_command tmux "[ \"\$1\" = -V ] && [ -n '$1' ] && echo '$1'; exit 0"
}

# fake_release <directory> <part of URL> <pin key> — a download whose URL
# contains that part gets an archive of the files in the directory, which
# matches the pin. Sets ARCHIVE, the path of the archive.
# shellcheck disable=SC2035 # the tests choose the names; none starts with -
fake_release() {
  ARCHIVE="$1.tar.gz"
  (cd "$1" && tar -czf "$ARCHIVE" *)
  serve "$2" "$ARCHIVE"
  match_pin "$ARCHIVE" "$3"
}

# fake_tmux_release <pin suffix> — a Linux server where tmux is all there is to
# download; the archive, like the real one, holds only the file tmux. Sets
# RELEASE, the directory it is built from.
# shellcheck disable=SC2034 # the tests read TMUX_DIR
fake_tmux_release() {
  TMUX_VERSION="$(pin TMUX_VERSION)"
  TMUX_DIR="$TEST_HOME/.local/tmux/$TMUX_VERSION"
  RELEASE="$BATS_TEST_TMPDIR/tmux-release"
  echo server >"$PROFILE"

  mkdir "$RELEASE"
  printf '#!/bin/sh\necho "tmux %s"\n' "$TMUX_VERSION" >"$RELEASE/tmux"
  chmod +x "$RELEASE/tmux"
  fake_release "$RELEASE" /tmux-builds/ "TMUX_SHA256_$1"
}

# fake_lazygit_release <pin suffix> [profile] — lazygit is all there is to
# download (profile local unless given); the archive, like the real one, holds
# LICENSE, README.md and lazygit. git on PATH is new enough unless a test
# replaces it.
# shellcheck disable=SC2034 # the tests read LAZYGIT_DIR
fake_lazygit_release() {
  LAZYGIT_VERSION="$(pin LAZYGIT_VERSION)"
  LAZYGIT_DIR="$TEST_HOME/.local/lazygit/$LAZYGIT_VERSION"
  RELEASE="$BATS_TEST_TMPDIR/lazygit-release"
  echo "${2:-local}" >"$PROFILE"
  fake_command git "echo 'git version 2.32.0'"

  mkdir "$RELEASE"
  printf '#!/bin/sh\necho "version=%s"\n' "$LAZYGIT_VERSION" >"$RELEASE/lazygit"
  chmod +x "$RELEASE/lazygit"
  echo 'license' >"$RELEASE/LICENSE"
  echo 'readme' >"$RELEASE/README.md"
  fake_release "$RELEASE" /lazygit/ "LAZYGIT_SHA256_$1"
}

# fake_server_releases — a Linux x86_64 server with Neovim and plug.vim in
# place, where tmux and lazygit are the downloads. No profile is saved.
fake_server_releases() {
  fake_os Linux x86_64
  fake_pinned_nvim
  fake_plug_vim
  fake_tmux_release linux_x86_64
  fake_lazygit_release linux_x86_64 server
  rm "$PROFILE"
}

# old_link <name> <target under HOME> — ~/.local/bin/<name> as a run with an
# older pin left it, with that version still unpacked.
old_link() {
  mkdir -p "$TEST_HOME/.local/bin" "$(dirname "$TEST_HOME/$2")"
  printf '#!/bin/sh\necho old\n' >"$TEST_HOME/$2"
  chmod +x "$TEST_HOME/$2"
  ln -s "$TEST_HOME/$2" "$TEST_HOME/.local/bin/$1"
}

# assert_link <name> <target> — ~/.local/bin/<name> in TEST_HOME is a symlink to
# exactly that target.
assert_link() {
  [ "$(readlink "$TEST_HOME/.local/bin/$1")" = "$2" ] || {
    printf '%s -> %s, expected %s\n' "$1" "$(readlink "$TEST_HOME/.local/bin/$1")" "$2"
    return 1
  }
}
