#!/usr/bin/env bats
# Sources the shell settings in a new shell with a throwaway HOME; assertions
# are on the environment the shell ends up with.

setup() {
  load helpers
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  FAKE_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir "$TEST_HOME" "$FAKE_BIN"
}

# nerd_font_after <zsh|bash> [VAR=value...] — sources that shell's interactive
# file and prints what LC_HAS_NERD_FONT is afterwards.
nerd_font_after() {
  local shell="$1" rc
  shift
  case "$shell" in
    zsh) rc="$REPO/.zshrc" ;;
    bash) rc="$REPO/.bashrc-darwin" ;;
  esac
  env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin "$@" "$(command -v "$shell")" -c \
    'source "$0" >/dev/null 2>&1; printf "%s\n" "${LC_HAS_NERD_FONT-unset}"' "$rc"
}

@test "macOS local shells set LC_HAS_NERD_FONT=1" {
  [ "$(uname -s)" = Darwin ] || skip "the shells read the real OS"
  echo local >"$TEST_HOME/.dotfiles-profile"

  [ "$(nerd_font_after zsh)" = 1 ]
  [ "$(nerd_font_after bash)" = 1 ]
}

@test "macOS local shells keep an LC_HAS_NERD_FONT that is already set" {
  [ "$(uname -s)" = Darwin ] || skip "the shells read the real OS"
  echo local >"$TEST_HOME/.dotfiles-profile"

  [ "$(nerd_font_after zsh LC_HAS_NERD_FONT=0)" = 0 ]
  [ "$(nerd_font_after bash LC_HAS_NERD_FONT=0)" = 0 ]
}

@test "shells outside the local profile leave LC_HAS_NERD_FONT unset" {
  [ "$(uname -s)" = Darwin ] || skip "the shells read the real OS"
  [ "$(nerd_font_after zsh)" = unset ]
  [ "$(nerd_font_after bash)" = unset ]

  echo portable >"$TEST_HOME/.dotfiles-profile"

  [ "$(nerd_font_after zsh)" = unset ]
  [ "$(nerd_font_after bash)" = unset ]
}

# link_bash_settings — links the bash settings into the throwaway HOME, without
# the git prompt and completion helpers, which only `local` gets.
link_bash_settings() {
  local f
  for f in "$REPO"/.bash_profile "$REPO"/.bashrc "$REPO"/.bashrc-* \
    "$REPO"/.bash_aliases "$REPO"/.bash_aliases-*; do
    ln -s "$f" "$TEST_HOME/$(basename "$f")"
  done
}

# enter_git_repository — makes an empty git repository with the branch trunk,
# with nothing of the developer's git config or environment, and changes to its
# directory, work.
enter_git_repository() {
  env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin \
    "$(command -v git)" init -q -b trunk "$BATS_TEST_TMPDIR/work"
  cd "$BATS_TEST_TMPDIR/work"
}

# prompt_of_bash [with-git-prompt] — runs an interactive bash on the linked
# bash settings, in a git repository, and prints what it shows as the prompt
# plus any errors (both go to stderr). `portable` and `server` do not link
# .git-prompt.sh; `local` does.
# Without --noediting, readline hides the start of a prompt wider than the
# terminal, which a long host name is enough for.
prompt_of_bash() {
  link_bash_settings
  [ "${1-}" != with-git-prompt ] || ln -s "$REPO/.git-prompt.sh" "$TEST_HOME/.git-prompt.sh"
  enter_git_repository
  env -i HOME="$TEST_HOME" PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" \
    "$(command -v bash)" --noediting --rcfile "$TEST_HOME/.bashrc" -i <<<'exit' 2>&1
}

@test "bash without the git prompt helper shows no error in the prompt" {
  run prompt_of_bash
  [ "$status" -eq 0 ]
  # The branch may still show: some systems define __git_ps1 themselves.
  assert_output_lacks 'command not found'
  # the prompt itself is still shown, with the directory name
  assert_output_contains 'work'
}

@test "bash with the git prompt helper shows the branch in the prompt" {
  run prompt_of_bash with-git-prompt
  [ "$status" -eq 0 ]
  assert_output_contains '(trunk)'
}

# in_bash <option> <command> — runs the command in an interactive bash started
# with that option (-i, or -il for a login shell) on the linked bash settings,
# with the test's fake commands first on PATH.
in_bash() {
  time_limited env -i HOME="$TEST_HOME" PATH="$FAKE_BIN:/usr/bin:/bin" \
    "$(command -v bash)" "$1" -c "$2" </dev/null
}

