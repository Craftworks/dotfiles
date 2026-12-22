# shellcheck shell=bash
# shellcheck disable=SC2154 # bats sets output
# Shared by install.bats and uninstall.bats: the throwaway HOME, the fake
# commands on PATH and the assertions both use. Load it, and call
# setup_throwaway_home from setup.

setup_throwaway_home() {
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
