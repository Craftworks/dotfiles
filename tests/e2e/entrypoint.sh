#!/bin/sh
# Writes the authorized key from E2E_AUTHORIZED_KEY, makes the host key on
# the first start, then runs sshd in the foreground.
set -eu

case "${E2E_AUTHORIZED_KEY:-}" in
  'ssh-ed25519 '*) ;;
  *)
    echo 'e2e: E2E_AUTHORIZED_KEY is not an ssh-ed25519 public key; start the container with tests/e2e/server.sh up' >&2
    exit 1
    ;;
esac
printf '%s\n' "$E2E_AUTHORIZED_KEY" >/etc/ssh/authorized_keys/tester

if [ ! -f /etc/ssh/hostkeys/ssh_host_ed25519_key ]; then
  ssh-keygen -q -t ed25519 -N '' -C e2e -f /etc/ssh/hostkeys/ssh_host_ed25519_key
fi

exec /usr/sbin/sshd -D -e
