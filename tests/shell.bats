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

# link_bash_settings — links the bash settings into the throwaway HOME.
link_bash_settings() {
  local f
  for f in "$REPO"/.bash_profile "$REPO"/.bashrc "$REPO"/.bashrc-* \
    "$REPO"/.bash_aliases "$REPO"/.bash_aliases-* "$REPO"/.git-files.sh; do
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

# isolate_bash_from_system_git — links the bash settings so that nothing of git
# is defined when they look for what is missing, whatever this system has: no
# Homebrew, a file of the test's in place of /etc/bash_completion (empty until
# the test writes SYSTEM_COMPLETION), and what a login shell read from /etc
# before is cleared.
isolate_bash_from_system_git() {
  SYSTEM_COMPLETION="$TEST_HOME/system-completion"
  link_bash_settings
  mkdir "$TEST_HOME/no-homebrew"
  fake_command brew "echo 'HOMEBREW_PREFIX=$TEST_HOME/no-homebrew'"
  : >"$SYSTEM_COMPLETION"
  rm "$TEST_HOME/.bashrc" "$TEST_HOME/.bash_aliases"
  sed "s|/etc/bash_completion|$SYSTEM_COMPLETION|g" "$REPO/.bashrc" >"$TEST_HOME/.bashrc"
  grep -qF "$SYSTEM_COMPLETION" "$TEST_HOME/.bashrc"
  echo 'unset -f __git_ps1; complete -r' >"$TEST_HOME/.bash_aliases"
}

# fake_git <sh body for --exec-path> — a git that runs the body for
# --exec-path and is the real one otherwise. It is in ~/.local/bin, which the
# settings put before every other directory, in login shells too.
fake_git() {
  mkdir -p "$TEST_HOME/.local/bin"
  FAKE_BIN="$TEST_HOME/.local/bin" fake_command git \
    "[ \"\$1\" != --exec-path ] || { $1; exit; }
exec '$(command -v git)' \"\$@\""
}

# fake_git_files <completion|''> <prompt|''> — a fake git whose installation has
# stand-ins for git's two files at these paths, relative to its prefix, GIT_ROOT.
# The stand-ins say who they are: GIT_COMPLETION=installed, and a prompt of
# (installed).
fake_git_files() {
  GIT_ROOT="$BATS_TEST_TMPDIR/git-root"
  rm -rf "$GIT_ROOT"
  mkdir -p "$GIT_ROOT/libexec/git-core" "$GIT_ROOT/share"
  fake_git "echo '$GIT_ROOT/libexec/git-core'"
  [ -z "$1" ] || put_git_file "$1" 'GIT_COMPLETION=installed; complete -W installed git'
  [ -z "$2" ] || put_git_file "$2" "__git_ps1() { printf ' (installed)'; }"
}

# put_git_file <path under GIT_ROOT> <contents>
put_git_file() {
  mkdir -p "$(dirname "$GIT_ROOT/$1")"
  echo "$2" >"$GIT_ROOT/$1"
}

# fake_git_with_real_prompt — a fake git whose installation has a copy of the
# git-prompt.sh that belongs to the developer's git, so that the test does not
# rely on the settings to find it. Skips the test when that git has none.
fake_git_with_real_prompt() {
  local exec_path prompt
  exec_path="$(git --exec-path)"
  prompt="$(find -L "$exec_path" "$exec_path/../../share/git-core" "$exec_path/../../share/git" \
    "$exec_path/../../etc" \( -name git-prompt.sh -o -name git-sh-prompt \) \
    -type f 2>/dev/null | head -n 1)" || true
  [ -n "$prompt" ] || skip 'the installed git has no git-prompt.sh'
  fake_git_files '' ''
  put_git_file share/git-core/git-prompt.sh "$(cat "$prompt")"
}

# add_changes — in a repository from enter_git_repository: one file with an
# unstaged change, one staged and one untracked.
add_changes() {
  echo one >changed
  git add changed
  git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m one
  echo two >changed
  echo new >staged
  git add staged
  echo new >untracked
}

# prompt_of_bash — runs an interactive bash on the settings in TEST_HOME and
# prints what it shows as the prompt plus any errors (both go to stderr).
# Without --noediting, readline hides the start of a prompt wider than the
# terminal, which a long host name is enough for.
prompt_of_bash() {
  time_limited env -i HOME="$TEST_HOME" PATH="$FAKE_BIN:/usr/bin:/bin" \
    "$(command -v bash)" --noediting --rcfile "$TEST_HOME/.bashrc" -i <<<'exit' 2>&1
}

@test "bash without git's prompt file shows the prompt without a branch or an error" {
  isolate_bash_from_system_git
  fake_git_files '' ''
  enter_git_repository

  run prompt_of_bash

  [ "$status" -eq 0 ]
  assert_output_lacks 'command not found'
  assert_output_lacks 'No such file'
  assert_output_lacks trunk
  # the prompt itself is still shown, with the directory name
  assert_output_contains work
}

@test "bash shows the branch as soon as __git_ps1 is defined, even by .bashrc-local" {
  isolate_bash_from_system_git
  fake_git_files '' ''
  echo "__git_ps1() { printf ' (mine)'; }" >"$TEST_HOME/.bashrc-local"

  run prompt_of_bash

  [ "$status" -eq 0 ]
  assert_output_contains '(mine)'
}

@test "the bash prompt marks changed, staged and untracked files" {
  isolate_bash_from_system_git
  fake_git_with_real_prompt
  enter_git_repository
  add_changes

  run prompt_of_bash

  [ "$status" -eq 0 ]
  assert_output_contains '(trunk *+%)'
}

@test ".bashrc-local can turn off a mark of the bash prompt" {
  isolate_bash_from_system_git
  fake_git_with_real_prompt
  enter_git_repository
  add_changes
  echo 'GIT_PS1_SHOWUNTRACKEDFILES=' >"$TEST_HOME/.bashrc-local"

  run prompt_of_bash

  [ "$status" -eq 0 ]
  assert_output_contains '(trunk *+)'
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
  # On macOS .bashrc-darwin warns when there is no brew.
  fake_command brew ''

  for option in -i -il; do
    # Read once more with its output in a file: at the start, bash itself
    # complains that it has no terminal.
    run in_bash "$option" '. ~/.bashrc >~/printed 2>&1'
    [ "$status" -eq 0 ]
    diff /dev/null "$TEST_HOME/printed"
  done
}

# What is defined for git in bash, in the words of fake_git_files.
SHOW_GIT_FILES='printf "completion=%s prompt=%s\n" "${GIT_COMPLETION-none}" "$(__git_ps1 2>/dev/null)"'

# assert_git_files <completion> <prompt> — an interactive bash has these, and
# reading .bashrc printed nothing about git and ended with status 0.
assert_git_files() {
  run in_bash -i ". ~/.bashrc >~/printed 2>&1; echo status=\$?; $SHOW_GIT_FILES"
  [ "$status" -eq 0 ]
  assert_output_contains 'status=0'
  assert_output_contains "completion=$1 prompt=$2"
  diff /dev/null "$TEST_HOME/printed"
}

@test "bash loads the completion and the prompt of the installed git, in each layout" {
  local completion prompt
  isolate_bash_from_system_git

  while read -r completion prompt; do
    echo "layout: $completion $prompt"
    fake_git_files "$completion" "$prompt"
    assert_git_files installed ' (installed)'
  done <<'EOF'
share/git-core/git-completion.bash share/git-core/git-prompt.sh
share/bash-completion/completions/git share/git-core/git-prompt.sh
share/bash-completion/completions/git share/git-core/contrib/completion/git-prompt.sh
share/bash-completion/completions/git share/git/git-prompt.sh
share/bash-completion/completions/git libexec/git-core/git-sh-prompt
share/git-core/git-completion.bash etc/bash_completion.d/git-prompt.sh
EOF
}

@test "bash uses the __git_ps1 that an old git has in its completion file" {
  isolate_bash_from_system_git
  fake_git_files '' share/git-core/git-prompt.sh
  put_git_file share/git-core/git-completion.bash \
    "GIT_COMPLETION=old; complete -W old git; __git_ps1() { printf ' (old)'; }"

  assert_git_files old ' (old)'
}

@test "bash loads nothing of git, silently, when the files are missing or git --exec-path fails" {
  isolate_bash_from_system_git

  fake_git_files '' ''
  assert_git_files none ''

  fake_git 'echo broken >&2; exit 1'
  assert_git_files none ''

  fake_git 'exit 0'
  assert_git_files none ''
}

@test "bash keeps the git completion and prompt that are already defined" {
  isolate_bash_from_system_git
  fake_git_files share/git-core/git-completion.bash share/git-core/git-prompt.sh

  echo 'GIT_COMPLETION=system; complete -W system git' >"$SYSTEM_COMPLETION"
  assert_git_files system ' (installed)'

  echo "__git_ps1() { printf ' (system)'; }" >"$SYSTEM_COMPLETION"
  assert_git_files installed ' (system)'
}

@test "a default completion counts as git completion" {
  "$(command -v bash)" -c 'complete -W x -D' 2>/dev/null || skip 'this bash has no complete -D'
  isolate_bash_from_system_git
  fake_git_files share/git-core/git-completion.bash ''
  echo 'complete -W default -D' >"$SYSTEM_COMPLETION"

  assert_git_files none ''
}

@test "a bash that is not interactive does not look for git's files" {
  isolate_bash_from_system_git
  fake_git "touch '$TEST_HOME/git-ran'"

  run in_bash -l true

  [ "$status" -eq 0 ]
  [ ! -e "$TEST_HOME/git-ran" ]
}

# stub_git_without_tools — /usr/bin/git is the only git, and xcode-select says
# that no developer tools are there. GIT_RAN appears if anything runs the stub:
# it hands over to the xcrun of DEVELOPER_DIR, which is a fake here.
stub_git_without_tools() {
  [ "$(uname -s)" = Darwin ] || skip '/usr/bin/git is a stub only on macOS'
  [ ! -e /usr/local/bin/git ] || skip 'a git in /usr/local/bin comes before the stub'
  GIT_RAN="$TEST_HOME/git-ran"
  DEVELOPER_TOOLS="$BATS_TEST_TMPDIR/developer-tools"
  mkdir -p "$DEVELOPER_TOOLS/usr/bin"
  FAKE_BIN="$DEVELOPER_TOOLS/usr/bin" fake_command xcrun "touch '$GIT_RAN'"
  FAKE_BIN="$DEVELOPER_TOOLS/usr/bin" fake_command git "touch '$GIT_RAN'"
  fake_command xcode-select 'exit 2'
}

@test "bash does not run the git stub of a Mac without the Command Line Tools" {
  stub_git_without_tools
  isolate_bash_from_system_git
  echo "export DEVELOPER_DIR='$DEVELOPER_TOOLS'" >>"$TEST_HOME/.bash_aliases"

  assert_git_files none ''
  [ ! -e "$GIT_RAN" ]

  # The fake does notice a stub that runs.
  fake_command xcode-select 'exit 0'
  assert_git_files none ''
  [ -e "$GIT_RAN" ]
}

# on_terminal <sh command> — runs the command with a terminal as its stdin,
# stdout and stderr, and prints what it shows there. A bash in it ends at its
# first prompt, by PROMPT_COMMAND.
on_terminal() {
  local -a script=(script -q /dev/null /bin/sh -c "$1")
  [ "$(uname -s)" = Darwin ] || script=(script -qec "$1" /dev/null)
  time_limited env -i HOME="$TEST_HOME" PATH="$FAKE_BIN:/usr/bin:/bin" \
    TERM=xterm PROMPT_COMMAND=exit "${script[@]}" </dev/null
}

# set_up_missing_git_files — a login bash finds neither of git's files.
set_up_missing_git_files() {
  isolate_bash_from_system_git
  fake_git_files '' ''
  BASH_BIN="$(command -v bash)"
}

@test "a login bash on a terminal says what is missing of git" {
  set_up_missing_git_files

  run on_terminal "'$BASH_BIN' -l -i"

  assert_output_contains '[WARN] git completion is missing'
  assert_output_contains '[WARN] git prompt (__git_ps1) is missing'
  assert_output_contains '.bashrc-local'
}

@test "a login bash says nothing about git once .bashrc-local provides the files" {
  set_up_missing_git_files
  echo "complete -W mine git; __git_ps1() { printf ' (mine)'; }" >"$TEST_HOME/.bashrc-local"

  run on_terminal "'$BASH_BIN' -l -i"
  assert_output_lacks '[WARN] git'

  # Only what is still missing is named.
  echo 'complete -W mine git' >"$TEST_HOME/.bashrc-local"
  run on_terminal "'$BASH_BIN' -l -i"
  assert_output_lacks '[WARN] git completion'
  assert_output_contains '[WARN] git prompt'
}

@test "bash says nothing about git to a program, or in a non-login shell" {
  local command
  set_up_missing_git_files

  for command in "'$BASH_BIN' -lc true" "'$BASH_BIN' -lic true" "'$BASH_BIN' -i" \
    "'$BASH_BIN' -l -i 2>~/stderr; cat ~/stderr"; do
    echo "command: $command"
    run on_terminal "$command"
    assert_output_lacks '[WARN] git'
  done
}

@test "a login bash says nothing about git when git is only the stub" {
  stub_git_without_tools
  isolate_bash_from_system_git
  # A login shell puts the system directories first.
  echo "export DEVELOPER_DIR='$DEVELOPER_TOOLS' PATH='$FAKE_BIN:/usr/bin:/bin'" >>"$TEST_HOME/.bash_aliases"

  run on_terminal "'$(command -v bash)' -l -i"

  assert_output_lacks '[WARN] git'
  [ ! -e "$GIT_RAN" ]
}

# link_zsh_settings — links the zsh settings into the throwaway HOME. Skips the
# test without a zsh.
link_zsh_settings() {
  local f
  command -v zsh >/dev/null || skip 'no zsh'
  for f in .zshenv .zprofile .zshrc .lscolors .git-files.sh; do
    ln -s "$REPO/$f" "$TEST_HOME/$f"
  done
}

# prompt_of_zsh [<line typed>...] — runs an interactive zsh on the settings in
# TEST_HOME, types the lines and exit, and prints the prompts it shows plus any
# errors, with escape sequences as they are. PATH has the fake commands and what
# TEST_PATH holds, by default the system's directories.
prompt_of_zsh() {
  printf '%s\n' "$@" exit |
    time_limited env -i HOME="$TEST_HOME" PATH="$FAKE_BIN:${TEST_PATH:-/usr/bin:/bin}" \
      TERM=xterm-256color "$(command -v zsh)" -i 2>&1
}

# assert_no_zsh_error — zsh reports errors as "zsh: ..." or "<file>:<line>: ...".
assert_no_zsh_error() {
  assert_output_lacks 'zsh:'
  assert_output_lacks 'command not found'
  assert_output_lacks 'no such file'
  assert_output_lacks "$TEST_HOME/."
}

@test "the zsh prompt marks changed, staged and untracked files" {
  link_zsh_settings
  fake_git_with_real_prompt
  enter_git_repository
  add_changes

  run prompt_of_zsh

  [ "$status" -eq 0 ]
  assert_no_zsh_error
  assert_output_contains '(trunk *+%)'
}

@test "the zsh prompt shows a branch name with prompt escapes and a command as it is" {
  link_zsh_settings
  fake_git_with_real_prompt
  enter_git_repository
  git checkout -q -b 'x%F{red}$(id)y'
  add_changes

  run prompt_of_zsh

  assert_no_zsh_error
  assert_output_contains '(x%F{red}$(id)y *+%)'
}

@test ".zshrc-local can turn off a mark of the zsh prompt" {
  link_zsh_settings
  fake_git_with_real_prompt
  enter_git_repository
  add_changes
  echo 'GIT_PS1_SHOWUNTRACKEDFILES=' >"$TEST_HOME/.zshrc-local"

  run prompt_of_zsh

  assert_output_contains '(trunk *+)'
}

@test "zsh finds the prompt file of Homebrew's git" {
  link_zsh_settings
  fake_git_files '' etc/bash_completion.d/git-prompt.sh

  run prompt_of_zsh

  assert_no_zsh_error
  assert_output_contains '(installed)'
}

@test "zsh keeps a __git_ps1 that is already defined" {
  link_zsh_settings
  fake_git_files '' share/git-core/git-prompt.sh
  echo "__git_ps1() { printf ' (mine)'; }" >"$TEST_HOME/.zshenv-local"

  run prompt_of_zsh

  assert_output_contains '(mine)'
  assert_output_lacks '(installed)'
}

@test "zsh looks for git's prompt file once, not at each prompt" {
  link_zsh_settings
  fake_git "echo x >>'$TEST_HOME/searches'"

  run prompt_of_zsh true true

  diff <(echo x) "$TEST_HOME/searches"
}

@test "zsh with a git that has no prompt file shows the branch without marks" {
  link_zsh_settings
  fake_git_files '' ''
  enter_git_repository
  add_changes

  run prompt_of_zsh

  assert_no_zsh_error
  assert_output_contains '(trunk)'
}

@test "zsh without git shows no branch and no error" {
  local tool
  link_zsh_settings
  enter_git_repository
  # The system's commands without git.
  TEST_PATH="$BATS_TEST_TMPDIR/no-git"
  mkdir "$TEST_PATH"
  for tool in /usr/bin/* /bin/*; do
    [ "${tool##*/}" = git ] || ln -sf "$tool" "$TEST_PATH/${tool##*/}"
  done
  # .zshenv adds Homebrew, which may have a git.
  echo "path=('$FAKE_BIN' '$TEST_PATH')" >"$TEST_HOME/.zshenv-local"

  run prompt_of_zsh

  [ "$status" -eq 0 ]
  assert_no_zsh_error
  assert_output_lacks trunk
  assert_output_contains work
}

@test "zsh does not run the git stub of a Mac without the Command Line Tools" {
  stub_git_without_tools
  link_zsh_settings
  enter_git_repository
  # With the slash zsh finds /usr/bin//git, which is the stub all the same.
  echo "path=('$FAKE_BIN' /usr/bin/ /bin); export DEVELOPER_DIR='$DEVELOPER_TOOLS'" \
    >"$TEST_HOME/.zshenv-local"

  run prompt_of_zsh true

  assert_no_zsh_error
  assert_output_lacks trunk
  [ ! -e "$GIT_RAN" ]

  # The fake does notice a stub that runs.
  fake_command xcode-select 'exit 0'
  run prompt_of_zsh true
  [ -e "$GIT_RAN" ]
}

@test "the zsh prompt has a red % only after a failing command" {
  local red=$'\e[31m%'
  link_zsh_settings
  fake_git_files '' share/git-core/git-prompt.sh

  run prompt_of_zsh true
  assert_output_contains '(installed)'
  assert_output_lacks "$red"

  run prompt_of_zsh false
  assert_output_contains '(installed)'
  assert_output_contains "$red"
}

@test "bash and zsh start without an error when .git-files.sh is not linked" {
  isolate_bash_from_system_git
  fake_git_files '' share/git-core/git-prompt.sh
  enter_git_repository
  rm "$TEST_HOME/.git-files.sh"

  assert_git_files none ''
  run on_terminal "'$(command -v bash)' -l -i"
  assert_output_lacks 'command not found'
  assert_output_lacks 'No such file'
  assert_output_lacks '[WARN] git'

  link_zsh_settings
  rm "$TEST_HOME/.git-files.sh"
  run prompt_of_zsh
  [ "$status" -eq 0 ]
  assert_no_zsh_error
  assert_output_contains '(trunk)'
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
  fake_git_files '' share/git-core/git-prompt.sh

  run without_homebrew /bin/bash --noediting -l -i <<<'exit'

  [ "$status" -eq 0 ]
  assert_output_contains '(installed)'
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
