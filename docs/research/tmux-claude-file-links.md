# Opening file paths from Claude Code output in Neovim under tmux

Research for [#64](https://github.com/Craftworks/dotfiles/issues/64), part of [#63](https://github.com/Craftworks/dotfiles/issues/63). Checked on 2026-12-16.

Every claim is tagged by how it was established:

- **[run]** observed by running it here
- **[doc]** stated in official documentation or a changelog
- **[src]** read in source code, not run
- **[inference]** my reasoning from the above

## Method and limits

- Versions: Claude Code 2.1.348, tmux 3.8a, Neovim 0.12.6, macOS 15.7.7. iTerm2 3.7.10 was read as source, not driven.
- Claude Code ran in a private tmux server with a temporary `HOME` and config directory, against a local mock of the API that returned fixed replies. Claude Code is closed source, so its behaviour comes from running it and from its docs.
- Terminal environments were imitated by setting environment variables. Clicks were injected as SGR mouse sequences by a scripted pseudo-terminal client attached to tmux.
- **Not verified:** any click in the iTerm2 GUI (all Cmd-click behaviour below is [src] or [doc]), a real SSH connection, a `tmux -CC` session, and Linux.

## Short answer

**Yes.** The route that covers both renderers, bare paths, links, line numbers and SSH is a **tmux mouse binding** that reads the clicked text and drives a running Neovim with `nvim --server`. It was run end to end: a click in one window opened the file at the right line in Neovim in another window, or in a side pane.

The catch is the gesture. In iTerm2, **Cmd-click on something iTerm2 recognises as a link or file stays in iTerm2 and never reaches tmux**. A tmux binding should therefore use another gesture, such as double-click.

This does not work under `tmux -CC`.

## What Claude Code emits

### When it emits OSC 8 hyperlinks

Classic renderer, inside tmux, one variable changed at a time [run]:

| Environment seen by Claude Code | File and markdown links |
| :- | :- |
| `TERM_PROGRAM=tmux`, version 3.8a or 3.4 (what tmux sets itself) | emitted |
| `TERM_PROGRAM=tmux`, version 3.3a | not emitted |
| version 3.3a plus `LC_TERMINAL=iTerm2` | emitted |
| `TERM_PROGRAM=iTerm.app`, no `TMUX` | emitted |
| no `TERM_PROGRAM` | not emitted |
| no `TERM_PROGRAM`, `LC_TERMINAL=iTerm2` | emitted |
| `FORCE_HYPERLINK=1` | emitted |
| `FORCE_HYPERLINK=0` | none at all, not even web URLs; markdown links are drawn as `label (url)` |

So **inside tmux 3.4 or later, Claude Code emits OSC 8 with no setup.** Web URLs stayed linked in every row except the last. `FORCE_HYPERLINK` is documented in [env-vars](https://code.claude.com/docs/en/env-vars).

### What gets linked

With links enabled [run]:

| In the output | OSC 8 target |
| :- | :- |
| Path in a tool row, e.g. `Read(/abs/path)` in the expanded transcript | `file:///abs/path`, **no line number** |
| Markdown link `[x](src/app.py)` | `src/app.py`, **relative, exactly as written** |
| Markdown link `[x](src/app.py#L12)` | `src/app.py#L12` |
| Markdown link to a `file://` URL | that URL |
| Bare path in a reply (relative, absolute, in backticks, with `:12`) | **no link** |

The `file://` URLs carry no host name [run].

### Which renderer, and what it does with clicks

Which renderer a session starts in depends on the machine ([fullscreen doc](https://code.claude.com/docs/en/fullscreen#fullscreen-by-default)) [doc]: a saved `tui` setting wins; users who started on or after 2026-05-06 get fullscreen; `tmux -CC` gets classic.

- **Classic:** Claude Code does not handle the mouse; the terminal and tmux do [run: no mouse tracking requested].
- **Fullscreen:** Claude Code captures the mouse [doc][run]. A plain click on a path in a reply, bare `src/app.py:12` included, **opens a view of the file beside the conversation at that line** [run, in tmux]. It needs a git repository and at least 110 columns ([doc](https://code.claude.com/docs/en/fullscreen#view-a-file-beside-the-conversation)). Cmd-click on a tool-row path opens it in the file manager ([doc](https://code.claude.com/docs/en/fullscreen#use-the-mouse), not run). Neither opens Neovim, and I found no setting that changes the opener in the settings reference.

A [mod](https://code.claude.com/docs/en/plugins/mods/overview) could also do this: redraw `AssistantMessage` with its own `Markdown` and handle `onLinkPress` with `$.process.run` ([type declarations](https://github.com/anthropics/claude-code/blob/main/mods/types/claude-code.d.ts)) [doc, not run]. It receives only `http`, `https` and `file` links, so it would have to turn bare paths into links itself, and a plain-click press is reported by the fullscreen renderer only.

## What tmux needs

- **OSC 8 needs tmux 3.4 or later** ([CHANGES](https://github.com/tmux/tmux/blob/3.8a/CHANGES)) [doc].
- tmux forwards a link to the outer terminal only if that client has the `hyperlinks` feature. It is on automatically when the terminal identifies itself as iTerm2 ([tty-keys.c](https://github.com/tmux/tmux/blob/3.8a/tty-keys.c#L1723), [tty-features.c](https://github.com/tmux/tmux/blob/3.8a/tty-features.c#L612)) [src][run]. A plain `xterm-256color` client received no link until `set -as terminal-features ',xterm*:hyperlinks'` or `tmux -T hyperlinks` [run].
- `allow-passthrough` is not needed for OSC 8 [run: links were forwarded without it].
- Click bindings need `set -g mouse on`. A root-table binding **receives the click even while the application is tracking the mouse**, fullscreen Claude Code included [run].

Formats available to a mouse binding [run]:

| Format | Value |
| :- | :- |
| `mouse_hyperlink` | the raw OSC 8 target under the pointer (`src/app.py#L12`, `file://...`) |
| `mouse_word` | the word under the pointer. With the default `word-separators`, a path is split at `/`, `.` and `:` (`src/app.py` gives `src`) |
| `mouse_line` | the whole screen row, including Claude Code's side view if open |
| `mouse_x`, `mouse_y` | pane-relative cell position, from 0 |

Setting `word-separators` to whitespace, quotes and brackets makes `mouse_word` return `src/app.py:12`. That option also changes what a double-click selects in copy mode.

Clicked text is untrusted terminal output: pass it to `run-shell` only through `#{q:...}` ([man page](https://github.com/tmux/tmux/blob/3.8a/tmux.1)) [doc].

## What can act on a click

| Handler | Opens in the running Neovim? | Bare paths | Over SSH | Notes |
| :- | :- | :- | :- | :- |
| tmux mouse binding + script | yes | yes | yes [inference] | recommended; not under `-CC` |
| Claude Code itself (fullscreen) | no, its own view | yes | yes [inference] | nothing to configure |
| iTerm2 on an OSC 8 link | only with extra setup | no | no | see below |
| iTerm2 Semantic History | local files only | yes | no | see below |
| iTerm2 Smart Selection action | possible with a custom command | yes | needs Shell Integration | regex based, not tried |
| Claude Code mod | yes [inference] | only if it rewrites them | yes [inference] | fullscreen; not tried |

### iTerm2 (3.7.10 source)

- Cmd-click tries an OSC 8 link first, then an existing file (Semantic History), then Smart Selection ([URLActionFactory](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/SemanticHistory/iTermURLActionFactory.m#L200-L232)) [src].
- While an application has mouse reporting on, a Cmd-click on a range iTerm2 has underlined is **not** reported to it; elsewhere it is reported with the meta bit, which tmux sees as `M-MouseDown1Pane` ([PTYMouseHandler](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/TerminalView/PTYMouseHandler.m#L1560-L1570), [VT100Output](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/VT100/VT100Output.m#L845-L860)) [src]. Option-click is never reported.
- `file://` link without a fragment: handed to macOS, so the default app for the file type opens. With `#L12`: goes through Semantic History with the line. With another machine's host name: offers to download it ([URLActionHelper](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/SemanticHistory/iTermURLActionHelper.m#L307-L500)) [src].
- Claude Code's `file://` URLs have no host, so **from a remote server iTerm2 treats them as paths on the Mac** [inference].
- A relative link such as `src/app.py` is handed to macOS unchanged [src], and macOS has no handler for a URL without a scheme [run]. Expect Cmd-click on it to do nothing useful.
- The advanced setting `urlHandlerCommand` replaces the opener for links, web URLs included, so a handler must still `open` those. It builds a `/bin/sh -c` command from `url.absoluteString` with **no shell escaping** ([source](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/SemanticHistory/iTermURLActionHelper.m#L381-L402)) [src]. Terminal output can contain any link, so treat it as a command injection risk; I did not test it.
- [Semantic History](https://iterm2.com/documentation-preferences-profiles-advanced.html) "Run command" gets `\1` file name and `\2` line number [doc]; the path is shell-escaped [src]. It runs on the Mac, so only for local files. Under plain tmux, relative paths need the pane's directory, which tmux forwards only with `set-titles on` and a shell that sends OSC 7 ([server-client.c](https://github.com/tmux/tmux/blob/3.8a/server-client.c#L2630-L2697)) [src]. Claude Code itself sent no OSC 7 [run].
- [Smart Selection](https://iterm2.com/documentation-smart-selection.html) actions have `\d` (directory) and `\h` (host); over SSH they require Shell Integration [doc].

## Line numbers

| Source of the path | Line number available |
| :- | :- |
| Bare `path:12` in a reply | yes, parsed from the word |
| Markdown link with `#L12` | yes, from the link target |
| Tool-row `file://` link | no |

## Reusing a running Neovim

Run with 0.12.6; see also [remote.txt](https://github.com/neovim/neovim/blob/v0.12.6/runtime/doc/remote.txt).

- `nvim --server SOCK --remote FILE` opens the file with `:drop` in the running instance [run].
- `--remote +12 FILE` does **not** work: `+12` is opened as a file name [run]. Jump afterwards with `--remote-send '<C-\><C-N>:12<CR>'` (also works from terminal mode).
- **Relative paths resolve against the server's working directory**, not the caller's [run]. Always pass absolute paths.
- With no server, `--remote` falls back to editing locally [run], which is useless inside `run-shell`. Check the socket first with `--remote-expr 1`.
- Finding the socket: have Neovim record `v:servername` in a tmux pane option. The option disappears with the pane.

## Sketch that was run

Tested together: register the socket, bind, open. Paths below are placeholders, and the plumbing around it (where the script lives, how `nvim` gets on tmux's `PATH`) is for the spec to decide.

`init.vim`:

```vim
if has('nvim') && !empty($TMUX_PANE)
  call system(['tmux', 'set-option', '-p', '-t', $TMUX_PANE, '@nvim_server', v:servername])
endif
```

`tmux.conf`:

```tmux
set -g mouse on
set -g word-separators " \"'`()[]<>{}|,;="
bind -n DoubleClick1Pane run-shell -t = "tmux-open #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
bind -n M-MouseDown1Pane run-shell -t = "tmux-open #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
```

`tmux-open`:

```bash
#!/usr/bin/env bash
# usage: tmux-open PANE link=URI word=WORD cwd=DIR
pane=$1 link=${2#link=} word=${3#word=} cwd=${4#cwd=}
line=
if [[ $link ]]; then
  case $link in http://*|https://*) exit 0 ;; esac   # the terminal opens web links
  [[ $link =~ ^(.*)\#L?([0-9]+)$ ]] && link=${BASH_REMATCH[1]} line=${BASH_REMATCH[2]}
  [[ $link == file://* ]] && { link=${link#file://}; printf -v link '%b' "${link//%/\\x}"; }
  path=$link
else
  # first run of path characters in the word, with an optional :LINE
  [[ $word =~ ([A-Za-z0-9_./~+@-]+)(:([0-9]+))? ]] || exit 0
  path=${BASH_REMATCH[1]} line=${BASH_REMATCH[3]}
fi
[[ $path == /* ]] || path=$cwd/$path                 # the server resolves relative paths against its own cwd
[[ -f $path ]] || exit 0

while read -r p sock; do
  [[ $sock ]] && nvim --server "$sock" --remote-expr 1 >/dev/null 2>&1 || continue
  nvim --server "$sock" --remote "$path"             # --remote takes no +LINE
  [[ $line ]] && nvim --server "$sock" --remote-send "<C-\\><C-N>:$line<CR>"
  tmux select-window -t "$p" \; select-pane -t "$p"
  exit 0
done < <(tmux list-panes -s -t "$pane" -F '#{pane_id} #{@nvim_server}')
tmux new-window -a -t "$(tmux display -p -t "$pane" '#{window_id}')" nvim ${line:++$line} "$path"
```

Results, triggered through the `M-MouseDown1Pane` binding (that `DoubleClick1Pane` reaches a binding was run separately) [run]:

- Opened at the right line: bare relative path, path in parentheses, path with Japanese text attached to it, markdown link with `#L5`, percent-encoded `file://` URL of a file with a Japanese name and a space.
- A web link was ignored. With no Neovim registered, a new window was created with it.
- The same script served Neovim in another window and in a side pane. Which one you get depends only on where Neovim was started.
- With fullscreen Claude Code, a double-click caught by a tmux binding did not open Claude Code's side view, while a single click still did.

Limits of the sketch:

- Binding `DoubleClick1Pane` replaces tmux's double-click word copy. Right-click (`MouseDown3Pane`, which replaces the pane menu) also reached a binding under fullscreen [run].
- `M-MouseDown1Pane` is meant for Cmd-click on text iTerm2 does not underline [src]; the binding was run with a synthetic meta-click only.
- Bare paths containing spaces or non-ASCII characters are not recognised. Links are.
- Relative paths resolve against the pane's directory. If Claude Code is working elsewhere (for example in a worktree), the click does nothing, or opens a same-named file [inference].
- A bare path that Claude Code wraps across rows cannot be recovered from one click [inference].
- Not tried: `:drop` while the cursor is in a file-explorer window.

## `tmux -CC`

- iTerm2 draws the panes itself and sends input with `send-keys` ([TmuxGateway](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/tmux/TmuxGateway.m#L1277)) [src]. Input sent that way skips tmux key tables [run], so **tmux click bindings cannot fire**.
- Claude Code's fullscreen renderer is incompatible with `-CC` ([doc](https://code.claude.com/docs/en/fullscreen#use-with-tmux)), so there is no built-in click-to-view.
- OSC 8 links still reach iTerm2 [inference], leaving only the iTerm2 handlers above. None of them reaches Neovim on a remote host without extra setup.

## SSH

- With the tmux binding, the click travels to the remote host as ordinary mouse input, and tmux, the script and Neovim all run there. Nothing to set up on the Mac [inference, not run over SSH].
- Claude Code detects links from the remote tmux's `TERM_PROGRAM` (3.4 or later). macOS's `ssh_config` sends `LC_*`, so `LC_TERMINAL=iTerm2` also arrives if the server accepts it [inference].
- On a server with tmux older than 3.4, no links are passed, but the script's bare-word path does not depend on them; markdown links would then show as `label (url)`, which is also clickable as a word [inference].

## Web URLs

They keep opening in the browser. iTerm2 underlines and opens them itself on Cmd-click, so they never reach tmux [src], and the script ignores `http` and `https`.

## Choices left open

1. **Gesture:** double-click (works on everything, loses word copy), right-click (loses the pane menu), or Cmd-click (splits between iTerm2 and tmux).
2. **Claude Code renderer:** fullscreen gives click-to-view with no setup; classic has no handling of its own.
3. **`FORCE_HYPERLINK=0`:** shows link targets as text and stops Claude Code from making links that iTerm2 would capture on Cmd-click. iTerm2 still underlines bare web URLs and existing local files.
4. **`tmux -CC`:** choosing it gives up the tmux binding.
