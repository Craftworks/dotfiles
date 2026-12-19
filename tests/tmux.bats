#!/usr/bin/env bats
# Loads ~/.tmux.conf in a real tmux: the one on the developer's PATH, which is
# skipped when missing or older than the minimum version install.sh checks.
# It runs on its own socket under the test's temporary directory, with a
# temporary HOME and TMUX_TMPDIR, so no running tmux server is touched.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  mkdir "$TEST_HOME" "$BATS_TEST_TMPDIR/tmux-tmp"
  SOCKET="$BATS_TEST_TMPDIR/tmux-tmp/s"

  local min_major min_minor
  min_major="$(sed -n "s/^TMUX_MIN_MAJOR=\([0-9][0-9]*\)$/\1/p" "$REPO/install.sh")"
  min_minor="$(sed -n "s/^TMUX_MIN_MINOR=\([0-9][0-9]*\)$/\1/p" "$REPO/install.sh")"
  [ -n "$min_major" ] && [ -n "$min_minor" ] || {
    echo 'install.sh has no TMUX_MIN_MAJOR=<n> and TMUX_MIN_MINOR=<n> lines' >&2
    return 1
  }

  TMUX_BIN="$(command -v tmux || true)"
  [ -n "$TMUX_BIN" ] || skip 'no tmux on PATH'
  local re='([0-9]+)\.([0-9]+)' version
  version="$("$TMUX_BIN" -V)"
  [[ "$version" =~ $re ]] || skip "tmux does not report a version: $version"
  if [ "${BASH_REMATCH[1]}" -lt "$min_major" ] ||
    { [ "${BASH_REMATCH[1]}" -eq "$min_major" ] && [ "${BASH_REMATCH[2]}" -lt "$min_minor" ]; }; then
    skip "$version is older than $min_major.$min_minor"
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
