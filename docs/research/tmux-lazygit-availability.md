# tmux and lazygit availability on macOS and Linux

Research for [#66](https://github.com/Craftworks/dotfiles/issues/66), part of [#63](https://github.com/Craftworks/dotfiles/issues/63). Checked on 2026-12-16. It does not choose an install route ([#73](https://github.com/Craftworks/dotfiles/issues/73) does).

Nothing was installed or run. Package versions come from package indexes and repository metadata. The `v3.8a` static tmux archives were downloaded only to compare their sha256 and to read their binary headers.

## Short answer

- **Homebrew** has the latest of both (tmux 3.8a, lazygit 0.68.0), but cannot be told to install a chosen version.
- **Distribution packages** work for tmux but vary widely (1.8 to 3.8). lazygit is missing from Amazon Linux, Debian 12 and Ubuntu 24.04 and older.
- **Pinnable binaries** exist for both, on macOS and Linux, x86_64 and arm64: [tmux/tmux-builds](https://github.com/tmux/tmux-builds) and the [lazygit releases](https://github.com/jesseduffield/lazygit/releases). Each asset has a sha256.
- Popups need tmux 3.2, the passthrough switch 3.3, OSC 8 hyperlinks 3.4, and selectable extended-key formats 3.5.
- Three catches: the static tmux for macOS is built without the jemalloc workaround that upstream makes the macOS default; lazygit checks for updates unless configured not to; lazygit needs git 2.32 or later.

## Homebrew

| Formula | Version | Bottles (prebuilt) |
|---|---|---|
| [tmux](https://formulae.brew.sh/formula/tmux) | 3.8a | macOS arm64 (Sequoia, Tahoe, Golden Gate), Linux arm64 and x86_64 |
| [lazygit](https://formulae.brew.sh/formula/lazygit) | 0.68.0 | same |

- Neither formula has a versioned variant (`versioned_formulae` is empty in the [tmux](https://formulae.brew.sh/api/formula/tmux.json) and [lazygit](https://formulae.brew.sh/api/formula/lazygit.json) API data), so the version is whatever Homebrew currently ships.
- There are no Intel macOS bottles for these two. Homebrew lists Intel macOS as [Tier 3](https://docs.brew.sh/Support-Tiers).
- On Linux, Tier 1 requires glibc 2.39 or later and an Ubuntu release in standard support (or a Homebrew Docker image). With glibc 2.13 to 2.38, which includes Amazon Linux 2023 (2.34), it is [Tier 2](https://docs.brew.sh/Support-Tiers): Homebrew installs its own glibc.
- Homebrew on Linux installs to `/home/linuxbrew/.linuxbrew` and needs a compiler and development tools first ([requirements](https://docs.brew.sh/Homebrew-on-Linux)).

## Distribution packages

The git column matters because lazygit 0.68.0 refuses to start with [git older than 2.32.0](https://github.com/jesseduffield/lazygit/blob/v0.68.0/pkg/app/app.go).

| Distribution | tmux | lazygit | git |
|---|---|---|---|
| Amazon Linux 2023 | 3.6a (3.2a on older repository versions) | none | 2.50.1 |
| Amazon Linux 2 (end of support 2026-06-30) | 1.8 | none | 2.47.3 |
| Debian 13 trixie | 3.5a (backports 3.7c) | 0.50.0 | 2.47.3 |
| Debian 12 bookworm | 3.3a (backports 3.5a) | none | 2.39.5 |
| Debian 11 bullseye (LTS ended 2026-08-31) | 3.1c | none | 2.30.2, too old |
| Ubuntu 26.10 stonking | 3.7b | 0.57.0 (universe) | 2.55.0 |
| Ubuntu 26.04 LTS resolute | 3.6a | 0.57.0 (universe) | 2.53.0 |
| Ubuntu 24.04 LTS noble | 3.4 | none | 2.43.0 |
| Ubuntu 22.04 LTS jammy | 3.2a | none | 2.34.1 |
| Ubuntu 20.04 LTS focal | 3.0a | none | 2.25.1, too old |

Sources:

- **Debian**: [madison](https://qa.debian.org/madison.php?package=tmux+lazygit+git&text=on), [sources.debian.org/tmux](https://sources.debian.org/src/tmux/); bullseye end date from the [LTS page](https://wiki.debian.org/LTS).
- **Ubuntu**: [madison](https://people.canonical.com/~ubuntu-archive/madison.cgi?package=tmux,lazygit,git&text=on).
- **Amazon Linux 2023**: metadata of the [core repository](https://cdn.amazonlinux.com/al2023/core/mirrors/latest/x86_64/mirror.list) (x86_64 and aarch64) and the [package list](https://docs.aws.amazon.com/linux/al2023/release-notes/all-packages-AL2023.12.html). Neither tmux nor lazygit is in [SPAL](https://docs.aws.amazon.com/linux/al2023/ug/spal.html), the EPEL-derived supplementary repository ([package list](https://docs.aws.amazon.com/linux/al2023/release-notes/al-2023-spal-packages.html), repository metadata).
- **Amazon Linux 2**: metadata of the [core repository](https://cdn.amazonlinux.com/2/core/latest/x86_64/mirror.list) (`amazon-linux-extras` topics were not checked); end of support from the [FAQ](https://aws.amazon.com/amazon-linux-2/faqs/).

Notes:

- On Amazon Linux 2023, tmux 3.6a first appears in repository version `2023.11.20260514` (found by comparing the versioned repositories). An instance [stays locked to the repository version of its AMI](https://docs.aws.amazon.com/linux/al2023/ug/deterministic-upgrades.html), so one built from an older AMI installs 3.2a until it is upgraded with `dnf upgrade --releasever=...`.
- [Amazon Linux 2027](https://aws.amazon.com/about-aws/whats-new/2026/09/announcing-amazon-linux-2027/) is in public preview; its packages were not checked.
- lazygit's README says the Debian and Ubuntu packages are [far behind its releases](https://github.com/jesseduffield/lazygit/blob/v0.68.0/README.md#debian-and-ubuntu).

## Binaries that can be pinned

Neither project's releases are marked immutable by GitHub, so the sha256 in `install-pins.env` is what guarantees the content.

### tmux

The tmux project publishes a [source tarball](https://github.com/tmux/tmux/releases/tag/3.8a) (building needs a compiler, libevent and ncurses) and, in [tmux/tmux-builds](https://github.com/tmux/tmux-builds), prebuilt binaries that the [tmux wiki](https://github.com/tmux/tmux/wiki/Installing) points to.

Assets of [tmux-builds v3.8a](https://github.com/tmux/tmux-builds/releases/tag/v3.8a); each archive holds a single `tmux` file:

| Asset | sha256 |
|---|---|
| `tmux-3.8a-linux-x86_64.tar.gz` | `246a351ab97115f5ed73b76e34cf483e7fdfbee36ba0b1d2ccac6b3210b59c20` |
| `tmux-3.8a-linux-arm64.tar.gz` | `8ded7724c932105d36caa6a3ba841f9dd4f31ae825c4c5e1edce8fd9a30ecca2` |
| `tmux-3.8a-macos-x86_64.tar.gz` | `d672f75b75151c27554ba0bd2ed18077db3d4117546381ec38ae5e669b2a2aba` |
| `tmux-3.8a-macos-arm64.tar.gz` | `548ea629c0439c44d8fdae413af509aa26e1ede9fc579fd9bdd731ef7d918aa9` |

- **Linux**: statically linked against musl, so no distribution dependency. It ships no terminfo database and reads the system's (`/etc/terminfo`, `/lib/terminfo`, `/usr/share/terminfo`; [build script](https://github.com/tmux/tmux-builds/blob/v3.8a/scripts/build_ncurses.sh)).
- **macOS**: links only system libraries, and the binary header requires **macOS 15.0 or later**.
- **macOS has no jemalloc**: tmux [3.7c](https://github.com/tmux/tmux/blob/3.8a/CHANGES) made jemalloc the macOS default to avoid crashes (server aborts on entering copy mode, attributed to the system `calloc`; [tmux#5385](https://github.com/tmux/tmux/issues/5385)). tmux-builds passes [`--disable-jemalloc`](https://github.com/tmux/tmux-builds/blob/v3.8a/scripts/build_tmux.sh) on macOS because its [static build did not work with it](https://github.com/tmux/tmux-builds/pull/3). The Homebrew formula does depend on jemalloc on macOS.
- **Checksums**: there is no checksum or signature file; the values above are GitHub's asset digests, which matched the downloaded files.
- **Release behaviour**: the [release workflow](https://github.com/tmux/tmux-builds/blob/v3.8a/.github/workflows/create-release.yml) deletes and recreates a release if its tag is pushed again, so an asset can change under the same URL (a pinned sha256 would then fail). The `preview` release is rebuilt from `master` and must not be pinned.
- **Lag**: 3.8 appeared in tmux-builds about two months after upstream; 3.8a, one day after.

### lazygit

[lazygit v0.68.0](https://github.com/jesseduffield/lazygit/releases/tag/v0.68.0) publishes [`checksums.txt`](https://github.com/jesseduffield/lazygit/releases/download/v0.68.0/checksums.txt), which matches GitHub's asset digests:

| Asset | sha256 |
|---|---|
| `lazygit_0.68.0_linux_x86_64.tar.gz` | `a6d8b2b1e193f5a51cd69d7f33009d38842e57740a38099deb0a2865cd7c58a4` |
| `lazygit_0.68.0_linux_arm64.tar.gz` | `13b33efd07da18bb72728c794aafbcd5a5f6dd21ad427a235e4edf161660ccce` |
| `lazygit_0.68.0_darwin_x86_64.tar.gz` | `c1959acf74a07087eb5892a7064981a16b8438973723950a2936d6e76a3b1901` |
| `lazygit_0.68.0_darwin_arm64.tar.gz` | `fe9fec74347dd42eb82d89c85ad0cfc8182b127d64ab1abc10168ae5c810862e` |

- Built with [`CGO_ENABLED=0`](https://github.com/jesseduffield/lazygit/blob/v0.68.0/.goreleaser.yml), so the Linux binary has no libc dependency. The README states [macOS 12 or later](https://github.com/jesseduffield/lazygit/blob/v0.68.0/README.md#binary-releases).
- **Updates itself**: the default is [`update.method: prompt` with a daily check](https://github.com/jesseduffield/lazygit/blob/v0.68.0/docs/Config.md), and a release-archive binary can update itself. Keeping a pin means shipping a config with `update.days: 0` (turns the checks off).
- Releases are frequent: 0.67.0, then 0.68.0 ten days later ([releases](https://github.com/jesseduffield/lazygit/releases)).
- The upstream [`install.sh`](https://github.com/jesseduffield/lazygit/blob/v0.68.0/install.sh) installs the latest release, which the pinning rules in `CONTRACTS.md` rule out.

## tmux versions by feature

From [`CHANGES`](https://github.com/tmux/tmux/blob/3.8a/CHANGES) unless noted.

| Feature | Introduced | Later changes |
|---|---|---|
| Popups (`display-popup`) | 3.2 | 3.3: borderless (`-B`), border lines, styles, title, environment. 3.9, not yet released: popups become [modal floating panes](https://github.com/tmux/tmux/blob/master/CHANGES); the command remains |
| OSC 8 hyperlinks | 3.4 | `mouse_hyperlink` format in 3.4 ([man page](https://github.com/tmux/tmux/blob/3.4/tmux.1)); hyperlinks shown in copy mode and `copy_cursor_hyperlink` in 3.5 |
| Extended keys (`extended-keys`) | 3.2 (CSI u output only) | 3.2a: `always`. 3.5: reworked, modes 1 and 2, new `extended-keys-format` |
| Passthrough (DCS `tmux;`) | 1.5, always allowed | 3.3: gated by `allow-passthrough`, **off by default**. 3.4: value `all` (also invisible panes) |

Defaults that a configuration has to deal with:

- `extended-keys` is `off` and `allow-passthrough` is `off` in [3.8a](https://github.com/tmux/tmux/blob/3.8a/options-table.c).
- `extended-keys-format` defaults to `xterm` in 3.8a, whereas 3.2 to 3.4 only send CSI u.
- OSC 8 reaches the outer terminal only if tmux knows it has the `hyperlinks` feature. tmux 3.4 and later [enable it by default for iTerm2](https://github.com/tmux/tmux/blob/3.4/tty-features.c) (and for tmux as the outer terminal); other terminals may need `terminal-features`.

What each version floor gives on the distribution packages above:

| tmux | Distribution packages at this level | Missing |
|---|---|---|
| 1.8 | Amazon Linux 2 | popups, OSC 8, extended keys, passthrough switch |
| 3.0a, 3.1c | Ubuntu 20.04, Debian 11 | the same |
| 3.2a, 3.3a | Ubuntu 22.04, Debian 12, older Amazon Linux 2023 | OSC 8, `extended-keys-format` (3.2a also lacks the passthrough switch) |
| 3.4 | Ubuntu 24.04 | `extended-keys-format` |
| 3.5a and later | Debian 13, Ubuntu 26.04 and 26.10, current Amazon Linux 2023 | nothing in this list |
