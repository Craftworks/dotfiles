#!/usr/bin/env bash
# Removes what install.sh put on this machine, for all settings or the named
# ones: home links, unpacked tools and their links, plugins, fonts and the
# profile file, but not Neovide. Shows the list and asks first. Anything at those
# paths that is not the installer's is reported and left. Run with --help for the
# command line.
set -euo pipefail

DOTFILES_COMMAND=uninstall
# shellcheck source=install-layout.sh
source "$(dirname "${BASH_SOURCE[0]}")/install-layout.sh"

# A version directory gets this name in front before its files go. Deleting may
# stop halfway, with the program already gone, and the next run still has to
# know the rest as ours.
REMOVING_PREFIX='.dotfiles-removing-'

# What the run will do, filled by the dotfiles_plan_* functions below. REMOVE
# holds kind<TAB>path in the order of removal; LEFT holds path and reason.
# UNREADABLE counts the paths in LEFT that may be ours but could not be checked:
# they make the run fail like a removal that did.
REMOVE=()
LEFT=()
UNREADABLE=0

dotfiles_usage() {
  printf '%s\n' \
    'Usage: ./uninstall.sh [-n | --dry-run] [-f | --force] [SETTING...]' \
    '       ./uninstall.sh -h | --help' \
    '' \
    'Lists what install.sh put on this machine, asks, and removes it. With no' \
    "SETTING, removes everything and then $PROFILE_FILE; with SETTINGs, only those." \
    'Anything that is not the work of install.sh and this clone is left and reported.' \
    'Neovide.app and its config are always left.' \
    '' \
    '  -n, --dry-run  only print the list, even with --force' \
    '  -f, --force    do not ask' \
    '' \
    "Settings: $ALL_SETTINGS (see ./install.sh --help)"
}

dotfiles_exists() {
  [[ -e "$1" || -L "$1" ]]
}

# dotfiles_leave <path> <reason> — reports a path that stays; a path with
# nothing there needs no report.
dotfiles_leave() {
  ! dotfiles_exists "$1" || LEFT+=("$1 — $2")
}

# dotfiles_leave_other <path> <what the installer would have put there>
dotfiles_leave_other() {
  if [[ -L "$1" ]]; then
    dotfiles_leave "$1" "links to $(readlink "$1"), not $2"
  else
    dotfiles_leave "$1" "not $2"
  fi
}

# dotfiles_leave_unreadable <path>
dotfiles_leave_unreadable() {
  dotfiles_leave "$1" 'cannot be read, so not checked; fix its permissions and re-run'
  UNREADABLE=$((UNREADABLE + 1))
}

# dotfiles_every_link <os> <settings> — dotfiles_plan_links for every profile,
# because the saved one may have changed since a link was made; each line once.
dotfiles_every_link() {
  local profile
  for profile in $ALL_PROFILES; do
    dotfiles_plan_links "$profile" "$1" "$2"
  done | awk '!seen[$0]++'
}

# dotfiles_other_setting_using <home path> <os> <settings> — prints a setting that is not
# one of these, needs the link at that path too, and is installed: another of its
# links is in place. Prints nothing when there is none.
dotfiles_other_setting_using() {
  local other home rel needs installed
  for other in $ALL_SETTINGS; do
    ! dotfiles_has_word "$3" "$other" || continue
    needs=0 installed=0
    while IFS=$'\t' read -r _ home rel; do
      if [[ "$home" == "$1" ]]; then
        needs=1
      elif dotfiles_link_is_to "$home" "${DOTFILES_ROOT}/${rel}"; then
        installed=1
      fi
    done < <(dotfiles_every_link "$2" "$other")
    if [[ "$needs" -eq 1 && "$installed" -eq 1 ]]; then
      printf '%s\n' "$other"
      return 0
    fi
  done
}

# dotfiles_plan_home_links <os> <settings> — our links of these settings, except
# one that another installed setting still needs.
dotfiles_plan_home_links() {
  local home rel other
  while IFS=$'\t' read -r _ home rel; do
    if ! dotfiles_link_is_to "$home" "${DOTFILES_ROOT}/${rel}"; then
      dotfiles_leave_other "$home" "a link to ${DOTFILES_ROOT}/${rel}"
      continue
    fi
    other="$(dotfiles_other_setting_using "$home" "$1" "$2")"
    if [[ -n "$other" ]]; then
      dotfiles_leave "$home" "the $other setting uses it too"
    else
      REMOVE+=("link"$'\t'"$home")
    fi
  done < <(dotfiles_every_link "$1" "$2")
}

