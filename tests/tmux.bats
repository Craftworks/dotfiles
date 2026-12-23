#!/usr/bin/env bats
# Loads ~/.tmux.conf in a real tmux and checks what it does with the bell and
# the mouse. The tmux is the one on the developer's PATH; all tests are skipped
# when it is missing or older than the minimum version install.sh checks.
#
# A second tmux, the driver, is the terminal: a client of the tested tmux runs
# in a pane of it, mouse input is typed into that pane, and every byte the
# client writes goes to a log. Both servers have a socket, a HOME and a
# TMUX_TMPDIR under the test's temporary directory, so no running tmux server is
# touched. teardown stops both, and fails if a process of theirs is left.

ESC=$'\033'
BEL=$'\007'

# A test that hangs is stopped after this many seconds. Every wait below ends
# sooner by itself, and says what it saw.
setup_file() {
  export BATS_TEST_TIMEOUT=60
}

setup() {
  load helpers
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  BIN="$BATS_TEST_TMPDIR/bin"
  mkdir "$TEST_HOME" "$BIN" "$BATS_TEST_TMPDIR/tmux-tmp"
  SOCKET="$BATS_TEST_TMPDIR/tmux-tmp/s"
  DRIVER_SOCKET="$BATS_TEST_TMPDIR/tmux-tmp/d"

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

  # The config runs tmux by name.
  ln -s "$TMUX_BIN" "$BIN/tmux"
  ln -s "$REPO/.tmux.conf" "$TEST_HOME/.tmux.conf"
}

teardown() {
  [ -n "${TMUX_BIN:-}" ] || return 0
  local server group groups=''
  for server in in_tmux in_driver; do
    groups="$groups $("$server" list-panes -a -F '#{pid} #{pane_pid}' 2>/dev/null || true)"
  done
  for server in in_tmux in_driver; do
    "$server" kill-server 2>/dev/null || true
  done
  # A server and each of its panes lead a process group. A shell command of the
  # config is in the server's group and outlives it when it hangs, as one that
  # calls a Neovim that does not answer.
  for group in $groups; do
    kill -TERM -- "-$group" 2>/dev/null || true
  done
  wait_until all_gone $groups || {
    for group in $groups; do
      kill -KILL -- "-$group" 2>/dev/null || true
    done
    return 1
  }
}

# all_gone [<process group id>...] — succeeds when none of the process groups has
# a process left, and so when none is given. Else prints the first that has one.
all_gone() {
  local group
  for group in "$@"; do
    ! kill -0 -- "-$group" 2>/dev/null || {
      echo "process group $group is still there"
      return 1
    }
  done
}

# isolated_tmux <tmux argument>... — runs tmux with the test's HOME and nothing
# of the caller's environment. For in_tmux and in_driver, which add the socket.
isolated_tmux() {
  env -i HOME="$TEST_HOME" TMUX_TMPDIR="$BATS_TEST_TMPDIR/tmux-tmp" SHELL=/bin/sh \
    XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR" PATH="$BIN:/usr/bin:/bin" "$TMUX_BIN" "$@"
}

# in_tmux <tmux command>... — a command to the tested tmux.
in_tmux() {
  isolated_tmux -S "$SOCKET" "$@"
}

# in_driver <tmux command>... — a command to the tmux that is the terminal.
in_driver() {
  isolated_tmux -S "$DRIVER_SOCKET" -f /dev/null "$@"
}

# wait_until <command> [<argument>...] — repeats the command until it succeeds.
# Fails after 10 seconds, with what the command printed last.
wait_until() {
  local said deadline=$((SECONDS + 10))
  until said="$("$@" 2>&1)"; do
    [ "$SECONDS" -lt "$deadline" ] || {
      printf 'gave up waiting for: %s\n%s\n' "$*" "$said" | cat -v >&2
      return 1
    }
    sleep 0.05
  done
}

# prints <text> <command> [<argument>...] — succeeds when the command prints
# exactly the text.
prints() {
  local expected="$1" actual
  shift
  actual="$("$@")"
  [ "$actual" = "$expected" ] || {
    printf 'it printed: %s\n' "$actual"
    return 1
  }
}

# has_bytes <file> <bytes> — succeeds when the file has these bytes on one line.
has_bytes() {
  LC_ALL=C grep -qaF -- "$2" "$1" || {
    # A client's log is long, and mostly redraws of the clock.
    printf 'the OSC sequences in it:\n'
    LC_ALL=C grep -ao "$ESC][^$ESC$BEL]*" "$1" | sort -u
    return 1
  }
}

# start_session <sh command> — starts the tested tmux with one session, test,
# whose window, work, runs the command in the test's HOME. The mouse and the
# clipboard are off until ~/.tmux.conf is read: tmux may have them on by
# default, which would hide that the file no longer sets them.
start_session() {
  printf '%s\n' 'set -g mouse off' 'set -s set-clipboard off' >"$BATS_TEST_TMPDIR/off.conf"
  in_tmux -f "$BATS_TEST_TMPDIR/off.conf" -f "$TEST_HOME/.tmux.conf" new-session -d -s test -n work -x 100 -y 29 -c "$TEST_HOME" "$1"
}

# attach_client <name> [<tmux option>] — attaches a client to the session, in a
# driver session of this name. What it writes to its terminal goes to
# $BATS_TEST_TMPDIR/<name>.
attach_client() {
  in_driver new-session -d -s "$1" -x 100 -y 30 \
    "exec env -u TMUX -u TMUX_PANE TERM=xterm-256color '$TMUX_BIN' -S '$SOCKET' ${2:-} attach-session -t test" \; \
    pipe-pane -O "exec cat >'$BATS_TEST_TMPDIR/$1'"
}

