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

Windows（PowerShell。bash は不要）:

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-Dotfiles.ps1
```

OS は自動で判定されるので、対話で選ぶのはプロファイル（`portable` / `local` / `server`）です。macOS の `local` で Neovide がまだ無ければ、入れるかどうかも尋ねます（既定は「入れない」。後から `./install.sh neovide` で入れられます）。各プロファイルで何が入るかは SPEC の「プロファイル一覧」を見てください。

プロファイルを変えるときは、インストーラを引数なしで再実行します。作成済みのリンクやダウンロード済みのものは「既に正しい」と表示され、そのまま使われます。

macOS / Linux では、一部だけを入れられます（例: `./install.sh nvim zsh`）。プロファイルがまだ保存されていなければ尋ねます。指定できる名前は `./install.sh --help` で確認してください。

macOS / Linux で入れたものを消すには、`./uninstall.sh` を実行します。一覧を見て確認してから消えます。

## git の名前とメールアドレス（macOS / Linux の `local`）

`.gitconfig` には、コミットに使う名前とメールアドレスが入っていません。アカウントごとに 1 回、git のユーザー別ファイル `~/.config/git/config` に設定します。値は自分のものに書き換えてください。

```sh
mkdir -p ~/.config/git
git config --file ~/.config/git/config user.name 'Your Name'
git config --file ~/.config/git/config user.email 'you@example.com'
```

`git config --global` は使いません。`~/.gitconfig` がこのリポジトリへのリンクなので、リポジトリのファイルが書き換わります。

## tmux のワークフローの準備（macOS の `local`）

iTerm2 が `tmux -CC` で 1 つのアカウントの tmux に接続し、各タブから ssh でほかのアカウントの tmux に入る使い方の準備です。`<account>` は `tmux-project` を実行するアカウント、`<repos>` と `<projects>` は `~/.tmux-project-local` に書くディレクトリです。インストーラはここに書いたことを何もしません。

前提:

- [ ] 作業に使うほかのアカウントを作る。
- [ ] システム設定の「リモートログイン」をオンにする。
- [ ] iTerm2 を使うアカウントから `<account>@localhost` へ、`<account>` からほかの各アカウントの `@localhost` へ、鍵で ssh できるようにする（`ssh <account>@localhost true` がパスワードを聞かずに通る）。
- [ ] それぞれのアカウントで `./install.sh` を `local` で実行する。
- [ ] 通知は、ベルを鳴らすプログラムから届く。プログラムの側で、注意を引きたいときにベルを鳴らす設定にする（例: Claude Code の `preferredNotifChannel` を `terminal_bell` にする）。

iTerm2 の全体の設定:

- [ ] Applications in terminal may access clipboard: オン。
- [ ] Mirror tmux paste buffer to local clipboard: オフ。iTerm2 が勧めてきても断る。
- [ ] Allow sending of clipboard contents: Never。
- [ ] Use "tmux" profile rather than profile of the connecting session: オフ。
- [ ] Open tmux windows as: Tabs in the attaching window。
- [ ] Automatically bury the tmux client session after connecting: オン（`tmux -CC` を実行した側のタブを隠す）。
- [ ] Native full screen windows: 既定（オン）のまま。
- [ ] macOS のシステム設定で、iTerm2 の通知を許可する。

iTerm2 の Default プロファイル（`server` への ssh にも使う）:

- [ ] Notification Center Alerts: オン。Filter Alerts で "Send escape sequence-generated alerts" をオン、"Bell" をオフ。
- [ ] Silence bell: オフ。Show bell icon in tabs: オン。
- [ ] Font: MesloLGS Nerd Font。サイズは画面に合わせる（小さい画面で 3 つのペインを並べるなら小さめ）。
- [ ] Left Option key: Esc+。Right Option key: Normal。
- [ ] Report keys using CSI u: オフ（既定）。

iTerm2 の `tmux-project` プロファイル:

- [ ] Default プロファイルを複製し、Command を `ssh -t <account>@localhost tmux-project` にする。
- [ ] Window Type を Full Screen にする。

`<account>` で:

- [ ] `~/.tmux-project-local` をテンプレートから作り、`<...>` を書き換える。

  ```sh
  cp .tmux-project-local.example ~/.tmux-project-local
  ```

- [ ] `~/<repos>/` にプロジェクトの bare リポジトリ（`<project>.git`）を置く。ほかの各アカウントでは、作業ツリーを `~/<projects>/<project>` に置く。

インストールの後:

- [ ] 各アカウントで `tmux -V` が [SPEC.md](SPEC.md) の「tmux」にある版以降を示す（macOS の tmux は、上の「インストール」のとおり Homebrew で入れる）。

注意:

- `<account>` で `tmux new -A -s <project>` を実行しない。`-CC` で表示しているセッションそのものに入ってしまう。

## マシン固有の上書き

- bash: `~/.bashrc-local` を作ると、`.bashrc` の最後に読み込まれます。
- zsh: `~/.zshrc-local` を作ると、`.zshrc` の最後に読み込まれます。`~/.zshenv-local` は `.zshenv` の最後に読み込まれます（非対話シェルでも読まれるので、PATH の設定だけを書きます）。
- git（`local`）: `~/.gitconfig-local` を作ると、`.gitconfig` の最後に読み込まれます。
- Windows: `powershell/profile.local.ps1` を作ると、共通の `powershell/profile.ps1` から読み込まれます（git では追跡しません）。

## Vim しか無いとき

Neovim を入れられない環境では、同じ設定を Vim（8.0.1630 以降）で読めます。

```sh
vim -N -u /path/to/dotfiles/nvim/init.vim
```
