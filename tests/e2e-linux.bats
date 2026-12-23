#!/usr/bin/env bats
# Runs tests/e2e/linux.sh as a separate process in a throwaway git repository,
# with fakes of colima and docker that log their arguments. The fake docker has
# the image unless a test says otherwise, and lists the files of the tree that
# each container gets. PATH holds nothing else but the programs listed in setup.

setup() {
  load helpers
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  WORK="$BATS_TEST_TMPDIR/repo"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  LOG="$BATS_TEST_TMPDIR/log"
  mkdir -p "$WORK/tests/e2e" "$FAKE_BIN"
  : >"$LOG"

  # Nothing of the developer's git config, in setup or in the run.
  export HOME="$BATS_TEST_TMPDIR"
  unset XDG_CONFIG_HOME

  local program
  for program in bash cat dirname git tar; do
    fake_command "$program" "exec '$(command -v "$program")' \"\$@\""
  done
  fake_command colima "echo \"colima \$*\" >>'$LOG'"
  fake_docker

  cp "$REPO/tests/e2e/linux.sh" "$REPO/tests/e2e/linux.Dockerfile" "$WORK/tests/e2e/"
  git init -q "$WORK"
  commit
}

commit() {
  git -C "$WORK" add .
  git -C "$WORK" -c user.name=test -c user.email=test@example.invalid \
    -c commit.gpgsign=false commit -qm test
}

# fake_docker [sh body to run first] — $* holds the arguments of docker.
fake_docker() {
  fake_command docker "echo \"docker \$*\" >>'$LOG'
${1:-}
case \" \$* \" in
  *' run '*) tar -tf - ;;
  *' build '*) cat >/dev/null ;;
esac"
}

