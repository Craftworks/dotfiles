#!/usr/bin/env bash
# Download the pinned NeoVide macOS DMG, install to /Applications (local only).
set -euo pipefail

DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PINS_FILE="${DOTFILES_ROOT}/install-pins.env"

dotfiles_msg() {
  printf '%s\n' "$*" >&2
}

usage() {
  cat <<'EOF'
Usage: ./download-neovide.sh [--help]

Downloads the pinned NeoVide DMG for this Mac and installs Neovide.app to
/Applications. Apple Silicon (M1 and later) and Intel are supported; on
Rosetta-translated shells on Apple Silicon, the arm64 DMG is chosen.

Version and sha256 come from install-pins.env only.
Writes the DMG to ~/Downloads/.

Also makes Neovide, opened from Finder, start the Neovim that ./install.sh puts
at ~/.local/bin/nvim: adds neovim-bin with its absolute path to
~/.config/neovide/config.toml (XDG_CONFIG_HOME is ignored, as an app opened from
Finder does not get it). This happens before the DMG is mounted.

A config that already sets neovim-bin is never changed; another value is only
reported. To opt out, comment the neovim-bin line out. A symlinked config is not
touched; the line to add is printed.

Does not install Neovim — run ./install.sh for that, before or after this script.
EOF
}

dotfiles_elapsed() {
  local start="$1"
  printf '%ss' "$(( $(date +%s) - start ))"
}

dotfiles_load_neovide_pins() {
  local re="^([A-Za-z0-9_]+)='([^']*)'$"
  local line n=0 key
  if [[ ! -f "$PINS_FILE" ]]; then
    dotfiles_msg "dotfiles neovide: stopped — missing $PINS_FILE; restore it from git"
    exit 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ ! "$line" =~ $re ]]; then
      dotfiles_msg "dotfiles neovide: stopped — $PINS_FILE line $n is not KEY='value': $line"
      exit 1
    fi
    printf -v "PIN_${BASH_REMATCH[1]}" '%s' "${BASH_REMATCH[2]}"
  done <"$PINS_FILE"
  for key in NEOVIDE_VERSION NEOVIDE_SHA256_macos_arm64 NEOVIDE_SHA256_macos_x86_64; do
    key="PIN_${key}"
    if [[ -z "${!key:-}" ]]; then
      dotfiles_msg "dotfiles neovide: stopped — $PINS_FILE has no value for ${key#PIN_}"
      exit 1
    fi
  done
}

# Prints asset name then expected sha256 (one per line).
dotfiles_neovide_mac_asset() {
  local machine="$1" asset key
  if [[ "$machine" == x86_64 ]] && [[ "$(sysctl -n sysctl.proc_translated 2>/dev/null || true)" == 1 ]]; then
    machine=arm64
  fi
  case "$machine" in
    arm64)
      asset='Neovide-aarch64-apple-darwin.dmg'
      key=PIN_NEOVIDE_SHA256_macos_arm64
      ;;
    x86_64)
      asset='Neovide-x86_64-apple-darwin.dmg'
      key=PIN_NEOVIDE_SHA256_macos_x86_64
      ;;
    *)
      dotfiles_msg "dotfiles neovide: stopped — unsupported macOS architecture (uname -m=$machine)"
      return 1
      ;;
  esac
  printf '%s\n' "$asset" "${!key}"
}

dotfiles_download() {
  local url="$1"
  local out="$2"
  local code rc
  if command -v curl >/dev/null 2>&1; then
    rc=0
    code="$(curl -fsSL --connect-timeout 15 --max-time 600 --retry 2 -o "$out" -w '%{http_code}' "$url")" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
      dotfiles_msg "dotfiles neovide: stopped — download failed (curl exit=$rc, HTTP ${code:-none}) for $url"
      return 1
    fi
  elif command -v wget >/dev/null 2>&1; then
    if ! wget -q -T 30 -t 2 -O "$out" "$url"; then
      dotfiles_msg "dotfiles neovide: stopped — download failed (wget) for $url"
      return 1
    fi
  else
    dotfiles_msg 'dotfiles neovide: stopped — neither curl nor wget is available'
    return 1
  fi
}

dotfiles_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    dotfiles_msg 'dotfiles neovide: stopped — neither sha256sum nor shasum is available'
    return 1
  fi
}