# dotfiles_plan_unpacked <os> <settings> — the links, then every version.
dotfiles_plan_unpacked() {
  local dir program names name link versions entry
  while IFS=$'\t' read -r dir program names; do
    for name in $names; do
      link="${NVIM_LINK_DIR}/${name}"
      if dotfiles_link_is_own "$link" "$dir" "$program"; then
        REMOVE+=("link"$'\t'"$link")
      else
        dotfiles_leave_other "$link" 'a link made by install.sh'
      fi
    done

    versions="${dir%/*}"
    if [[ ! -d "$versions" ]]; then
      dotfiles_leave "$versions" 'not a directory'
      continue
    elif [[ ! -r "$versions" || ! -x "$versions" ]]; then
      dotfiles_leave_unreadable "$versions"
      continue
    fi
    for entry in "$versions"/* "$versions"/.[!.]*; do
      if [[ -d "$entry" && ! -L "$entry" ]] &&
        [[ "${entry##*/}" == "$REMOVING_PREFIX"* || (-f "$entry/$program" && -x "$entry/$program") ]]; then
        REMOVE+=("version"$'\t'"$entry")
      else
        dotfiles_leave "$entry" "not an unpacked version (no program $program in it)"
      fi
    done
  done < <(dotfiles_plan_tools "$1" "$2")
}

# dotfiles_plan_nvim_data <os> <saved profile, or '' when there is none> —
# plugins and fonts. Nothing in them shows who installed them; only the saved
# profile says that install.sh did.
dotfiles_plan_nvim_data() {
  local style font actual reason="profile $2 does not install it"
  [[ -n "$2" ]] || reason="$PROFILE_FILE does not name a profile, so it may belong to the owner of this machine"

  if ! dotfiles_profile_has_plugins "$2"; then
    dotfiles_leave "$VIM_PLUG_AUTOLOAD" "$reason"
    dotfiles_leave "$VIM_PLUGIN_DIR" "$reason"
  else
    if [[ -f "$VIM_PLUG_AUTOLOAD" && ! -L "$VIM_PLUG_AUTOLOAD" ]]; then
      REMOVE+=("file"$'\t'"$VIM_PLUG_AUTOLOAD")
    else
      dotfiles_leave_other "$VIM_PLUG_AUTOLOAD" 'a file'
    fi
    if [[ -d "$VIM_PLUGIN_DIR" && ! -L "$VIM_PLUGIN_DIR" ]]; then
      REMOVE+=("plugins"$'\t'"$VIM_PLUGIN_DIR")
    else
      dotfiles_leave_other "$VIM_PLUGIN_DIR" 'a directory'
    fi
  fi

  [[ "$1" == darwin ]] || return 0
  for style in $NERD_FONT_STYLES; do
    font="${NERD_FONT_DIR}/$(dotfiles_font_file "$style")"
    if ! dotfiles_profile_has_font "$2" "$1"; then
      dotfiles_leave "$font" "$reason"
    elif [[ ! -f "$font" || -L "$font" ]]; then
      dotfiles_leave_other "$font" 'a file'
    elif [[ ! -r "$font" ]] || ! actual="$(dotfiles_sha256 "$font")"; then
      dotfiles_leave_unreadable "$font"
    elif [[ "$actual" != "$(dotfiles_font_sha256 "$style")" ]]; then
      dotfiles_leave "$font" 'differs from its pin'
    else
      REMOVE+=("file"$'\t'"$font")
    fi
  done
}

# Neovide and its config always stay: other accounts may use the app, and nothing
# shows who installed it.
dotfiles_plan_neovide() {
  local reason='install.sh may not have put it there; delete it yourself if nobody needs it'
  dotfiles_leave "${APPLICATIONS_DIR}/Neovide.app" "shared by the accounts of this Mac, and $reason"
  dotfiles_leave "${USER_APPLICATIONS_DIR}/Neovide.app" "$reason"
  dotfiles_leave "$NEOVIDE_CONFIG" 'the config of Neovide, which is left too'
}

# Prints LEFT, then REMOVE.
dotfiles_show_plan() {
  local item kind path
  if [[ "${#LEFT[@]}" -gt 0 ]]; then
    dotfiles_msg 'dotfiles uninstall: will be left:'
    for item in "${LEFT[@]}"; do
      dotfiles_msg "  $item"
    done
  fi
  [[ "${#REMOVE[@]}" -gt 0 ]] || return 0
  dotfiles_msg 'dotfiles uninstall: will be removed:'
  for item in "${REMOVE[@]}"; do
    kind="${item%%$'\t'*}"
    path="${item#*$'\t'}"
    case "$kind" in
      link) dotfiles_msg "  $path -> $(readlink "$path")" ;;
      plugins) dotfiles_msg "  $path (all plugins, with any local changes in them)" ;;
      version) dotfiles_msg "  $path (directory)" ;;
      *) dotfiles_msg "  $path" ;;
    esac
  done
}