# linux [VAR=value]... [-- argument...]
linux() {
  local vars=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do
    vars+=("$1")
    shift
  done
  [ $# -eq 0 ] || shift
  env -i HOME="$HOME" PATH="$FAKE_BIN" ${vars[@]+"${vars[@]}"} \
    "$WORK/tests/e2e/linux.sh" "$@" </dev/null
}

# linux, for tests that send it SIGINT: bats' parallel jobs may ignore the
# signal, which bash cannot undo for its children, but perl can.
interruptible_linux() {
  env -i HOME="$HOME" PATH="$FAKE_BIN" "$(command -v perl)" \
    -e '$SIG{INT} = "DEFAULT"; exec @ARGV' "$WORK/tests/e2e/linux.sh" </dev/null
}

@test "a missing docker or colima stops the run and is named" {
  rm "$FAKE_BIN/colima"
  run linux
  [ "$status" -ne 0 ]
  assert_output_contains 'missing: colima'

  rm "$FAKE_BIN/docker"
  run linux
  [ "$status" -ne 0 ]
  assert_output_contains 'missing: docker'
  [ ! -s "$LOG" ]
}

@test "both checks run, each in its own container" {
  run linux

  [ "$status" -eq 0 ]
  [ "$(grep -c 'docker .*run --rm' "$LOG")" -eq 2 ]
  grep -q 'scripts/check' "$LOG"
  grep -qF './install.sh' "$LOG"
}

@test "a failing container fails the run, shows its output, and the other still runs" {
  local part
  for part in scripts/check uninstall.sh; do
    : >"$LOG"
    fake_docker "case \"\$*\" in *run*$part*) echo 'what went wrong'; exit 1 ;; esac"

    run linux

    [ "$status" -ne 0 ]
    assert_output_contains 'what went wrong'
    assert_output_contains 'failed:'
    [ "$(grep -c 'docker .*run --rm' "$LOG")" -eq 2 ]
  done
}

@test "the containers get the committed tree, and uncommitted changes are pointed out" {
  touch "$WORK/committed"
  commit
  run linux
  [ "$status" -eq 0 ]
  assert_output_contains committed
  assert_output_lacks 'not checked'

  touch "$WORK/new-file"
  run linux
  [ "$status" -eq 0 ]
  assert_output_lacks new-file
  assert_output_contains 'not checked'
}

@test "the image is built only when there is none for this Dockerfile" {
  run linux
  [ "$status" -eq 0 ]
  ! grep -q 'docker .*build' "$LOG" || false

  fake_docker 'case "$*" in *"image inspect"*) exit 1 ;; esac'
  run linux
  [ "$status" -eq 0 ]
  [ "$(grep -c 'docker .*build' "$LOG")" -eq 1 ]
}

@test "a failing build stops the run before any container" {
  fake_docker 'case "$*" in *"image inspect"* | *build*) exit 1 ;; esac'

  run linux

  [ "$status" -ne 0 ]
  ! grep -q 'docker .*run --rm' "$LOG" || false
}

@test "the VM's power-off is set before the first container and again after a failure" {
  fake_docker 'case "$*" in *run*) exit 1 ;; esac'

  run linux

  [ "$status" -ne 0 ]
  diff <(printf '%s\n' start power-off container container power-off) \
    <(sed -n -e 's/^colima start .*/start/p' -e 's/.*systemd-run.*/power-off/p' \
      -e 's/^docker .*run --rm.*/container/p' "$LOG")
}

@test "Ctrl-C during the first container keeps the second from starting" {
  # docker passes the signal on, waits for the container to end and then exits
  # normally. The wait matters: bash 3.2 can miss a signal without it.
  fake_docker 'case "$*" in *run*) kill -INT "$PPID"; /bin/sleep 0.3; exit 1 ;; esac'

  run interruptible_linux

  [ "$status" -eq 130 ]
  [ "$(grep -c 'docker .*run --rm' "$LOG")" -eq 1 ]
}

@test "a VM that does not start, or whose power-off cannot be set, is stopped and ends the run" {
  local command
  for command in start ssh; do
    : >"$LOG"
    fake_command colima "echo \"colima \$*\" >>'$LOG'; [ \"\$1\" != $command ]"

    run linux

    [ "$status" -ne 0 ]
    grep -q '^colima stop .*dotfiles-linux' "$LOG"
    ! grep -q '^docker' "$LOG" || false
  done
}

@test "Ctrl-C while the VM starts stops the VM" {
  fake_command colima "echo \"colima \$*\" >>'$LOG'
[ \"\$1\" != start ] || { kill -INT \"\$PPID\"; /bin/sleep 0.3; exit 1; }"

  run interruptible_linux

  [ "$status" -eq 130 ]
  grep -q '^colima stop .*dotfiles-linux' "$LOG"
  ! grep -q '^docker' "$LOG" || false
}

@test "a VM that has its power-off set is not stopped by the run" {
  run linux
  [ "$status" -eq 0 ]
  ! grep -q '^colima stop' "$LOG" || false
}

@test "a Docker that does not answer is not taken for a missing image" {
  fake_docker 'echo "cannot connect" >&2; exit 1'

  run linux DOCKER_HOST=unix:///some/docker.sock

  [ "$status" -ne 0 ]
  assert_output_contains 'cannot connect'
  assert_output_contains 'Docker does not answer'
  assert_output_lacks 'building'
}

@test "with DOCKER_HOST set, that Docker is used and colima is not needed" {
  rm "$FAKE_BIN/colima"
  fake_docker 'echo "host $DOCKER_HOST"'

  run linux DOCKER_HOST=unix:///some/docker.sock

  [ "$status" -eq 0 ]
  assert_output_contains 'host unix:///some/docker.sock'
  ! grep -q -- '--context' "$LOG" || false
}

@test "--help says how to stop and delete the VM; an argument is rejected" {
  run linux -- --help
  [ "$status" -eq 0 ]
  assert_output_contains 'colima stop dotfiles-linux'
  assert_output_contains 'colima delete dotfiles-linux'

  run linux -- up
  [ "$status" -eq 2 ]
  [ ! -s "$LOG" ]
}