# Makes Neovide's config name the pinned Neovim by absolute path. A line that
# already sets neovim-bin, active or commented out, is the user's decision and
# leaves the file alone. The rest of the TOML is never parsed.
dotfiles_neovide_ensure_config() {
  # Where Neovide opened from Finder reads it: a GUI app does not get the
  # shell's XDG_CONFIG_HOME, so it is ignored here too.
  local config="${HOME}/.config/neovide/config.toml"
  # Neovide expands neither ~ nor $HOME in this value.
  local expected="\"${HOME}/.local/bin/nvim\""
  local setting_re="^[[:space:]]*(#[#[:space:]]*)?[\"']?neovim-bin[\"']?[[:space:]]*=[[:space:]]*(.*)$"
  # A quoted TOML string, without whatever follows it on the line.
  local string_re="^(\"[^\"]*\"|'[^']*')"
  local text current='' commented=''

  # A symlink is managed elsewhere: neither followed nor replaced.
  if [[ -L "$config" ]]; then
    dotfiles_msg "dotfiles neovide:   $config is a symlink; not changed"
    dotfiles_msg 'dotfiles neovide:   add this line yourself, above any [table] header:'
    dotfiles_msg "dotfiles neovide:     neovim-bin = $expected"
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
      if [[ "$current" == "$expected" || "$current" == "'${HOME}/.local/bin/nvim'" ]]; then
        dotfiles_msg "dotfiles neovide:   $config already names the pinned Neovim"
      else
        dotfiles_msg "dotfiles neovide:   $config sets another neovim-bin; not changed"
        dotfiles_msg "dotfiles neovide:     current:  $current"
        dotfiles_msg "dotfiles neovide:     expected: $expected"
      fi
      return 0
    fi
    if [[ -n "$commented" ]]; then
      dotfiles_msg "dotfiles neovide:   neovim-bin is commented out in $config; not changed"
      return 0
    fi
  fi

  dotfiles_neovide_prepend_config "$config" "neovim-bin = $expected" || return 1
  dotfiles_msg "dotfiles neovide:   added neovim-bin to $config (restart Neovide if it is open)"
}

