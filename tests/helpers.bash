# shellcheck shell=bash
# shellcheck disable=SC2154 # bats sets output
# Shared by the test files: fake commands, the pins and assertions on output.
# Load it from setup. REPO, the root of this repository, and FAKE_BIN are the
# caller's to set, before the first call of a helper that names them.

# fake_command <name> <sh body> — puts a fake into the existing directory
# FAKE_BIN, replacing an earlier one of that name. The body sees the fake's
# arguments and may exit. Uses REPO.
#
# Every fake is a symlink to one fixed executable, with its body in a data file:
# macOS holds up the first run of each new executable, and one per fake took
# more than half of the suite's time there. So replace a fake only by calling
# this again: writing to its path would change the tracked executable.
fake_command() {
  printf '%s\n' "$2" >"$FAKE_BIN/$1.body"
  ln -sf "$REPO/tests/fake-command" "$FAKE_BIN/$1"
}

# fake_os Darwin|Linux [machine] — a fake uname in FAKE_BIN that reports this
# system; the machine is arm64 on Darwin and x86_64 on Linux unless given.
fake_os() {
  local machine=x86_64
  [ "$1" = Darwin ] && machine=arm64
  [ -z "${2:-}" ] || machine="$2"
  fake_command uname "case \"\$1\" in -m) echo $machine ;; *) echo $1 ;; esac"
}

# pin <key> — prints the value of the key in REPO's install-pins.env, or nothing
# if the key is not there.
pin() {
  sed -n "s/^$1='\(.*\)'$/\1/p" "$REPO/install-pins.env"
}

# time_limited <command> [<argument>...] — runs the command and returns its exit
# status. One that has not ended after 10 seconds is killed, and the status is
# 124. For programs that can wait for input forever: editors and interactive
# shells. Perl, because macOS has no timeout command, and a timer inside an
# editor does not fire while it is busy.
time_limited() {
  perl -e '
    my $pid = fork // die "time_limited: cannot fork: $!\n";
    if (!$pid) { exec @ARGV or die "time_limited: cannot run $ARGV[0]: $!\n" }
    $SIG{ALRM} = sub {
      kill KILL => $pid;
      print STDERR "time_limited: killed after 10 seconds: @ARGV\n";
      exit 124;
    };
    alarm 10;
    waitpid $pid, 0;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
  ' -- "$@"
}

# The assertions look for fixed text in output, which bats' run sets, and print
# all of it when they fail. Plain [ ] and grep, here and in the tests: on bash
# 3.2 a failing [[ ]] in the middle of a test does not fail it.

# assert_output_contains <text>
assert_output_contains() {
  grep -qF -- "$1" <<<"$output" || {
    printf 'missing from output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

# assert_output_lacks <text>
assert_output_lacks() {
  if grep -qF -- "$1" <<<"$output"; then
    printf 'unexpected in output: %s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  fi
}
