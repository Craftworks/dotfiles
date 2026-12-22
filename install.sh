#!/usr/bin/env bash
# Profile selection, Neovim bootstrap, ~/.dotfiles-profile, home → repo
# symlinks, vim-plug / PlugInstall (Unix), the Nerd Font (macOS local), tmux
# (pinned on Linux, checked on macOS) and lazygit, for all settings or the named
# ones. Run with --help for the command line.
set -euo pipefail

PROFILE_FILE="${HOME}/.dotfiles-profile"
# The caller's PATH, kept because the vim-plug step prepends to PATH.
CALLER_PATH="$PATH"
DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

dotfiles_msg() {
  printf '%s\n' "$*" >&2
}

# MesloLGS Nerd Font Mono (macOS local): these four faces of Meslo.tar.xz, each
# pinned as MESLO_SHA256_<style>.
NERD_FONT_STYLES='Regular Bold Italic BoldItalic'

# Loads install-pins.env (shared with Install-Dotfiles.ps1; format contract
# is in that file). Only KEY='value' lines are accepted and nothing is
# executed, so both installers read exactly the same values.
dotfiles_load_pins() {
  local file="${DOTFILES_ROOT}/install-pins.env"
  local re="^([A-Za-z0-9_]+)='([^']*)'$"
  local line n=0 key
  if [[ ! -f "$file" ]]; then
    dotfiles_msg "dotfiles install: stopped — missing $file (pinned versions); restore it from git"
    exit 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ ! "$line" =~ $re ]]; then
      dotfiles_msg "dotfiles install: stopped — $file line $n is not KEY='value': $line"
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
    LAZYGIT_SHA256_linux_arm64 LAZYGIT_SHA256_linux_x86_64; do
    key="PIN_${key}"
    if [[ -z "${!key:-}" ]]; then
      dotfiles_msg "dotfiles install: stopped — $file has no value for ${key#PIN_}"
      exit 1
    fi
  done
}
dotfiles_load_pins

VIM_PLUG_COMMIT="$PIN_VIM_PLUG_COMMIT"
VIM_PLUG_URL="https://raw.githubusercontent.com/junegunn/vim-plug/${VIM_PLUG_COMMIT}/plug.vim"
VIM_PLUG_SHA256="$PIN_VIM_PLUG_SHA256"
VIM_PLUG_AUTOLOAD="${XDG_DATA_HOME:-${HOME}/.local/share}/nvim/site/autoload/plug.vim"

NVIM_VERSION="$PIN_NVIM_VERSION"
NVIM_RELEASE_URL="https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}"
# Tarball is unpacked to NVIM_INSTALL_DIR; NVIM_LINK_DIR/nvim points at its
# bin/nvim. ~/.local/bin is put on PATH by .bashrc when it exists (XDG).
NVIM_INSTALL_DIR="${HOME}/.local/nvim/${NVIM_VERSION}"
NVIM_LINK_DIR="${HOME}/.local/bin"

NERD_FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/${PIN_NERD_FONTS_VERSION}/Meslo.tar.xz"
NERD_FONT_DIR="${HOME}/Library/Fonts"

TMUX_VERSION="$PIN_TMUX_VERSION"
TMUX_RELEASE_URL="https://github.com/tmux/tmux-builds/releases/download/v${TMUX_VERSION}"
# Linux: the archive holds the single file tmux, unpacked into TMUX_INSTALL_DIR
# and linked from the same ~/.local/bin as nvim.
TMUX_INSTALL_DIR="${HOME}/.local/tmux/${TMUX_VERSION}"
TMUX_LINK="${NVIM_LINK_DIR}/tmux"

LAZYGIT_VERSION="$PIN_LAZYGIT_VERSION"
LAZYGIT_RELEASE_URL="https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}"
# macOS and Linux: lazygit is taken out of the archive into LAZYGIT_INSTALL_DIR
# and linked from the same ~/.local/bin as nvim.
LAZYGIT_INSTALL_DIR="${HOME}/.local/lazygit/${LAZYGIT_VERSION}"
LAZYGIT_LINK="${NVIM_LINK_DIR}/lazygit"

# nvim-macos-arm64.tar.gz -> PIN_NVIM_SHA256_macos_arm64
dotfiles_nvim_asset_sha256() {
  local key="${1#nvim-}"
  key="PIN_NVIM_SHA256_${key%.tar.gz}"
  key="${key//-/_}"
  [[ -n "${!key:-}" ]] || return 1
  printf '%s\n' "${!key}"
}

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
      dotfiles_msg "dotfiles install: error — unsupported OS (uname -s=$sys)"
      return 1
      ;;
  esac
}

# Every setting name (GLOSSARY: セッティング), in the order they are installed.
ALL_SETTINGS='bash zsh tmux lazygit git nvim'

dotfiles_profile_settings() {
  case "$1" in
    portable) printf '%s\n' 'bash zsh nvim' ;;
    local) printf '%s\n' "$ALL_SETTINGS" ;;
    server) printf '%s\n' 'bash tmux lazygit nvim' ;;
  esac
}

dotfiles_setting_summary() {
  case "$1" in
    bash) printf '%s\n' 'bash startup and alias files (local: also git prompt and completion)' ;;
    zsh) printf '%s\n' '.zshenv, .zprofile, .zshrc, .lscolors' ;;
    tmux) printf '%s\n' ".tmux.conf (macOS: checks for tmux $TMUX_MIN_MAJOR.$TMUX_MIN_MINOR or later; Linux: pinned tmux; local: tmux-project)" ;;
    lazygit) printf '%s\n' 'pinned lazygit and its config.yml (warns when git is older than 2.32)' ;;
    git) printf '%s\n' '.gitconfig' ;;
    nvim) printf '%s\n' 'pinned Neovim, nvim and vi links, init.vim (local, server: plugins; macOS local: Nerd Font)' ;;
  esac
}

# dotfiles_has_word <space-separated list> <word>
dotfiles_has_word() {
  local word
  for word in $1; do
    [[ "$word" == "$2" ]] && return 0
  done
  return 1
}

dotfiles_usage() {
  local setting profile profiles
  printf '%s\n' \
    'Usage: ./install.sh [SETTING...]' \
    '       ./install.sh -h | --help' \
    '' \
    'With no SETTING, asks for the profile and installs every setting in it.' \
    "With SETTINGs, installs only those, using the profile saved in $PROFILE_FILE" \
    'without asking for it or rewriting that file. If the file does not exist yet,' \
    'asks for the profile and saves it.' \
    '' \
    'Settings [profiles that include them]:'
  for setting in $ALL_SETTINGS; do
    profiles=''
    for profile in portable local server; do
      if dotfiles_has_word "$(dotfiles_profile_settings "$profile")" "$setting"; then
        profiles="${profiles:+$profiles, }$profile"
      fi
    done
    printf '  %-7s %s [%s]\n' "$setting" "$(dotfiles_setting_summary "$setting")" "$profiles"
  done
}