dotfiles_neovide_config_failed() {
  dotfiles_msg "dotfiles neovide: stopped — could not write $1: $2"
  dotfiles_msg 'dotfiles neovide: next — fix the permissions or the path, then re-run ./download-neovide.sh'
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
          '# Added by dotfiles (download-neovide.sh) so Neovide starts the pinned Neovim.' \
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

# Mounts dmg, copies Neovide.app to /Applications, unmounts.
dotfiles_neovide_install_dmg() {
  local dmg="$1"
  local attach_out dev mount_dir app_src="/Applications/Neovide.app"

  if pgrep -xq Neovide 2>/dev/null; then
    dotfiles_msg 'dotfiles neovide: stopped — Neovide is running; quit the app and re-run'
    return 1
  fi

  attach_out="$(hdiutil attach -nobrowse -readonly "$dmg")" || {
    dotfiles_msg "dotfiles neovide: stopped — could not mount DMG: $dmg"
    return 1
  }
  dev="$(printf '%s\n' "$attach_out" | awk 'NF { dev=$1 } END { print dev }')"
  mount_dir="$(printf '%s\n' "$attach_out" | awk '/\/Volumes\// { print $NF; exit }')"
  if [[ -z "$mount_dir" || ! -d "$mount_dir" ]]; then
    hdiutil detach "$dev" -quiet 2>/dev/null || true
    dotfiles_msg "dotfiles neovide: stopped — mount succeeded but volume path is unknown; hdiutil output:"
    dotfiles_msg "$attach_out"
    return 1
  fi

  dotfiles_msg "dotfiles neovide:   mounted at $mount_dir"
  if [[ ! -d "$mount_dir/Neovide.app" ]]; then
    hdiutil detach "$dev" -quiet || true
    dotfiles_msg "dotfiles neovide: stopped — $mount_dir/Neovide.app not found"
    return 1
  fi

  dotfiles_msg "dotfiles neovide:   installing Neovide.app -> $app_src"
  if [[ -d "$app_src" ]]; then
    dotfiles_msg 'dotfiles neovide:   replacing existing /Applications/Neovide.app'
    rm -rf "$app_src"
  fi
  if ! ditto "$mount_dir/Neovide.app" "$app_src"; then
    hdiutil detach "$dev" -quiet || true
    dotfiles_msg 'dotfiles neovide: stopped — ditto failed while copying Neovide.app'
    return 1
  fi

  if ! hdiutil detach "$dev" -quiet; then
    dotfiles_msg "dotfiles neovide: warn — could not unmount $dev (Neovide is installed; eject the volume manually)"
  else
    dotfiles_msg 'dotfiles neovide:   unmounted DMG'
  fi
  dotfiles_msg "dotfiles neovide:   installed $app_src"
}

dotfiles_ensure_downloaded() {
  local url="$1"
  local dest="$2"
  local expected_sha256="$3"
  local asset="$4"
  local run_start="$5"
  local step_ts actual

  if [[ -f "$dest" ]]; then
    actual="$(dotfiles_sha256 "$dest")" || return 1
    if [[ "$actual" == "$expected_sha256" ]]; then
      dotfiles_msg "dotfiles neovide: step 3/6 — already in Downloads and checksum OK ($(dotfiles_elapsed "$run_start")); no download"
      return 0
    fi
    dotfiles_msg "dotfiles neovide: stopped — $dest exists but sha256 mismatch (expected $expected_sha256, got $actual); remove it and re-run"
    return 1
  fi

  step_ts="$(date +%s)"
  dotfiles_msg "dotfiles neovide: step 3/6 — downloading $url"
  dotfiles_download "$url" "${dest}.part" || return 1
  actual="$(dotfiles_sha256 "${dest}.part")" || return 1
  if [[ "$actual" != "$expected_sha256" ]]; then
    rm -f "${dest}.part"
    dotfiles_msg "dotfiles neovide: stopped — sha256 mismatch for $asset (expected $expected_sha256, got $actual)"
    return 1
  fi
  mv "${dest}.part" "$dest"
  dotfiles_msg "dotfiles neovide: step 3/6 — saved to Downloads ($(dotfiles_elapsed "$step_ts") download)"
}

main() {
  local start step_ts asset expected_sha256 actual url dest dir machine arch_label
  if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
    usage
    exit 0
  fi
  if [[ $# -gt 0 ]]; then
    dotfiles_msg "dotfiles neovide: stopped — unknown argument: $1 (use --help)"
    exit 1
  fi
  if [[ "$(uname -s)" != Darwin ]]; then
    dotfiles_msg 'dotfiles neovide: stopped — this script is macOS only (use GitHub releases on other OS)'
    exit 1
  fi

  start="$(date +%s)"
  dotfiles_msg "dotfiles neovide: step 1/6 — loading pins from install-pins.env ($(dotfiles_elapsed "$start"))"
  dotfiles_load_neovide_pins

  dotfiles_msg "dotfiles neovide: step 2/6 — selecting DMG for this Mac ($(dotfiles_elapsed "$start"))"
  machine="$(uname -m)"
  if ! {
    IFS= read -r asset
    IFS= read -r expected_sha256
  } < <(dotfiles_neovide_mac_asset "$machine"); then
    exit 1
  fi
  case "$asset" in
    *aarch64*) arch_label='Apple Silicon (arm64)' ;;
    *x86_64*) arch_label='Intel (x86_64)' ;;
    *) arch_label="$machine" ;;
  esac

  url="https://github.com/neovide/neovide/releases/download/${PIN_NEOVIDE_VERSION}/${asset}"
  dir="${HOME}/Downloads"
  dest="${dir}/${asset}"

  dotfiles_msg "dotfiles neovide:   version ${PIN_NEOVIDE_VERSION}, ${arch_label}, file ${dest}"

  if [[ ! -d "$dir" ]]; then
    dotfiles_msg "dotfiles neovide: stopped — Downloads directory missing: $dir"
    exit 1
  fi

  dotfiles_ensure_downloaded "$url" "$dest" "$expected_sha256" "$asset" "$start" || exit 1

  if [[ ! -x "${HOME}/.local/bin/nvim" ]]; then
    dotfiles_msg "dotfiles neovide: warn — ${HOME}/.local/bin/nvim not found; NeoVide needs Neovim 0.12+ (run ./install.sh)"
  fi

  dotfiles_msg "dotfiles neovide: step 4/6 — pointing Neovide at the pinned Neovim ($(dotfiles_elapsed "$start"))"
  dotfiles_neovide_ensure_config || exit 1

  step_ts="$(date +%s)"
  dotfiles_msg "dotfiles neovide: step 5/6 — mounting DMG and installing to /Applications ($(dotfiles_elapsed "$start"))"
  dotfiles_neovide_install_dmg "$dest" || exit 1
  dotfiles_msg "dotfiles neovide: step 6/6 — install finished ($(dotfiles_elapsed "$step_ts") mount+copy, $(dotfiles_elapsed "$start") total)"
  dotfiles_msg "dotfiles neovide: done — DMG ${dest}, app /Applications/Neovide.app"
  dotfiles_msg 'dotfiles neovide: next — launch from Applications or run: open -a Neovide'
}

main "$@"