# type_mouse <event>... — types mouse events into the client named normal, all
# in one write. An event is <button>;<column>;<row> and M (press, motion, wheel)
# or m (release). The first pane's text starts at column 1 of row 2, below the
# border with its title.
type_mouse() {
  local event events=''
  for event in "$@"; do
    events="$events$ESC[<$event"
  done
  # The client asks for the mouse when it is ready for it.
  wait_until prints 1 in_driver display-message -p -t normal: '#{mouse_any_flag}'
  in_driver send-keys -t normal: -l "$events"
}

# shows <in_tmux|in_driver> <pane> <regular expression> — succeeds when a line
# on the screen of that tmux's pane matches. The pane normal: of the driver is
# the screen of the client named normal.
shows() {
  local screen
  screen="$("$1" capture-pane -p -t "$2")"
  grep -q -- "$3" <<<"$screen" || {
    printf 'the screen has:\n%s\n' "$screen"
    return 1
  }
}

@test ".tmux.conf loads in a real tmux without errors" {
  # The server reads ~/.tmux.conf on start but keeps its errors to itself;
  # source-file, as prefix r does, prints them and fails.
  in_tmux new-session -d -s test

  run in_tmux source-file "$TEST_HOME/.tmux.conf"

  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a bell notifies a normal client by OSC 9, and writes nothing to a control-mode client" {
  start_session 'cat'
  in_tmux select-pane -t test: -T 'build done'
  # The hook writes to the clients in this order, so once the normal one has the
  # notification, the control-mode one has been passed over.
  attach_client control -C
  wait_until prints 1 in_tmux list-clients -F '#{client_control_mode}'
  attach_client normal
  wait_until prints $'1\n0' in_tmux list-clients -F '#{client_control_mode}'

  printf '\a' >"$(in_tmux display-message -p -t test: '#{pane_tty}')"

  wait_until has_bytes "$BATS_TEST_TMPDIR/normal" "$ESC]9;test: 0:work: build done$BEL"
  # Its log does work: the bell is in it, as the control protocol writes it.
  wait_until has_bytes "$BATS_TEST_TMPDIR/control" '\007'
  run has_bytes "$BATS_TEST_TMPDIR/control" "$ESC]9;"
  [ "$status" -eq 1 ]
}

@test "the wheel sends Up and Down to a pane on the alternate screen that did not ask for the mouse" {
  start_session "stty -icanon -echo; printf '\033[?1049h'; exec cat >'$BATS_TEST_TMPDIR/keys'"
  wait_until prints 1 in_tmux display-message -p -t test: '#{alternate_on}'
  attach_client normal

  type_mouse '64;10;5M'
  wait_until prints "$ESC[A" cat "$BATS_TEST_TMPDIR/keys"

  type_mouse '65;10;5M'
  wait_until prints "$ESC[A$ESC[B" cat "$BATS_TEST_TMPDIR/keys"
}

@test "a drag copies the selected text to the terminal's clipboard by OSC 52" {
  start_session "echo 'alpha bravo charlie'; exec cat"
  attach_client normal
  wait_until shows in_driver normal: 'alpha bravo charlie'

  # tmux has to start the selection before the button comes up, as it does for
  # a hand; one write with all of the drag is over too soon.
  type_mouse '0;7;2M' '32;8;2M'
  wait_until prints 1 in_tmux display-message -p -t test: '#{pane_in_mode}'
  type_mouse '32;11;2M' '0;11;2m'

  # bravo in base64; no selection named, which means the clipboard.
  wait_until has_bytes "$BATS_TEST_TMPDIR/normal" "$ESC]52;;YnJhdm8="
}

@test "a double-click on file:LINE opens the file at that line in the running Neovim and goes to its pane" {
  local nvim nvim_pane
  nvim="$(command -v nvim)" || skip 'no nvim on PATH'
  ln -s "$nvim" "$BIN/nvim"
  stub_plugins "$BATS_TEST_TMPDIR/stubs"
  # The portable profile does not tell tmux about Neovim.
  echo local >"$TEST_HOME/.dotfiles-profile"
  printf 'line %s\n' one two three four >"$TEST_HOME/notes.txt"

  start_session "echo 'see notes.txt:3'; exec cat"
  nvim_pane="$(in_tmux split-window -d -h -P -F '#{pane_id}' -t test: \
    "exec nvim -i NONE --cmd 'set runtimepath^=$BATS_TEST_TMPDIR/stubs' -u '$REPO/nvim/init.vim'")"
  attach_client normal
  wait_until shows in_driver normal: 'see notes\.txt:3'
  wait_until shows in_driver normal: '\[No Name\]'
  wait_until neovim_is_recorded "$nvim_pane"

  type_mouse '0;7;2M' '0;7;2m' '0;7;2M' '0;7;2m'

  wait_until prints 1 in_tmux display-message -p -t "$nvim_pane" '#{pane_active}'
  # The status line of init.vim has the file on its left, and the line and
  # column on its right.
  wait_until shows in_tmux "$nvim_pane" 'notes\.txt .* 3,1 '
}

# neovim_is_recorded <pane> — succeeds when the pane has its Neovim's server.
neovim_is_recorded() {
  [ -n "$(in_tmux display-message -p -t "$1" '#{@nvim_server}')" ]
}
