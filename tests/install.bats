#!/usr/bin/env bats
# Runs install.sh as a separate process against a throwaway HOME: the profile,
# named settings, the links in HOME and the full server install. The other
# install-*.bats files cover one setting each, and the links in ~/.local/bin.
# The only inputs are arguments, stdin, that HOME, SHELL and PATH (with fake
# commands on it); assertions are on exit status, messages, links and the
# profile file.

setup() {
  load installer-helpers
  setup_throwaway_home
}

# install_named_answering <profile> <setting>... — a run that names settings and
# is expected to ask for the profile.
install_named_answering() {
  local answer="$1"
  shift
  env -i HOME="$TEST_HOME" TMPDIR="$BATS_TEST_TMPDIR/tmp" \
    PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO/install.sh" "$@" <<<"$answer"
}

# assert_step_outcome <step number> done|skipped|stopped — the step ended with this
# outcome, reported once, and with no other.
assert_step_outcome() {
  local outcomes
  outcomes="$(sed -nE "s#.*step $1/5 .* — (done|skipped) .*#\1#p; s#.*stopped at step $1/5 .*#stopped#p" <<<"$output")"
  [ "$outcomes" = "$2" ] || {
    printf 'step %s/5 ended with: %s, expected %s\n--- output ---\n%s\n' "$1" "${outcomes:-nothing}" "$2" "$output"
    return 1
  }
}

PORTABLE_DARWIN_DOTFILES='.bash_aliases
.bash_aliases-darwin
.bash_profile
.bashrc
.bashrc-darwin
.lscolors
.zprofile
.zshenv
.zshrc'

PORTABLE_LINUX_DOTFILES='.bash_aliases
.bash_aliases-linux
.bash_profile
.bashrc
.bashrc-linux
.lscolors
.zprofile
.zshenv
.zshrc'

