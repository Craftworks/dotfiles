#!/usr/bin/env bash
# Interactive profile selection; writes ~/.dotfiles-profile only (no symlinks yet).
set -euo pipefail

PROFILE_FILE="${HOME}/.dotfiles-profile"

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

main() {
  local os profile start_ts

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 1/2 detect OS — starting'
  os="$(dotfiles_detect_os)"
  dotfiles_msg "dotfiles install: step 1/2 detect OS — done (os=$os, $(( $(date +%s) - start_ts ))s)"

  start_ts=$(date +%s)
  dotfiles_msg 'dotfiles install: step 2/2 select profile — starting'
  profile="$(dotfiles_prompt_profile)"
  dotfiles_msg "dotfiles install: selected profile=$profile"

  if [[ "$profile" == server && "$os" != linux ]]; then
    dotfiles_msg "dotfiles install: stopped — profile server is only allowed on linux (detected OS=$os); did not write $PROFILE_FILE"
    exit 1
  fi

  printf '%s\n' "$profile" >"$PROFILE_FILE"
  dotfiles_msg "dotfiles install: step 2/2 select profile — done ($(( $(date +%s) - start_ts ))s)"
  dotfiles_msg "dotfiles install: wrote $PROFILE_FILE (1 line): $profile"
  dotfiles_msg "dotfiles install: complete — next slices will link dotfiles for profile=$profile on os=$os"
}

main "$@"