# Rejects every argument that is not a setting name, before anything changes.
dotfiles_check_names() {
  local arg bad=0
  for arg in "$@"; do
    if ! dotfiles_has_word "$ALL_SETTINGS" "$arg"; then
      dotfiles_msg "dotfiles install: stopped — '$arg' is not a setting name; use one of: $ALL_SETTINGS (see ./install.sh --help). Nothing was changed"
      bad=1
    fi
  done
  return "$bad"
}

# dotfiles_check_in_profile <profile> <next step on rejection> <name>...
dotfiles_check_in_profile() {
  local profile="$1"
  local next="$2"
  local arg allowed bad=0
  shift 2
  allowed="$(dotfiles_profile_settings "$profile")"
  for arg in "$@"; do
    if ! dotfiles_has_word "$allowed" "$arg"; then
      dotfiles_msg "dotfiles install: stopped — '$arg' is not included in profile $profile (it has: $allowed); $next. Nothing was changed"
      bad=1
    fi
  done
  return "$bad"
}

# The profile for a run that names settings when the profile file exists: it is
# only read, so a bad one stops the run instead of being asked for again.
dotfiles_saved_profile() {
  if ! dotfiles_read_profile_file; then
    dotfiles_msg "dotfiles install: stopped — left $PROFILE_FILE as is; fix it, or run ./install.sh with no arguments to choose the profile again. Nothing was changed"
    return 1
  fi
}

dotfiles_prompt_profile() {
  local choice profile
  while true; do
    dotfiles_msg ''
    dotfiles_msg 'Select profile:'
    dotfiles_msg '  1) portable — borrowed machine, minimal setup'
    dotfiles_msg '  2) local    — your daily machine'
    dotfiles_msg '  3) server    — Linux server / SSH (Linux only)'
    printf 'Enter 1, 2, or 3 (or portable | local | server): ' >&2
    # Without this, closed stdin would repeat the invalid-choice message forever.
    # A last line with no newline still counts as input.
    if ! read -r choice && [[ -z "$choice" ]]; then
      dotfiles_msg ''
      dotfiles_msg 'dotfiles install: stopped — no profile was entered (stdin is closed); run interactively, or pipe in portable, local or server. Nothing was changed'
      return 1
    fi
    profile="${choice//[[:space:]]/}"
    case "$profile" in
      1 | portable)
        printf '%s\n' 'portable'
        return 0
        ;;
      2 | local)
        printf '%s\n' 'local'
        return 0
        ;;
      3 | server)
        printf '%s\n' 'server'
        return 0
        ;;
      *)
        dotfiles_msg "dotfiles install: invalid choice $choice — use 1–3 or portable | local | server"
        ;;
    esac
  done
}

dotfiles_read_profile_file() {
  local line
  if [[ ! -f "$PROFILE_FILE" ]]; then
    dotfiles_msg "dotfiles install: error — missing $PROFILE_FILE"
    return 1
  fi
  line="$(head -n 1 "$PROFILE_FILE" | tr -d '[:space:]')"
  case "$line" in
    portable | local | server)
      printf '%s\n' "$line"
      ;;
    *)
      dotfiles_msg "dotfiles install: error — $PROFILE_FILE must contain one line: portable, local, or server (got: $line)"
      return 1
      ;;
  esac
}

# dotfiles_plan_links <profile> <os> <settings>
# Prints lines: setting<TAB>home_path<TAB>repo_relative_path
dotfiles_plan_links() {
  local profile="$1"
  local os="$2"
  local setting files rel base

  for setting in $3; do
    case "$setting" in
      bash)
        files='.bashrc .bash_profile .bash_aliases'
        if [[ "$os" == linux ]]; then
          files="$files .bashrc-linux .bash_aliases-linux"
        elif [[ "$os" == darwin ]]; then
          files="$files .bashrc-darwin .bash_aliases-darwin"
        fi
        if [[ "$profile" == local ]]; then
          files="$files .git-prompt.sh .git-completion.bash"
        fi
        ;;
      zsh) files='.zshenv .zprofile .zshrc .lscolors' ;;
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
    esac

    for rel in $files; do
      if [[ ! -e "${DOTFILES_ROOT}/${rel}" ]]; then
        dotfiles_msg "dotfiles install: plan — skip $rel (not in repo)"
        continue
      fi
      printf '%s\t%s\t%s\n' "$setting" "${HOME}/${rel}" "$rel"
    done
  done
}

# dotfiles_report_settings <settings> <plan>
# A setting with no planned link had none of its files in the repo.
dotfiles_report_settings() {
  local setting installed='' skipped=''
  for setting in $1; do
    case $'\n'"$2" in
      *$'\n'"$setting"$'\t'*) installed="${installed:+$installed }$setting" ;;
      *) skipped="${skipped:+$skipped }$setting" ;;
    esac
  done
  dotfiles_msg "dotfiles install: installed settings: ${installed:-none}"
  if [[ -n "$skipped" ]]; then
    dotfiles_msg "dotfiles install: skipped settings (files not in repo): $skipped"
  fi
}

dotfiles_link_state() {
  local home_path="$1"
  local repo_abs="$2"

  if [[ ! -e "$home_path" ]]; then
    printf '%s\n' 'create'
    return 0
  fi
  if [[ -L "$home_path" ]] && [[ "$(readlink "$home_path")" == "$repo_abs" ]]; then
    printf '%s\n' 'ok'
    return 0
  fi
  printf '%s\n' 'conflict'
  return 0
}

# dotfiles_apply_symlinks <plan from dotfiles_plan_links>
# Checks every planned target before creating any link.
dotfiles_apply_symlinks() {
  local -a planned=()
  local line setting home rel repo_abs
  local conflict=0

  while IFS=$'\t' read -r setting home rel; do
    [[ -z "$rel" ]] && continue
    planned+=("${home}"$'\t'"${rel}")
  done <<<"$1"

  if [[ "${#planned[@]}" -eq 0 ]]; then
    dotfiles_msg 'dotfiles install: link — nothing to link'
    return 0
  fi

  dotfiles_msg "dotfiles install: link — preflight ${#planned[@]} target(s)"
  local state
  for line in "${planned[@]}"; do
    home="${line%%$'\t'*}"
    rel="${line#*$'\t'}"
    repo_abs="${DOTFILES_ROOT}/${rel}"
    state="$(dotfiles_link_state "$home" "$repo_abs")"
    case "$state" in
      ok)
        dotfiles_msg "dotfiles install: link $home: already correct -> $repo_abs"
        ;;
      create)
        dotfiles_msg "dotfiles install: link $home: will create -> $repo_abs"
        ;;
      conflict)
        dotfiles_msg "dotfiles install: link $home: conflict — exists and is not a symlink to $repo_abs; aborting (no changes)"
        conflict=1
        ;;
    esac
  done

  if [[ "$conflict" -ne 0 ]]; then
    exit 1
  fi

  local created=0
  local unchanged=0
  for line in "${planned[@]}"; do
    home="${line%%$'\t'*}"
    rel="${line#*$'\t'}"
    repo_abs="${DOTFILES_ROOT}/${rel}"

    if [[ -L "$home" ]] && [[ "$(readlink "$home")" == "$repo_abs" ]]; then
      unchanged=$((unchanged + 1))
      continue
    fi

    mkdir -p "$(dirname "$home")"
    ln -sfn "$repo_abs" "$home"
    dotfiles_msg "dotfiles install: link $home: created -> $repo_abs"
    created=$((created + 1))
  done

  dotfiles_msg "dotfiles install: link — done (created=$created, already_correct=$unchanged, total=${#planned[@]})"
}

