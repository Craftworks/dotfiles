#!/usr/bin/env bats
# Runs tmux-project, linked as the tmux setting links it, against a throwaway
# HOME holding bare repositories and ~/.tmux-project-local. tmux is a fake
# that logs each call's arguments and answers list-sessions with the sessions
# a test sets, so no tmux server is started or reached.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  TMUX_LOG="$BATS_TEST_TMPDIR/tmux-calls"
  SESSIONS="$BATS_TEST_TMPDIR/sessions"
  REMOTE_TMUX_LOG="$BATS_TEST_TMPDIR/remote-tmux-calls"
  mkdir -p "$TEST_HOME/.local/bin" "$FAKE_BIN"
  ln -s "$REPO/tmux/tmux-project" "$TEST_HOME/.local/bin/tmux-project"

  # list-sessions fails as tmux does with no server, unless sessions are set.
  cat >"$FAKE_BIN/tmux" <<EOF
#!/bin/sh
echo "\$*" >>'$TMUX_LOG'
if [ "\$1" = list-sessions ]; then
  [ -f '$SESSIONS' ] || { echo 'no server running' >&2; exit 1; }
  cat '$SESSIONS'
fi
exit 0
EOF
  chmod +x "$FAKE_BIN/tmux"
}

# sessions <name>... — the sessions the fake tmux server has.
sessions() {
  printf '%s\n' "$@" >"$SESSIONS"
}

# bare_repos <name>... — bare repositories under ~/repos (only HEAD is needed).
bare_repos() {
  local name
  for name in "$@"; do
    mkdir -p "$TEST_HOME/repos/$name.git"
    echo 'ref: refs/heads/main' >"$TEST_HOME/repos/$name.git/HEAD"
  done
}

local_file() {
  printf '%s\n' "$@" >"$TEST_HOME/.tmux-project-local"
}

# A local file with repos and projects and two windows, the first account
# listed twice.
default_local_file() {
  local_file '# made by the test' 'repos     repos' 'projects  work' '' \
    'window1   acct-a' 'window2   acct.b' 'window3   acct-a'
}

# tmux_project <stdin> [arg]... — run as the iTerm2 profile's ssh command
# runs it: from PATH, with nothing of the developer's environment.
tmux_project() {
  local answer="$1"
  shift
  env -i HOME="$TEST_HOME" PATH="$TEST_HOME/.local/bin:$FAKE_BIN:/usr/bin:/bin" \
    tmux-project "$@" <<<"$answer"
}

assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

# No tmux call other than list-sessions.
assert_no_session_touched() {
  [ ! -e "$TMUX_LOG" ] || [ -z "$(grep -v '^list-sessions' "$TMUX_LOG")" ] || {
    printf 'unexpected tmux calls:\n'
    cat "$TMUX_LOG"
    return 1
  }
}

@test "without ~/.tmux-project-local, says how to create it from the template and stops" {
  bare_repos alpha

  run tmux_project '1'

  [ "$status" -ne 0 ]
  assert_output_contains "cp $REPO/.tmux-project-local.example $TEST_HOME/.tmux-project-local"
  [ ! -e "$TMUX_LOG" ]
}

@test "the menu lists sessions first, then bare repositories without a session, without .git" {
  default_local_file
  sessions beta zeta
  bare_repos alpha beta gamma

  run tmux_project ''

  diff <(printf '%s\n' 'Sessions:' '  1) beta' '  2) zeta' 'Repositories without a session:' \
    '  3) alpha' '  4) gamma') <(grep -v '^Number: \|^tmux-project: ' <<<"$output")
}

@test "a typo at the menu creates no session" {
  default_local_file
  bare_repos alpha

  run tmux_project 'alpah'

  [ "$status" -ne 0 ]
  assert_output_contains 'not a number from the list: alpah'
  assert_no_session_touched
}

@test "a number outside the list creates no session" {
  default_local_file
  bare_repos alpha

  run tmux_project '2'

  [ "$status" -ne 0 ]
  assert_output_contains 'not a number from the list: 2'
  assert_no_session_touched
}

@test "an existing session is attached with -CC" {
  default_local_file
  sessions alpha beta
  bare_repos alpha beta

  run tmux_project '2'

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' 'list-sessions -F #{session_name}' '-CC attach -t beta') "$TMUX_LOG"
}

# remote_command <project> — the quoted command each window's ssh runs on its
# account: tmux starts in ~/work/<project>, or in the home with a message.
remote_command() {
  printf '%s' "'cd ~/work/$1 || set -- \\; display -d 0 \"~/work/$1 is missing\"; tmux new -A -s $1 \"\$@\"'"
}

