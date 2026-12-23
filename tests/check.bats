#!/usr/bin/env bats
# Runs scripts/check as a separate process in a throwaway git repository, with
# fakes of the three tools it needs. shellcheck and bats log their arguments;
# a test makes either of them fail. PATH holds nothing else but the programs
# listed in setup, so a tool a test removes is missing on every machine.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  WORK="$BATS_TEST_TMPDIR/repo"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  SHELLCHECK_LOG="$BATS_TEST_TMPDIR/shellcheck-args"
  BATS_LOG="$BATS_TEST_TMPDIR/bats-args"
  mkdir -p "$WORK/scripts" "$WORK/tests" "$FAKE_BIN"

  # Nothing of the developer's git config, in setup or in the run.
  export HOME="$BATS_TEST_TMPDIR"
  unset XDG_CONFIG_HOME

  local program
  for program in bash dirname getconf git; do
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$program")" >"$FAKE_BIN/$program"
    chmod +x "$FAKE_BIN/$program"
  done
  fake_command shellcheck "printf '%s\n' \"\$@\" >'$SHELLCHECK_LOG'"
  fake_command bats "printf '%s\n' \"\$*\" >'$BATS_LOG'"
  fake_command parallel "echo 'GNU parallel 20231122'"

  cp "$REPO/scripts/check" "$WORK/scripts/check"
  git init -q "$WORK"
  git -C "$WORK" add .
}

fake_command() {
  printf '#!/bin/sh\n%s\n' "$2" >"$FAKE_BIN/$1"
  chmod +x "$FAKE_BIN/$1"
}

check() {
  env -i HOME="$HOME" PATH="$FAKE_BIN" "$WORK/scripts/check" </dev/null
}

# Plain [ ] and grep throughout: on bash 3.2 a failing [[ ]] in the middle of
# a test does not fail it.
assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

@test "every shell script and sourced helper is linted, tracked or not" {
  printf '#!/usr/bin/env bash\n' >"$WORK/tracked.sh"
  printf '#!/bin/sh\n' >"$WORK/no-extension"
  printf '#! /usr/bin/env sh\n' >"$WORK/env-sh"
  printf '#!/bin/bash -e\n' >"$WORK/with-option"
  printf '#!/usr/bin/env zsh\n' >"$WORK/zsh-script"
  printf '# shellcheck shell=bash\n' >"$WORK/tests/helpers.bash"
  git -C "$WORK" add .
  printf '#!/bin/bash\n' >"$WORK/new and untracked"
  printf '#!/usr/bin/env bats\n' >"$WORK/tests/some.bats"
  printf '# a vendored file\n#!/bin/sh\n' >"$WORK/vendored.sh"
  printf 'ignored\n' >"$WORK/.gitignore"
  printf '#!/bin/sh\n' >"$WORK/ignored"

  run check

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' env-sh 'new and untracked' no-extension scripts/check \
    tests/helpers.bash tracked.sh with-option) <(grep -v '^-' "$SHELLCHECK_LOG" | LC_ALL=C sort)
}

@test "the whole test directory runs in parallel, and failures show their output" {
  run check

  [ "$status" -eq 0 ]
  grep -qE '^--jobs [1-9][0-9]* --print-output-on-failure tests$' "$BATS_LOG"
}

@test "a ShellCheck warning fails the run, and the tests still run" {
  fake_command shellcheck 'echo "SC2086: a warning"; exit 1'

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'SC2086: a warning'
  assert_output_contains 'failed: shellcheck'
  [ -f "$BATS_LOG" ]
}

@test "a failing test fails the run" {
  fake_command bats 'echo "not ok 1 a test"; exit 1'

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'not ok 1 a test'
  assert_output_contains 'failed: bats'
}

@test "missing tools stop the run before any check, all named with a way to install them" {
  rm "$FAKE_BIN/shellcheck" "$FAKE_BIN/parallel"

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'missing: ShellCheck, GNU parallel'
  assert_output_contains 'brew install shellcheck parallel'
  assert_output_contains 'apt-get install shellcheck parallel'
  [ ! -e "$BATS_LOG" ]
}

@test "bats missing is named by its package on each system" {
  rm "$FAKE_BIN/bats"

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'missing: bats-core'
  assert_output_contains 'brew install bats-core'
  assert_output_contains 'apt-get install bats'
}

@test "a parallel that is not GNU parallel counts as missing" {
  # moreutils installs another program under the same name.
  fake_command parallel 'echo "parallel: invalid option -- -" >&2; exit 1'

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'missing: GNU parallel'
}

@test "a file that cannot be read stops the run" {
  [ "$(id -u)" -ne 0 ] || skip 'root reads every file'
  printf '#!/bin/sh\n' >"$WORK/secret.sh"
  chmod 000 "$WORK/secret.sh"

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'secret.sh'
  [ ! -e "$SHELLCHECK_LOG" ]
}

@test "outside a git repository the run stops instead of linting nothing" {
  mv "$WORK/.git" "$BATS_TEST_TMPDIR/not-git"

  run check

  [ "$status" -ne 0 ]
  assert_output_contains 'git could not list'
  [ ! -e "$BATS_LOG" ]
}