# After installing nvim: if the caller's PATH does not start the pinned binary
# with both nvim and vi, says what to do. Only a linked bash / zsh setting puts
# NVIM_LINK_DIR on PATH, and only the login shell's own setting counts.
dotfiles_report_path() {
  local profile="$1"
  local target="${NVIM_INSTALL_DIR}/bin/nvim"
  local login="${SHELL:-}"
  local name found setting rc offered='' advice='' linked=0 reached=1

  for name in nvim vi; do
    found="$(PATH="$CALLER_PATH" command -v "$name" || true)"
    [[ -n "$found" && "$found" -ef "$target" ]] || reached=0
  done
  [[ "$reached" -eq 0 ]] || return 0

  login="${login##*/}"
  for setting in bash zsh; do
    dotfiles_has_word "$(dotfiles_profile_settings "$profile")" "$setting" || continue
    offered="${offered:+$offered }$setting"
    case "$login" in
      bash | zsh) [[ "$login" == "$setting" ]] || continue ;;
    esac
    # The file of each setting that adds NVIM_LINK_DIR to PATH.
    rc='.bashrc'
    [[ "$setting" == bash ]] || rc='.zshenv'
    [[ "$(dotfiles_link_state "${HOME}/${rc}" "${DOTFILES_ROOT}/${rc}")" != ok ]] || linked=1
  done

  if [[ "$linked" -eq 1 ]]; then
    advice='open a new shell to start the pinned Neovim with nvim and vi'
  else
    for setting in $offered; do
      advice="${advice:+$advice or }./install.sh $setting"
    done
    advice="nvim and vi do not start the pinned Neovim yet; run $advice (login shell: ${login:-unknown}), then open a new shell"
  fi
  dotfiles_msg "dotfiles install: PATH — $advice (for this shell only: export PATH=\"$NVIM_LINK_DIR:\$PATH\")"
}

# Prints the official tarball name for this machine, or fails with a reason.
# macOS: uname -m reports x86_64 inside a Rosetta-translated shell on Apple
# Silicon; sysctl.proc_translated=1 reveals that, and we pick arm64 so the
# binary matches the machine, not the translated shell (CONTRACTS.md).
dotfiles_nvim_asset() {
  local os="$1"
  local machine
  machine="$(uname -m)"
  case "$os" in
    darwin)
      if [[ "$machine" == x86_64 ]] && [[ "$(sysctl -n sysctl.proc_translated 2>/dev/null || true)" == 1 ]]; then
        machine=arm64
      fi
      case "$machine" in
        arm64) printf '%s\n' 'nvim-macos-arm64.tar.gz' ;;
        x86_64) printf '%s\n' 'nvim-macos-x86_64.tar.gz' ;;
        *)
          dotfiles_msg "dotfiles install: neovim — stopped: unsupported macOS architecture (uname -m=$machine)"
          return 1
          ;;
      esac
      ;;
    linux)
      case "$machine" in
        x86_64) printf '%s\n' 'nvim-linux-x86_64.tar.gz' ;;
        aarch64 | arm64) printf '%s\n' 'nvim-linux-arm64.tar.gz' ;;
        *)
          dotfiles_msg "dotfiles install: neovim — stopped: no official tarball for Linux architecture $machine (supported: x86_64, aarch64 / arm64); nothing was changed — on this machine use Vim with this config instead (README: Vim しか無いとき)"
          return 1
          ;;
      esac
      ;;
  esac
}

dotfiles_download() {
  local url="$1"
  local out="$2"
  local code rc
  if command -v curl >/dev/null 2>&1; then
    rc=0
    code="$(curl -fsSL --connect-timeout 15 --max-time 600 --retry 2 -o "$out" -w '%{http_code}' "$url")" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
      dotfiles_msg "dotfiles install: stopped: download failed (curl exit=$rc, HTTP ${code:-none}) for $url"
      return 1
    fi
  elif command -v wget >/dev/null 2>&1; then
    if ! wget -q -T 30 -t 2 -O "$out" "$url"; then
      dotfiles_msg "dotfiles install: stopped: download failed (wget) for $url"
      return 1
    fi
  else
    dotfiles_msg 'dotfiles install: stopped: neither curl nor wget is available to download'
    return 1
  fi
}

dotfiles_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    dotfiles_msg 'dotfiles install: stopped: neither sha256sum nor shasum is available to verify checksums'
    return 1
  fi
}

# Unpacks the pinned tarball into NVIM_INSTALL_DIR. The directory only
# appears once download, checksum, unpack, and a --version run all pass,
# so a failed run leaves nothing half-installed and a re-run starts clean.
# Runs in a subshell so the EXIT trap removes the work dir on every path.
dotfiles_nvim_install_tarball() (
  os="$1"
  asset="$(dotfiles_nvim_asset "$os")" || exit 1
  expected="$(dotfiles_nvim_asset_sha256 "$asset")"

  if [[ -e "$NVIM_INSTALL_DIR" ]]; then
    dotfiles_msg "dotfiles install: neovim — stopped: $NVIM_INSTALL_DIR exists but has no runnable bin/nvim; remove it and re-run"
    exit 1
  fi
  if ! mkdir -p "$(dirname "$NVIM_INSTALL_DIR")" ||
    ! work="$(mktemp -d "$(dirname "$NVIM_INSTALL_DIR")/.download.XXXXXX")"; then
    dotfiles_msg "dotfiles install: neovim — stopped: cannot create a work directory under $(dirname "$NVIM_INSTALL_DIR")"
    exit 1
  fi
  # shellcheck disable=SC2064
  trap "rm -rf '$work'" EXIT

  start_ts=$(date +%s)
  dotfiles_msg "dotfiles install: neovim — downloading $NVIM_RELEASE_URL/$asset"
  dotfiles_download "$NVIM_RELEASE_URL/$asset" "$work/$asset" || exit 1

  actual="$(dotfiles_sha256 "$work/$asset")" || exit 1
  if [[ "$actual" != "$expected" ]]; then
    dotfiles_msg "dotfiles install: neovim — stopped: sha256 mismatch for $asset (expected $expected, got $actual)"
    exit 1
  fi

  mkdir "$work/unpacked" || exit 1
  if ! tar -xzf "$work/$asset" -C "$work/unpacked" --strip-components=1; then
    dotfiles_msg "dotfiles install: neovim — stopped: could not unpack $asset (tar failed)"
    exit 1
  fi
  if ! "$work/unpacked/bin/nvim" --version >/dev/null 2>&1; then
    dotfiles_msg "dotfiles install: neovim — stopped: unpacked bin/nvim does not run on this machine ($asset)"
    exit 1
  fi
  if ! mv "$work/unpacked" "$NVIM_INSTALL_DIR"; then
    dotfiles_msg "dotfiles install: neovim — stopped: could not move the unpacked tree to $NVIM_INSTALL_DIR"
    exit 1
  fi
  dotfiles_msg "dotfiles install: neovim — downloaded and verified ($(( $(date +%s) - start_ts ))s, unpacked to $NVIM_INSTALL_DIR)"
)

