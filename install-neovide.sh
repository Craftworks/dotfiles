# shellcheck shell=bash
# Neovide.app and its config (macOS local), sourced by install.sh: the pinned
# disk image goes into an applications directory when there is no Neovide yet, and
# an app that is there is never changed. Uses the pins, paths, download and
# checksum code of the sourcing script. The interface is dotfiles_find_neovide,
# dotfiles_wants_neovide and dotfiles_ensure_neovide.

# The first release that shows IME composing text in place again.
NEOVIDE_MIN_MAJOR=0
NEOVIDE_MIN_MINOR=16

# Prints the path of the Neovide.app on this Mac, or nothing when there is none.
# Whatever has that name counts, even when it is broken.
dotfiles_find_neovide() {
  local dir
  for dir in "$APPLICATIONS_DIR" "$USER_APPLICATIONS_DIR"; do
    if [[ -e "$dir/Neovide.app" || -L "$dir/Neovide.app" ]]; then
      printf '%s\n' "$dir/Neovide.app"
      return 0
    fi
  done
}

# Asks whether to install Neovide; succeeds on a yes. Enter alone and the end of
# input mean no. Asks on every call: the answer is not saved.
dotfiles_wants_neovide() {
  local answer=''
  printf 'Install Neovide, a GUI for Neovim? [y/N]: ' >&2
  # A last line with no newline still counts as input.
  read -r answer || dotfiles_msg ''
  case "$answer" in
    y | Y | yes | YES) return 0 ;;
  esac
  return 1
}

# Installs the pinned Neovide unless there is one, and makes its config name the
# pinned Neovim. An app that was there is only checked: an old one gets a warning,
# one whose version cannot be read is a failure. Fails after saying why.
dotfiles_ensure_neovide() {
  local app
  app="$(dotfiles_find_neovide)"
  if [[ -n "$app" ]]; then
    dotfiles_msg "dotfiles install: neovide — $app is already there; not replaced"
  else
    dotfiles_neovide_install || return 1
  fi
  if [[ ! -x "${NVIM_LINK_DIR}/nvim" ]]; then
    dotfiles_msg "dotfiles install: neovide — ${NVIM_LINK_DIR}/nvim, which Neovide starts, is not there yet; run ./install.sh nvim"
  fi
  dotfiles_neovide_ensure_config || return 1
  [[ -z "$app" ]] || dotfiles_neovide_check_version "$app"
}

# dotfiles_neovide_check_version <app>
dotfiles_neovide_check_version() {
  local version rc=0
  version="$(defaults read "$1/Contents/Info" CFBundleShortVersionString)" || version=''
  dotfiles_version_below "$version" "$NEOVIDE_MIN_MAJOR" "$NEOVIDE_MIN_MINOR" || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    dotfiles_msg "dotfiles install: neovide — stopped: cannot read the version of $1 (CFBundleShortVersionString: ${version:-none}); fix its permissions, or delete it to have the pinned one installed, and re-run ./install.sh neovide"
    return 1
  elif [[ "$rc" -eq 0 ]]; then
    dotfiles_msg "dotfiles install: neovide — warning: $1 is $version; before $NEOVIDE_MIN_MAJOR.$NEOVIDE_MIN_MINOR.0, IME composing text is not shown in place. To update, delete $1 and run ./install.sh neovide"
  fi
}

