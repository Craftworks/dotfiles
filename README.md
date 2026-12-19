# Craftworks's dotfiles

自分の Mac / Windows / Linux サーバーでも、借り物のマシンでも、慣れた環境を clone + インストーラ 1 回で再現するための dotfiles です。何がどう入るかは [SPEC.md](SPEC.md) にあります。

## インストール

```sh
git clone https://github.com/Craftworks/dotfiles.git
cd dotfiles
```

macOS / Linux:

```sh
./install.sh
```

macOS の `local` では、先に Homebrew で tmux を入れておきます（`brew install tmux`）。

Windows（PowerShell。Make や bash は不要）:

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-Dotfiles.ps1
```

OS は自動で判定されるので、対話で選ぶのはプロファイル（`portable` / `local` / `server`）だけです。各プロファイルで何が入るかは SPEC の「プロファイル一覧」を見てください。

プロファイルを変えるときは、インストーラを引数なしで再実行します。作成済みのリンクやダウンロード済みのものは「既に正しい」と表示され、そのまま使われます。

macOS / Linux では、一部だけを入れられます（例: `./install.sh nvim zsh`）。プロファイルがまだ保存されていなければ尋ねます。指定できる名前は `./install.sh --help` で確認してください。

## マシン固有の上書き

- zsh: `~/.zshrc-local` を作ると、`.zshrc` の最後に読み込まれます。`~/.zshenv-local` は `.zshenv` の最後に読み込まれます（非対話シェルでも読まれるので、PATH の設定だけを書きます）。
- Windows: `powershell/profile.local.ps1` を作ると、共通の `powershell/profile.ps1` から読み込まれます（git では追跡しません）。

## Vim しか無いとき

Neovim を入れられない環境では、同じ設定を Vim（8.0.1630 以降）で読めます。

```sh
vim -N -u /path/to/dotfiles/nvim/init.vim
```

## legacy

- `make install`（`Makefile` / `_install.sh` / `_uninstall.sh`）は、統合インストーラができるまでの legacy です。新しい環境では `install.sh` を使ってください。
