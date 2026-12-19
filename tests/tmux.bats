#!/usr/bin/env bats
# Loads ~/.tmux.conf in a real tmux: the one on the developer's PATH, which is
# skipped when missing or older than the minimum version. It runs on its own
# socket under the test's temporary directory, with a temporary HOME and
# TMUX_TMPDIR, so no running tmux server is touched.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  mkdir "$TEST_HOME" "$BATS_TEST_TMPDIR/tmux-tmp"
  SOCKET="$BATS_TEST_TMPDIR/tmux-tmp/s"

  TMUX_BIN="$(command -v tmux || true)"
  [ -n "$TMUX_BIN" ] || skip 'no tmux on PATH'
  local re='([0-9]+)\.([0-9]+)' version
  version="$("$TMUX_BIN" -V)"
  [[ "$version" =~ $re ]] || skip "tmux does not report a version: $version"
  if [ "${BASH_REMATCH[1]}" -lt 3 ] || { [ "${BASH_REMATCH[1]}" -eq 3 ] && [ "${BASH_REMATCH[2]}" -lt 5 ]; }; then
    skip "$version is older than 3.5"
  fi
}

teardown() {
  [ -z "${TMUX_BIN:-}" ] || [ ! -S "$SOCKET" ] || in_tmux kill-server 2>/dev/null || true
}

# in_tmux <tmux command>... — runs tmux on the test's socket and HOME only.
in_tmux() {
  env -i HOME="$TEST_HOME" TMUX_TMPDIR="$BATS_TEST_TMPDIR/tmux-tmp" \
    PATH=/usr/bin:/bin "$TMUX_BIN" -S "$SOCKET" "$@"
}

@test ".tmux.conf loads in a real tmux without errors" {
  ln -s "$REPO/.tmux.conf" "$TEST_HOME/.tmux.conf"
  # The server reads ~/.tmux.conf on start but keeps its errors to itself;
  # source-file, as prefix r does, prints them and fails.
  in_tmux new-session -d -s test

  run in_tmux source-file "$TEST_HOME/.tmux.conf"

  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
