# shellcheck shell=bash
# shellcheck disable=SC2034 # the constants are for the scripts that source this
# What install.sh puts where: setting names, home links, install locations, pins
# and the test for "is this link ours?". Sourced by install.sh and
# uninstall.sh, so that one can remove what the other places. The steps of
# a download are in install.sh (install-neovide.sh for Neovide); a tool that it
# unpacks under ~/.local needs its line in dotfiles_plan_tools here.
#
# The sourcing script first sets DOTFILES_COMMAND to its own name without .sh;
# it labels the messages. Sourcing reads install-pins.env and exits when that
# file is unusable; nothing is changed.

PROFILE_FILE="${HOME}/.dotfiles-profile"
DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

dotfiles_msg() {
  printf '%s\n' "$*" >&2
}

# MesloLGS Nerd Font Mono (macOS local): these four faces of Meslo.tar.xz, each
# pinned as MESLO_SHA256_<style>.
NERD_FONT_STYLES='Regular Bold Italic BoldItalic'

# Loads install-pins.env (shared with Install-Dotfiles.ps1; format contract
# is in that file). Only KEY='value' lines are accepted and nothing is
# executed, so every script reads exactly the same values.
dotfiles_load_pins() {
  local file="${DOTFILES_ROOT}/install-pins.env"
  local re="^([A-Za-z0-9_]+)='([^']*)'$"
  local line n=0 key
  if [[ ! -f "$file" ]]; then
    dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: stopped — missing $file (pinned versions); restore it from git"
    exit 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ ! "$line" =~ $re ]]; then
      dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: stopped — $file line $n is not KEY='value': $line"
      exit 1
    fi
    printf -v "PIN_${BASH_REMATCH[1]}" '%s' "${BASH_REMATCH[2]}"
  done <"$file"
  for key in NVIM_VERSION NVIM_SHA256_macos_arm64 NVIM_SHA256_macos_x86_64 \
    NVIM_SHA256_linux_arm64 NVIM_SHA256_linux_x86_64 VIM_PLUG_COMMIT VIM_PLUG_SHA256 \
    NERD_FONTS_VERSION NERD_FONTS_MESLO_SHA256 \
    MESLO_SHA256_${NERD_FONT_STYLES// / MESLO_SHA256_} \
    TMUX_VERSION TMUX_SHA256_linux_arm64 TMUX_SHA256_linux_x86_64 \
    LAZYGIT_VERSION LAZYGIT_SHA256_darwin_arm64 LAZYGIT_SHA256_darwin_x86_64 \
    LAZYGIT_SHA256_linux_arm64 LAZYGIT_SHA256_linux_x86_64 \
    NEOVIDE_VERSION NEOVIDE_SHA256_macos_arm64 NEOVIDE_SHA256_macos_x86_64; do
    key="PIN_${key}"
    if [[ -z "${!key:-}" ]]; then
      dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: stopped — $file has no value for ${key#PIN_}"
      exit 1
    fi
  done
}
dotfiles_load_pins

# Programs are linked here; .bashrc and .zshenv put it on PATH.
NVIM_LINK_DIR="${HOME}/.local/bin"

# Each *_INSTALL_DIR is the pinned version, unpacked; other versions are its
# siblings. The program is bin/nvim in it for Neovim, and tmux (Linux only) or
# lazygit at its top.
NVIM_INSTALL_DIR="${HOME}/.local/nvim/${PIN_NVIM_VERSION}"
TMUX_INSTALL_DIR="${HOME}/.local/tmux/${PIN_TMUX_VERSION}"
TMUX_LINK="${NVIM_LINK_DIR}/tmux"
LAZYGIT_INSTALL_DIR="${HOME}/.local/lazygit/${PIN_LAZYGIT_VERSION}"
LAZYGIT_LINK="${NVIM_LINK_DIR}/lazygit"

VIM_PLUG_AUTOLOAD="${XDG_DATA_HOME:-${HOME}/.local/share}/nvim/site/autoload/plug.vim"
# vim-plug's own default for Neovim.
VIM_PLUGIN_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/nvim/plugged"
NERD_FONT_DIR="${HOME}/Library/Fonts"

# macOS: Neovide.app may be in either of these. The variable is only for the
# tests, which must not touch the real /Applications.
APPLICATIONS_DIR="${DOTFILES_APPLICATIONS_DIR:-/Applications}"
USER_APPLICATIONS_DIR="${HOME}/Applications"
# Where Neovide opened from Finder reads its config: a GUI app does not get the
# shell's XDG_CONFIG_HOME, so that is ignored here too.
NEOVIDE_CONFIG="${HOME}/.config/neovide/config.toml"

dotfiles_detect_os() {
  local sys
  sys="$(uname -s)"
  case "$sys" in
    Darwin)
      printf '%s\n' 'darwin'
      ;;
    Linux)
      printf '%s\n' 'linux'
      ;;
    MINGW* | MSYS* | CYGWIN* | Windows_NT*)
      printf '%s\n' 'windows'
      ;;
    *)
      dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: error — unsupported OS (uname -s=$sys)"
      return 1
      ;;
  esac
}