# dotfiles_neovide_unmount <mount point> — succeeds when no image is mounted there
# any more, or none was; otherwise says how to unmount it.
dotfiles_neovide_unmount() {
  # Another program, such as Spotlight, may hold the image for a moment; it is
  # read-only, so force is harmless.
  hdiutil detach -quiet "$1" 2>/dev/null || hdiutil detach -quiet -force "$1" 2>/dev/null || true
  # Still on another device than its parent: still mounted.
  if [[ "$(df -P "$1" | awk 'END { print $1 }')" != "$(df -P "${1%/*}" | awk 'END { print $1 }')" ]]; then
    dotfiles_msg "dotfiles install: neovide — could not unmount $1; run: hdiutil detach -force '$1'"
    return 1
  fi
}

# Puts the pinned Neovide.app into APPLICATIONS_DIR, or into USER_APPLICATIONS_DIR
# when this account cannot write there. The app is copied to a hidden directory
# next to its place and renamed, so a failed or interrupted run leaves no
# Neovide.app. Runs in a subshell so the EXIT trap unmounts the image and removes
# the work directories on every path.
dotfiles_neovide_install() (
  arch="$(dotfiles_release_arch darwin neovide)" || exit 1
  key="PIN_NEOVIDE_SHA256_macos_${arch}"
  asset="Neovide-${arch/arm64/aarch64}-apple-darwin.dmg"
  url="https://github.com/neovide/neovide/releases/download/${PIN_NEOVIDE_VERSION}/${asset}"

  dir="$APPLICATIONS_DIR"
  if [[ ! -d "$dir" || ! -w "$dir" ]]; then
    dir="$USER_APPLICATIONS_DIR"
    dotfiles_msg "dotfiles install: neovide — cannot write to $APPLICATIONS_DIR; using $dir"
  fi
  if ! mkdir -p "$dir" || ! staging="$(mktemp -d "$dir/.dotfiles-neovide.XXXXXX")"; then
    dotfiles_msg "dotfiles install: neovide — stopped: cannot create a work directory in $dir (see the error above)"
    exit 1
  fi
  # shellcheck disable=SC2064
  trap "rm -rf '$staging'" EXIT
  if ! work="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-neovide.XXXXXX")"; then
    dotfiles_msg "dotfiles install: neovide — stopped: cannot create a work directory under ${TMPDIR:-/tmp}"
    exit 1
  fi
  # shellcheck disable=SC2064
  trap "rm -rf '$staging' '$work'" EXIT

  start_ts=$(date +%s)
  dotfiles_download_verified neovide "$url" "${!key}" "$work/$asset" || exit 1

  mount="$work/mount"
  mkdir "$mount" || exit 1
  # Before the attach, which may have mounted the image when a signal ends it.
  # shellcheck disable=SC2064
  trap "rm -rf '$staging'; dotfiles_neovide_unmount '$mount' && rm -rf '$work'" EXIT
  if ! hdiutil attach -nobrowse -noautoopen -readonly -mountpoint "$mount" "$work/$asset" </dev/null >/dev/null; then
    dotfiles_msg "dotfiles install: neovide — stopped: could not mount $asset (see the error above); nothing was installed"
    exit 1
  fi

  if [[ ! -d "$mount/Neovide.app" ]]; then
    dotfiles_msg "dotfiles install: neovide — stopped: no Neovide.app in $asset; nothing was installed"
    exit 1
  fi
  if ! ditto "$mount/Neovide.app" "$staging/Neovide.app"; then
    dotfiles_msg "dotfiles install: neovide — stopped: could not copy Neovide.app to $dir (see the error above); nothing was installed"
    exit 1
  fi
  # mv would put the app inside one that has appeared since.
  if [[ -e "$dir/Neovide.app" || -L "$dir/Neovide.app" ]] ||
    ! mv "$staging/Neovide.app" "$dir/Neovide.app"; then
    dotfiles_msg "dotfiles install: neovide — stopped: could not move the new app to $dir/Neovide.app, or another one appeared there meanwhile; re-run ./install.sh neovide"
    exit 1
  fi
  dotfiles_msg "dotfiles install: neovide — installed $dir/Neovide.app $PIN_NEOVIDE_VERSION ($(( $(date +%s) - start_ts ))s)"
)

# Makes Neovide's config name the pinned Neovim by absolute path. A line that
# already sets neovim-bin, active or commented out, is the user's decision and
# leaves the file alone. The rest of the TOML is never parsed.
dotfiles_neovide_ensure_config() {
  local config="$NEOVIDE_CONFIG"
  # Neovide expands neither ~ nor $HOME in this value.
  local expected="\"${NVIM_LINK_DIR}/nvim\""
  local setting_re="^[[:space:]]*(#[#[:space:]]*)?[\"']?neovim-bin[\"']?[[:space:]]*=[[:space:]]*(.*)$"
  # A quoted TOML string, without whatever follows it on the line.
  local string_re="^(\"[^\"]*\"|'[^']*')"
  local text current='' commented=''

  # A symlink is managed elsewhere: neither followed nor replaced.
  if [[ -L "$config" ]]; then
    dotfiles_msg "dotfiles install: neovide — $config is a symlink; not changed"
    dotfiles_msg 'dotfiles install: neovide — add this line yourself, above any [table] header:'
    dotfiles_msg "dotfiles install: neovide —   neovim-bin = $expected"
    return 0
  fi

  if [[ -e "$config" ]]; then
    if [[ ! -f "$config" || ! -r "$config" ]]; then
      dotfiles_neovide_config_failed "$config" 'it is not a readable file'
      return 1
    fi
    while IFS= read -r text || [[ -n "$text" ]]; do
      [[ "$text" =~ $setting_re ]] || continue
      if [[ -n "${BASH_REMATCH[1]}" ]]; then
        commented=1
        continue
      fi
      current="${BASH_REMATCH[2]}"
      if [[ "$current" =~ $string_re ]]; then
        current="${BASH_REMATCH[1]}"
      fi
      break
    done <"$config"

    if [[ -n "$current" ]]; then
      if [[ "$current" == "$expected" || "$current" == "'${NVIM_LINK_DIR}/nvim'" ]]; then
        dotfiles_msg "dotfiles install: neovide — $config already names the pinned Neovim"
      else
        dotfiles_msg "dotfiles install: neovide — $config sets another neovim-bin; not changed"
        dotfiles_msg "dotfiles install: neovide —   current:  $current"
        dotfiles_msg "dotfiles install: neovide —   expected: $expected"
      fi
      return 0
    fi
    if [[ -n "$commented" ]]; then
      dotfiles_msg "dotfiles install: neovide — neovim-bin is commented out in $config; not changed"
      return 0
    fi
  fi

  dotfiles_neovide_prepend_config "$config" "neovim-bin = $expected" || return 1
  dotfiles_msg "dotfiles install: neovide — added neovim-bin to $config (restart Neovide if it is open)"
}

dotfiles_neovide_config_failed() {
  dotfiles_msg "dotfiles install: neovide — stopped: could not write $1: $2"
  dotfiles_msg 'dotfiles install: neovide — fix the permissions or the path, then re-run ./install.sh neovide'
}

# Puts the line at the top of the config, above any table header, so that it is
# a top-level key. The file is replaced by a rename, so an interrupted run
# leaves the old one intact.
dotfiles_neovide_prepend_config() {
  local config="$1" line="$2"
  local dir="${config%/*}" tmp err

  if ! err="$(mkdir -p "$dir" 2>&1)"; then
    dotfiles_neovide_config_failed "$config" "$err"
    return 1
  fi
  if ! tmp="$(mktemp "${config}.XXXXXX" 2>&1)"; then
    dotfiles_neovide_config_failed "$config" "$tmp"
    return 1
  fi
  # cp -p first keeps the existing file's mode through the rewrite. No comments
  # inside $( ): bash 3.2 trips over quotes in them.
  if ! err="$({
    if [[ -e "$config" ]]; then
      cp -p "$config" "$tmp"
    else
      chmod 644 "$tmp"
    fi &&
      {
        printf '%s\n' \
          '# Added by dotfiles (install-neovide.sh) so Neovide starts the pinned Neovim.' \
          '# To opt out, comment out the next line; it will then not be added again.' \
          "$line" &&
          if [[ -e "$config" ]]; then
            printf '\n' && cat "$config"
          fi
      } >"$tmp" &&
      mv -f "$tmp" "$config"
  } 2>&1)"; then
    rm -f "$tmp"
    dotfiles_neovide_config_failed "$config" "$err"
    return 1
  fi
}
