# CONTRACTS.md

インストーラと設定の実装の契約。この文書にあるのはリポジトリ全体の規則、ピン留め、索引で、道具ごとの契約は [docs/contracts/](docs/contracts/) にある。用語は [GLOSSARY.md](GLOSSARY.md)、決定の理由は [docs/adr/](docs/adr/)、やらないことは [.out-of-scope/](.out-of-scope/)、進捗は GitHub Issues にある。

## 索引

触るパスの行にある文書を読む。複数の行に当たれば、すべて読む。

| 文書 | パス |
|------|------|
| [testing.md](docs/contracts/testing.md) | `scripts/check`、`tests/`、`.github/workflows/`。ほかのパスの挙動を変えるときは、その道具の確かめ方（手で確かめる項目を含む）をここで探す |
| [installer.md](docs/contracts/installer.md) | `install.sh`、`uninstall.sh`、`install-layout.sh`、`install-pins.env`、`Install-Dotfiles.ps1`。道具ごとの処理を触るときは、その道具の文書も読む |
| [neovim.md](docs/contracts/neovim.md) | `nvim/`、`.gitconfig`（`core.editor`）、`Install-Dotfiles.ps1`、`.zshrc` と `.bashrc-darwin`（`LC_HAS_NERD_FONT`） |
| [neovide.md](docs/contracts/neovide.md) | `download-neovide.sh`、`nvim/neovide.vim` |
| [tmux.md](docs/contracts/tmux.md) | `.tmux.conf`、`tmux/`、`.tmux-project-local.example` |
| [lazygit.md](docs/contracts/lazygit.md) | `lazygit/` |
| [shell.md](docs/contracts/shell.md) | `.zshenv`、`.zprofile`、`.zshrc`、`.lscolors`、`.bash*`、`.git-prompt.sh`、`.git-completion.bash`、`powershell/`、`Install-Dotfiles.ps1` |

## リポジトリ

- リポ内に symlink を置かない。ホームからリポ内ファイルへのリンクはインストーラが作る。
- `.gitignore` はこのリポ専用で、`~/.gitignore` にリンクしない。
- `.gitconfig` に名前とメールアドレス（`user.name`、`user.email`）を書かない。`local` の全アカウントが同じファイルを使うので、アカウントごとに git のユーザー別ファイル `~/.config/git/config` に書く（コマンドは [README.md](README.md)）。`~/.gitconfig` はリポ内へのリンクなので、`git config --global` での設定は案内しない。
- マシン固有の上書きは gitignore 済みの `*-local` と `powershell/profile.local.ps1`。
- スクリプトは、確かめられなかったこと（読めない、コマンドが失敗した）を失敗として扱い、「確かめた結果、違った」と区別する。警告だけで続けるのは、契約（この文書と `docs/contracts/`）がそう決めたものに限る。

## ピン留め

- `install-pins.env` は `KEY='value'` 行のみ。両インストーラとも評価せずに読み、値をスクリプトに複製しない。
- `latest` やブランチ追従はしない。
- フォントは版、アーカイブの sha256、置くファイルそれぞれの sha256 を固定する。
- Neovim プラグインのピンは `install-pins.env` でなく `nvim/init.vim` の `Plug` 行に置く。40 桁の commit hash を指定し（タグは動かせる）、タグ名はコメントに書く。タグの無い commit を選ぶときは、その理由をコメントに書く。
- lazygit は版と、OS とアーキテクチャごとの公式アーカイブの sha256 を固定する。
- Linux の tmux は tmux-builds の版と、アーキテクチャごとのアーカイブの sha256 を固定する。macOS の tmux はピンせず、`PATH` 上の Homebrew の tmux を使う（[ADR-0005](docs/adr/0005-homebrew-tmux-on-macos.md)）。