# Every setting name (GLOSSARY: セッティング), in the order they are installed.
ALL_SETTINGS='bash zsh tmux lazygit git nvim neovide'

ALL_PROFILES='portable local server'

# dotfiles_profile_settings <profile> <os> — the settings that exist there.
dotfiles_profile_settings() {
  case "$1" in
    portable) printf '%s\n' 'bash zsh nvim' ;;
    local)
      if [[ "$2" == darwin ]]; then
        printf '%s\n' "$ALL_SETTINGS"
      else
        printf '%s\n' "$(dotfiles_without_word "$ALL_SETTINGS" neovide)"
      fi
      ;;
    server) printf '%s\n' 'bash tmux lazygit nvim' ;;
  esac
}

# dotfiles_setting_profiles <setting> <os> — prints the profiles that have the
# setting on that OS, separated by ", "; nothing when none has.
dotfiles_setting_profiles() {
  local profile profiles=''
  for profile in $ALL_PROFILES; do
    if dotfiles_has_word "$(dotfiles_profile_settings "$profile" "$2")" "$1"; then
      profiles="${profiles:+$profiles, }$profile"
    fi
  done
  printf '%s\n' "$profiles"
}

# Whether the nvim setting of a profile includes vim-plug and the plugins.
dotfiles_profile_has_plugins() {
  [[ "$1" == local || "$1" == server ]]
}

# dotfiles_profile_has_font <profile> <os> — the same for the Nerd Font.
dotfiles_profile_has_font() {
  [[ "$1" == local && "$2" == darwin ]]
}

# dotfiles_has_word <space-separated list> <word>
dotfiles_has_word() {
  local word
  for word in $1; do
    [[ "$word" == "$2" ]] && return 0
  done
  return 1
}

# dotfiles_without_word <space-separated list> <word> — prints the list without it.
dotfiles_without_word() {
  local word rest=''
  for word in $1; do
    [[ "$word" == "$2" ]] || rest="${rest:+$rest }$word"
  done
  printf '%s\n' "$rest"
}

# Rejects every argument that is not a setting name, before anything changes.
dotfiles_check_names() {
  local arg bad=0
  for arg in "$@"; do
    if ! dotfiles_has_word "$ALL_SETTINGS" "$arg"; then
      dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: stopped — '$arg' is not a setting name; use one of: $ALL_SETTINGS (see ./${DOTFILES_COMMAND}.sh --help). Nothing was changed"
      bad=1
    fi
  done
  return "$bad"
}

# dotfiles_order_settings <name>... — prints the checked names once each, in
# ALL_SETTINGS order.
dotfiles_order_settings() {
  local setting ordered=''
  for setting in $ALL_SETTINGS; do
    if dotfiles_has_word "$*" "$setting"; then
      ordered="${ordered:+$ordered }$setting"
    fi
  done
  printf '%s\n' "$ordered"
}

# Prints the saved profile. Fails, saying why, when the file is missing or holds
# anything else.
dotfiles_read_profile_file() {
  local line
  if [[ ! -f "$PROFILE_FILE" ]]; then
    dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: error — missing $PROFILE_FILE"
    return 1
  fi
  line="$(head -n 1 "$PROFILE_FILE" | tr -d '[:space:]')"
  if ! dotfiles_has_word "$ALL_PROFILES" "$line"; then
    dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: error — $PROFILE_FILE must contain one line: portable, local, or server (got: $line)"
    return 1
  fi
  printf '%s\n' "$line"
}

