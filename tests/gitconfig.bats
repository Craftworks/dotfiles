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
