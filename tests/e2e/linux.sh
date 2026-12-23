#!/usr/bin/env bash
# Checks the committed tree in throwaway Ubuntu containers: scripts/check, then
# install.sh and uninstall.sh with real downloads. Exits 0 when both passed; a
# failing one does not keep the other from running. Run with --help for more.
set -euo pipefail

VM=dotfiles-linux
IDLE=2h
# A container that hangs is stopped after this and counts as failed.
PART_LIMIT=15m
DOCKERFILE=tests/e2e/linux.Dockerfile

usage() {
  cat <<EOT
Usage: tests/e2e/linux.sh
       tests/e2e/linux.sh -h | --help

Checks HEAD on Ubuntu, as a non-root user, each part in a new container:

  1. scripts/check
  2. install.sh with real downloads (profile server), uninstall.sh --force,
     and a second uninstall.sh --force that must find nothing to remove

HEAD need not be pushed. Uncommitted changes are not checked. No host
directory is mounted. Tests that need Neovim or a newer tmux than Ubuntu's are
skipped in part 1, and listed as such; CI runs them.

Needs git, docker and colima. The containers run in a colima VM of their own,
$VM, made on the first run. It stays up, so that the next run starts
at once, and powers itself off $IDLE after the last run. The current Docker
context and other colima profiles are left alone. With DOCKER_HOST set, that
Docker is used instead, and colima is neither needed nor touched.

  Stop the VM now:  colima stop $VM
  Delete it:        colima delete $VM --data --force
EOT
}

msg() {
  printf 'linux: %s\n' "$*" >&2
}

stop() {
  msg "stopped — $*"
  exit 1
}

need_command() {
  command -v "$1" >/dev/null || stop "missing: $1; $2"
}

# (Re)starts the countdown to the VM's power-off. It runs inside the VM, so it
# needs no process on this machine and survives an interrupted run. The lock is
# for two runs at once: the second timer needs the first one gone.
set_power_off() {
  colima ssh --profile "$VM" -- sudo flock /run/dotfiles-idle.lock sh -c "
    systemctl stop dotfiles-idle.timer 2>/dev/null
    systemd-run --quiet --collect --unit=dotfiles-idle --on-active=$IDLE systemctl poweroff" </dev/null
}

# run_in_container <bash commands> — runs them in the root of a copy of the
# commit without its git data, and returns their status.
run_in_container() {
  local status=0
  git archive "$commit" | "${DOCKER[@]}" run --rm --init --interactive "$image" \
    timeout "$PART_LIMIT" bash -c "set -euo pipefail
mkdir ~/dotfiles
cd ~/dotfiles
tar -xf -
exec </dev/null
$1" || status=$?
  [[ "$status" -ne 124 ]] || msg "stopped after the limit of $PART_LIMIT"
  return "$status"
}

case "$#:${1:-}" in
  0:) ;;
  1:-h | 1:--help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

need_command docker 'install the docker CLI (macOS: brew install docker)'
DOCKER=(docker)
if [[ -z "${DOCKER_HOST:-}" ]]; then
  need_command colima 'install it (macOS: brew install colima), or set DOCKER_HOST to use another Docker'
  DOCKER=(docker --context "colima-$VM")
fi

# Read once: HEAD may move during the run.
commit="$(git rev-parse --short HEAD)"
changes="$(git status --porcelain)"
# The tag names the Dockerfile's content, so a changed one has no image yet.
image="dotfiles-linux:$(git rev-parse "$commit:$DOCKERFILE")"

# Ctrl-C reaches docker too, which then exits normally; without the trap, bash
# would take that for a failed part and go on with the next.
trap 'exit 130' INT

msg "checking $commit"
[[ -z "$changes" ]] || msg 'uncommitted changes are not checked'

if [[ -z "${DOCKER_HOST:-}" ]]; then
  # Until the power-off is set, nothing else would stop a VM left half started.
  trap 'colima stop --force "$VM" </dev/null || :' EXIT
  colima start "$VM" --activate=false --ssh-config=false --mount none \
    --cpus 2 --memory 2 --disk 10 </dev/null ||
    stop "colima could not start the VM $VM (see the error above)"
  set_power_off || stop "could not set the power-off of the VM $VM (see the error above)"
  trap - EXIT
fi

"${DOCKER[@]}" info >/dev/null || stop 'Docker does not answer (see the error above)'

if ! "${DOCKER[@]}" image inspect "$image" >/dev/null 2>&1; then
  msg 'building the image'
  git show "$commit:$DOCKERFILE" | "${DOCKER[@]}" build --tag "$image" - ||
    stop 'the image could not be built (see the error above)'
fi

failed=''

msg 'scripts/check'
# It lists the files with git.
run_in_container 'git init --quiet
scripts/check' || failed="$failed scripts/check"

msg 'install.sh and uninstall.sh'
# The image's own ~/.bashrc is in the way of the link.
run_in_container 'mv ~/.bashrc ~/.bashrc.orig
./install.sh <<<server
./uninstall.sh --force
./uninstall.sh --force 2>&1 | tee ~/second-uninstall
grep -qF "nothing to remove" ~/second-uninstall || {
  echo "the second uninstall.sh found something to remove" >&2
  exit 1
}' || failed="$failed install/uninstall"

if [[ -z "${DOCKER_HOST:-}" ]]; then
  set_power_off || failed="$failed power-off"
fi

[[ -z "$failed" ]] || {
  msg "failed:$failed"
  exit 1
}
msg "all passed on $commit"
