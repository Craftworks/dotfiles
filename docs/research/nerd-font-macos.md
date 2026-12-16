# Nerd Font rendering and font candidates on macOS

Research for [#48](https://github.com/Craftworks/dotfiles/issues/48), checked on 2026-12-16. It does not choose a font.

Every claim is tagged by how it was established:

- **[doc]** stated by the project's documentation or release data
- **[src]** read in the project's source code
- **[probe]** measured on a Mac (macOS 15.7.7, Apple silicon) with a small CoreText program; nothing was installed
- **[check]** still needs a look in a real terminal (listed at the end)
- **[inference]** my reasoning from the above

## Short answer

| Terminal | Symbols Only as a fallback | How the font is selected | Can a script set it safely? |
|---|---|---|---|
| iTerm2 | Not expected automatically. Works through "Special Exceptions" (map icon ranges to the symbols font), or use a patched text font | Per profile | Yes for adding a profile (Dynamic Profile JSON). Making it the default is a separate step |
| Terminal.app | Very likely not: there is no fallback setting and macOS does not fall back for these code points. A patched text font is needed | One font per profile | Possible with AppleScript, but it needs Automation consent. Editing the plist is not safe |
| Neovide | Yes, when listed in `guifont` as a fallback | `guifont`, or `config.toml` | Yes. `guifont` is already set by the repo's `nvim/neovide.vim` |

## How macOS finds a glyph

Nerd Font icons live in the Private Use Area (PUA: U+E000–U+F8FF and U+F0000 upwards). The Nerd Fonts README describes fallback to a `SymbolsOnly` font as something "most systems" do, and adds that "scaling and placement of the fallback symbols can be hit or miss"; the fallback configuration it ships is for fontconfig (Linux) [doc: [README, option 7](https://github.com/ryanoasis/nerd-fonts#option-7-font-fallback)].

On macOS, CoreText's default fallback did **not** reach a symbols font [probe]:

- From Menlo, Monaco and Courier, U+E0A0, U+E5FF, U+E702, U+F07B and U+F024B all resolved to `LastResort` (the missing-glyph font).
- This stayed so after registering Symbols Only for the test process. The registration worked: with an explicit cascade list naming the font, the same code points resolved to it.
- Control: some fonts shipped with macOS do contain U+F07B (Wingdings, Webdings), and fallback from Monaco still returned `LastResort`. So fallback does not search installed fonts for PUA code points.
- Japanese text is different: U+3042 fell back from Menlo to Hiragino Sans.

Limit: the probe did not test a font installed in `~/Library/Fonts`. The control makes a different result unlikely [inference].

So an app shows icons from an icons-only font only if the app itself names that font.

## iTerm2

(Source read at [`cd0e205`](https://github.com/gnachman/iTerm2/tree/cd0e2058186d69b6610a6d1ff12df170f5c90bd0); the app checked here is 3.7.10.)

- A profile has one text font and, optionally, a non-ASCII font that draws all non-ASCII text [doc: [Profiles > Text](https://iterm2.com/documentation-preferences-profiles-text.html); src: [`FontTable.swift`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/sources/Fonts/FontTable.swift#L451)].
- With the non-ASCII font enabled, **Special Exceptions** map code point ranges to other fonts [doc: same page].
- A search of the source found no PUA fallback of iTerm2's own [src].
- "Install Nerd Font Bundle" in Special Exceptions writes a preset that maps the icon ranges to the font with PostScript name `SymbolsNF` [doc: same page; src: [`nerd.itse`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/OtherResources/nerd.itse), [`NerdFontInstaller.swift`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/sources/Settings/NerdFontInstaller.swift)].
  - `SymbolsNF` is the non-Mono font of the current Symbols Only release [probe]. If it is already installed, the button downloads nothing; otherwise iTerm2 asks, then downloads its own bundle [src].
  - The preset misses 216 of the 10,624 non-ASCII code points in the current Symbols font (newer icons) [probe]. A hand-written config can cover whole PUA ranges instead.

Three ways to get icons:

1. Text font = a patched Nerd Font.
2. Keep the text font; enable the non-ASCII font, set it to the same font as the text font (so other non-ASCII text looks as before), and add Special Exceptions for U+E000–U+F8FF and U+F0000 upwards pointing at the symbols font.
3. Set the non-ASCII font to the symbols font. Not advisable: every other non-ASCII character would then depend on fallback [inference].

### Setting it by script

- A JSON file in `~/Library/Application Support/iTerm2/DynamicProfiles` adds a profile; iTerm2 reloads the folder while running, and one malformed file stops all files there from being processed [doc: [Dynamic Profiles](https://iterm2.com/documentation-dynamic-profiles.html)]. No existing preference file is edited.
- `Guid` and `Name` are required. Unspecified settings come from a parent profile, by default the default profile [doc: same page]. Give an explicit parent if the new profile is to become the default.
- Font keys are `Normal Font`, `Non Ascii Font`, `Use Non-ASCII Font` and `Special Font Config` (a JSON string) [src: [`ITAddressBookMgr.h`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/sources/Settings/Profiles/ITAddressBookMgr.h)]. A font value is `"PostScriptName size"` [src: [`NSFont+iTerm.m`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/sources/Categories/NSFont+iTerm.m)], so writing it also fixes the size.
- The default profile is the `Default Bookmark Guid` preference [src]. Choosing it in the UI is the safe way; writing it with `defaults` while iTerm2 runs was not tested [check].

## Terminal.app

- A profile has a single font; the Text settings offer no second font and no fallback list [doc: [Profiles > Text](https://support.apple.com/guide/terminal/change-profiles-text-settings-trmltxt/mac)]. (Apple Support rate-limited direct fetching, so the Apple Support pages here were read through search excerpts.)
- Given the CoreText result above, Symbols Only alone is not expected to show [inference; check]. The text font has to be a patched Nerd Font. Meslo LG is a modified Menlo [doc: [Meslo README](https://github.com/andreberg/Meslo-Font)], so its patched build changes the look least [inference].

### Setting it by script

- The scripting dictionary (`Terminal.sdef` inside the app) exposes `font name` and `font size` of a settings set, and the `default settings` and `startup settings` of the application [doc].
- An app that sends Apple events to another needs the user's consent (System Settings > Privacy & Security > Automation) [doc: [Allow apps to control other apps](https://support.apple.com/en-au/guide/mac-help/mchl07817563/mac)]. So running the installer from iTerm2 would raise a prompt, and it cannot be relied on unattended or over SSH [inference; check].
- In a `.terminal` profile the font is an archived `NSFont` object, not a name [doc: the profiles bundled with the app]. Editing the preferences with `defaults` or `plutil` is not advisable [inference]. Importing a `.terminal` file is a documented UI route [doc: [Import and export profiles](https://support.apple.com/guide/terminal/import-and-export-terminal-profiles-trml4299c696/mac)].

## Neovide

(Source read at the commit of the version pinned in `install-pins.env`.)

- `guifont` takes a comma-separated fallback list [doc: [configuration](https://neovide.dev/configuration.html)].
- Neovide tries the configured fonts, then a bundled Fira Code Nerd Font, then fonts already loaded, then a system lookup [src: [`caching_shaper.rs`](https://github.com/neovide/neovide/blob/4b197d0f9fedfb57506e48a5d98910ffd9e724c7/src/renderer/fonts/caching_shaper.rs#L296), [`font_loader.rs`](https://github.com/neovide/neovide/blob/4b197d0f9fedfb57506e48a5d98910ffd9e724c7/src/renderer/fonts/font_loader.rs#L129)].
- The bundled font is built from **Nerd Fonts 2.1.0**: 8,565 of the 10,610 PUA code points in the current Symbols font are not in it [probe]. That includes the whole U+F0000 block, which current plugin defaults use: nvim-web-devicons (59 of 343 glyphs), neo-tree (20 of 44), nvim-tree (2 of 17), mini.icons (286 of 387), counted in their sources at the time of checking [src].
- So Neovide shows some icons with nothing installed, but not all. Adding the symbols font to the list fixes that, e.g. `Menlo,Symbols Nerd Font Mono` in `nvim/neovide.vim`, which currently sets `Menlo`.
- A listed font that is not installed is skipped with a warning while another one loads [src: [`update_font_options`](https://github.com/neovide/neovide/blob/4b197d0f9fedfb57506e48a5d98910ffd9e724c7/src/renderer/fonts/caching_shaper.rs#L132)], so the change is harmless before the font is there. The file is shared with other OSes.

## Icon width

- PUA code points have East Asian Width "Ambiguous" [doc: [EastAsianWidth.txt](https://www.unicode.org/Public/UCD/latest/ucd/EastAsianWidth.txt)]. Keep Neovim's default `ambiwidth=single`, which the repo does not change.
- iTerm2's "Ambiguous characters are double-width" covers the PUA [src: [`iTermCharacterWidth.c`](https://github.com/gnachman/iTerm2/blob/cd0e2058186d69b6610a6d1ff12df170f5c90bd0/sources/CharacterSets/iTermCharacterWidth.c#L674)]. It is off by default; turning it on would disagree with Neovim. Terminal.app has the equivalent option "East Asian Ambiguous characters are wide" [doc: [Profiles > Advanced](https://support.apple.com/guide/terminal/change-profiles-advanced-settings-trmladvn/mac)]; its effect on PUA is untested [check].
- Patched fonts come as `Nerd Font Mono` (one cell), `Nerd Font` (icons about 1.5 cells) and `Nerd Font Propo` [doc: [FAQ](https://github.com/ryanoasis/nerd-fonts/wiki/FAQ-and-Troubleshooting#which-font)]. For a narrow explorer, Mono keeps icons inside their cell.
- "Mono" means something weaker for Symbols Only: its Mono glyphs are a full em wide (12 pt at 12 pt size, against a 7.2 pt Menlo cell) [probe]. Used as a fallback, an icon may overlap the following space or be scaled down, depending on the app [check].

## Colour in Terminal.app on macOS 15

- 24-bit colour arrived in Terminal with macOS 26 [doc: [WWDC25 Platforms State of the Union](https://developer.apple.com/videos/play/wwdc2025/102/), "Terminal has a fresh look with 24-bit color ... and support for Powerline fonts"]. On 15, expect 256 colours.
- Neovim turns `termguicolors` on only if `COLORTERM`, terminfo or a terminal query reports truecolor [src: [`defaults.lua`](https://github.com/neovim/neovim/blob/779c36969e31080503be2dfccbcc3f999e289606/runtime/lua/vim/_core/defaults.lua#L991)]. macOS 15's `xterm-256color` entry reports 256 colours and no truecolor capability [probe], so it should stay off [inference; check]. iTerm2 sets `COLORTERM=truecolor` [src], and Neovide is a GUI, so this concerns Terminal.app only.
- Consequences for an explorer:
  - Do not force `termguicolors`; the nvim-tree README suggests setting it, which would be wrong here [inference].
  - Highlights need 256-colour (`cterm`) values or links to groups that have them. The current colorscheme, molokai, defines them.
  - nvim-web-devicons sets `ctermfg` per icon, and nvim-tree links its git groups to standard groups [src].
  - Some neo-tree fallback groups set only `gui` colours (conflict, untracked, dimmed files), so they would be uncoloured [src: [`highlights.lua`](https://github.com/nvim-neo-tree/neo-tree.nvim/blob/main/lua/neo-tree/ui/highlights.lua)]. Git status letters and symbols still show.

## Font candidates

Versions are what was current on the check date. "Digest" means the GitHub release asset publishes a sha256.

### Icons only

| Font | Nerd Fonts | Licence | Download | Digest | Homebrew cask |
|---|---|---|---|---|---|
| Symbols Nerd Font (Mono and non-Mono) | 3.5.1 | Archive `LICENSE` is MIT; its README lists a licence per icon set (MIT, OFL 1.1, CC BY 4.0, Apache 2.0, and "unlicensed" for Font Logos) | `NerdFontsSymbolsOnly.tar.xz`, 2.4 MB | Yes, and `SHA-256.txt` | `font-symbols-only-nerd-font` |

### Patched Latin fonts (no Japanese glyphs)

From the same [Nerd Fonts release](https://github.com/ryanoasis/nerd-fonts/releases/latest), with digests and `SHA-256.txt`.

| Font | Licence of the base font | `.tar.xz` | Cask |
|---|---|---|---|
| Meslo LG (Menlo-like) | Apache 2.0 | 5.2 MB | `font-meslo-lg-nerd-font` |
| Hack | MIT and Bitstream Vera | 2.8 MB | `font-hack-nerd-font` |
| JetBrains Mono | OFL 1.1 | 7.3 MB | `font-jetbrains-mono-nerd-font` |

Licences: [license audit](https://github.com/ryanoasis/nerd-fonts/blob/-/license-audit.md).

### Fonts with Japanese glyphs and Nerd Font icons

All are under OFL 1.1 per their repositories.

| Font | Embedded Nerd Fonts | Zip | Digest | Cask |
|---|---|---|---|---|
| [PlemolJP NF](https://github.com/yuru7/PlemolJP) | 3.5.0 | 153 MB | Yes | `font-plemol-jp-nf` |
| [UDEV Gothic NF](https://github.com/yuru7/udev-gothic) | 3.3.0 | 61 MB | Yes | `font-udev-gothic-nf` |
| [Moralerspace](https://github.com/yuru7/moralerspace) (all variants include icons) | 3.4.0 | 102 MB | Yes | `font-moralerspace`, `-hw` |
| [HackGen NF](https://github.com/yuru7/HackGen) | 3.3.0 | 25 MB | No | `font-hackgen-nerd` |
| [Firge Nerd](https://github.com/yuru7/Firge) (icons in Console variants) | 3.0.2 | 16 MB | No | `font-firgenerd` |
| [Bizin Gothic NF](https://github.com/yuru7/bizin-gothic) | not stated | 14 MB | No | none found |
| [Explex NF](https://github.com/yuru7/Explex) | not stated | 21 MB | No | none found |
| [Cica](https://github.com/miiton/Cica) | not stated; released 2022, before Nerd Fonts 3.0, so 2.x | 23 MB | No | `font-cica` |

Embedded versions are from each project's release notes [doc].

- Cica predates the v3 code points, so current explorer icons would be missing [inference].
- A Japanese font is not needed for Japanese to display: it already falls back to Hiragino. It matters only if the maintainer wants Latin and Japanese designed together [inference].
- Widths differ between variants: half:full 1:2 or 3:5, and "Console"/`HW` variants [doc: project READMEs].

## Installing

- A font cask moves files into the installing user's `~/Library/Fonts` [doc: [Cask Cookbook](https://docs.brew.sh/Cask-Cookbook), [`--fontdir`](https://docs.brew.sh/Manpage)].
- Where a Homebrew prefix is shared between accounts, the cask can be listed as installed while the current user has no font file (seen on the Mac checked) [probe]. Homebrew does not support multi-user setups [doc: [FAQ](https://docs.brew.sh/FAQ)]. An installer should check for the font, not for the cask.
- A cask installs whatever version Homebrew currently has, while the repo's contract forbids following latest. Downloading a release asset and verifying a sha256 would match the existing pin pattern [inference].

## Still to check in a real terminal

Test line (zsh): `print '[][][][\U000F024B]abc'`. In Neovim: `:echo "[][][\U000f024b]"`.

1. **Terminal.app, Symbols Only installed, font left as is:** do the four icons show, or boxes / question marks?
2. **Terminal.app, a patched Mono font (e.g. Meslo):** icons show in one cell; line height and Japanese text look acceptable.
3. **iTerm2, Symbols Only installed, font left as is:** expected not to show.
4. **iTerm2, Special Exceptions (by hand, and via a Dynamic Profile JSON):** icons show; size and overlap with the next cell are acceptable, for both `SymbolsNFM` and `SymbolsNF`; accented letters and Japanese look as before.
5. **Neovide, `guifont` with `Symbols Nerd Font Mono` as fallback:** all icons including `U+F024B` show, and size is acceptable. Compare without it.
6. **Terminal.app on macOS 15, Neovim:** `:set termguicolors?` reports off; colours of the explorer (git states, folders, icons) are readable; no stray characters at startup.
7. **Ambiguous width:** note the current iTerm2 and Terminal.app settings; with the option on, confirm whether icon lines break.
8. **After installing:** whether running iTerm2, Terminal.app and Neovide see the new font without a restart.
9. **If the installer is to script Terminal.app:** which consent prompt appears when run from iTerm2 and from Terminal.app.

## Questions for the decision ticket

- If item 1 confirms no fallback: is changing Terminal.app's text font acceptable, or should Terminal.app go without icons?
- Should the installer change terminal settings at all, or only install the font and add an opt-in profile?
- Release asset with a pinned checksum, or Homebrew cask?
- What should the explorer show when the terminal has no Nerd Font, for example a `server` machine reached over SSH from Windows or Linux? (Icons are drawn with the client's font.)
