# Craftworks's dotfiles

自分の Mac / Windows / Linux サーバーでも、借り物のマシンでも、慣れた環境を clone + インストーラ 1 回で再現するための dotfiles です。設計と挙動の契約は [SPEC.md](SPEC.md) にあります。

## インストール

```sh
git clone https://github.com/Craftworks/dotfiles.git
cd dotfiles
```

macOS / Linux:

```sh
./install.sh
```

Windows（PowerShell。Make や bash は不要）:

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-Dotfiles.ps1
```

OS は自動で判定されます。プロファイルだけを対話で選びます。

| プロファイル | 想定 |
|--------------|------|
| `portable` | 借り物・緊急・一時のマシン |
| `local` | 自分の常用機 |
| `server` | Linux サーバー（EC2・コンテナ・SSH）。Linux でのみ選べる |

選んだプロファイルは `~/.dotfiles-profile` に 1 行で保存され、Neovim の設定（`nvim/init.vim`）もこれを読みます。プロファイルを変えるときは、インストーラを再実行してください。作成済みのリンクやダウンロード済みのものは「既に正しい」と表示されて、そのまま使われます。

プロファイルごとに何が入るか、固定しているバージョンなどは SPEC とインストーラを参照してください。

## マシン固有の上書き

- Windows: `powershell/profile.local.ps1` を作ると、共通の `powershell/profile.ps1` から読み込まれます（git では追跡しません）。

## Vim しか無いとき

Neovim を入れられない環境では、同じ設定を Vim（8.0.1630 以降）で読めます。

```sh
vim -N -u /path/to/dotfiles/nvim/init.vim
```

## メンテしないもの

- MacVim と `.gvimrc`。GUI が必要なら Neovim（NeoVide）を使います。

## legacy

- `make install`（`Makefile` / `_install.sh` / `_uninstall.sh`）は、統合インストーラができるまでの legacy です。新しい環境では `install.sh` を使ってください。