# assert_portable_install <dotfiles> — exactly the links of a portable run.
assert_portable_install() {
  local expected rel
  expected="$(printf '%s\n' "$1" .config/nvim/init.vim .local/bin/nvim .local/bin/vi | LC_ALL=C sort)"
  diff <(printf '%s\n' "$expected") <(home_links)

  for rel in $1; do
    [ "$(readlink "$TEST_HOME/$rel")" = "$REPO/$rel" ]
  done
  [ "$(readlink "$TEST_HOME/.config/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
  assert_link nvim "$NVIM_BIN"
  assert_link vi "$NVIM_BIN"

  diff <(echo portable) "$PROFILE"
}

@test "portable on macOS creates the links and writes the profile file" {
  fake_pinned_nvim

  run install_answering portable

  [ "$status" -eq 0 ]
  assert_output_contains 'vim-plug — skipped (profile portable)'
  assert_output_contains 'complete — profile=portable os=darwin'
  assert_portable_install "$PORTABLE_DARWIN_DOTFILES"
}

@test "portable on Linux links the Linux bash files" {
  fake_os Linux
  fake_pinned_nvim

  run install_answering portable

  [ "$status" -eq 0 ]
  assert_output_contains 'complete — profile=portable os=linux'
  assert_portable_install "$PORTABLE_LINUX_DOTFILES"
}

@test "re-running succeeds and reports existing links as already correct" {
  fake_pinned_nvim
  run install_answering portable
  [ "$status" -eq 0 ]

  run install_answering portable

  [ "$status" -eq 0 ]
  local rel
  for rel in $PORTABLE_DARWIN_DOTFILES; do
    assert_output_contains "link $TEST_HOME/$rel: already correct -> $REPO/$rel"
  done
  assert_output_contains "link $TEST_HOME/.config/nvim/init.vim: already correct -> $REPO/nvim/init.vim"
  assert_output_contains "neovim — link already correct: $TEST_HOME/.local/bin/nvim"
  assert_output_contains "vi — already correct: $TEST_HOME/.local/bin/vi"
  assert_portable_install "$PORTABLE_DARWIN_DOTFILES"
}

@test "a conflicting file in HOME stops the run before anything is downloaded or changed" {
  fake_command curl "touch '$BATS_TEST_TMPDIR/curl-ran'; exit 7"
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  assert_output_contains 'move it away and re-run'
  assert_output_contains 'Nothing was changed'
  diff <(echo .zshrc) <(ls -A "$TEST_HOME")
  diff <(echo 'my own zshrc') "$TEST_HOME/.zshrc"
  [ ! -e "$BATS_TEST_TMPDIR/curl-ran" ]
}

@test "a conflict leaves an existing profile file unchanged when another profile is chosen" {
  echo local >"$PROFILE"
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  diff <(echo local) "$PROFILE"
}

@test "every conflicting file is named, not only the first" {
  echo 'my own bashrc' >"$TEST_HOME/.bashrc"
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.bashrc: conflict"
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  diff <(printf '%s\n' .bashrc .zshrc) <(ls -A "$TEST_HOME")
}

@test "a file where a link needs a directory is a conflict, and nothing is changed" {
  fake_command curl "touch '$BATS_TEST_TMPDIR/curl-ran'; exit 7"
  echo 'not a directory' >"$TEST_HOME/.config"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.config/nvim/init.vim: conflict — $TEST_HOME/.config "
  assert_output_contains 'move it away and re-run'
  assert_output_contains 'Nothing was changed'
  diff <(echo .config) <(ls -A "$TEST_HOME")
  diff <(echo 'not a directory') "$TEST_HOME/.config"
  [ ! -e "$BATS_TEST_TMPDIR/curl-ran" ]
}

@test "a dangling symlink where a link needs a directory is a conflict too" {
  mkdir "$TEST_HOME/.config"
  ln -s "$TEST_HOME/gone" "$TEST_HOME/.config/nvim"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.config/nvim/init.vim: conflict — $TEST_HOME/.config/nvim "
  diff <(echo .config) <(ls -A "$TEST_HOME")
}

@test "a symlink to a directory above a link, and a dangling one in its place, are no conflicts" {
  fake_pinned_nvim
  mkdir "$TEST_HOME/dotconfig"
  ln -s dotconfig "$TEST_HOME/.config"
  ln -s "$TEST_HOME/gone" "$TEST_HOME/.zshrc"

  run install_answering portable

  [ "$status" -eq 0 ]
  [ "$(readlink "$TEST_HOME/.config")" = dotconfig ]
  [ "$(readlink "$TEST_HOME/dotconfig/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
  [ "$(readlink "$TEST_HOME/.zshrc")" = "$REPO/.zshrc" ]
}

@test "a file that appears during the Neovim step stops the run and is not replaced" {
  # The installer runs the downloaded nvim once, to check it, before linking.
  RELEASE="$BATS_TEST_TMPDIR/nvim-release"
  mkdir -p "$RELEASE/nvim-macos-arm64/bin"
  printf '#!/bin/sh\necho "my own zshrc" >"$HOME/.zshrc"\n' >"$RELEASE/nvim-macos-arm64/bin/nvim"
  chmod +x "$RELEASE/nvim-macos-arm64/bin/nvim"
  fake_release "$RELEASE" /neovim/ NVIM_SHA256_macos_arm64

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  assert_output_contains 'move it away and re-run'
  assert_step_outcome 3 done
  assert_step_outcome 4 stopped
  assert_output_lacks 'Nothing was changed'
  diff <(echo 'my own zshrc') "$TEST_HOME/.zshrc"
  # What was done before the links stays; no dotfile is linked.
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
  diff <(echo portable) "$PROFILE"
}

@test "server on a non-Linux OS stops without writing the profile file" {
  fake_pinned_nvim

  run install_answering server

  [ "$status" -ne 0 ]
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  assert_output_contains 're-run ./install.sh with no arguments and choose portable or local'
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "a Neovim failure leaves the profile file unwritten" {
  # No unpacked nvim, so the installer has to download and the fake curl fails.
  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains 'download failed (curl exit=7'
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "a Neovim failure leaves an existing profile file unchanged" {
  echo local >"$PROFILE"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_output_contains 'download failed (curl exit=7'
  diff <(echo local) "$PROFILE"
}

@test "naming one setting links only its files and keeps the profile file" {
  echo portable >"$PROFILE"

  run install_named zsh

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo portable) "$PROFILE"
  assert_output_contains 'installed settings: zsh'
  assert_output_contains 'ensure Neovim — skipped (nvim not named)'
  assert_output_contains 'vim-plug and Neovim plugins — skipped (nvim not named)'
}

@test "without nvim, the Neovim and plugin steps end as skipped, not done" {
  echo portable >"$PROFILE"

  run install_named zsh

  [ "$status" -eq 0 ]
  assert_step_outcome 3 skipped
  assert_step_outcome 4 done
  assert_step_outcome 5 skipped
}

@test "with nvim, the Neovim and plugin steps end as done, plugins or not" {
  fake_os Linux
  fake_pinned_nvim
  fake_plug_vim

  echo portable >"$PROFILE"
  run install_named nvim
  [ "$status" -eq 0 ]
  assert_output_contains 'vim-plug — skipped (profile portable)'
  assert_step_outcome 3 done
  assert_step_outcome 5 done

  echo server >"$PROFILE"
  run install_named nvim
  [ "$status" -eq 0 ]
  assert_step_outcome 3 done
  assert_step_outcome 5 done
}

@test "steps that do not apply to the OS end as skipped, not done" {
  fake_os MINGW64_NT-10.0

  # The first run still writes the profile file, so its step 4 is done.
  run install_answering portable
  [ "$status" -eq 0 ]
  assert_step_outcome 3 skipped
  assert_step_outcome 4 done
  assert_step_outcome 5 skipped

  run install_named nvim
  [ "$status" -eq 0 ]
  assert_step_outcome 3 skipped
  assert_step_outcome 4 skipped
  assert_step_outcome 5 skipped
  [ -z "$(home_links)" ]
}

@test "order and repeats of names do not matter" {
  echo portable >"$PROFILE"
  fake_pinned_nvim

  run install_named nvim zsh nvim

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: zsh nvim'
  diff <(printf '%s\n' .config/nvim/init.vim .local/bin/nvim .local/bin/vi .lscolors .zprofile .zshenv .zshrc) <(home_links)
}

@test "bash and git on local link their own files, without Neovim or vim-plug" {
  echo local >"$PROFILE"

  run install_named git bash

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: bash git'
  assert_output_contains 'vim-plug and Neovim plugins — skipped (nvim not named)'
  diff <(printf '%s\n' .bash_aliases .bash_aliases-darwin .bash_profile .bashrc .bashrc-darwin \
    .git-completion.bash .git-prompt.sh .gitconfig) <(home_links)
}

@test "screen is rejected as an unknown setting" {
  fake_os Linux
  echo server >"$PROFILE"

  run install_named screen

  [ "$status" -ne 0 ]
  assert_output_contains "'screen' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
  diff <(echo server) "$PROFILE"
}

@test "cursor is rejected as an unknown setting" {
  echo local >"$PROFILE"

  run install_named cursor

  [ "$status" -ne 0 ]
  assert_output_contains "'cursor' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
  diff <(echo local) "$PROFILE"
}

@test "--help and -h list the settings and change nothing" {
  local flag setting
  for flag in --help -h; do
    run install_named zsh "$flag"

    [ "$status" -eq 0 ]
    for setting in bash zsh tmux lazygit git nvim; do
      grep -qE "^  $setting " <<<"$output"
    done
    [ -z "$(ls -A "$TEST_HOME")" ]
  done
}

@test "an unknown name stops the run even when other names are valid" {
  echo portable >"$PROFILE"

  run install_named zsh vim

  [ "$status" -ne 0 ]
  assert_output_contains "'vim' is not a setting name; use one of: bash zsh tmux lazygit git nvim (see"
  assert_output_contains 'Nothing was changed'
  [ -z "$(home_links)" ]
}

@test "a name the profile does not include stops the run even when others are included" {
  echo portable >"$PROFILE"

  run install_named zsh tmux

  [ "$status" -ne 0 ]
  assert_output_contains "'tmux' is not included in profile portable"
  assert_output_contains 'run ./install.sh with no arguments'
  [ -z "$(home_links)" ]
  diff <(echo portable) "$PROFILE"
}

@test "naming a setting without a profile file asks for the profile and installs only that setting" {
  run install_named_answering portable zsh

  [ "$status" -eq 0 ]
  assert_output_contains 'Select profile:'
  assert_output_contains 'installed settings: zsh'
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo portable) "$PROFILE"
}

@test "a link that cannot be created ends the linking step as stopped" {
  [ "$(id -u)" -ne 0 ] || skip 'root can write to any directory'
  echo portable >"$PROFILE"
  fake_pinned_nvim
  mkdir "$TEST_HOME/.config"
  chmod 555 "$TEST_HOME/.config"

  run install_named nvim
  chmod 755 "$TEST_HOME/.config"

  [ "$status" -ne 0 ]
  assert_output_contains "could not link $TEST_HOME/.config/nvim/init.vim"
  assert_step_outcome 4 stopped
  [ -z "$(ls -A "$TEST_HOME/.config")" ]
}

@test "a profile file that cannot be written ends its step as stopped" {
  fake_pinned_nvim
  mkdir "$PROFILE"

  run install_answering portable

  [ "$status" -ne 0 ]
  assert_step_outcome 4 stopped
  assert_output_contains "could not write $PROFILE: Is a directory"
  assert_output_contains 'move it away or make it writable, and re-run'
  # What was done before stays; no dotfile is linked.
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
}

@test "a conflict in a first named run changes nothing, profile file included" {
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_named_answering portable zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  assert_output_contains 'Nothing was changed'
  diff <(echo .zshrc) <(ls -A "$TEST_HOME")
  diff <(echo 'my own zshrc') "$TEST_HOME/.zshrc"
}

@test "a Neovim failure in a first named run leaves the profile file unwritten" {
  run install_named_answering portable zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains "not done: $PROFILE, dotfile links, vim-plug"
  [ ! -e "$PROFILE" ]
  [ -z "$(home_links)" ]
}

@test "an unknown name is rejected before the profile prompt" {
  run install_named_answering portable vim

  [ "$status" -ne 0 ]
  assert_output_contains "'vim' is not a setting name"
  assert_output_lacks 'Select profile:'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "a name the chosen profile does not include changes nothing, profile file included" {
  run install_named_answering portable zsh tmux

  [ "$status" -ne 0 ]
  assert_output_contains "'tmux' is not included in profile portable"
  assert_output_contains 're-run and choose a profile that includes it. Nothing was changed'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "choosing server on a non-Linux OS in a first named run changes nothing" {
  run install_named_answering server tmux

  [ "$status" -ne 0 ]
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  assert_output_contains 're-run and choose portable or local. Nothing was changed'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "a run that names settings after the first one does not prompt" {
  run install_named_answering portable zsh
  [ "$status" -eq 0 ]

  run install_named bash

  [ "$status" -eq 0 ]
  assert_output_lacks 'Select profile:'
  assert_output_contains 'using saved profile=portable'
}

@test "a profile prompt with no input left stops the run and changes nothing" {
  run install_named zsh

  [ "$status" -ne 0 ]
  assert_output_contains 'no profile was entered'
  [ -z "$(ls -A "$TEST_HOME")" ]
}

@test "an invalid profile file stops the run and is not overwritten" {
  echo laptop >"$PROFILE"

  run install_named zsh

  [ "$status" -ne 0 ]
  assert_output_contains 'must contain one line: portable, local, or server (got: laptop)'
  assert_output_contains 'Nothing was changed'
  diff <(echo laptop) "$PROFILE"
  [ -z "$(home_links)" ]
}

@test "a saved server profile on a non-Linux OS stops the run" {
  echo server >"$PROFILE"

  run install_named tmux nvim

  [ "$status" -ne 0 ]
  assert_output_contains "cannot install 'tmux nvim'"
  assert_output_contains 'profile server is only allowed on linux (detected OS=darwin)'
  assert_output_contains 'run ./install.sh with no arguments and choose portable or local'
  assert_output_contains 'Nothing was changed'
  diff <(echo server) "$PROFILE"
  [ -z "$(home_links)" ]
}

@test "a conflict in a setting that was not named does not block the run" {
  echo portable >"$PROFILE"
  echo 'my own bashrc' >"$TEST_HOME/.bashrc"

  run install_named zsh

  [ "$status" -eq 0 ]
  diff <(printf '%s\n' .lscolors .zprofile .zshenv .zshrc) <(home_links)
  diff <(echo 'my own bashrc') "$TEST_HOME/.bashrc"
}

@test "a conflict in a named setting stops the run before any link" {
  echo portable >"$PROFILE"
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_named bash zsh

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  [ -z "$(home_links)" ]
}

# run_into_conflict <setting>... — a named run with a saved profile, the pinned
# Neovim ready to link and a conflicting ~/.zshrc. It has to stop for that file
# and keep the profile file; the links are left to the test to check.
run_into_conflict() {
  echo portable >"$PROFILE"
  fake_pinned_nvim
  echo 'my own zshrc' >"$TEST_HOME/.zshrc"

  run install_named "$@"

  [ "$status" -ne 0 ]
  assert_output_contains "link $TEST_HOME/.zshrc: conflict"
  diff <(echo portable) "$PROFILE"
  diff <(echo 'my own zshrc') "$TEST_HOME/.zshrc"
}

@test "nvim zsh: a conflict creates no nvim or vi link" {
  run_into_conflict nvim zsh
  diff /dev/null <(home_links)
}

@test "zsh nvim: a conflict creates no nvim or vi link" {
  run_into_conflict zsh nvim
  diff /dev/null <(home_links)
}

@test "nvim zsh: a conflict leaves nvim and vi links on the older version" {
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim

  run_into_conflict nvim zsh

  assert_link nvim "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  assert_link vi "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
}

@test "zsh nvim: a conflict leaves nvim and vi links on the older version" {
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim

  run_into_conflict zsh nvim

  assert_link nvim "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  assert_link vi "$TEST_HOME/.local/nvim/v0.0.1/bin/nvim"
  diff <(printf '%s\n' .local/bin/nvim .local/bin/vi) <(home_links)
}

@test "once the conflicting file is moved away, the same command moves nvim and vi to the pin" {
  old_link nvim .local/nvim/v0.0.1/bin/nvim
  old_link vi .local/nvim/v0.0.1/bin/nvim
  run_into_conflict nvim zsh
  mv "$TEST_HOME/.zshrc" "$TEST_HOME/zshrc.mine"

  run install_named nvim zsh

  [ "$status" -eq 0 ]
  assert_link nvim "$NVIM_BIN"
  assert_link vi "$NVIM_BIN"
  [ "$(readlink "$TEST_HOME/.zshrc")" = "$REPO/.zshrc" ]
  diff <(echo portable) "$PROFILE"
}

@test "a Neovim failure in a named run links nothing and keeps the profile file" {
  echo local >"$PROFILE"

  run install_named zsh nvim

  [ "$status" -ne 0 ]
  assert_output_contains 'not done: dotfile links, vim-plug'
  [ -z "$(home_links)" ]
  diff <(echo local) "$PROFILE"
}

# Exactly the links of a server run on Linux: bash, tmux (no tmux-project),
# lazygit and nvim, each pointing where it should.
assert_server_install() {
  local rel
  diff <(printf '%s\n' .bash_aliases .bash_aliases-linux .bash_profile .bashrc .bashrc-linux \
    .config/lazygit/config.yml .config/nvim/init.vim .local/bin/lazygit .local/bin/nvim \
    .local/bin/tmux .local/bin/vi .tmux.conf) <(home_links)
  for rel in .bash_aliases .bash_aliases-linux .bash_profile .bashrc .bashrc-linux .tmux.conf; do
    [ "$(readlink "$TEST_HOME/$rel")" = "$REPO/$rel" ]
  done
  [ "$(readlink "$TEST_HOME/.config/lazygit/config.yml")" = "$REPO/lazygit/config.yml" ]
  [ "$(readlink "$TEST_HOME/.config/nvim/init.vim")" = "$REPO/nvim/init.vim" ]
  assert_link nvim "$NVIM_BIN"
  assert_link vi "$NVIM_BIN"
  assert_link tmux "$TMUX_DIR/tmux"
  assert_link lazygit "$LAZYGIT_DIR/lazygit"
  diff <(echo server) "$PROFILE"
}

@test "server on Linux with no arguments installs every setting, and a re-run downloads nothing" {
  fake_server_releases

  run install_answering server

  [ "$status" -eq 0 ]
  assert_output_contains 'installed settings: bash tmux lazygit nvim'
  assert_output_contains 'complete — profile=server os=linux'
  assert_output_lacks 'warning'
  [ "$(grep -c . "$CURL_LOG")" -eq 2 ]
  grep -qF "/tmux-builds/releases/download/v$(pin TMUX_VERSION)/" "$CURL_LOG"
  grep -qF "/lazygit/releases/download/v$(pin LAZYGIT_VERSION)/" "$CURL_LOG"
  assert_server_install

  rm "$CURL_LOG"
  run install_answering server

  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  assert_output_contains "tmux — reusing earlier unpack at $TMUX_DIR"
  assert_output_contains "lazygit — reusing earlier unpack at $LAZYGIT_DIR"
  assert_output_contains "link $TEST_HOME/.tmux.conf: already correct -> $REPO/.tmux.conf"
  assert_output_contains 'complete — profile=server os=linux'
  assert_server_install
}
