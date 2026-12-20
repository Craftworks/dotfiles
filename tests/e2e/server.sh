#!/usr/bin/env bash
# Starts and stops a Debian 12 container with sshd, for checks that need a
# Linux server over real ssh. Run with --help for the command line.
set -euo pipefail

E2E_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-e2e"
KEY="$STATE_DIR/id_ed25519"
SSH_CONFIG="$STATE_DIR/ssh_config"
PORT=2222

e2e_msg() {
  printf '%s\n' "$*" >&2
}

usage() {
  cat <<EOF
Usage: tests/e2e/server.sh up | down
       tests/e2e/server.sh -h | --help

up    Starts the container (building the image if there is none), waits until
      ssh logs in, and prints the ssh command. A running container is kept.
down  Removes the container and its image. The next up starts with a fresh
      home and picks up changes to tests/e2e/.

The container is a Debian 12 server with one account, tester, reached by key
only, on 127.0.0.1:$PORT. Nothing from this repository is in it; clone it
there as on any server.

The key pair is made for this use only, on the first up, in
$STATE_DIR (outside the repository; nothing there is
committed). The container's host key is kept in a Docker volume, so it stays
the same after down and up. If the volume is gone (docker volume rm, or a
new Docker VM), up removes the known_hosts file there before it makes a new
one.

Needs a running Docker on this machine (for example: colima start). Uses the
current Docker context and mounts no host directory.
EOF
}

e2e_compose() {
  docker compose -f "$E2E_DIR/compose.yaml" "$@"
}

# Makes the key pair once, and rewrites the ssh config, which is derived.
e2e_prepare_keys() {
  mkdir -p "$STATE_DIR"
  chmod 700 "$STATE_DIR"
  if [[ ! -f "$KEY" ]]; then
    ssh-keygen -q -t ed25519 -N '' -C dotfiles-e2e -f "$KEY"
  fi
  cat >"$SSH_CONFIG" <<EOF
Host e2e
  HostName 127.0.0.1
  Port $PORT
  User tester
  IdentityFile "$KEY"
  IdentitiesOnly yes
  UserKnownHostsFile "$STATE_DIR/known_hosts"
  StrictHostKeyChecking accept-new
EOF
}

e2e_up() {
  local i
  if ! docker info >/dev/null 2>&1; then
    e2e_msg 'e2e: stopped — Docker is not running (docker info failed); start it (for example: colima start) and re-run'
    exit 1
  fi
  e2e_prepare_keys
  # A missing volume means a new host key, which the old known_hosts rejects.
  if ! docker volume inspect dotfiles-e2e_hostkeys >/dev/null 2>&1; then
    rm -f "$STATE_DIR/known_hosts"
  fi
  E2E_AUTHORIZED_KEY="$(cat "$KEY.pub")" e2e_compose up -d
  for ((i = 0; i < 30; i++)); do
    if ssh -F "$SSH_CONFIG" -o BatchMode=yes -o ConnectTimeout=2 e2e true 2>/dev/null; then
      printf '%s\n' "ssh -F \"$SSH_CONFIG\" e2e"
      return 0
    fi
    sleep 1
  done
  e2e_msg "e2e: stopped — the container started but ssh to 127.0.0.1:$PORT did not log in within 30 s; see the log with: docker compose -f \"$E2E_DIR/compose.yaml\" logs"
  ssh -F "$SSH_CONFIG" -o BatchMode=yes -o ConnectTimeout=2 e2e true || true
  exit 1
}

if [[ $# -ne 1 ]]; then
  usage >&2
  exit 2
fi
case "$1" in
  up) e2e_up ;;
  down) e2e_compose down --rmi local ;;
  -h | --help) usage ;;
  *)
    usage >&2
    exit 2
    ;;
esac
