# Neovim file explorer candidates

Research for [#46](https://github.com/Craftworks/dotfiles/issues/46), part of [#44](https://github.com/Craftworks/dotfiles/issues/44). Checked on 2026-12-16. This branch is throwaway and is not meant to be merged.

## Method and limits

- Sources: each plugin's repository at the commit listed under [Snapshot](#snapshot), GitHub metadata, and the Neovim runtime at the `v0.12.6` and `v0.13.0` tags.
- **Nothing was run.** Startup time, on-screen width, rendering in iTerm2, Terminal.app and Neovide, and actual behaviour on the pinned Neovim are **not verified**. Statements about behaviour come from documentation and source code. The prototype ticket has to check them.

## Short answer

- Only tree explorers meet "git marks" plus "expand and collapse directories": **nvim-tree.lua**, **neo-tree.nvim**, the **snacks.nvim explorer**, and **fern.vim** with add-ons.
- **oil.nvim** and **mini.files** are not trees and have no built-in git status. **netrw** has a tree style but no git status and no icons.
- Shortlist to try: **nvim-tree.lua** (recommended first), **neo-tree.nvim**, **snacks.nvim explorer**.
- All candidates declare a minimum Neovim version below the pinned `v0.12.6`.

## Requirement matrix

| Candidate | Git marks | Expand / collapse | Open into editor window by keyboard | Declared minimum | Required extras |
|---|---|---|---|---|---|
| nvim-tree.lua | built in, on by default | yes | `<CR>` / `o`; letter prompt if several windows | Neovim 0.10 | none |
| neo-tree.nvim | built in, on by default | yes | `<CR>`; uses the previous window | Neovim 0.8 | plenary.nvim, nui.nvim |
| snacks explorer | built in, on by default | yes | `<CR>` / `l`; `<S-CR>` picks a window | Neovim 0.9.4 | none for the tree; `fd` for its search |
| fern.vim | add-on plugin | yes (`l` / `h`) | `<CR>` / `e`; `s` picks a window | Neovim 0.4.4 | 3 add-on repos for git and icons; git 2.25 |
| oil.nvim | third-party add-on | **no** | `<CR>` | Neovim 0.10 | none |
| mini.files | **no** (write your own) | **no** (column view) | `l` | Neovim 0.10 | none |
| netrw | **no** | yes (tree style) | `<CR>` with `g:netrw_browse_split=4` | built in | none |

"Icon provider" plugins (nvim-web-devicons or mini.icons) are optional extras for the Lua candidates.

## Candidates

### nvim-tree.lua

- **Requirements**: Neovim >= 0.10; "at least `n - 0.1` stable" is guaranteed ([README][nt-req]). With 0.13.0 as current stable this still covers 0.12, but CI checks run on `stable` and `nightly` only ([ci.yml][nt-ci]), so 0.12.6 is not exercised there.
- **Git**: on by default, shown on files and directories (`show_on_dirs`, `show_on_open_dirs`). Marks can sit `before`, `after`, in the `signcolumn`, or `right_align`. `git` calls time out after 400 ms and git integration is disabled after 5 timeouts ([help][nt-git]). `[c` / `]c` jump between changes.
- **Keys** ([default mappings][nt-maps]): `<CR>` / `o` open or toggle, `<BS>` close directory, `W` collapse all, `E` expand all, `q` close.
- **Width**: default 30 on the left. Accepts a column count, a percentage, or a `{min, max, padding}` table that fits the longest line ([help][nt-width]). Also a floating mode ([help][nt-float]) and `actions.open_file.quit_on_open`. `signcolumn` (default `yes`) can be turned off.
- **Defaults to note**: dotfiles shown, git-ignored files hidden (`I` toggles). A window picker prompts for a letter when more than one editor window could take the file ([help][nt-picker]). The buffer-local `<C-k>` (info popup) shadows this repo's `<C-k><C-k>` map inside the tree.
- **netrw**: disabling it is "strongly recommended" and done at the top of the config ([help][nt-netrw]).
- **Dependencies**: none required; nvim-web-devicons optional.
- **Startup**: the `plugin/` file registers commands; `setup()` must be called and loads the core modules at startup ([source][nt-setup]). Not measured.
- **Maintenance**: 6 releases in 12 months (latest v1.20.0, 2026-11-27), 31 commits in 90 days. The README says the plugin is stable and new major features will not be added ([README][nt-roadmap]).
- **Releases / tags**: release-please; moving `vN` and `vN.M` tags besides exact ones ([README][nt-tags]).
- **Without a Nerd Font**: most git glyphs are plain Unicode (`✗ ✓ ★ ➜ ◌`), but folder, arrow, file, deleted and unmerged glyphs are Nerd Font code points and need overriding or hiding ([defaults][nt-defaults]).

### neo-tree.nvim

- **Requirements**: Neovim 0.8+ ([README][neo-req]); CI includes 0.12.0 ([ci.yml][neo-ci]).
- **Git**: on by default. Markers to the right of names, and highlight colours on files and directories ([help][neo-git]).
- **Keys** ([defaults][neo-cr]): `<CR>` opens or toggles, `C` closes a node, `z` closes all, `q` closes, `?` lists keys.
- **Window choice**: opens in the previously used window, skipping terminal, quickfix and similar ([source][neo-win]).
- **Width**: default 40 on the left; a number, percentage or function; `auto_expand_width` (off) only widens. Positions include `float` and `current` ([defaults][neo-pos]). Extra columns (size, dates) appear only in wide windows.
- **Defaults to note**: dotfiles and git-ignored files hidden ([defaults][neo-hide]); `close_if_last_window` is off but available ([defaults][neo-last]).
- **Dependencies**: plenary.nvim and nui.nvim are required. **plenary.nvim declares itself no longer actively maintained and to be archived** ([README][plenary]). neo-tree tracks this in [#2014](https://github.com/nvim-neo-tree/neo-tree.nvim/issues/2014); the removal PR [#2054](https://github.com/nvim-neo-tree/neo-tree.nvim/pull/2054) is still a draft.
- **Startup**: the `plugin/` file registers `:Neotree` and autocommands and requires the main modules later ([source][neo-plugin]). `setup()` is optional. Not measured.
- **Maintenance**: 4 releases in 12 months (latest 3.42.0, 2026-09-01), 17 commits in 90 days.
- **Releases / tags**: README installs from the `v3.x` branch and promises breaking changes only on a new branch ([README][neo-branch]).
- **Without a Nerd Font**: "default symbols will require a nerd font" ([help][neo-font]); folder, expander and most git symbols are configurable.

### snacks.nvim explorer

- **Requirements**: Neovim >= 0.9.4 ([README][sn-req]).
- **What it is**: "a picker in disguise" ([docs][sn-doc]), one module of a large plugin collection. Only enabled modules load.
- **Git**: on by default, right-aligned marks, directories show the aggregate state, `]g` / `[g` jump ([docs][sn-gitdoc]).
- **Keys** ([docs][sn-nav]): `<CR>` / `l` open or toggle, `h` close directory, `Z` close all.
- **Width**: the sidebar layout is `width = 40` **and** `min_width = 40`, so both must be lowered ([layout][sn-layout]). It also has a bordered input line above the list, which costs rows. Other layouts, including floating, are available.
- **Defaults to note**: hidden and ignored files are off (`H` / `I` toggle). In the list window `<C-n>`, `<C-p>` and `<C-k>` move the cursor ([defaults][sn-keys]), shadowing this repo's tab and search-highlight maps there.
- **Dependencies**: none required for browsing. Searching inside the explorer runs `fd` ([source][sn-fd]), which macOS does not ship.
- **Startup**: `setup()` is required; it registers autocommands and loads modules on events. Not measured.
- **Maintenance**: 2 releases in 12 months (v2.31.0 2026-03-20, v2.32.0 2026-12-08), 5 commits in 90 days.
- **Releases / tags**: release-please, semver tags.
- **Without a Nerd Font**: file and folder icons are Nerd Font glyphs and can be disabled or replaced; several git glyphs also need overriding ([defaults][sn-icons]).

### fern.vim

- **Requirements**: Vim 8.2.5136+ or Neovim 0.4.4+, pure Vim script, no dependencies ([README][fern-req]).
- **Git and icons**: separate repos: [fern-git-status.vim][fern-git] (git 2.25+, last commit 2021-07-15), [fern-renderer-nerdfont.vim][fern-render] (last pushed 2024-07) and [nerdfont.vim][nerdfont].
- **Keys**: `<CR>` on a directory **enters** it instead of expanding ([source][fern-enter]); `l` expands and `h` collapses. An Enter that expands folders needs remapping.
- **Width**: drawer mode, default 30, `-width=` ([help][fern-width]). The last-window case is handled: by default fern quits when only the drawer is left.
- **Startup**: the `plugin/` file defines commands and autocommands; the rest is autoloaded. Not measured.
- **Maintenance**: 4 patch releases in 12 months (latest v1.59.3, 2026-10-05), 2 commits in 90 days.
- **Without a Nerd Font**: best of the group; the default renderer is ASCII ([help][fern-ascii]) and git badges are letters.

### oil.nvim

- Edits one directory as a buffer. It **cannot show a tree**, by design ([README][oil-tree]).
- No built-in git status; third-party add-ons exist, for example [oil-git-status.nvim][oil-git] (needs two sign columns).
- Neovim 0.10+ ([README][oil-req]). 1 release in 12 months (v2.16.0); a v3.0.0 release PR that drops 0.8 and 0.9 is open ([#755](https://github.com/stevearc/oil.nvim/pull/755)).

### mini.files

- Column (Miller) view in floating windows, **not a tree**, and no git or diagnostic information out of the box ([help][mini-compare]). `User` events allow adding marks by hand.
- Default widths are 50 focused and 15 unfocused ([help][mini-width]). Floating, so no permanent width.
- Part of mini.nvim (Neovim 0.10+), also published standalone. Very active as a library.

### netrw

- Tree style via `g:netrw_liststyle=3`, sidebar via `:Lexplore`, open into the previous window via `g:netrw_browse_split=4` ([help][netrw-help]).
- No git marks and no file icons. No dependencies, no extra startup cost on 0.12, ASCII only.
- On 0.13 directory editing moves to the built-in `dir` plugin ([news][news013]).

## Narrow display

Every tree candidate can be narrowed by setting a width. Two other ways cost no permanent width, and both are worth trying in the prototype:

1. A toggle key plus close-on-open (the tree is visible only while choosing).
2. A floating window.

nvim-tree can fit the width to the longest entry, within a minimum and maximum; neo-tree's `auto_expand_width` is documented as widening only. Columns actually used per row were not measured.

## Fit with this repo

- **Profiles**: all candidates install through vim-plug inside the `local` / `server` block of `nvim/init.vim`; `portable` is unaffected.
- **Lua configuration**: `CONTRACTS.md` requires `init.vim` to load under Vim 8.0. Putting `setup()` in a separate file, sourced only when plugins are ready (as `neovide.vim` is for Neovide), avoids Lua in `init.vim`.
- **Window closing**: `neovide.vim` quits on ⌘W only when `winnr('$') == 1`. With a sidebar open, closing the last file window leaves the tree alone on screen, as does `:q` unless the plugin handles it.
- **Neovide and fonts**: Neovide 0.17.4 embeds FiraCode Nerd Font and appends it to the font fallback list ([loader][nv-font], [fallback][nv-fallback]). Icons should therefore appear in Neovide without installing a font. iTerm2 and Terminal.app need the font set in the terminal.
- **Terminal.app colours**: Neovim enables `termguicolors` when it detects 24-bit support ([help][tgc]). Whether Terminal.app qualifies depends on the macOS version (not verified). Without it, highlights defined with GUI colours only, such as some neo-tree git highlights ([source][neo-hl]), may show no colour.
- **Version pinning**: `init.vim` lists plugins without a tag or commit today. Whether the explorer should be pinned is open.
- **A future Neovim bump**: 0.13 opens directories with its own `dir` plugin ([source][dir013]). oil.nvim ([source][oil-dir]) and mini.files ([source][mini-dir]) disable it explicitly. nvim-tree, neo-tree and snacks clear the `FileExplorer` group, which `dir.lua` also resets, but I found no explicit handling of the `nvim.dir` group in them. Check `nvim <directory>` when bumping.

## Shortlist and recommendation

This is a suggestion for the prototype, not the decision.

1. **nvim-tree.lua** (try first): no required dependencies, git marks on directories too, git mark placement and width are very adjustable (including fit-to-content), `<CR>` both expands folders and opens files, and it had the most releases of the explorers here in the last 12 months. Watch: netrw must be disabled, the window-letter prompt, `<C-k>`.
2. **neo-tree.nvim**: the fullest sidebar, opens into the previous window without prompting, has a last-window option. Watch: two dependencies, one of them (plenary) being retired; wider default; more Nerd Font symbols to replace if the font is missing.
3. **snacks.nvim explorer**: one repo, sidebar with git marks and fuzzy filtering. Watch: 40-column minimum by default, `fd` for search, key shadowing, a slower release pace, and a large collection for one feature.

Left out: oil.nvim, mini.files (no tree, no built-in git), netrw (no git marks), fern.vim (needs four repos, the git add-on has not changed since 2021, `<CR>` does not expand).

## Snapshot

| Repository | Commit | Latest release or tag | Open issues and PRs |
|---|---|---|---|
| nvim-tree/nvim-tree.lua | `017a2e4` (2026-12-16) | v1.20.0 | 110 |
| nvim-neo-tree/neo-tree.nvim | `0375b1b` (2026-12-14) | 3.42.0 | 179 |
| folke/snacks.nvim | `c3c86b1` (2026-12-11) | v2.32.0 | 184 |
| lambdalisue/vim-fern | `eaf8395` (2026-10-06) | v1.59.3 | 25 |
| stevearc/oil.nvim | `4111fbe` (2026-12-13) | v2.16.0 | 171 |
| nvim-mini/mini.nvim | `4038466` (2026-12-15) | v0.18.0 | 40 |
| nvim-mini/mini.files | `bf67139` (2026-11-27) | tag v0.18.0 | (tracked in mini.nvim) |

All are MIT or Apache-2.0 except nvim-tree.lua, which is GPL-3.0 or later ([LICENSE][nt-license]). None is archived.

[nt-req]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/README.md#L56
[nt-ci]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/.github/workflows/ci.yml
[nt-git]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L1507
[nt-maps]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L393
[nt-width]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L1139
[nt-float]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L1176
[nt-picker]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L1771
[nt-netrw]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L862
[nt-setup]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/lua/nvim-tree.lua#L11-L17
[nt-roadmap]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/README.md#L207
[nt-tags]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/README.md#L64
[nt-defaults]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/doc/nvim-tree-lua.txt#L1978
[nt-license]: https://github.com/nvim-tree/nvim-tree.lua/blob/017a2e4/LICENSE
[neo-req]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/README.md#L68-L75
[neo-ci]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/.github/workflows/ci.yml
[neo-git]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/doc/neo-tree.txt#L1320-L1332
[neo-cr]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/defaults.lua#L440
[neo-win]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/utils/init.lua#L692
[neo-pos]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/defaults.lua#L396
[neo-hide]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/defaults.lua#L569
[neo-last]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/defaults.lua#L18
[neo-plugin]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/plugin/neo-tree.lua
[neo-branch]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/README.md#L118
[neo-font]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/doc/neo-tree.txt#L1332
[neo-hl]: https://github.com/nvim-neo-tree/neo-tree.nvim/blob/0375b1b/lua/neo-tree/ui/highlights.lua#L307-L313
[plenary]: https://github.com/nvim-lua/plenary.nvim/blob/74b06c6/README.md#L5-L11
[sn-req]: https://github.com/folke/snacks.nvim/blob/c3c86b1/README.md#L48
[sn-doc]: https://github.com/folke/snacks.nvim/blob/c3c86b1/docs/explorer.md#L3
[sn-gitdoc]: https://github.com/folke/snacks.nvim/blob/c3c86b1/docs/explorer.md#L107
[sn-nav]: https://github.com/folke/snacks.nvim/blob/c3c86b1/docs/explorer.md#L90
[sn-layout]: https://github.com/folke/snacks.nvim/blob/c3c86b1/lua/snacks/picker/config/layouts.lua#L22-L42
[sn-keys]: https://github.com/folke/snacks.nvim/blob/c3c86b1/lua/snacks/picker/config/defaults.lua#L306-L308
[sn-fd]: https://github.com/folke/snacks.nvim/blob/c3c86b1/lua/snacks/picker/source/explorer.lua#L268-L280
[sn-icons]: https://github.com/folke/snacks.nvim/blob/c3c86b1/lua/snacks/picker/config/defaults.lua#L347-L385
[fern-req]: https://github.com/lambdalisue/vim-fern/blob/eaf8395/README.md
[fern-git]: https://github.com/lambdalisue/vim-fern-git-status/blob/1513363/README.md
[fern-render]: https://github.com/lambdalisue/vim-fern-renderer-nerdfont/blob/325629c/README.md
[nerdfont]: https://github.com/lambdalisue/vim-nerdfont/blob/3a28b3f/README.md
[fern-enter]: https://github.com/lambdalisue/vim-fern/blob/eaf8395/autoload/fern/mapping/open.vim#L49-L50
[fern-width]: https://github.com/lambdalisue/vim-fern/blob/eaf8395/doc/fern.txt#L541
[fern-ascii]: https://github.com/lambdalisue/vim-fern/blob/eaf8395/doc/fern.txt#L278-L288
[oil-tree]: https://github.com/stevearc/oil.nvim/blob/4111fbe/README.md#L445
[oil-git]: https://github.com/refractalize/oil-git-status.nvim/blob/a3e2ccb/README.md
[oil-req]: https://github.com/stevearc/oil.nvim/blob/4111fbe/README.md#L23
[oil-dir]: https://github.com/stevearc/oil.nvim/blob/4111fbe/lua/oil/init.lua#L1212-L1224
[mini-compare]: https://github.com/nvim-mini/mini.nvim/blob/4038466/doc/mini-files.txt#L35
[mini-width]: https://github.com/nvim-mini/mini.nvim/blob/4038466/doc/mini-files.txt#L630
[mini-dir]: https://github.com/nvim-mini/mini.nvim/blob/4038466/lua/mini/files.lua#L1372-L1377
[netrw-help]: https://github.com/neovim/neovim/blob/v0.12.6/runtime/pack/dist/opt/netrw/doc/netrw.txt#L2412
[news013]: https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/news.txt#L575
[dir013]: https://github.com/neovim/neovim/blob/v0.13.0/runtime/plugin/dir.lua#L50
[tgc]: https://github.com/neovim/neovim/blob/v0.12.6/runtime/doc/options.txt#L6805
[nv-font]: https://github.com/neovide/neovide/blob/0.17.4/src/renderer/fonts/font_loader.rs#L22
[nv-fallback]: https://github.com/neovide/neovide/blob/0.17.4/src/renderer/fonts/caching_shaper.rs#L312-L317