# dotfiles_link_is_own <link> <install dir> <path in it> — succeeds when link is
# a symlink this installer made for some version of the tool: its target is that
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

# dotfiles_link_binary <name> <link> <install dir> <path in it> — points link at
# that path of the unpacked pinned version. Creates a missing link and moves our
# own link from another version, which stays if the move fails; refuses to
# replace anything else. <name> only labels the messages.
dotfiles_link_binary() {
  local name="$1" link="$2" target="$3/$4" old='' new="$2.dotfiles-new"
  if [[ -L "$link" ]] && [[ "$(readlink "$link")" == "$target" ]]; then
    dotfiles_msg "dotfiles install: $name — link already correct: $link -> $target"
    return 0
  fi
  if dotfiles_link_is_own "$link" "$3" "$4"; then
    old="$(readlink "$link")"
  elif [[ -e "$link" || -L "$link" ]]; then
    dotfiles_msg "dotfiles install: $name — stopped: $link exists and is not a symlink to $target; move it away and re-run"
    return 1
  fi
  # Renamed into place, because ln -f removes the old link before making the new
  # one. The fixed name lets a re-run replace what an interrupted run left.
  if ! mkdir -p "$(dirname "$link")" || ! ln -sfn "$target" "$new" || ! mv -f "$new" "$link"; then
    rm -f "$new"
    dotfiles_msg "dotfiles install: $name — stopped: could not link $link -> $target (see the error above); check that $(dirname "$link") is a writable directory and re-run"
    return 1
  fi
  if [[ -n "$old" ]]; then
    dotfiles_msg "dotfiles install: $name — link moved: $link -> $target (was $old)"
  else
    dotfiles_msg "dotfiles install: $name — link created: $link -> $target"
  fi
}

# Points NVIM_LINK_DIR/vi at the same binary as NVIM_LINK_DIR/nvim.
#   missing                              -> create
#   symlink resolving to that binary     -> nothing (relative links count)
#   our own link to another version      -> move
#   broken / other symlink, regular file -> show what is there and ask;
#                                           declined or non-interactive -> fail
#   anything else (directory, ...)       -> fail without asking
# Never replaces anything but our own link without an explicit "y" from a
# terminal, and fails when ln fails, so "created" / "replaced" are only printed
# for a real link.
dotfiles_vi_link() {
  local target="${NVIM_INSTALL_DIR}/bin/nvim"
  local link="${NVIM_LINK_DIR}/vi"
  local what answer current

  if [[ -L "$link" ]]; then
    current="$(readlink "$link")"
    # -ef compares the resolved files (device + inode), not the link text.
    if [[ "$link" -ef "$target" ]]; then
      dotfiles_msg "dotfiles install: vi — already correct: $link -> $current (resolves to $target)"
      return 0
    fi
    if dotfiles_link_is_own "$link" "$NVIM_INSTALL_DIR" bin/nvim; then
      dotfiles_link_binary vi "$link" "$NVIM_INSTALL_DIR" bin/nvim
      return
    fi
    if [[ -e "$link" ]]; then
      what="symlink to another existing file: $link -> $current"
    else
      what="broken symlink: $link -> $current (target does not exist)"
    fi
  elif [[ -f "$link" ]]; then
    what="regular file: $link ($(wc -c <"$link" | tr -d ' ') bytes; replacing deletes it)"
  elif [[ -e "$link" ]]; then
    dotfiles_msg "dotfiles install: vi — stopped: $link exists and is not a file or symlink; move it away and re-run (nothing changed)"
    return 1
  else
    if ! mkdir -p "$NVIM_LINK_DIR" || ! ln -s "$target" "$link"; then
      dotfiles_msg "dotfiles install: vi — stopped: could not create $link -> $target (see the error above); check that $NVIM_LINK_DIR is a writable directory and re-run"
      return 1
    fi
    dotfiles_msg "dotfiles install: vi — created: $link -> $target"
    return 0
  fi

  dotfiles_msg "dotfiles install: vi — found $what"
  if [[ ! -t 0 ]]; then
    dotfiles_msg "dotfiles install: vi — stopped: not replacing without confirmation (stdin is not a terminal); run interactively, or move $link away and re-run (nothing changed)"
    return 1
  fi
  printf 'Replace it with %s -> %s? [y/N]: ' "$link" "$target" >&2
  read -r answer || answer=''
  case "$answer" in
    y | Y | yes | YES)
      if ! ln -sfn "$target" "$link"; then
        dotfiles_msg "dotfiles install: vi — stopped: could not replace $link (see the error above); it may be unchanged or removed — check it, fix permissions on $NVIM_LINK_DIR, and re-run"
        return 1
      fi
      dotfiles_msg "dotfiles install: vi — replaced: $link -> $target"
      ;;
    *)
      dotfiles_msg "dotfiles install: vi — stopped: declined; $link left as is (nothing changed). Move it away or re-run and answer y"
      return 1
      ;;
  esac
}

# Removes ~/bin/nvim when it was our symlink to the same target (pre-XDG layout).
dotfiles_nvim_remove_legacy_link() {
  local target="${NVIM_INSTALL_DIR}/bin/nvim"
  local legacy="${HOME}/bin/nvim"
  if [[ -L "$legacy" ]] && [[ "$(readlink "$legacy")" == "$target" ]]; then
    rm -f "$legacy"
    dotfiles_msg "dotfiles install: neovim — removed legacy symlink $legacy (use ${NVIM_LINK_DIR}/nvim)"
  fi
}