@test ".bashrc-local overrides a variable, an alias and the prompt" {
  local option
  link_bash_settings
  cat >"$TEST_HOME/.bashrc-local" <<'EOF'
HISTSIZE=42
alias ll='echo mine'
PS1='mine> '
EOF

  for option in -i -il; do
    run in_bash "$option" 'printf "<%s>\n" "$HISTSIZE" "$(alias ll)" "$PS1"'
    [ "$status" -eq 0 ]
    assert_output_contains '<42>'
    assert_output_contains "<alias ll='echo mine'>"
    assert_output_contains '<mine> >'
  done
}

@test "bash reads .bash_aliases exactly once on macOS and on Linux" {
  local os
  link_bash_settings
  rm "$TEST_HOME/.bash_aliases"
  echo 'echo read >>~/reads' >"$TEST_HOME/.bash_aliases"

  for os in Darwin Linux; do
    fake_os "$os"
    rm -f "$TEST_HOME/reads"
    in_bash -i true
    diff <(echo read) "$TEST_HOME/reads"
  done
}

@test "bash starts without an error when there is no .bashrc-local" {
  local option
  link_bash_settings
  # On macOS .bashrc-darwin reads this file, and warns when there is no brew.
  ln -s "$REPO/.git-completion.bash" "$TEST_HOME/.git-completion.bash"
  fake_command brew ''

  for option in -i -il; do
    # Read once more with its output in a file: at the start, bash itself
    # complains that it has no terminal.
    run in_bash "$option" '. ~/.bashrc >~/printed 2>&1'
    [ "$status" -eq 0 ]
    diff /dev/null "$TEST_HOME/printed"
  done
}

# skip_unless_homebrew_can_be_hidden — for the tests that call without_homebrew.
skip_unless_homebrew_can_be_hidden() {
  [ "$(uname -s)" = Darwin ] || skip 'Homebrew is hidden only on macOS'
  [ -x /usr/bin/sandbox-exec ] || skip 'no sandbox-exec to hide Homebrew with'
  [ ! -e /usr/local/bin/brew ] || skip 'Homebrew in /usr/local (Intel) is not hidden'
}

# without_homebrew <command> [<argument>...] — runs the command with TEST_HOME
# as HOME where /opt/homebrew cannot be seen, as on a Mac without Homebrew. The
# status is the command's, or 125 when Homebrew is still visible. Uses
# time_limited: an interactive shell can wait for a terminal forever.
# /etc/paths.d is hidden as a whole, because Homebrew's installer adds a file
# there and path_helper complains about a single file it cannot read.
without_homebrew() {
  time_limited env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin \
    /usr/bin/sandbox-exec -p '(version 1)
      (allow default)
      (deny file-read* process-exec
        (subpath "/opt/homebrew")
        (subpath "/private/etc/paths.d"))' \
    /bin/sh -c '[ ! -e /opt/homebrew/bin/brew ] || {
        echo "without_homebrew: Homebrew is visible in the sandbox" >&2
        exit 125
      }
      exec "$@"' sh "$@"
}

# link_as_local — links the bash and zsh settings into TEST_HOME by running the
# installer with the local profile. Neither setting downloads anything.
link_as_local() {
  echo local >"$TEST_HOME/.dotfiles-profile"
  env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin "$REPO/install.sh" bash zsh </dev/null
}

@test "bash on a Mac without Homebrew shows the prompt and only warns that brew is missing" {
  skip_unless_homebrew_can_be_hidden
  link_as_local
  enter_git_repository

  run without_homebrew /bin/bash --noediting -l -i <<<'exit'

  [ "$status" -eq 0 ]
  assert_output_contains '(trunk)'
  assert_output_contains '[WARN] brew is not installed'
  # The warning's second line has the command that installs Homebrew.
  output="$(grep -v '^\[WARN\]' <<<"$output" | tr '[:upper:]' '[:lower:]')"
  assert_output_lacks brew
}

@test "zsh on a Mac without Homebrew starts without errors and keeps it out of PATH" {
  skip_unless_homebrew_can_be_hidden
  link_as_local

  run without_homebrew /bin/zsh -l -i -c 'print -r -- "PATH=$PATH"' </dev/null

  [ "$status" -eq 0 ]
  assert_output_lacks /opt/homebrew
  # PATH is the only line: any other would be an error from the settings.
  [ "${#lines[@]}" -eq 1 ]
  [ "${output#PATH=}" != "$output" ]
}
