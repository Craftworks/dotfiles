#!/usr/bin/env bash
# Profile selection, ~/.dotfiles-profile, and home → repo symlinks (Unix).
set -euo pipefail

PROFILE_FILE="${HOME}/.dotfiles-profile"
DOTFILES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

dotfiles_msg() {
  printf '%s\n' "$*" >&2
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

dotfiles_prompt_profile() {
  local choice profile
  while true; do
    dotfiles_msg ''
    dotfiles_msg 'Select profile:'
    dotfiles_msg '  1) portable — borrowed machine, minimal setup'
    dotfiles_msg '  2) local    — your daily machine'
    dotfiles_msg '  3) server    — Linux server / SSH (Linux only)'
    printf 'Enter 1, 2, or 3 (or portable | local | server): ' >&2
    read -r choice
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

# Prints lines: home_path<TAB>repo_relative_path
dotfiles_plan_links() {
  local profile="$1"
  local os="$2"
  local -a repos=()

  repos+=(.bashrc .bash_profile .bash_aliases)
  if [[ "$os" == linux ]]; then
    repos+=(.bashrc-linux .bash_aliases-linux)
  elif [[ "$os" == darwin ]]; then
    repos+=(.bashrc-darwin .bash_aliases-darwin)
  fi

  case "$profile" in
    portable)
      ;;
    local)
      repos+=(.screenrc .gitconfig .git-prompt.sh .git-completion.bash)
      ;;
    server)
      repos+=(.screenrc)
      ;;
  esac

  local rel home repo_abs
  for rel in "${repos[@]}"; do
    repo_abs="${DOTFILES_ROOT}/${rel}"
    if [[ ! -e "$repo_abs" ]]; then
      dotfiles_msg "dotfiles install: plan — skip $rel (not in repo)"
      continue
    fi
    home="${HOME}/${rel}"
    printf '%s\t%s\n' "$home" "$rel"
  done

  # Every profile gets the same init; it reads ~/.dotfiles-profile itself.
  printf '%s\t%s\n' "${XDG_CONFIG_HOME:-${HOME}/.config}/nvim/init.vim" 'nvim/init.vim'

  if [[ "$profile" == local ]]; then
    dotfiles_plan_cursor_links "$os"
  fi
}

dotfiles_plan_cursor_links() {
  local os="$1"
  local settings_repo="${DOTFILES_ROOT}/cursor/settings.json"
  local keybind_repo="${DOTFILES_ROOT}/cursor/keybindings.json"
  local settings_home keybind_home

  if [[ ! -f "$settings_repo" && ! -f "$keybind_repo" ]]; then
    dotfiles_msg 'dotfiles install: plan — skip cursor (cursor/ not in repo yet)'
    return 0
  fi

  case "$os" in
    darwin)
      settings_home="${HOME}/Library/Application Support/Cursor/User/settings.json"
      keybind_home="${HOME}/Library/Application Support/Cursor/User/keybindings.json"
      ;;
    linux)
      settings_home="${HOME}/.config/Cursor/User/settings.json"
      keybind_home="${HOME}/.config/Cursor/User/keybindings.json"
      ;;
    *)
      return 0
      ;;
  esac

  if [[ -f "$settings_repo" ]]; then
    printf '%s\t%s\n' "$settings_home" 'cursor/settings.json'
  fi
  if [[ -f "$keybind_repo" ]]; then
    printf '%s\t%s\n' "$keybind_home" 'cursor/keybindings.json'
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

dotfiles_apply_symlinks() {
  local profile="$1"
  local os="$2"
  local -a planned=()
  local line home rel repo_abs
  local conflict=0

  while IFS=$'\t' read -r home rel; do
    [[ -z "$rel" ]] && continue
    planned+=("${home}"$'\t'"${rel}")
  done < <(dotfiles_plan_links "$profile" "$os")

  if [[ "${#planned[@]}" -eq 0 ]]; then
    dotfiles_msg 'dotfiles install: link — nothing to link for this profile'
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

main() {
  local os profile start_ts

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 1/3 detect OS — starting'
  os="$(dotfiles_detect_os)"
  dotfiles_msg "dotfiles install: step 1/3 detect OS — done (os=$os, $(( $(date +%s) - start_ts ))s)"

  if [[ "$os" == windows ]]; then
    dotfiles_msg 'dotfiles install: symlink step applies to Unix only; on Windows use Install-Dotfiles.ps1 (slice 5)'
  fi

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 2/3 select profile — starting'
  profile="$(dotfiles_prompt_profile)"
  dotfiles_msg "dotfiles install: selected profile=$profile"

  if [[ "$profile" == server && "$os" != linux ]]; then
    dotfiles_msg "dotfiles install: stopped — profile server is only allowed on linux (detected OS=$os); did not write $PROFILE_FILE"
    exit 1
  fi

  printf '%s\n' "$profile" >"$PROFILE_FILE"
  dotfiles_msg "dotfiles install: step 2/3 select profile — done ($(( $(date +%s) - start_ts ))s)"
  dotfiles_msg "dotfiles install: wrote $PROFILE_FILE (1 line): $profile"

  profile="$(dotfiles_read_profile_file)"

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 3/3 symlink dotfiles — starting'
  if [[ "$os" == darwin || "$os" == linux ]]; then
    dotfiles_apply_symlinks "$profile" "$os"
  else
    dotfiles_msg 'dotfiles install: step 3/3 symlink dotfiles — skipped (non-Unix OS)'
  fi
  dotfiles_msg "dotfiles install: step 3/3 symlink dotfiles — done ($(( $(date +%s) - start_ts ))s)"
  dotfiles_msg "dotfiles install: complete — profile=$profile os=$os"
}

main "$@"