# Makes sure the pinned official tarball is unpacked and that NVIM_LINK_DIR/nvim
# and NVIM_LINK_DIR/vi point at it. An nvim elsewhere on PATH (Homebrew, apt,
# ...) is never used: every machine runs the same pinned binary (CONTRACTS.md).
dotfiles_ensure_nvim() {
  local os="$1"
  local other

  other="$(command -v nvim || true)"
  if [[ -n "$other" && "$other" != "${NVIM_LINK_DIR}/nvim" ]]; then
    dotfiles_msg "dotfiles install: neovim — ignoring $other on PATH; using the pinned $NVIM_VERSION tarball (${NVIM_LINK_DIR} comes first on PATH via .bashrc)"
  fi

  if [[ -x "${NVIM_INSTALL_DIR}/bin/nvim" ]]; then
    dotfiles_msg "dotfiles install: neovim — reusing earlier unpack at $NVIM_INSTALL_DIR"
  else
    dotfiles_nvim_install_tarball "$os" || return 1
  fi
  dotfiles_link_binary neovim "${NVIM_LINK_DIR}/nvim" "$NVIM_INSTALL_DIR" bin/nvim || return 1
  dotfiles_nvim_remove_legacy_link
  dotfiles_vi_link || return 1
  dotfiles_msg "dotfiles install: neovim — installed via official tarball $NVIM_VERSION: ${NVIM_LINK_DIR}/{nvim,vi} -> ${NVIM_INSTALL_DIR}/bin/nvim"
}

# Ensures plug.vim exists at VIM_PLUG_AUTOLOAD with the pinned checksum.
dotfiles_ensure_plug_vim() {
  local dest="$VIM_PLUG_AUTOLOAD"
  local actual
  local tmp_dir tmp_file start_ts

  if [[ -f "$dest" ]]; then
    actual="$(dotfiles_sha256 "$dest")" || return 1
    if [[ "$actual" == "$VIM_PLUG_SHA256" ]]; then
      dotfiles_msg "dotfiles install: vim-plug — already present at $dest"
      return 0
    fi
    dotfiles_msg "dotfiles install: vim-plug — replacing $dest (checksum mismatch)"
  fi

  if ! tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-plug.XXXXXX")"; then
    dotfiles_msg 'dotfiles install: vim-plug — stopped: cannot create a temporary directory'
    return 1
  fi
  tmp_file="${tmp_dir}/plug.vim"
  start_ts=$(date +%s)
  dotfiles_msg "dotfiles install: vim-plug — downloading $VIM_PLUG_URL"
  dotfiles_download "$VIM_PLUG_URL" "$tmp_file" || {
    rm -rf "$tmp_dir"
    return 1
  }
  actual="$(dotfiles_sha256 "$tmp_file")" || {
    rm -rf "$tmp_dir"
    return 1
  }
  if [[ "$actual" != "$VIM_PLUG_SHA256" ]]; then
    dotfiles_msg "dotfiles install: vim-plug — stopped: sha256 mismatch (expected $VIM_PLUG_SHA256, got $actual)"
    rm -rf "$tmp_dir"
    return 1
  fi
  mkdir -p "$(dirname "$dest")" || {
    rm -rf "$tmp_dir"
    return 1
  }
  if ! mv "$tmp_file" "$dest"; then
    dotfiles_msg "dotfiles install: vim-plug — stopped: could not move plug.vim to $dest"
    rm -rf "$tmp_dir"
    return 1
  fi
  rm -rf "$tmp_dir"
  dotfiles_msg "dotfiles install: vim-plug — installed $dest ($(( $(date +%s) - start_ts ))s)"
}

# Runs headless PlugInstall for init.vim listed in nvim/init.vim (local/server only).
dotfiles_plug_install() {
  local nvim_bin start_ts log rc
  if ! command -v git >/dev/null 2>&1; then
    dotfiles_msg 'dotfiles install: vim-plug — stopped: git is required to clone plugins; install git and re-run'
    return 1
  fi
  export PATH="${NVIM_LINK_DIR}:${PATH}"
  nvim_bin="$(command -v nvim)" || true
  if [[ -z "$nvim_bin" ]]; then
    dotfiles_msg 'dotfiles install: vim-plug — stopped: nvim is not on PATH (re-run after Neovim bootstrap or open a new shell)'
    return 1
  fi

  start_ts=$(date +%s)
  # The bang moves an installed plugin to a changed commit pin; without it the
  # plugin stays where it is.
  dotfiles_msg 'dotfiles install: vim-plug — running nvim --headless "+PlugInstall! --sync" +qa'
  log="$(mktemp "${TMPDIR:-/tmp}/dotfiles-plug-install.XXXXXX")" || {
    dotfiles_msg 'dotfiles install: vim-plug — stopped: cannot create a log file'
    return 1
  }
  set +e
  "$nvim_bin" --headless "+PlugInstall! --sync" +qa >"$log" 2>&1
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]]; then
    dotfiles_msg "dotfiles install: vim-plug — stopped: PlugInstall failed (nvim exit $rc); output:"
    sed 's/^/  /' "$log" >&2 || cat "$log" >&2
    rm -f "$log"
    return 1
  fi
  rm -f "$log"
  dotfiles_msg "dotfiles install: vim-plug — PlugInstall pass finished ($(( $(date +%s) - start_ts ))s); checking plugin directories and pins"

  log="$(mktemp "${TMPDIR:-/tmp}/dotfiles-plug-verify.XXXXXX")" || {
    dotfiles_msg 'dotfiles install: vim-plug — stopped: cannot create a verify log file'
    return 1
  }
  # +cq only runs when the check could not quit by itself, so a script that
  # fails to load stops the run too.
  local quote="'" check="${DOTFILES_ROOT}/nvim/check-plugins.vim"
  set +e
  "$nvim_bin" --headless \
    "+execute 'source' fnameescape('${check//$quote/$quote$quote}')" \
    +cq \
    >"$log" 2>&1
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]]; then
    dotfiles_msg "dotfiles install: vim-plug — stopped: plugins are missing or not at their pinned commit (nvim exit $rc); output:"
    sed 's/^/  /' "$log" >&2 || cat "$log" >&2
    rm -f "$log"
    return 1
  fi
  rm -f "$log"
  dotfiles_msg "dotfiles install: vim-plug — PlugInstall verified ($(( $(date +%s) - start_ts ))s total)"
}

dotfiles_ensure_vim_plugins() {
  local profile="$1"
  case "$profile" in
    portable)
      dotfiles_msg 'dotfiles install: vim-plug — skipped (profile portable)'
      return 0
      ;;
    local | server)
      dotfiles_ensure_plug_vim || return 1
      dotfiles_plug_install || return 1
      ;;
    *)
      dotfiles_msg "dotfiles install: vim-plug — stopped: unknown profile $profile"
      return 1
      ;;
  esac
}

dotfiles_font_file() {
  printf 'MesloLGSNerdFontMono-%s.ttf\n' "$1"
}

dotfiles_font_sha256() {
  local key="PIN_MESLO_SHA256_$1"
  printf '%s\n' "${!key}"
}

