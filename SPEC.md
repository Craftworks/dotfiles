# dotfiles の設計

Craftworks の個人用 dotfiles です。自分の Mac / Windows / Linux サーバーでも、借りたマシンでも、`git clone` してインストーラを 1 回実行すれば、いつもの環境になります。

## プロファイル

インストーラは OS を自動で判定し、プロファイルを尋ねます。macOS の `local` で Neovide がまだ無ければ、入れるかどうかも尋ねます。

- **`portable`** — 借り物や一時的なマシン
- **`local`** — 自分の常用機
- **`server`** — EC2、コンテナ、SSH 先の Linux

### プロファイル一覧

| プロファイル | Linux | macOS | Windows |
|--------------|-------|-------|---------|
| `portable` | 最小限の shell 設定（bash / zsh）、Neovim（プラグインなし） | 同左 | PowerShell profile、Neovim（プラグインなし） |
| `local` | shell 設定（bash / zsh）、git、tmux、lazygit、Neovim + プラグイン | shell 設定（bash / zsh。brew / muse / Claude 関連を含む）、git、tmux、lazygit、Neovim + プラグイン、Nerd Font、Neovide（任意） | PowerShell profile、git（未実装、[#135](https://github.com/Craftworks/dotfiles/issues/135)）、Neovim + プラグイン |
| `server` | tmux、lazygit、最小限の bash、Neovim + プラグイン | 選べません | 選べません |

選んだプロファイルは `~/.dotfiles-profile` に保存され、Neovim の設定もこれを読みます。

## 一部だけ入れる

macOS / Linux では、セッティング（1 つの道具の設定一式）を名前で指定して、それだけを入れられます。保存済みのプロファイルを使うので、プロファイルは尋ねません（`nvim` では、既存の `vi` を置き換えるかを尋ねることがあります）。プロファイルがまだ保存されていないマシンでは、その場で尋ねて保存します。Windows は未実装です（[#27](https://github.com/Craftworks/dotfiles/issues/27)）。

| セッティング | 中身 | プロファイル |
|--------------|------|--------------|
| `bash` | bash の起動ファイルとエイリアス（OS 別を含む）、`.git-files.sh` | すべて |
| `zsh` | `.zshenv` / `.zprofile` / `.zshrc` / `.lscolors` / `.git-files.sh` | `portable`、`local` |
| `nvim` | Neovim、`nvim` / `vi` コマンド、`init.vim`。`portable` 以外ではプラグインも。macOS の `local` では Nerd Font も | すべて |
| `tmux` | `.tmux.conf`。Linux では tmux 本体も。`local` では `tmux-project` も | `local`、`server` |
| `lazygit` | lazygit 本体（バージョン固定）とその設定（更新を確かめず、編集のキーで Neovim を開く） | `local`、`server` |
| `git` | `.gitconfig`（エディタは `vi`。名前とメールアドレスは含みません） | `local` |
| `neovide` | Neovide（バージョン固定。既にあればそのまま）と、このリポジトリの Neovim を使う設定。尋ねずに入れます | `local`（macOS だけ） |

## アンインストール

macOS / Linux では、`uninstall.sh` がインストーラの入れたものを消します。消すものと残すものの一覧を出し、確認してから消します。セッティングを名前で指定すれば、その分だけを消します。bash と zsh が共用する `.git-files.sh` は、もう一方が入っていれば残します。

- 消すもの: 設定ファイルのリンク、取ってきた Neovim / tmux / lazygit（前のバージョンも）とそのリンク、プラグイン（中で加えた変更も）、Nerd Font、保存したプロファイル（名前を指定したときは残します）。
- 残すもの: 自分で置いたファイルや、ほかを指すリンク、マシン固有の上書き、Neovim の履歴、Homebrew で入れたもの、Neovide とその設定、clone したこのリポジトリ。
- プロファイルが `portable` のときや、保存されていないときは、プラグインとフォントも残します。

Windows は未実装です。

## シェル

- **macOS / Linux**: bash。`.bashrc` と `.bash_aliases` が、OS に応じて `-darwin` / `-linux` の付いたファイルを読み込みます。git の補完と、プロンプトのブランチ表示には、インストール済みの git に付属するファイルを使います。ブランチの横には、未ステージ（`*`）とステージ済み（`+`）の変更、stash（`$`）、未追跡のファイル（`%`）、upstream との差（`<` 遅れ、`>` 先行、`<>` 分岐、`=` 同じ）も出ます。付属のファイルが見つからなければ、ログイン時に入れ方を表示します。
- **macOS / Linux の zsh**（`portable` / `local`）: `.zshenv`、`.zprofile`、`.zshrc`、`.lscolors` と、bash と共用の `.git-files.sh` が入ります。`ll` / `la` / `lh` などのエイリアス、ディレクトリ名と git のブランチを色分けしたプロンプト（ブランチの横に bash と同じ印。インストール済みの git に付属のファイルが無ければブランチだけ）、nord 配色の ls の色（macOS では `gls` があるときだけ。リンク切れは赤く点滅）、補完、履歴を設定します。
- **Windows**: PowerShell。インストーラが `powershell/profile.ps1` を読み込む 1 行を PowerShell の profile に追記します。実行ポリシーで読めない場合は、ポリシーを変えずに解除コマンドを表示します。

マシン固有の設定は、git で追跡しない `*-local`（bash は `~/.bashrc-local`、zsh は `~/.zshenv-local` と `~/.zshrc-local`、git は `~/.gitconfig-local`）や `powershell/profile.local.ps1` に書きます。

## エディタ

Neovim の設定は `nvim/init.vim` と、Neovide だけが読む `nvim/neovide.vim` です。インストーラは `init.vim` を `~/.config/nvim/init.vim`（Windows は `%LOCALAPPDATA%\nvim`）にリンクします。プラグインは `portable` 以外で vim-plug により入ります。ファイルツリーと git の変更の表示もその 1 つです（下の節）。プラグインが入っていれば、保存時に lint します（その linter がマシンにある場合）。ターミナルの Neovim はマウスを使いません。ドラッグでの選択とコピーは、ターミナルの操作のままです。

プラグインが入っていれば、配色は背景を暗くした nord です。端末が 24 ビット色に対応していると分かる場合と Neovide では 24 ビット色、それ以外（素の Vim を含む）では近い 256 色になります。

インストーラは Neovim の公式バイナリ（Windows は zip、macOS は Intel / Apple Silicon 別の tar.gz、Linux は x86_64 / arm64 の tar.gz）を取ってきます。macOS / Linux ではどのプロファイルでも、Homebrew やパッケージマネージャで入れた Neovim が既にあってもこちらを使います。Windows では Neovim が無いときだけ取ってきます。ダウンロードするもののバージョンとチェックサムは `install-pins.env` で固定しています。

macOS の `local` では、アイコン入りのフォント MesloLGS Nerd Font Mono（Regular / Bold / Italic / BoldItalic）も `~/Library/Fonts` に入ります。Terminal.app でアイコンが出ないときに手で実行するコマンドは、インストーラが表示します。

どの OS でも `vi` でこの Neovim が起動します。Windows では PowerShell だけです。

GUI の Neovide は、macOS / Windows の `local` でインストール時に希望した場合だけ入ります。Windows のインストーラはまだ希望を尋ねません（[#138](https://github.com/Craftworks/dotfiles/issues/138)）。macOS では、`/Applications`（書き込めなければ `~/Applications`）に入り、Finder から開いてもこのリポジトリの Neovim を使います。Neovide が既にあれば、置き換えません。0.16.0 より古ければ、更新のしかたを表示します。

Neovide では、マウスを Neovim が受け取り（スクロールでき、ドラッグは Select モードになります）、アニメーションを切ります。フォントは MesloLGS Nerd Font Mono（無ければ Menlo）です。プラグインが入っていれば、IME で変換中の文字をカーソル位置に表示します。タブを開く、閉じる、保存、コピー、貼り付けには、macOS では ⌘、それ以外では主に Ctrl を使うキーを割り当てます。macOS では、⌘=（⌘+、⌘;）で表示を拡大、⌘- で縮小し、⌘0 で元の大きさに戻します。

`<Space>w` で次のウィンドウへ移ります（`Ctrl-w w` と同じ）。ファイルツリーと編集ウィンドウの 2 つだけなら、押すたびに往復します。

### ファイルツリー

Neovim の左に 18 桁で開き、ファイルを開いても残ります。背景は黒で、下のステータスラインには何も出ません。幅に収まらない名前は、ツリー内でカーソルを合わせると全体が出ます。`<Space>e`（Neovide は ⌘B も）で開閉し、開閉の状態は Neovim のタブ間で揃います。`nvim ディレクトリ` で起動したときは最初から開きます。タブの最後のファイルのウィンドウを `:q`（Neovide は ⌘W）で閉じると、ツリーも一緒に閉じます。ツリーにカーソルがあるタブも、タブ行にはそのタブのファイルの名前を出します。

ツリー内のキーは既定のままです（`g?` で一覧）。作成、改名、削除（確認あり）もできます。dotfile と git が無視するファイルも表示し、`.git` は隠します。`I` で無視するファイル、`U` で `.git` の表示を切り替えます。編集中のファイルを追いかけ、`git checkout` などの外からの変更も反映します。

git の状態は文字で表示します（`M` 変更、`S` ステージ済み、`U` 未追跡、`D` 削除、`R` 改名、`!` 衝突、`I` 無視）。削除したファイルは行がありません。ディレクトリ内のファイルなら、そのディレクトリに印が付きます。

ファイルとディレクトリのアイコンは、環境変数 `LC_HAS_NERD_FONT` が `1` なら表示し、`0` なら消します。未設定なら macOS の `local` だけ表示します。macOS の `local` のシェルは `1` を設定するので、`LC_*` を受け付ける SSH 先でもアイコンが出ます。

### git の変更と Neogit

編集中のファイルの、まだステージしていない変更の行の左端に印が付きます（mini.diff）。未追跡のファイルには付きません。`<Space>d` でファイル全体の差分をその場に重ねて表示し、もう一度押すと消えます。ファイルツリーの中では何もしません。mini.diff の既定のキー（`gh` でステージ、`gH` で元に戻す、`[h` `]h` `[H` `]H` で変更の間を移動）も使えます。

`<Space>g` で Neogit（git の状態の表示、ステージ、コミット）を新しいタブに開きます。

## tmux

`local` と `server` では、tmux の設定 `~/.tmux.conf` が入ります。どのアカウントでも、どのプロファイルでも同じファイルです。

macOS では Homebrew で入れた tmux（3.7 以降）を使い、インストーラは tmux を入れません。Linux では、インストーラがバージョンを固定した tmux を取ってきます。

プレフィックスは `Ctrl-t` で、どこでも同じです。tmux の既定のキーはそのままで、次のキーを足します。

| キー | 動作 |
|------|------|
| `Ctrl-t t` | `Ctrl-t` そのものを送る（中の tmux や、`Ctrl-t` を使うプログラムへ） |
| `Ctrl-t Ctrl-t` | 直前のペインへ移る |
| `Ctrl-t h` / `j` / `k` / `l` | 左 / 下 / 上 / 右のペインへ移る（既定の `l` を置き換えます） |
| `Ctrl-t \|` / `Ctrl-t -` | 左右 / 上下に分割する |
| `Ctrl-t c` | 新しいウィンドウを開く |
| `Ctrl-t r` | `~/.tmux.conf` を読み直す |
| `Ctrl-t S` | 今のウィンドウを分けて、左上で `nvim`、左下（高さの 25%）と右（幅の 30%）でシェルを開く。右では使うツールを自分で起動する |
| `Ctrl-t G` | 今のペインのディレクトリで、lazygit を枠なしの全画面のポップアップで開く。`lazygit` セッティングが無ければ、エラーを出して閉じる |

分割と新しいウィンドウは、今のペインのディレクトリで開きます。

### マウスとコピー

マウスは tmux が受け取ります。クリックでペインを選び、境界のドラッグで大きさを変えます。右クリックは tmux のペインのメニューです。

- **ダブルクリック**: パスなら、そのウィンドウの（無ければそのセッションの）Neovim で開きます。`パス:行` ならその行へ移ります。パスでないものは何もしません。
- **ドラッグ**: ペインの中だけを選び、離すと tmux のバッファと、OSC 52 で手元の Mac のクリップボードにコピーします（SSH 先でも同じ）。貼り付けは Cmd+V か `Ctrl-t ]` です。ペインのプログラムは、クリップボードも tmux のバッファも読めません。
- **コピーモード**: vi のキーで、`v` で選び始め、`y` でコピーして抜け、`Ctrl-v` で矩形の選択を切り替えます。
- **ホイール**: マウスを使わない全画面のプログラム（Neovim、`less` など）には上下の矢印キーとして送ります。それ以外は tmux の既定のままです（シェルでは履歴をさかのぼります）。

### ベルの通知

ペインのプログラムがベルを鳴らすと、セッション名、ウィンドウ、ペインのタイトルを書いた通知が、iTerm2 から通知センターに出ます。

### ステータス行と枠

配色は nord（24 ビット色）です。ステータス行は下にあり、左にセッション名、続いてウィンドウの一覧（`番号:名前`、今のウィンドウは水色）、右に `ユーザー@ホスト` と日付、曜日、時刻（`19(Sat) 20:30:28`、毎秒更新）を出します。ベルが鳴ったウィンドウはオレンジになり、名前の後ろに ` !` が付きます。

ペインの上の枠には、プログラムが付けたタイトル（無ければコマンド名）を出します。今のペインは枠の色で分かります。

### `tmux-project`（macOS の `local`）

`tmux-project` は、プロジェクトのセッションを作るか、あればそれに接続し、`tmux -CC` で iTerm2 のタブとして出します。iTerm2 のプロファイルのコマンド `ssh -t <account>@localhost tmux-project`（`<account>` は `tmux-project` を実行するアカウント）から起動します。

- 引数が無ければメニューを出します。先に既存のセッション、続いて `~/<repos>/` の bare リポジトリのうちセッションの無いもの（名前から `.git` を除いたもの）です。`tmux-project <project>` はメニューを飛ばします。
- 新しいセッションは、最初のウィンドウ `repo` が `~/<repos>/<project>.git` のシェルです。続いて `~/.tmux-project-local` に書いたウィンドウを、書いた順に作ります。それぞれのウィンドウは、書いたアカウントの素の tmux のセッション `<project>` に ssh で入ります。そのアカウントでは `~/<projects>/<project>` で始まり、そのディレクトリが無ければホームで始まって、そのことをステータス行に出します。
- ディレクトリとウィンドウは `~/.tmux-project-local` に書きます（作り方は [README.md](README.md)）。

`server` には `tmux-project` はありません。ssh の後に `tmux new -A -s <name>` を入力します。`Ctrl-t S` と `Ctrl-t G` は同じように使えます。

### 制限

- iTerm2 では、Claude Code の click-to-view が動きません。
- ペインに画像は出せません。
- `tmux -CC` で接続したウィンドウでは、マウスは iTerm2 が扱います。
- Neovim がプロンプト（Press ENTER など）を出している間は、ダブルクリックしたファイルはプロンプトを閉じてから開きます。
