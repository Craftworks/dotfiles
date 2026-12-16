# How Claude Code behaves inside tmux

Research for [#65](https://github.com/Craftworks/dotfiles/issues/65), part of [#63](https://github.com/Craftworks/dotfiles/issues/63). Checked on 2026-12-16 with Claude Code 2.1.348, tmux 3.8a on macOS 15.7, and the sources of iTerm2 3.7.10. It does not choose between plain tmux and `tmux -CC` ([#67](https://github.com/Craftworks/dotfiles/issues/67)) or a notification method ([#72](https://github.com/Craftworks/dotfiles/issues/72)).

## How to read the evidence

- **[run]**: observed by running Claude Code in a private tmux server. The outer terminal was a script that answered terminal queries as iTerm2 3.7.10 would and recorded what tmux sent to it. Claude Code used a throwaway config directory, a fake API key and a local mock API, with non-essential traffic (including feature-flag fetching) turned off.
- **[docs]** / **[source]**: read only, not observed.

**iTerm2 itself was never driven.** Nothing here shows what iTerm2 draws, which notification it pops up, or what it sends for a key.

## Short answer

Plain tmux inside iTerm2 needs three tmux options and one environment variable. The fourth line below is part of the documented set, but iTerm2 did not need it:

```tmux
set -g allow-passthrough on   # desktop notifications
set -g focus-events on        # lets Claude Code know whether it has focus
set -s extended-keys on       # Shift+Enter inserts a newline
set -as terminal-features 'xterm*:extkeys'   # for terminals tmux does not recognise
```

```sh
export CLAUDE_CODE_TMUX_TRUECOLOR=1   # 24-bit colour
```

The tmux lines are the [documented set](https://code.claude.com/docs/en/terminal-config#configure-tmux). After changing them, detach, attach again and restart Claude Code [docs].

| Behaviour | Empty `tmux.conf` [run] | Remedy | What still differs from a plain terminal |
|---|---|---|---|
| Shift+Enter | Submits the prompt | `extended-keys on` | Nothing seen |
| Desktop notification | Never sent | `allow-passthrough on` | Not delivered while Claude's window is hidden |
| Colour | 256 colours | the environment variable | Nothing seen |
| Hooks | Fire | none needed | Hooks cannot write to the terminal directly (true outside tmux too) |
| Links (OSC 8) | Forwarded to the outer terminal | none needed | Not click-tested |
| Copy (`/copy`) | Fills tmux's buffer and sends OSC 52 on | iTerm2 clipboard setting | Also lands in the tmux paste buffer |
| Tab title | Not passed to iTerm2 | `set-titles on` | |
| Progress bar, program status | Not reported | none found | Lost inside tmux |

Under `tmux -CC` there are two further problems, described [below](#iterm2-tmux--cc): Claude Code does not notice control mode, and the default notification setting sends nothing.

## Shift+Enter and extended keys

- The script sent a modified-key sequence if tmux had asked it for one, and a plain Enter otherwise, as an xterm-style terminal does.
- With an empty config tmux did not ask, and Shift+Enter submitted the prompt. With only `set -s extended-keys on`, and with all four lines, it inserted a newline [run].
- The `terminal-features` line was not needed for iTerm2: tmux recognises iTerm2 from its version reply and adds `extkeys` itself ([tty-keys.c](https://github.com/tmux/tmux/blob/3.8a/tty-keys.c#L1723), [tty-features.c](https://github.com/tmux/tmux/blob/3.8a/tty-features.c#L612)) [source]; the one-line run above confirms it with the simulated reply [run]. It still matters for a terminal tmux cannot identify.
- `Ctrl+J`, and `\` then Enter, insert a newline with no setup [docs: [terminal config](https://code.claude.com/docs/en/terminal-config#enter-multiline-prompts)].
- `Ctrl+B` (background a task) is tmux's default prefix, so it takes two presses [docs: [interactive mode](https://code.claude.com/docs/en/interactive-mode)]. This depends on the prefix chosen in [#70](https://github.com/Craftworks/dotfiles/issues/70).

## Notifications and hooks

Claude Code notifies only when you seem to be away: about 6 seconds after a permission prompt with no keystroke, and about 60 seconds after finishing [docs: [Notification hook](https://code.claude.com/docs/en/hooks#notification)].

What reached the outer terminal [run]:

| Setup | Claude's window on screen | Claude's window hidden |
|---|---|---|
| Default channel, no `allow-passthrough` | nothing (Claude Code writes no notification at all) | nothing |
| Default channel, `allow-passthrough on` | OSC 9 notification | nothing (tmux drops it) |
| Default channel, `allow-passthrough all` | OSC 9 notification | OSC 9 notification |
| `preferredNotifChannel: "terminal_bell"`, empty config | bell | bell, and tmux flags the window |

- The on-screen case with `all` was not run separately; `all` only widens `on`.
- `all` needs tmux 3.4 [docs: [tmux setup for notifications](https://code.claude.com/docs/en/hooks#get-terminal-notifications-inside-tmux-or-gnu-screen)]. `allow-passthrough` applies to every program in the pane, not only Claude Code [docs].
- iTerm2 shows an alert only after **Settings > Profiles > Terminal > Notification Center Alerts**, with "Send escape sequence-generated alerts" enabled under Filter Alerts [docs].
- The `Notification` hook fired with `permission_prompt` and `idle_prompt` whether or not anything reached the terminal, so it is the dependable route for a hidden window [run].
- A hook has no controlling terminal. To emit a bell or notification it returns [`terminalSequence`](https://code.claude.com/docs/en/hooks#emit-terminal-notifications), which needs the same tmux setup [docs, not tested].
- The bug where notifications were not sent inside tmux on the default setting was fixed in 2.1.326 ([changelog](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md)).

## Truecolor

- Inside tmux Claude Code wrote only 256-colour codes, although tmux 3.8a sets `COLORTERM=truecolor` in the pane ([environ.c](https://github.com/tmux/tmux/blob/3.8a/environ.c#L267)). With `CLAUDE_CODE_TMUX_TRUECOLOR=1` it wrote 24-bit codes and tmux passed them to the outer terminal [run].
- The limit is deliberate, keyed on tmux being present rather than on what tmux can do ([maintainer comment on claude-code#35148](https://github.com/anthropics/claude-code/issues/35148#issuecomment-5348006275)). A custom status line is affected too ([claude-code#81594](https://github.com/anthropics/claude-code/issues/81594), open).
- The [variable's documentation](https://code.claude.com/docs/en/env-vars) also asks for `terminal-overrides ',*:Tc'`. That was not needed here: tmux had already given the simulated iTerm2 the `RGB` feature [run]. It is needed for a terminal tmux cannot identify.
- Set in the shell environment for the test. Setting it through `env` in `settings.json` was not tried.

## Passthrough

Claude Code wraps some sequences in tmux's passthrough envelope: notifications, a copy of the clipboard sequence, and images [run for the first two; docs for images]. Without `allow-passthrough on`, tmux discards them ([input.c](https://github.com/tmux/tmux/blob/3.8a/input.c#L2620)). Images also need `focus-events on` [docs].

## Clipboard

`/copy` results [run]:

| Case | Claude Code says | tmux paste buffer | Sent on to the outer terminal |
|---|---|---|---|
| Local, empty config | "Copied to clipboard" (ran `pbcopy`) | filled | OSC 52, by tmux |
| Simulated SSH, empty config | "Copied to tmux buffer" | filled | OSC 52, by tmux |
| Simulated SSH, passthrough on | "Copied to tmux buffer" | filled | OSC 52 twice (tmux and passthrough) |

- So OSC 52 went out over the simulated SSH session with no clipboard setting in tmux (`set-clipboard` at its default, `external`).
- iTerm2 ignores OSC 52 until **Settings > General > Selection > Applications in terminal may access clipboard** is on [docs: [troubleshooting](https://code.claude.com/docs/en/troubleshooting)]. `/terminal-setup` in iTerm2 turns it on [docs].
- Copy by mouse selection was not tested; the [docs](https://code.claude.com/docs/en/fullscreen#keep-native-text-selection) describe the same routes. To make iTerm2's own selection instead, hold Option while dragging [docs].

## Scrolling and redraw

- New installs usually start in the [fullscreen renderer](https://code.claude.com/docs/en/fullscreen#fullscreen-by-default), which keeps the conversation on the alternate screen. tmux copy mode then sees only the visible part. `Ctrl+O` then `/` searches, and `Ctrl+O` then `[` writes the conversation into scrollback [docs].
- The wheel does not depend on `set -g mouse on`: tmux forwarded Claude's mouse request with the mouse option off [run; also the 2.1.326 changelog]. `mouse on` is needed to scroll Claude while another pane is active [docs].
- With `/tui default` (classic renderer) history goes to tmux, which keeps 2000 lines per pane by default ([options-table.c](https://github.com/tmux/tmux/blob/3.8a/options-table.c)). Open reports of lost lines in classic mode under tmux: [#116492](https://github.com/anthropics/claude-code/issues/116492), [#103987](https://github.com/anthropics/claude-code/issues/103987).
- Flicker: tmux 3.7 and later answer the synchronized-output query, and Claude Code's debug log under 3.8a showed `synchronizedOutput=yes` [run]. Through 3.6 expect more flicker [docs]. Flicker itself was not measured.
- Claude Code turns its scroll-region optimisation off inside tmux (debug log) [run]; see [#98349](https://github.com/anthropics/claude-code/issues/98349).
- Still open: [screen corruption in tmux](https://github.com/anthropics/claude-code/issues/29937). Not reproduced or looked for here.

## Other differences inside tmux

- **Tab title**: Claude Code sets the pane title, but tmux passes no title to iTerm2 by default. With `set -g set-titles on` and `set -g set-titles-string '#{pane_title}'` it arrived [run].
- **Progress bar** (OSC 9;4): written when run directly, not written in any tmux run [run]. The 2.1.78 changelog says passthrough carries it; that was not what 2.1.348 did here.
- **Program status** (OSC 7501, the working/waiting indicator): tmux does not answer the query, so none is reported [run; [docs](https://code.claude.com/docs/en/terminal-config#see-session-status-in-your-terminal)]. iTerm2's optional [Claude Code integration](https://iterm2.com/documentation-session-status.html) uses hooks for this inside tmux [docs].
- **Links**: Claude Code wrote OSC 8 links for a URL, an issue reference and a Markdown link to a relative path (the link target was the bare path), and tmux 3.8a forwarded them [run]. Clicking and opening files belongs to [#64](https://github.com/Craftworks/dotfiles/issues/64).
- **Focus**: with `focus-events off`, tmux did not ask the outer terminal for focus reports [run], so Claude Code cannot learn that it lost focus. The [session recap](https://code.claude.com/docs/en/interactive-mode#session-recap) depends on that [docs]. One open report says the redraw on focus-out counts as pane activity ([#72067](https://github.com/anthropics/claude-code/issues/72067)).
- **Agent teams**: teammates stay in-process by default; with `teammateMode: "auto"` they open as tmux panes [docs: [settings](https://code.claude.com/docs/en/settings-reference#teammatemode)].

## iTerm2 `tmux -CC`

The test acted as the control-mode client. What iTerm2 does with the output is from its source.

### Claude Code does not detect control mode

The docs say fullscreen rendering is [incompatible with `-CC`](https://code.claude.com/docs/en/fullscreen#use-with-tmux) (dead mouse wheel, double-click can corrupt the terminal) and that Claude Code starts in the classic renderer there. With a default setup it did not [run]:

| Pane environment under `-CC` | Renderer |
|---|---|
| As tmux sets it (`TERM_PROGRAM=tmux`, `TERM=tmux-256color`) | fullscreen |
| Same, with `tui: "fullscreen"` saved | fullscreen |
| Only `TERM_PROGRAM=iTerm.app` forced | fullscreen |
| Only `TERM=xterm-256color` forced | fullscreen |
| Both forced | classic ("tmux -CC (iTerm2 integration mode) detected") |
| `CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN=1` | classic |

tmux has set `TERM_PROGRAM=tmux` in panes since 3.2 ([environ.c](https://github.com/tmux/tmux/blob/3.8a/environ.c#L267)), which would explain it; Claude Code's detection code is not public, so the cause is inferred from the table. No matching upstream issue turned up in a short search. **Until it is fixed, set `CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN=1` for `-CC` sessions.** The variable also turns fullscreen off everywhere else it is set.

### Notifications

With the default channel nothing was sent, with or without `allow-passthrough`, because tmux does not know which terminal is behind a control client [run]. Setting `preferredNotifChannel` to `"iterm2"` produced a wrapped OSC 9 that reached the control client even without `allow-passthrough`, and `"terminal_bell"` produced a bell [run]. iTerm2 unwraps the envelope itself ([VT100Parser.m](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/VT100/VT100Parser.m#L322)) [source].

### Keys, colour, other

- Shift+Enter worked with an empty config when the test sent the bytes through `send-keys -H` [run]. iTerm2 sends keys as tmux commands ([TmuxGateway.m](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/tmux/TmuxGateway.m#L1221)) [source].
- Still keep `extended-keys on`. After a reattach iTerm2 restores each pane's key mode from tmux ([TmuxStateParser.m](https://github.com/gnachman/iTerm2/blob/v3.7.10/sources/tmux/TmuxStateParser.m#L46), tmux 3.5+), and tmux records it only with that option: `pane_key_mode` was `VT10x` without it and `Ext 2` with it [run; the effect on reattach is inferred].
- Colour is limited to 256 as in plain tmux [run].
- iTerm2 can [pause a pane](https://iterm2.com/documentation-preferences-general.html) that falls behind, and output may be lost. [`CLAUDE_CODE_NONBLOCKING_STDOUT=1`](https://code.claude.com/docs/en/env-vars) keeps Claude Code from freezing on a paused pane [docs].
- Older reports, closed as not planned: control keys shown as `0x1` ([#50995](https://github.com/anthropics/claude-code/issues/50995); iTerm2 3.7.10 sends these as literal bytes [source]) and teammate spawning failing on pane count ([#24261](https://github.com/anthropics/claude-code/issues/24261)).

## Older tmux on servers

Only tmux 3.8a was run. Distribution versions are in the [availability research](https://github.com/Craftworks/dotfiles/blob/research/tmux-lazygit-availability/docs/research/tmux-lazygit-availability.md) (for example Ubuntu 22.04 has 3.2a, 24.04 has 3.4, Debian 13 has 3.5a, Amazon Linux 2 has 1.8).

| tmux older than | What is missing or different |
|---|---|
| 3.3 | No `allow-passthrough` option; set `preferredNotifChannel` to `"iterm2"` [docs: [terminal config](https://code.claude.com/docs/en/terminal-config#configure-tmux)] |
| 3.4 | No OSC 8 links and no `allow-passthrough all` |
| 3.5 | Older extended-keys implementation; `escape-time` defaults to 500 ms, which delays a lone Esc (`set -sg escape-time 10` fixes it) |
| 3.7 | No synchronized output |

Sources: [tmux CHANGES](https://github.com/tmux/tmux/blob/3.8a/CHANGES) and `options-table.c` at each tag [source].

A simulated remote pane (SSH variables set, local terminal variables removed) still identified iTerm2 through tmux: notifications arrived with passthrough on, and `/copy` produced OSC 52 [run]. No real SSH connection or Linux server was used.

## Not verified

- Anything on iTerm2's side: the alerts, the clipboard write, Shift+Enter as iTerm2 encodes it, and how `-CC` renders.
- Behaviour with feature flags fetched from Anthropic, which may differ.
- Mouse selection, image paste, window resizing, long-session redraw.
- Linux, real SSH, and any tmux other than 3.8a.