# expected_new_session <project> — the calls that build the session from
# default_local_file and attach it.
expected_new_session() {
  printf '%s\n' \
    "new-session -d -s $1 -n repo -c $TEST_HOME/repos/$1.git" \
    "new-window -t $1: -n window1" \
    "send-keys -t $1: -l ssh -t acct-a@localhost $(remote_command "$1")" \
    "send-keys -t $1: Enter" \
    "new-window -t $1: -n window2" \
    "send-keys -t $1: -l ssh -t acct.b@localhost $(remote_command "$1")" \
    "send-keys -t $1: Enter" \
    "new-window -t $1: -n window3" \
    "send-keys -t $1: -l ssh -t acct-a@localhost $(remote_command "$1")" \
    "send-keys -t $1: Enter" \
    "select-window -t $1:^" \
    "-CC attach -t $1"
}

@test "a new session gets window repo, then one window per local-file line in order, each sent the ssh command" {
  default_local_file
  sessions beta
  bare_repos alpha beta

  run tmux_project '2'

  [ "$status" -eq 0 ]
  diff <(echo 'list-sessions -F #{session_name}'; expected_new_session alpha) "$TMUX_LOG"
}

# run_typed_command <account home> — runs, as the first window's shell would,
# the command tmux-project typed into it. ssh is a fake that runs the remote
# command with sh in <account home>; that account's tmux is a fake that logs
# the directory it was started in and its arguments.
run_typed_command() {
  local remote_bin="$BATS_TEST_TMPDIR/remote-bin" typed
  mkdir -p "$remote_bin" "$1"
  cat >"$remote_bin/ssh" <<EOF
#!/bin/sh
cd '$1' && HOME='$1' exec sh -c "\$3"
EOF
  cat >"$remote_bin/tmux" <<EOF
#!/bin/sh
echo "\$PWD: \$*" >>'$REMOTE_TMUX_LOG'
EOF
  chmod +x "$remote_bin/ssh" "$remote_bin/tmux"
  typed="$(sed -n 's/^send-keys -t [^ ]* -l //p' "$TMUX_LOG" | head -n 1)"
  env -i HOME="$TEST_HOME" PATH="$remote_bin:/usr/bin:/bin" bash -c "$typed"
}

@test "a window's ssh command starts the account's tmux in ~/<projects>/<project>" {
  default_local_file
  bare_repos alpha
  tmux_project '' alpha
  mkdir -p "$BATS_TEST_TMPDIR/acct-a/work/alpha"

  run run_typed_command "$BATS_TEST_TMPDIR/acct-a"

  [ "$status" -eq 0 ]
  diff <(echo "$BATS_TEST_TMPDIR/acct-a/work/alpha: new -A -s alpha") "$REMOTE_TMUX_LOG"
}

@test "without ~/<projects>/<project>, the account's tmux starts in the home with a message" {
  default_local_file
  bare_repos alpha
  tmux_project '' alpha

  run run_typed_command "$BATS_TEST_TMPDIR/acct-a"

  [ "$status" -eq 0 ]
  diff <(echo "$BATS_TEST_TMPDIR/acct-a: new -A -s alpha ; display -d 0 ~/work/alpha is missing") \
    "$REMOTE_TMUX_LOG"
}

@test "tmux-project <project> skips the menu" {
  default_local_file
  bare_repos alpha beta

  run tmux_project '' beta

  [ "$status" -eq 0 ]
  diff <(echo 'list-sessions -F #{session_name}'; expected_new_session beta) "$TMUX_LOG"
  [ -z "$(grep -F 'Number:' <<<"$output")" ]
}

@test "tmux-project <project> attaches an existing session" {
  default_local_file
  sessions beta
  bare_repos beta

  run tmux_project '' beta

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' 'list-sessions -F #{session_name}' '-CC attach -t beta') "$TMUX_LOG"
}

@test "tmux-project <project> without a session or a bare repository creates nothing" {
  default_local_file
  bare_repos alpha

  run tmux_project '' alpah

  [ "$status" -ne 0 ]
  assert_output_contains "no session alpah and no bare repository $TEST_HOME/repos/alpah.git"
  assert_no_session_touched
}

@test "a local-file line that is not two fields stops before tmux is touched" {
  local_file 'repos repos' 'projects work' 'window1 acct-a # first'
  bare_repos alpha

  run tmux_project '1'

  [ "$status" -ne 0 ]
  assert_output_contains "$TEST_HOME/.tmux-project-local line 3: expected two fields"
  [ ! -e "$TMUX_LOG" ]
}

@test "the template's placeholders are refused until they are filled in" {
  cp "$REPO/.tmux-project-local.example" "$TEST_HOME/.tmux-project-local"
  bare_repos alpha

  run tmux_project '1'

  [ "$status" -ne 0 ]
  assert_output_contains "$TEST_HOME/.tmux-project-local line"
  [ ! -e "$TMUX_LOG" ]
}
