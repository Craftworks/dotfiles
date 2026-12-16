# dotfiles の設計

Craftworks の個人用 dotfiles です。自分の Mac / Windows / Linux サーバーでも、借りたマシンでも、`git clone` してインストーラを 1 回実行すれば、いつもの環境になります。

## プロファイル

インストーラは OS を自動で判定し、プロファイルだけを尋ねます。

- **`portable`** — 借り物や一時的なマシン
- **`local`** — 自分の常用機
- **`server`** — EC2、コンテナ、SSH 先の Linux

### プロファイル一覧

| プロファイル | Linux | macOS | Windows |
|--------------|-------|-------|---------|
| `portable` | 最小限の shell 設定（bash / zsh）、Neovim（プラグインなし） | 同左 | PowerShell profile、Neovim（プラグインなし） |
| `local` | shell 設定（bash / zsh）、screen、Neovim + プラグイン、Cursor 設定 | shell 設定（bash / zsh。brew / muse / Claude 関連を含む）、screen、Neovim + プラグイン、Nerd Font、Neovide（任意）、Cursor 設定 | PowerShell profile、git、Neovim + プラグイン、Cursor 設定 |
| `server` | screen、最小限の bash、Neovim + プラグイン | 選べません | 選べません |

選んだプロファイルは `~/.dotfiles-profile` に保存され、Neovim の設定もこれを読みます。

## 一部だけ入れる

macOS / Linux では、セッティング（1 つの道具の設定一式）を名前で指定して、それだけを入れられます。保存済みのプロファイルを使うので、プロファイルは尋ねません（`nvim` では、既存の `vi` を置き換えるかを尋ねることがあります）。プロファイルがまだ保存されていないマシンでは、その場で尋ねて保存します。Windows は未実装です（[#27](https://github.com/Craftworks/dotfiles/issues/27)）。

| セッティング | 中身 | プロファイル |
|--------------|------|--------------|
| `bash` | bash の起動ファイルとエイリアス（OS 別を含む）。`local` では git のプロンプトと補完も | すべて |
| `zsh` | `.zshenv` / `.zprofile` / `.zshrc` / `.lscolors` | `portable`、`local` |
| `nvim` | Neovim、`nvim` / `vi` コマンド、`init.vim`。`portable` 以外ではプラグインも。macOS の `local` では Nerd Font も | すべて |
| `screen` | `.screenrc` | `local`、`server` |
| `git` | `.gitconfig` | `local` |
| `cursor` | Cursor の設定とキーバインド（[まだ用意していません](https://github.com/Craftworks/dotfiles/issues/5)） | `local` |

## シェル

- **macOS / Linux**: bash。`.bashrc` と `.bash_aliases` が、OS に応じて `-darwin` / `-linux` の付いたファイルを読み込みます。
- **macOS / Linux の zsh**（`portable` / `local`）: `.zshenv`、`.zprofile`、`.zshrc`、`.lscolors` が入ります。`ll` / `la` / `lh` などのエイリアス、ディレクトリ名と git のブランチを色分けしたプロンプト、nord 配色の ls の色（macOS では `gls` があるときだけ。リンク切れは赤く点滅）、補完、履歴を設定します。
- **Windows**: PowerShell。インストーラが `powershell/profile.ps1` を読み込む 1 行を PowerShell の profile に追記します。実行ポリシーで読めない場合は、ポリシーを変えずに解除コマンドを表示します。

マシン固有の設定は、git で追跡しない `*-local`（zsh は `~/.zshenv-local` と `~/.zshrc-local`）や `powershell/profile.local.ps1` に書きます。

## エディタ

Neovim の設定は `nvim/init.vim` と、Neovide だけが読む `nvim/neovide.vim` です。インストーラは `init.vim` を `~/.config/nvim/init.vim`（Windows は `%LOCALAPPDATA%\nvim`）にリンクします。プラグインは `portable` 以外で vim-plug により入ります。ファイルツリー（nvim-tree.lua と nvim-web-devicons。commit を固定）もその 1 つです（下の節）。プラグインが入っていれば、保存時に lint します（その linter がマシンにある場合）。ターミナルの Neovim はマウスを使いません。ドラッグでの選択とコピーは、ターミナルの操作のままです。

インストーラは Neovim の公式バイナリ（Windows は zip、macOS は Intel / Apple Silicon 別の tar.gz、Linux は x86_64 / arm64 の tar.gz）を取ってきます。macOS / Linux ではどのプロファイルでも、Homebrew やパッケージマネージャで入れた Neovim が既にあってもこちらを使います。Windows では Neovim が無いときだけ取ってきます。ダウンロードするもののバージョンとチェックサムは `install-pins.env` で固定しています。

macOS の `local` では、アイコン入りのフォント MesloLGS Nerd Font Mono（Regular / Bold / Italic / BoldItalic）も `~/Library/Fonts` に入ります。Terminal.app でアイコンが出ないときに手で実行するコマンドは、インストーラが表示します。

どの OS でも `vi` でこの Neovim が起動します。Windows は未実装です（[#7](https://github.com/Craftworks/dotfiles/issues/7)）。

GUI の Neovide は、macOS / Windows の `local` でインストール時に希望した場合だけ入ります。インストーラはまだ希望を尋ねません（[#6](https://github.com/Craftworks/dotfiles/issues/6)）。macOS では、`download-neovide.sh` で入れた Neovide は Finder から開いてもこのリポジトリの Neovim を使います。

Neovide では、マウスを Neovim が受け取り（スクロールでき、ドラッグは Select モードになります）、アニメーションを切ります。フォントは MesloLGS Nerd Font Mono（無ければ Menlo）です。プラグインが入っていれば、IME で変換中の文字をカーソル位置に表示します。タブを開く、閉じる、保存、コピー、貼り付けには、macOS では ⌘、それ以外では主に Ctrl を使うキーを割り当てます。

### ファイルツリー

Neovim の左に約 25 桁で開き、ファイルを開いても残ります。`<Space>e`（Neovide は ⌘B も）で開閉し、開閉の状態は Neovim のタブ間で揃います。`nvim ディレクトリ` で起動したときは最初から開きます。タブの最後のファイルのウィンドウを `:q`（Neovide は ⌘W）で閉じると、ツリーも一緒に閉じます。

キーは nvim-tree の既定です（`g?` で一覧）。作成、改名、削除（確認あり）もできます。dotfile と git が無視するファイルも表示し、`.git` は隠します。`I` で無視するファイル、`U` で `.git` の表示を切り替えます。編集中のファイルを追いかけ、`git checkout` などの外からの変更も反映します。

git の状態は文字で表示します（`M` 変更、`S` ステージ済み、`U` 未追跡、`D` 削除、`R` 改名、`!` 衝突、`I` 無視）。削除したファイルは行が無く、親ディレクトリに印が付きます。

ファイルとディレクトリのアイコンは、環境変数 `LC_HAS_NERD_FONT` が `1` なら表示し、`0` なら消します。未設定なら macOS の `local` だけ表示します。macOS の `local` のシェルは `1` を設定するので、`LC_*` を受け付ける SSH 先でもアイコンが出ます。

## GNU screen

macOS の `local` と Linux の `server` では `.screenrc` を入れます。

## Cursor

`local` で Cursor の設定とキーバインドを入れる予定ですが、まだ用意していません（[#5](https://github.com/Craftworks/dotfiles/issues/5)）。rules と skills は別のリポジトリで管理しています。