# dotfiles_confirm — succeeds on a yes typed at a terminal.
dotfiles_confirm() {
  local answer=''
  if [[ ! -t 0 ]]; then
    dotfiles_msg 'dotfiles uninstall: stopped — cannot ask, because stdin is not a terminal; run it in a terminal, or add --force. Nothing was changed'
    return 1
  fi
  printf 'Remove these? [y/N]: ' >&2
  read -r answer || dotfiles_msg ''
  case "$answer" in
    y | Y | yes | YES) return 0 ;;
  esac
  dotfiles_msg 'dotfiles uninstall: stopped — declined. Nothing was changed'
  return 1
}

# dotfiles_remove <kind> <path> — fails, after the command's own error, when
# something of it is still there.
dotfiles_remove() {
  local path="$2" name="${2##*/}"
  case "$1" in
    version)
      if [[ "$name" != "$REMOVING_PREFIX"* ]]; then
        path="${2%/*}/${REMOVING_PREFIX}${name}"
        mv "$2" "$path" || return 1
      fi
      rm -rf "$path"
      ;;
    plugins) rm -rf "$path" ;;
    *) rm -f "$path" ;;
  esac
}

main() {
  local arg os settings profile item path dry_run=0 force=0 bad=0 failed
  local -a names=()

  for arg in "$@"; do
    case "$arg" in
      -h | --help)
        dotfiles_usage
        exit 0
        ;;
      -n | --dry-run) dry_run=1 ;;
      -f | --force) force=1 ;;
      -*)
        dotfiles_msg "dotfiles uninstall: stopped — unknown option '$arg' (see ./uninstall.sh --help). Nothing was changed"
        bad=1
        ;;
      *) names+=("$arg") ;;
    esac
  done
  settings="$ALL_SETTINGS"
  if [[ "${#names[@]}" -gt 0 ]]; then
    dotfiles_check_names "${names[@]}" || bad=1
    settings="$(dotfiles_order_settings "${names[@]}")"
  fi
  [[ "$bad" -eq 0 ]] || exit 1

  os="$(dotfiles_detect_os)"
  if [[ "$os" == windows ]]; then
    dotfiles_msg 'dotfiles uninstall: stopped — only macOS and Linux are supported. Nothing was changed'
    exit 1
  fi

  dotfiles_plan_home_links "$os" "$settings"
  dotfiles_plan_unpacked "$os" "$settings"
  if dotfiles_has_word "$settings" nvim; then
    if [[ -f "$PROFILE_FILE" && ! -r "$PROFILE_FILE" ]]; then
      dotfiles_leave_unreadable "$PROFILE_FILE"
    fi
    # The reason next to each path left says what is wrong with the file.
    profile="$(dotfiles_read_profile_file 2>/dev/null)" || profile=''
    dotfiles_plan_nvim_data "$os" "$profile"
  fi
  if [[ "$os" == darwin ]] && dotfiles_has_word "$settings" neovide; then
    dotfiles_plan_neovide
  fi
  # Last: until all else is gone, a re-run needs it to know the plugins are ours.
  if [[ "${#names[@]}" -eq 0 ]]; then
    if [[ -f "$PROFILE_FILE" && ! -L "$PROFILE_FILE" ]]; then
      REMOVE+=("profile"$'\t'"$PROFILE_FILE")
    else
      dotfiles_leave_other "$PROFILE_FILE" 'a file'
    fi
  fi

  dotfiles_show_plan
  if [[ "${#REMOVE[@]}" -eq 0 ]]; then
    dotfiles_msg 'dotfiles uninstall: nothing to remove'
    [[ "$UNREADABLE" -eq 0 || "$dry_run" -eq 1 ]] || exit 1
    exit 0
  fi
  if [[ "$dry_run" -eq 1 ]]; then
    dotfiles_msg 'dotfiles uninstall: dry run — nothing was changed'
    exit 0
  fi
  [[ "$force" -eq 1 ]] || dotfiles_confirm || exit 1

  failed="$UNREADABLE"
  for item in "${REMOVE[@]}"; do
    path="${item#*$'\t'}"
    if [[ "${item%%$'\t'*}" == profile && "$failed" -gt 0 ]]; then
      dotfiles_msg "dotfiles uninstall: kept $path, because a re-run needs it"
    elif dotfiles_remove "${item%%$'\t'*}" "$path"; then
      dotfiles_msg "dotfiles uninstall: removed $path"
    else
      dotfiles_msg "dotfiles uninstall: failed to remove $path (see the error above)"
      failed=$((failed + 1))
    fi
  done

  dotfiles_msg "dotfiles uninstall: the clone is still at $DOTFILES_ROOT"
  if [[ "$failed" -gt 0 ]]; then
    dotfiles_msg "dotfiles uninstall: stopped — $failed item(s) could not be checked or removed; fix what is reported above and re-run"
    exit 1
  fi
  dotfiles_msg 'dotfiles uninstall: complete'
}

main "$@"