# Makes the four files in NERD_FONT_DIR match their pins. Nothing is downloaded
# when they already do; otherwise no file is moved into place until the archive
# and all four unpacked files are verified. A move cut short is repaired by the
# next run. Ends with the command for Terminal.app, which is never run here and
# whose settings are neither read nor changed.
# Runs in a subshell so the EXIT trap removes the work dir on every path.
dotfiles_ensure_font() (
  stale=''
  for style in $NERD_FONT_STYLES; do
    file="$(dotfiles_font_file "$style")"
    dest="$NERD_FONT_DIR/$file"
    # A directory there would take the new file inside it instead.
    if [[ -e "$dest" && ! -f "$dest" ]]; then
      dotfiles_msg "dotfiles install: font — stopped: $dest exists and is not a file; move it away and re-run"
      exit 1
    fi
    if [[ -f "$dest" ]]; then
      if ! actual="$(dotfiles_sha256 "$dest")"; then
        dotfiles_msg "dotfiles install: font — stopped: cannot read $dest to check it (see the error above); fix its permissions or move it away, and re-run"
        exit 1
      fi
      [[ "$actual" != "$(dotfiles_font_sha256 "$style")" ]] || continue
      dotfiles_msg "dotfiles install: font — $file differs from the pin; replacing it"
    else
      dotfiles_msg "dotfiles install: font — $file is missing; installing it"
    fi
    stale="${stale:+$stale }$style"
  done

  if [[ -n "$stale" ]]; then
    if ! work="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-font.XXXXXX")"; then
      dotfiles_msg "dotfiles install: font — stopped: cannot create a work directory under ${TMPDIR:-/tmp}"
      exit 1
    fi
    # shellcheck disable=SC2064
    trap "rm -rf '$work'" EXIT
    archive="$work/Meslo.tar.xz"

    start_ts=$(date +%s)
    dotfiles_msg "dotfiles install: font — downloading $NERD_FONT_URL"
    dotfiles_download "$NERD_FONT_URL" "$archive" || exit 1
    actual="$(dotfiles_sha256 "$archive")" || exit 1
    if [[ "$actual" != "$PIN_NERD_FONTS_MESLO_SHA256" ]]; then
      dotfiles_msg "dotfiles install: font — stopped: sha256 mismatch for Meslo.tar.xz (expected $PIN_NERD_FONTS_MESLO_SHA256, got $actual); nothing was placed in $NERD_FONT_DIR"
      exit 1
    fi

    files=()
    for style in $NERD_FONT_STYLES; do
      files+=("$(dotfiles_font_file "$style")")
    done
    if ! mkdir "$work/unpacked" ||
      ! tar -xJf "$archive" -C "$work/unpacked" "${files[@]}"; then
      dotfiles_msg "dotfiles install: font — stopped: could not unpack Meslo.tar.xz (see the error above; tar needs xz support); nothing was placed in $NERD_FONT_DIR"
      exit 1
    fi
    for style in $NERD_FONT_STYLES; do
      file="$(dotfiles_font_file "$style")"
      actual="$(dotfiles_sha256 "$work/unpacked/$file")" || exit 1
      if [[ "$actual" != "$(dotfiles_font_sha256 "$style")" ]]; then
        dotfiles_msg "dotfiles install: font — stopped: sha256 mismatch for $file (expected $(dotfiles_font_sha256 "$style"), got $actual); nothing was placed in $NERD_FONT_DIR"
        exit 1
      fi
    done

    if ! mkdir -p "$NERD_FONT_DIR"; then
      dotfiles_msg "dotfiles install: font — stopped: cannot create $NERD_FONT_DIR (see the error above)"
      exit 1
    fi
    for style in $stale; do
      file="$(dotfiles_font_file "$style")"
      if ! mv -f "$work/unpacked/$file" "$NERD_FONT_DIR/$file"; then
        dotfiles_msg "dotfiles install: font — stopped: could not move $file into $NERD_FONT_DIR (see the error above); fix it and re-run"
        exit 1
      fi
    done
    dotfiles_msg "dotfiles install: font — downloaded and verified ($(( $(date +%s) - start_ts ))s)"
  fi

  dotfiles_msg "dotfiles install: font — MesloLGS Nerd Font Mono is installed in $NERD_FONT_DIR"
  dotfiles_msg 'dotfiles install: font — if icons do not show in Terminal.app, run this (it sets the font of the default profile and keeps the size):'
  dotfiles_msg "  osascript -e 'tell application \"Terminal\" to set font name of default settings to \"MesloLGSNFM-Regular\"'"
)