# dotfiles_plan_links <profile> <os> <settings>
# Prints lines: setting<TAB>home_path<TAB>repo_relative_path
# The settings may include ones the profile does not have. A link that several of
# them need is printed once, for one of them.
dotfiles_plan_links() {
  local profile="$1"
  local os="$2"
  local setting files rel base

  for setting in $3; do
    case "$setting" in
      bash)
        files='.bashrc .bash_profile .bash_aliases .git-files.sh'
        if [[ "$os" == linux ]]; then
          files="$files .bashrc-linux .bash_aliases-linux"
        elif [[ "$os" == darwin ]]; then
          files="$files .bashrc-darwin .bash_aliases-darwin"
        fi
        ;;
      zsh)
        files='.zshenv .zprofile .zshrc .lscolors'
        # bash and zsh share this file; plan its link once.
        dotfiles_has_word "$3" bash || files="$files .git-files.sh"
        ;;
      tmux)
        files='.tmux.conf'
        # tmux-project builds the sessions iTerm2 shows with -CC: local only.
        if [[ "$profile" == local ]]; then
          printf '%s\t%s\t%s\n' tmux "${NVIM_LINK_DIR}/tmux-project" 'tmux/tmux-project'
        fi
        ;;
      git) files='.gitconfig' ;;
      nvim)
        # Every profile gets the same init; it reads ~/.dotfiles-profile itself.
        printf '%s\t%s\t%s\n' nvim "${XDG_CONFIG_HOME:-${HOME}/.config}/nvim/init.vim" 'nvim/init.vim'
        continue
        ;;
      lazygit)
        # Where lazygit looks: XDG_CONFIG_HOME when set, else the OS default.
        base="${HOME}/.config"
        [[ "$os" != darwin ]] || base="${HOME}/Library/Application Support"
        printf '%s\t%s\t%s\n' lazygit "${XDG_CONFIG_HOME:-$base}/lazygit/config.yml" 'lazygit/config.yml'
        continue
        ;;
      # Its config is a file of its own, not a link.
      neovide) continue ;;
    esac

    for rel in $files; do
      printf '%s\t%s\t%s\n' "$setting" "${HOME}/${rel}" "$rel"
    done
  done
}

# dotfiles_plan_tools <os> <settings>
# Prints a line for each tool the installer unpacks under ~/.local:
# install_dir<TAB>path of the program in it<TAB>its links in NVIM_LINK_DIR
# (space-separated names)
dotfiles_plan_tools() {
  local setting
  for setting in $2; do
    case "$setting" in
      tmux) [[ "$1" != linux ]] || printf '%s\t%s\t%s\n' "$TMUX_INSTALL_DIR" tmux tmux ;;
      lazygit) printf '%s\t%s\t%s\n' "$LAZYGIT_INSTALL_DIR" lazygit lazygit ;;
      nvim) printf '%s\t%s\t%s\n' "$NVIM_INSTALL_DIR" bin/nvim 'nvim vi' ;;
    esac
  done
}

# dotfiles_link_is_to <link> <target> — succeeds when link is a symlink with
# exactly that text: the test for a home link, whose target is DOTFILES_ROOT/<rel>.
dotfiles_link_is_to() {
  [[ -L "$1" && "$(readlink "$1")" == "$2" ]]
}

# dotfiles_link_is_own <link> <install dir> <path in it> — succeeds when link is
# a symlink the installer made for some version of the tool: its target is that
# path in a directory next to the install dir. The target's text decides, so a
# link whose version directory is gone is still ours; a link to a directory never
# is, since we only link programs.
dotfiles_link_is_own() {
  local versions="${2%/*}" current version
  [[ -L "$1" && ! -d "$1" ]] || return 1
  current="$(readlink "$1")"
  version="${current#"$versions/"}"
  version="${version%"/$3"}"
  [[ "$current" == "$versions/$version/$3" ]] || return 1
  case "$version" in
    '' | .* | */*) return 1 ;;
  esac
}

dotfiles_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    dotfiles_msg "dotfiles ${DOTFILES_COMMAND}: stopped: neither sha256sum nor shasum is available to verify checksums"
    return 1
  fi
}

dotfiles_font_file() {
  printf 'MesloLGSNerdFontMono-%s.ttf\n' "$1"
}

dotfiles_font_sha256() {
  local key="PIN_MESLO_SHA256_$1"
  printf '%s\n' "${!key}"
}
