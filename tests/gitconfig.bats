#!/usr/bin/env bats
# Reads .gitconfig, the file every account on `local` links, with git itself.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test ".gitconfig sets no identity, which each account sets for itself" {
  [ -r "$REPO/.gitconfig" ] # git answers a missing file as it does a missing key

  run git config --file "$REPO/.gitconfig" --get-regexp '^user\.(name|email)$'

  # 1 is git's answer for "no such key"; a file it cannot parse ends otherwise.
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test ".gitconfig makes vi git's editor, whatever the default of the git package" {
  local home="$BATS_TEST_TMPDIR/home"
  mkdir "$home"
  ln -s "$REPO/.gitconfig" "$home/.gitconfig"

  # Git's own default may be vi too. VISUAL and EDITOR come before the default
  # and after core.editor, so without the setting git answers with them.
  run env -i HOME="$home" PATH="$PATH" GIT_CONFIG_NOSYSTEM=1 TERM=xterm \
    VISUAL=not-the-setting EDITOR=not-the-setting git -C "$home" var GIT_EDITOR

  [ "$status" -eq 0 ]
  [ "$output" = vi ]
}
