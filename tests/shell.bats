#!/usr/bin/env bats
# Sources the shell settings in a new shell with a throwaway HOME; assertions
# are on the environment the shell ends up with.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  mkdir "$TEST_HOME"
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

# Plain [ ] throughout: on bash 3.2 a failing [[ ]] in the middle of a test
# does not fail it.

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

# prompt_of_bash [with-git-prompt] — runs an interactive bash on the linked
# bash settings, in a git repository, and prints what it shows as the prompt
# plus any errors (both go to stderr). `portable` and `server` do not link
# .git-prompt.sh; `local` does.
# Without --noediting, readline hides the start of a prompt wider than the
# terminal, which a long host name is enough for.
prompt_of_bash() {
  local f
  for f in "$REPO"/.bashrc "$REPO"/.bashrc-* "$REPO"/.bash_aliases "$REPO"/.bash_aliases-*; do
    ln -s "$f" "$TEST_HOME/$(basename "$f")"
  done
  [ "${1-}" != with-git-prompt ] || ln -s "$REPO/.git-prompt.sh" "$TEST_HOME/.git-prompt.sh"
  git init -q -b trunk "$BATS_TEST_TMPDIR/work"
  cd "$BATS_TEST_TMPDIR/work"
  env -i HOME="$TEST_HOME" PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" \
    "$(command -v bash)" --noediting --rcfile "$TEST_HOME/.bashrc" -i <<<'exit' 2>&1
}

@test "bash without the git prompt helper shows no error in the prompt" {
  run prompt_of_bash
  [ "$status" -eq 0 ]
  # The branch may still show: some systems define __git_ps1 themselves.
  case "$output" in *"command not found"*) false ;; esac
  # the prompt itself is still shown, with the directory name
  case "$output" in *"work"*) ;; *) false ;; esac
}

@test "bash with the git prompt helper shows the branch in the prompt" {
  run prompt_of_bash with-git-prompt
  [ "$status" -eq 0 ]
  case "$output" in *"(trunk)"*) ;; *) false ;; esac
}