# dotfiles_version_below <text> <major> <minor> — succeeds when the first
# major.minor in text is older than major.minor; returns 2 when text has none.
dotfiles_version_below() {
  local re='([0-9]+)\.([0-9]+)' major minor
  [[ "$1" =~ $re ]] || return 2
  major=$((10#${BASH_REMATCH[1]}))
  minor=$((10#${BASH_REMATCH[2]}))
  ((major < $2 || (major == $2 && minor < $3)))
}

# macOS takes tmux from PATH (ADR-0005). ~/.tmux.conf needs at least this
# version; syntax newer than it raises these numbers (CONTRACTS.md).
TMUX_MIN_MAJOR=3
TMUX_MIN_MINOR=7

# macOS: succeeds when tmux on the caller's PATH is new enough. Otherwise prints
# what is wrong and the brew command to fix it, and fails; the caller reports
# that at the end of the run, after every other setting is in place.
dotfiles_check_tmux() {
  local bin out rc=0
  bin="$(PATH="$CALLER_PATH" command -v tmux || true)"
  if [[ -z "$bin" ]]; then
    printf '%s\n' 'no tmux on PATH; install it with: brew install tmux'
    return 1
  fi
  out="$("$bin" -V 2>/dev/null || true)"
  dotfiles_version_below "$out" "$TMUX_MIN_MAJOR" "$TMUX_MIN_MINOR" || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    printf '%s\n' "$bin does not report a version (tmux -V); install tmux with: brew install tmux"
    return 1
  fi
  if [[ "$rc" -eq 0 ]]; then
    printf '%s\n' "$bin is $out; ~/.tmux.conf needs tmux $TMUX_MIN_MAJOR.$TMUX_MIN_MINOR or later; update it with: brew upgrade tmux"
    return 1
  fi
  dotfiles_msg "dotfiles install: tmux — using $bin ($out; $TMUX_MIN_MAJOR.$TMUX_MIN_MINOR or later is needed)"
}

# dotfiles_release_arch <os> <name> — prints the architecture word of the
# release archives (x86_64 or arm64) for this machine, or fails with a reason.
# On macOS a Rosetta-translated shell reports x86_64 on Apple Silicon; as for
# Neovim, sysctl.proc_translated=1 picks arm64.
dotfiles_release_arch() {
  local machine
  machine="$(uname -m)"
  if [[ "$1" == darwin && "$machine" == x86_64 ]] &&
    [[ "$(sysctl -n sysctl.proc_translated 2>/dev/null || true)" == 1 ]]; then
    machine=arm64
  fi
  case "$machine" in
    x86_64) printf '%s\n' 'x86_64' ;;
    aarch64 | arm64) printf '%s\n' 'arm64' ;;
    *)
      dotfiles_msg "dotfiles install: $2 — stopped: no $2 release for $1 architecture $machine (supported: x86_64, aarch64 / arm64)"
      return 1
      ;;
  esac
}

# dotfiles_install_release <name> <url> <expected sha256> <install dir>
#   <version flag> — takes the single file <name> out of the release archive at
# url into the install dir. As for Neovim, the directory only appears once
# download, checksum, unpack and a run with the version flag all pass. Runs in
# a subshell so the EXIT trap removes the work dir on every path.
dotfiles_install_release() (
  name="$1"
  url="$2"
  expected="$3"
  dir="$4"
  asset="${url##*/}"

  if [[ -e "$dir" ]]; then
    dotfiles_msg "dotfiles install: $name — stopped: $dir exists but has no runnable $name; remove it and re-run"
    exit 1
  fi
  if ! mkdir -p "$(dirname "$dir")" ||
    ! work="$(mktemp -d "$(dirname "$dir")/.download.XXXXXX")"; then
    dotfiles_msg "dotfiles install: $name — stopped: cannot create a work directory under $(dirname "$dir")"
    exit 1
  fi
  # shellcheck disable=SC2064
  trap "rm -rf '$work'" EXIT

  start_ts=$(date +%s)
  dotfiles_msg "dotfiles install: $name — downloading $url"
  dotfiles_download "$url" "$work/$asset" || exit 1

  actual="$(dotfiles_sha256 "$work/$asset")" || exit 1
  if [[ "$actual" != "$expected" ]]; then
    dotfiles_msg "dotfiles install: $name — stopped: sha256 mismatch for $asset (expected $expected, got $actual); nothing was placed in $dir"
    exit 1
  fi

  mkdir "$work/unpacked" || exit 1
  if ! tar -xzf "$work/$asset" -C "$work/unpacked" "$name"; then
    dotfiles_msg "dotfiles install: $name — stopped: could not unpack $name from $asset (see the error above)"
    exit 1
  fi
  if ! "$work/unpacked/$name" "$5" >/dev/null 2>&1; then
    dotfiles_msg "dotfiles install: $name — stopped: the unpacked $name does not run on this machine ($asset)"
    exit 1
  fi
  if ! mv "$work/unpacked" "$dir"; then
    dotfiles_msg "dotfiles install: $name — stopped: could not move the unpacked $name to $dir"
    exit 1
  fi
  dotfiles_msg "dotfiles install: $name — downloaded and verified ($(( $(date +%s) - start_ts ))s, unpacked to $dir)"
)

# dotfiles_ensure_release <name> <url> <expected sha256> <install dir> <link>
#   <version flag> — makes sure the pinned <name> is unpacked and the link
# points at it, as dotfiles_link_binary does; an unpacked version is reused.
dotfiles_ensure_release() {
  local name="$1" dir="$4"
  if [[ -x "$dir/$name" ]]; then
    dotfiles_msg "dotfiles install: $name — reusing earlier unpack at $dir"
  else
    dotfiles_install_release "$name" "$2" "$3" "$dir" "$6" || return 1
  fi
  dotfiles_link_binary "$name" "$5" "$dir" "$name"
}

# Linux: the pinned tmux-builds binary, whose archive holds only the file tmux.
dotfiles_ensure_tmux() {
  local arch key
  arch="$(dotfiles_release_arch linux tmux)" || return 1
  key="PIN_TMUX_SHA256_linux_${arch}"
  dotfiles_ensure_release tmux "$TMUX_RELEASE_URL/tmux-${TMUX_VERSION}-linux-${arch}.tar.gz" \
    "${!key}" "$TMUX_INSTALL_DIR" "$TMUX_LINK" -V
}

# dotfiles_ensure_lazygit <os> — the pinned official release for the OS and
# architecture; only lazygit is taken from the archive.
dotfiles_ensure_lazygit() {
  local arch key
  arch="$(dotfiles_release_arch "$1" lazygit)" || return 1
  key="PIN_LAZYGIT_SHA256_${1}_${arch}"
  dotfiles_ensure_release lazygit "$LAZYGIT_RELEASE_URL/lazygit_${LAZYGIT_VERSION}_${1}_${arch}.tar.gz" \
    "${!key}" "$LAZYGIT_INSTALL_DIR" "$LAZYGIT_LINK" --version
}

# lazygit refuses to start with a git older than this.
LAZYGIT_GIT_MIN_MAJOR=2
LAZYGIT_GIT_MIN_MINOR=32

# Prints a warning when git on the caller's PATH is missing, reports no version
# or is too old for lazygit; prints nothing when it will do.
dotfiles_check_git_for_lazygit() {
  local bin out rc=0 need="lazygit needs git $LAZYGIT_GIT_MIN_MAJOR.$LAZYGIT_GIT_MIN_MINOR or later"
  bin="$(PATH="$CALLER_PATH" command -v git || true)"
  if [[ -z "$bin" ]]; then
    printf '%s\n' "no git on PATH; $need and will not start until git is installed"
    return 0
  fi
  out="$("$bin" --version 2>/dev/null || true)"
  dotfiles_version_below "$out" "$LAZYGIT_GIT_MIN_MAJOR" "$LAZYGIT_GIT_MIN_MINOR" || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    printf '%s\n' "$bin does not report a version (git --version); $need and may not start"
  elif [[ "$rc" -eq 0 ]]; then
    printf '%s\n' "$bin is $out; $need and will not start until git is updated"
  fi
}

main() {
  local os profile start_ts arg settings setting plan=''
  local named=0 ask=1 not_done next tmux_advice='' git_warning=''

  for arg in "$@"; do
    case "$arg" in
      -h | --help)
        dotfiles_usage
        exit 0
        ;;
    esac
  done
  if [[ "$#" -gt 0 ]]; then
    named=1
    dotfiles_check_names "$@" || exit 1
    # A saved profile is used as is; without one, this run asks and saves it.
    [[ ! -e "$PROFILE_FILE" ]] || ask=0
  fi

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 1/5 detect OS — starting'
  os="$(dotfiles_detect_os)"
  dotfiles_msg "dotfiles install: step 1/5 detect OS — done (os=$os, $(( $(date +%s) - start_ts ))s)"

  if [[ "$os" == windows ]]; then
    dotfiles_msg 'dotfiles install: Neovim and symlink steps apply to Unix only; on Windows use Install-Dotfiles.ps1 (slice 5)'
  fi

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 2/5 select profile — starting'
  if [[ "$ask" -eq 1 ]]; then
    profile="$(dotfiles_prompt_profile)" || exit 1
    dotfiles_msg "dotfiles install: selected profile=$profile"
  else
    profile="$(dotfiles_saved_profile)" || exit 1
    dotfiles_msg "dotfiles install: using saved profile=$profile from $PROFILE_FILE"
  fi

  if [[ "$profile" == server && "$os" != linux ]]; then
    if [[ "$ask" -eq 0 ]]; then
      dotfiles_msg "dotfiles install: stopped — cannot install '$*': profile server is only allowed on linux (detected OS=$os), and $PROFILE_FILE says server; run ./install.sh with no arguments and choose portable or local. Nothing was changed"
    elif [[ "$named" -eq 1 ]]; then
      dotfiles_msg "dotfiles install: stopped — cannot install '$*': profile server is only allowed on linux (detected OS=$os); did not write $PROFILE_FILE; re-run and choose portable or local. Nothing was changed"
    else
      dotfiles_msg "dotfiles install: stopped — profile server is only allowed on linux (detected OS=$os); did not write $PROFILE_FILE; re-run ./install.sh with no arguments and choose portable or local"
    fi
    exit 1
  fi

  # Settings are taken in ALL_SETTINGS order, so argument order and repeats do
  # not matter. No arguments means every setting of the profile.
  if [[ "$named" -eq 1 ]]; then
    if [[ "$ask" -eq 1 ]]; then
      next='re-run and choose a profile that includes it'
    else
      next='to change the profile, run ./install.sh with no arguments'
    fi
    dotfiles_check_in_profile "$profile" "$next" "$@" || exit 1
    settings=''
    for setting in $ALL_SETTINGS; do
      if dotfiles_has_word "$*" "$setting"; then
        settings="${settings:+$settings }$setting"
      fi
    done
  else
    settings="$(dotfiles_profile_settings "$profile")"
  fi
  dotfiles_msg "dotfiles install: step 2/5 select profile — done ($(( $(date +%s) - start_ts ))s)"

  # Neovim comes before the profile write: if it fails, ~/.dotfiles-profile
  # is left exactly as it was.
  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 3/5 ensure Neovim — starting'
  if ! dotfiles_has_word "$settings" nvim; then
    dotfiles_msg 'dotfiles install: step 3/5 ensure Neovim — skipped (nvim not named)'
  elif [[ "$os" == darwin || "$os" == linux ]]; then
    if ! dotfiles_ensure_nvim "$os"; then
      not_done='dotfile links, vim-plug'
      [[ "$ask" -eq 0 ]] || not_done="$PROFILE_FILE, $not_done"
      dotfiles_msg "dotfiles install: stopped at step 3/5 ($(( $(date +%s) - start_ts ))s); not done: $not_done. Neovim items reported above as created / already correct / downloaded are kept and reused on re-run"
      exit 1
    fi
  else
    dotfiles_msg 'dotfiles install: step 3/5 ensure Neovim — skipped (non-Unix OS)'
  fi
  dotfiles_msg "dotfiles install: step 3/5 ensure Neovim — done ($(( $(date +%s) - start_ts ))s)"

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 4/5 write profile and symlink dotfiles — starting'
  if [[ "$ask" -eq 0 ]]; then
    dotfiles_msg "dotfiles install: write profile — skipped (naming settings leaves $PROFILE_FILE as is)"
  else
    printf '%s\n' "$profile" >"$PROFILE_FILE"
    dotfiles_msg "dotfiles install: wrote $PROFILE_FILE (1 line): $profile"
    profile="$(dotfiles_read_profile_file)"
  fi

  if [[ "$os" == darwin || "$os" == linux ]]; then
    plan="$(dotfiles_plan_links "$profile" "$os" "$settings")"
    dotfiles_apply_symlinks "$plan"
  else
    dotfiles_msg 'dotfiles install: symlinks skipped (non-Unix OS)'
  fi
  dotfiles_msg "dotfiles install: step 4/5 write profile and symlink dotfiles — done ($(( $(date +%s) - start_ts ))s)"

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 5/5 vim-plug and Neovim plugins — starting'
  if ! dotfiles_has_word "$settings" nvim; then
    dotfiles_msg 'dotfiles install: step 5/5 vim-plug and Neovim plugins — skipped (nvim not named)'
  elif [[ "$os" == darwin || "$os" == linux ]]; then
    if ! dotfiles_ensure_vim_plugins "$profile"; then
      dotfiles_msg "dotfiles install: stopped at step 5/5 ($(( $(date +%s) - start_ts ))s); $PROFILE_FILE and symlinks are already in place — fix the error above and re-run"
      exit 1
    fi
  else
    dotfiles_msg 'dotfiles install: step 5/5 vim-plug — skipped (non-Unix OS)'
  fi
  dotfiles_msg "dotfiles install: step 5/5 vim-plug and Neovim plugins — done ($(( $(date +%s) - start_ts ))s)"
  # Part of the nvim setting: the explorer's icons need it.
  if [[ "$os" == darwin && "$profile" == local ]] && dotfiles_has_word "$settings" nvim; then
    if ! dotfiles_ensure_font; then
      dotfiles_msg "dotfiles install: stopped at the font step; $PROFILE_FILE, symlinks and plugins are already in place — fix the error above and re-run"
      exit 1
    fi
  fi
  if [[ "$os" == linux ]] && dotfiles_has_word "$settings" tmux; then
    if ! dotfiles_ensure_tmux; then
      dotfiles_msg "dotfiles install: stopped at the tmux step; $PROFILE_FILE, symlinks and the steps reported above as done are kept — fix the error above and re-run"
      exit 1
    fi
  fi
  if [[ "$os" == darwin || "$os" == linux ]] && dotfiles_has_word "$settings" lazygit; then
    if ! dotfiles_ensure_lazygit "$os"; then
      dotfiles_msg "dotfiles install: stopped at the lazygit step; $PROFILE_FILE, symlinks and the steps reported above as done are kept — fix the error above and re-run"
      exit 1
    fi
    git_warning="$(dotfiles_check_git_for_lazygit)"
  fi
  # macOS only checks tmux; what is wrong is reported once all else is done.
  if [[ "$os" == darwin ]] && dotfiles_has_word "$settings" tmux; then
    tmux_advice="$(dotfiles_check_tmux)" || true
  fi
  if [[ "$os" == darwin || "$os" == linux ]]; then
    dotfiles_report_settings "$settings" "$plan"
    if dotfiles_has_word "$settings" nvim; then
      dotfiles_report_path "$profile"
    fi
  fi
  if [[ -n "$git_warning" ]]; then
    dotfiles_msg "dotfiles install: lazygit — warning: $git_warning"
  fi
  if [[ -n "$tmux_advice" ]]; then
    dotfiles_msg "dotfiles install: tmux — $tmux_advice"
    dotfiles_msg 'dotfiles install: stopped — every other step is done; after that brew command, re-run ./install.sh tmux to pass the tmux check'
    exit 1
  fi
  dotfiles_msg "dotfiles install: complete — profile=$profile os=$os"
}

main "$@"
