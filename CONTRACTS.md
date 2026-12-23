# CONTRACTS.md

インストーラと設定の実装の契約。用語は [GLOSSARY.md](GLOSSARY.md)、決定の理由は [docs/adr/](docs/adr/)、やらないことは [.out-of-scope/](.out-of-scope/)、進捗は GitHub Issues にある。

## 実装の契約

### リポジトリ

- リポ内に symlink を置かない。ホームからリポ内ファイルへのリンクはインストーラが作る。
- `.gitignore` はこのリポ専用で、`~/.gitignore` にリンクしない。
- マシン固有の上書きは gitignore 済みの `*-local` と `powershell/profile.local.ps1`。
- スクリプトは、確かめられなかったこと（読めない、コマンドが失敗した）を失敗として扱い、「確かめた結果、違った」と区別する。警告だけで続けるのは、この文書がそう決めたものに限る。

### テスト

- 自動の確認は、すべて `scripts/check` で走る: ShellCheck と、`tests/` の全テスト（bats、CPU の数だけ並列）。どれかが失敗しても残りを走らせ、非ゼロで終了する。失敗したテストは、最後の `run` の出力も表示する。確認を足すときはここに足す。
- ShellCheck、bats-core、GNU parallel は開発時だけの依存で、インストーラの実行には要らない。`scripts/check` は、無ければ何も確かめずに止まり、入れ方を表示する。
- ShellCheck の対象は、1 行目が `sh` か `bash` の shebang、または `# shellcheck shell=` のファイル。読み込まれるだけのシェルのファイルを足すときは、1 行目にこれを書く。ホームにリンクする bash の設定と `.bats` は対象外。
- `scripts/check` 自体は、一時の git リポジトリと偽の `shellcheck`、`bats`、`parallel` で確かめる（`tests/check.bats`）。
- CI（`.github/workflows/check.yml`）は、push のたびに Linux で `scripts/check` だけを走らせる。確認の中身を workflow に書かない。macOS では走らせないので、手元の macOS で `scripts/check` を通す。本物が要るテストのために、Neovim と tmux はピンの版を `install.sh` で一時の `HOME` に入れる。action は commit SHA で、ランナーは版で指定する。
- `install.sh` と `uninstall.sh` は別プロセスで一時の `HOME` を相手に実行し、終了ステータス、メッセージ、できたリンクとプロファイルファイルで確かめる。内部の関数は呼ばない。
- ネットワーク、開発者の `HOME`、XDG ディレクトリ、`PATH` を持ち込まない。システムに何が入っているか（`/usr/bin` の tmux、bash-completion など）とホスト名の長さも前提にしない。
- vim-plug の取得、PlugInstall、`nvim/check-plugins.vim` はダウンロードと本物の Neovim が要るので手で確かめる。`bats` は偽の `plug.vim` と `nvim` で通す。
- フォントの取得は、偽の `curl`（テストが作る小さな `Meslo.tar.xz` を返す）、偽の `sha256sum`、本物の `tar` で確かめる。実物のダウンロード（ピンとアーカイブ内のファイル名）は手で確かめる。Neovide の `guifont` は自動テストせず、目で確かめる。
- `uninstall.sh` の確認への答えは、端末が要るので手で確かめる。
- 配色（`nvim/colors.vim`）は、開発者の `PATH` の本物の Neovim（無ければ skip）で、2 つのスキームの代わりの小さなスタブを読み込ませ、できたハイライトで確かめる（`tests/nvim-colors.bats`）。
- 本物のスキームと端末が要るものは、配色かピンを変えるたびに手で確かめる: 24 ビット色と 256 色でのタブ行、diff、`<Space>d`、ファイルツリー、Neogit。Neovide と素の Vim。SSH 先の tmux でどちらのスキームになるか。
- ファイルツリーの挙動（`nvim/tree.lua`）も、ピンした Neovim とプラグインが要るので手で確かめる。
- mini.diff と Neogit のキー（`nvim/git.lua`。`<Space>d`、`<Space>g`、mini.diff の既定のキー）も同じ理由で、ピンを変えるたびに手で確かめる。
- シェルの起動ファイルが決める環境変数と bash のプロンプトは、一時の `HOME` を相手に読み込ませて確かめる（`tests/shell.bats`）。
- `download-neovide.sh` のテストは、DMG のマウント以降に到達させない（実機の `/Applications/Neovide.app` を削除するため）。
- Linux の tmux の取得は、フォントと同じく、偽の `curl`（テストが作る、`tmux` 1 ファイルだけのアーカイブを返す）、偽の `sha256sum`、本物の `tar`、OS とアーキテクチャを返す偽の `uname` で確かめる。macOS の確認は偽の `tmux -V` で確かめる。
- 実物の tmux-builds のダウンロードは、ピンを変えるたびに手で確かめる: すべてのアーキテクチャで、アーカイブの sha256 がピンと一致し、中身が `tmux` 1 ファイルであること。
- lazygit の取得も同じく、偽の `curl`（テストが作る、`LICENSE`、`README.md`、`lazygit` のアーカイブを返す）、偽の `sha256sum`、本物の `tar`、偽の `uname` で確かめる。git の版の警告は偽の `git --version` で確かめる。
- 実物の lazygit のダウンロードは、ピンを変えるたびに手で確かめる: すべての OS とアーキテクチャで、アーカイブの sha256 がピンと一致し、`lazygit` がアーカイブの最上位にあること。
- `~/.tmux.conf` は本物の tmux で読み込めることを確かめる（`tests/tmux.bats`）。この tmux だけは開発者の `PATH` から探し、無いか、`install.sh` から読んだ最低版より古ければ skip する。`-S` で一時ディレクトリの下のソケットを使い、一時の `HOME` と `TMUX_TMPDIR` で動かし、動いている tmux サーバーには触れない。オプションの値は確かめない。
- iTerm2 と `tmux -CC` での `~/.tmux.conf` の見た目と動き（配色、ステータス行と枠、マウス、コピー、ベルの通知）は、変えるたびに手で確かめる。
- `tmux-project` は、リンク経由で別プロセスとして実行し、引数を記録して `list-sessions` にテストが決めたセッションを答える偽の `tmux` と、bare リポジトリと `~/.tmux-project-local` を置いた一時の `HOME` で確かめる（`tests/tmux-project.bats`）。ウィンドウに入力した ssh のコマンドは、リモートのコマンドを `sh` で実行する偽の `ssh` と、そのアカウントの偽の `tmux` で実行して確かめる。`tmux-project` にテスト用の切り替えは無く、最後の `exec tmux -CC attach` は本物の tmux に届かない。
- `tmux-project` が作るセッション（iTerm2 のタブ、各ウィンドウの ssh と入る先のディレクトリ、Mission Control の Space の名前）は、変えるたびに手で確かめる。
- このテストは開発者の新しい tmux で通るので、最低版より新しい構文は見逃す。`~/.tmux.conf` に新しい構文を使うときは、同じコミットで `install.sh` の macOS の最低版の確認を上げる。
- 本物の ssh で入る Linux が要る確認は、`tests/e2e/server.sh` が起こす Debian 12 のコンテナで手で行う。受け口は `127.0.0.1` だけで、鍵だけで入れる。鍵はテスト専用で、実行するユーザーのホームに作り、リポには置かない（共有の作業ツリーでは、秘密鍵がほかのアカウントから読めることがある）。ホストのディレクトリはマウントしない。`scripts/check` からは使わない。

### プロファイルファイル

- `~/.dotfiles-profile` に `portable` / `local` / `server` のいずれか 1 行だけを書く。OS は書かない。
- インストーラは OS を聞かずに判定し、プロファイルだけを聞く。`server` を linux 以外で選んだら中止する。入力が尽きたら、何も変えずに非ゼロで止める（`install.sh`）。

### セッティングの指定（`install.sh`）

- セッティングの名前と、プロファイル・OS ごとの中身、置き場所、「インストーラが張ったリンクか」の判定は、`install-layout.sh` の中の 1 か所ずつで定義する。`install.sh` と `uninstall.sh` はこれを読み込み、自分の一覧を持たない。引数なしの実行は、そのプロファイルの全セッティングを指定したのと同じ。
- すべての引数を、何かを変える前に検査する。1 つでも拒否したら、何も変えずに非ゼロで終了し、引数、理由、次にすることを表示する。
- 名前を指定した実行は、プロファイルファイルがあれば読むだけで、尋ねも書き換えもしない。不正なら止める。無ければプロファイルを尋ね、指定したセッティングを検査してから、Neovim の後、リンクの前に書く。
- Neovim の取得と `vi` リンクは `nvim` が選ばれたときだけ、vim-plug はさらに `portable` 以外のときだけ実行する。
- リンクの衝突検査は、選ばれたセッティングのリンクだけが対象。
- `nvim` を入れた実行の完了時に、呼び出し元の PATH で `nvim` と `vi` の両方が固定版にならなければ案内する。ログインシェル（`$SHELL`）の `bash` / `zsh` がリンク済みなら新しいシェルを開くこと、未リンクならプロファイルにあるシェルのセッティングを入れることを示す。

### アンインストール（`uninstall.sh`）

- 消すのは `install.sh` が置いたものだけ。リンクは指し先の文字列、フォントはピンとの一致、展開した版は「その道具の実行ファイルがあるディレクトリ」であることで決める。同じ場所にあるほかのものは、残して表示し、失敗にはしない。読めないために確かめられないものは失敗にし、プロファイルファイルも残す。
- ホームのリンクは、保存済みのプロファイルでなく、全プロファイルの分を調べる。
- vim-plug、プラグイン、フォントは、誰が入れたか見分けられないので、保存済みのプロファイルがそれを入れるものであるときだけ消す。プロファイルファイルが無いか不正なら残す。
- プロファイルファイルは、セッティングを指定しない実行で、ほかのすべてが消えた後にだけ消す。先に消すと、再実行がプラグインとフォントを残してしまう。
- 版のディレクトリは、`.dotfiles-removing-<版>` に改名してから消す。途中で止まって実行ファイルだけが無くなっても、再実行が続きを消せる。
- 空になったディレクトリは残す。

### ピン留め

- `install-pins.env` は `KEY='value'` 行のみ。両インストーラとも評価せずに読み、値をスクリプトに複製しない。
- `latest` やブランチ追従はしない。
- フォントは版、アーカイブの sha256、置くファイルそれぞれの sha256 を固定する。
- Neovim プラグインのピンは `install-pins.env` でなく `nvim/init.vim` の `Plug` 行に置く。40 桁の commit hash を指定し（タグは動かせる）、タグ名はコメントに書く。タグの無い commit を選ぶときは、その理由をコメントに書く。
- lazygit は版と、OS とアーキテクチャごとの公式アーカイブの sha256 を固定する。
- Linux の tmux は tmux-builds の版と、アーキテクチャごとのアーカイブの sha256 を固定する。macOS の tmux はピンせず、`PATH` 上の Homebrew の tmux を使う（[ADR-0005](docs/adr/0005-homebrew-tmux-on-macos.md)）。

### Neovim のブートストラップ

- **macOS / Linux**: 全プロファイルで公式 tarball を `~/.local/nvim/<version>/` に展開し、`~/.local/bin/nvim` から symlink する。PATH 上の既存 nvim は使わない（[ADR-0001](docs/adr/0001-pinned-neovim-binary.md)）。
- **macOS**: CPU の本来のアーキテクチャで tar.gz を選ぶ。`sysctl.proc_translated=1` なら arm64。
- **ピンを変えたとき**: `~/.local/bin` の `nvim`、`vi`、`tmux`（Linux）、`lazygit` が、インストーラが別の版に張った symlink なら、尋ねずにピンの版へ張り替え、前と後の指し先を表示する。インストーラが張ったものかは、指し先の文字列が `~/.local/<道具>/<版>/` の下の、その道具の実行ファイルかどうかで決める（前の版のディレクトリが消えていてもよい。ディレクトリへのリンクは含めない）。張り替えるのは新しい版の確認と展開の後で、張り替え自体を含め、どこで失敗しても前のリンクが残る。前の版のディレクトリは消さない。
- **`~/.local/bin/nvim`**: 上に当たらない別のものがあれば、置き換えずに止まる。
- **`~/.local/bin/vi`**: `~/.local/bin/nvim` と同じ実体への symlink。無ければ作り、正しければ何もせず、別の版へのリンクは張り替える（上の「ピンを変えたとき」）。それ以外の壊れた symlink、別の実体への symlink、通常ファイルは、何があるか（symlink なら指し先）を表示して置き換えるか確認する。断られたとき、または stdin が端末でないときは、置き換えずに非ゼロで止める。
- **git のエディタ**: `.gitconfig` に `core.editor` を書かない。git 既定の `vi` がこの Neovim になる。
- **Windows**: win64 zip をユーザー書き込み可能な場所に展開し、`bin` を PATH に追加する。権限で symlink が作れないときは、`init.vim` を `source` するスタブを書いて、その旨を出力する。

### vim-plug

`local` / `server` だけで、次の順に実行する。

1. `init.vim` のリンク後に、`plug.vim` を `stdpath('data')/site/autoload/` に置く。checksum が合わなければ上書きする。
2. `nvim --headless "+PlugInstall! --sync" +qa`。`!` が無いと、ピンを変えてもインストール済みのプラグインは動かない。
3. headless の Neovim で `nvim/check-plugins.vim` を読み、`g:plugs` の各ディレクトリがあり、ピンのあるプラグインの HEAD がピンと同じことを確かめる（clone やピンへの移動に失敗しても PlugInstall は 0 を返し得る）。違うプラグインは名前を表示する。プラグイン内のローカルの変更は捨てない。
4. どこかで失敗したら非ゼロで終了し、再実行できることを表示する。

### フォント

`nvim` セッティングの一部。macOS の `local` で `nvim` を入れる実行（引数なしを含む）だけが、プラグインの後に実行する。失敗したら非ゼロで終了する。

- 置くのは MesloLGS Nerd Font Mono の Regular / Bold / Italic / BoldItalic の 4 ファイルだけで、場所は `~/Library/Fonts` の直下。
- 4 つともピンと一致すれば何もダウンロードしない。無いか違うファイルは置き換え、名前を表示する。
- ダウンロード、確認、展開は `$TMPDIR` の下で行い、アーカイブと 4 ファイルのすべてがピンと一致してから移動する。移動の途中で止まっても、次の実行が直す。
- 実行のたび（ダウンロードしなかったときも）、入っていることと、Terminal.app でアイコンが出ないときに手で実行する `osascript` コマンドを表示する。コマンドは既定のプロファイルのフォントを変え、サイズは変えない。インストーラはこれを実行せず、Terminal.app の設定を読みも変えもしない。

### tmux

`tmux` セッティングは `local` と `server` にあり、`~/.tmux.conf` をリンクする。`local` では `~/.local/bin/tmux-project` もリンクし、`server` には入れない。本体の確認と取得は、リンクと vim-plug とフォントの後に行う。

- **macOS**: 何もダウンロードせず、`brew` も実行しない。呼び出し元の `PATH` にある `tmux` の `tmux -V` が最低版以降かを確かめる。無いか、版を出さないか、古ければ、ほかの選ばれたセッティング（`~/.tmux.conf` のリンクを含む）を済ませてから、`brew install tmux`（無い、版を出さない）か `brew upgrade tmux`（古い）を表示して非ゼロで終了する。入れてから再実行すれば通る。
- **Linux**: tmux-builds の静的バイナリを `~/.local/tmux/<version>/` に展開し、`~/.local/bin/tmux` から symlink する。Neovim と同じく、ディレクトリはダウンロード、sha256、展開、`tmux -V` の実行がすべて通ってから現れ、展開済みの版は再利用する。sha256 が合わなければ何も置かずに止まる。`~/.local/bin/tmux` が別の版へのリンクなら張り替え（Neovim の「ピンを変えたとき」）、ほかのものがあれば、置き換えずに止まる。
- 最低版は `install.sh` の 1 か所で決める。

### `~/.tmux.conf`

- 名前を出すプログラムは、このリポジトリが入れる Neovim（`prefix S`、ダブルクリック）と lazygit（`prefix G`）だけ。ほかのプログラム（コーディングツールなど）のための設定は書かない。
- tmux のプラグインもプラグインマネージャーも使わない（[.out-of-scope/tmux-plugins.md](.out-of-scope/tmux-plugins.md)）。
- `allow-passthrough` は off（既定）のまま書かない。`get-clipboard` は off にし、ペインのプログラムにクリップボードも tmux のバッファも読ませない。
- ベルのフック（`alert-bell`）は、control mode のクライアント（`-CC`）の tty には書かない。書くと制御の流れにバイトが混ざる。
- ホイールの割り当ては Neovim の `set mouse=` を前提にする。代替画面にいてマウスを求めていないペインにだけ上下の矢印キーを送り、それ以外は tmux の既定の動作にする。
- ダブルクリックした語は端末の出力なので信用せず、`#{q:}` を通してだけシェルに渡す。開くのは、絶対パスにしてファイルがあるときだけ。送り先は、ペインのオプション `@nvim_server` に Neovim が書いたサーバーのうち、応答したもの。

### `tmux-project`

iTerm2 は 1 つのアカウントの tmux に `-CC` で接続し、ほかのアカウントの素の tmux には ssh で入る（[ADR-0006](docs/adr/0006-tmux-cc-outside-plain-tmux-inside.md)）。

- `~/.tmux-project-local` は評価せずに読む。空行と `#` で始まる行は飛ばし、ほかの行は空白で区切った 2 つの欄。`repos` と `projects` はホームの下の相対ディレクトリで、それぞれ 1 回だけ。ほかの行は `<ウィンドウ名> <アカウント>` で、書いた順にウィンドウを作る。同じアカウントが 2 回あれば、同じセッションに入るウィンドウが 2 つできる。
- ウィンドウ名、アカウント、ディレクトリに使える文字は英字、数字、`.`、`_`、`-`（ディレクトリは `/` も。`..` は不可）。どれも tmux の引数か、シェルに入力する ssh のコマンドになるため。外れる行があれば、ファイル名、行番号、理由を表示し、tmux に触れずに非ゼロで止まる。
- プロジェクト名（bare リポジトリの名前から `.git` を除いたもの）は英字、数字、`_`、`-` だけ。tmux はセッション名の `.` と `:` を `_` に変えるため。使えない名前のリポジトリはメニューに出さず、そう表示する。
- メニューは一覧の番号だけを受け付け、それ以外は理由を表示して聞き直す。入力が尽きたら、セッションを作らずに非ゼロで終わる。
- `tmux-project <project>` は、そのセッションも `~/<repos>/<project>.git` も無ければ、何も作らずに非ゼロで止まる。
- `~/.tmux-project-local` が無ければ、リポジトリのテンプレートから作る `cp` コマンドを表示して非ゼロで止まる。テンプレートの場所は、リンクを辿った自分の実体から決める。テンプレートの `<...>` は使えない文字を含むので、書き換えるまで止まる。
- ウィンドウ `repo` 以外には、ssh のコマンドを `send-keys` で入力する。ssh が切れてもシェルが残り、履歴から入り直せる。そのコマンドはアカウントのシェルが sh、bash、zsh のどれでも同じに動き、`~/<projects>/<project>` が無ければホームで tmux を始め、そのことをキーを押すまでステータス行に出す。
- セッションは既定のサーバー（`-L` なし）に作り、最後に `exec tmux -CC attach -t <project>` で接続する。

### lazygit

`lazygit` セッティングは `local` と `server` にあり、macOS でも Linux でも本体を取得する。取得は、リンクと vim-plug とフォントと Linux の tmux の後に行う。

- **本体**: 公式のリリースアーカイブから `lazygit` だけを `~/.local/lazygit/<version>/` に取り出し、`~/.local/bin/lazygit` から symlink する。アーキテクチャは Neovim と同じく選ぶ（macOS は `sysctl.proc_translated=1` なら arm64）。ディレクトリが現れる条件（`lazygit --version` の実行まで）、展開済みの版の再利用、sha256 の不一致での停止、`~/.local/bin/lazygit` に別の版へのリンクやほかのものがあるときの扱いは、Linux の tmux と同じ。
- **設定**: `lazygit/config.yml` を、lazygit が読む場所にファイルとしてリンクする。`XDG_CONFIG_HOME` があれば `$XDG_CONFIG_HOME/lazygit/`、無ければ macOS は `~/Library/Application Support/lazygit/`、Linux は `~/.config/lazygit/`。lazygit は同じディレクトリに `state.yml` を書くので、ディレクトリはリンクしない。
- 設定に書くのは `update.days: 0`（更新を確かめない。版はピンで決める）と `os.editPreset: nvim`（編集のキーが `vim` を起動しないように）だけ。
- 呼び出し元の `PATH` の git が 2.32 より古い（無い、版を出さないを含む）ときも lazygit は入れ、起動しないことを警告して 0 で終了する。最低版 2.32 は `install.sh` の 1 か所で決める。

### zsh

- `.zshenv` / `.zprofile` / `.zshrc` / `.lscolors` は macOS / Linux の `portable` / `local` でリンクする。`server` には入れない。ログインシェルは変えない。
- bash のファイルは読まない。OS の違いは `.zshrc` の中で `$OSTYPE` で分ける。
- **`.zshenv`**: PATH だけを設定する。何も出力せず、外部コマンドを実行しない（`zsh -c` を遅くしないため）。brew はファイルの存在で探し、その `bin` / `sbin` を足す。
- **`.zshenv` の上書き**: 最後に `~/.zshenv-local` があれば読む。中身にも `.zshenv` の制約が適用され、ログインシェルでは 2 回読まれる。ここで PATH の先頭に足すと、下の順番の保証から外れる。
- **`.zprofile`**: `brew shellenv` を実行してから `.zshenv` を読み直す。
- どの種類のシェルでも、PATH の先頭は `~/.local/bin`、次が brew。macOS の `path_helper` が並べ替えた後もこの順になる。
- **`.zshrc`**: 環境変数のうち PATH は設定しない。`~/.lscolors` があれば読んで `LS_COLORS` を決める（無ければ未設定）。最後に `~/.zshrc-local` があれば読む。

### bash

- **`.bashrc` のプロンプト**: `__git_ps1` が定義されているときだけ、`PS1` にブランチの表示（`$(__git_ps1)`）を入れる。定義するのは `~/.git-prompt.sh` で、リンクするのは `local` だけ。`portable` / `server` では、システムの bash-completion が定義していない限りブランチ無しのプロンプトになり、エラーは出ない。
- **`.bashrc-snowleopard`**: 自分の `PS1` に `$(__git_ps1)` を持つが、ガードしない。`.bashrc` が `.bashrc-darwin` 経由で読んだ後に `PS1` を代入し直すので、この `PS1` は使われない。

### PowerShell

- `$PROFILE.CurrentUserAllHosts` に `powershell/profile.ps1` を dot-source する 1 行を追記する。
- 実行ポリシーは変更せず、読めない場合は警告と解除コマンドを出す。

### ファイルツリー（`nvim/tree.lua`）

- 幅は 18 桁で固定する。`winwidth`（既定 20）は今いるウィンドウを広げ、ツリーは 19 桁になるので、同じ 18 にする。切れる名前は `renderer.full_name` で、カーソルを合わせた行だけ全体を重ねて出す。
- ルートの行はディレクトリ名だけを出す（フルパスはツリーの幅で切れる）。
- netrw は無効にする。起動時にツリーを開くのは、Neovim にディレクトリを渡したときだけ。そのディレクトリをカレントにし、空の編集ウィンドウの横に開く。
- 開閉の状態は Neovim のタブ間で揃える。ツリーのウィンドウを `:q` で閉じても、全タブで閉じる。
- タブの最後のファイルのウィンドウ（フローティングでなく `buftype` が空のもの。ツリー、help、quickfix、ターミナルは数えない）を quit するときは、そのタブのツリーだけを閉じてから Neovim に処理させる。quit が拒否されたか取り消されたら、ツリーを戻す。これは `QuitPre` で行うので、閉じるキーは `:close` でなく `:quit` 系にする（Neovide の ⌘W / Ctrl+F4 は `:confirm quit`）。
- `<Space>e` と Neovide の ⌘B は、ツリーを読み込んだときだけ定義する。
- キーは nvim-tree の既定のまま。リポの `<C-k><C-k>` がツリー内でも効くように、ツリーの `<C-k>`（info）は `nowait` を外す。
- dotfile と git が無視するファイルは表示し、`.git` は隠す。
- git の状態は文字（`M` 変更、`S` ステージ済み、`U` 未追跡、`D` 削除、`R` 改名、`!` 衝突、`I` 無視）で出す。`termguicolors` は強制しない。

### mini.diff と Neogit（`nvim/git.lua`）

- mini.diff は `view = { style = "sign" }`。比べる相手は git の index なので、印はステージしていない変更だけに付き、未追跡のファイルには付かない。
- `<Space>d` は `MiniDiff.toggle_overlay` を呼ぶ。mini.diff が追っていないバッファ（ファイルツリーなど）では何もしない（`toggle_overlay` はそこではエラーになる）。
- mini.diff の既定のキー（`gh` / `gH`、`[h` `]h` `[H` `]H`）は変えない。
- `<Space>g` は `:Neogit`。開き方は Neogit の既定（`kind = "tab"`）のまま。
- 任意の連携（diff viewer、log pager、picker）のプラグインは入れない。
- mini.diff は git 2.38 以降が要る。インストーラは git の版を確かめない。

### 配色（`nvim/colors.vim`）

- 24 ビット色は `gbprod/nord.nvim`（diff は `fg`）、それ以外（Vim を含む）は `nordtheme/vim`。どちらも名前が `nord` なので、`nordtheme/vim` は runtimepath に入れず（`'on': []`）、パスで読む。
- Neovide と、読み込む時点で `termguicolors` が on の Neovim は `nord.nvim` で始める。ほかは `nordtheme/vim` で始め、起動後に `termguicolors` が on になったら `nord.nvim` に切り替える。
- `termguicolors` は設定しない。設定済みのオプションは、Neovim の自動判定が触らない。
- `background` は `dark` に固定する。端末の明るい背景を受けて `nord` が読み直されると、256 色のはずが `nord.nvim` になる。
- 256 色では、リンクでないハイライトのすべてに、GUI の色に RGB の二乗距離で最も近い番号（16〜255）を付ける。GUI の色が無いのに 0〜15 の色があるものは、色を外す。
- 背景は nord の `#2e3440` より暗い `#13161b` にする。どちらのスキームでも、背景がその色のハイライトを読み込みの後と起動後に塗り替える。文字色の `#2e3440` は変えない。
- ファイルツリーの背景は黒（`#000000`）。ステータスラインは 1 つのウィンドウだけ消せない（`laststatus` は全体の設定）ので、行を残して文字も背景も黒にする。
- 256 色の diff も、暗い背景に色付きの文字にする。
- ファイルツリーの git の印は、どの経路でも `nord.nvim` の色にする（変更は黄、未追跡は緑、削除は赤、無視は灰）。
- 現在のタブ（`TabLineSel`）は上書きしない。どちらのスキームも背景色で区別できる。
- 行末の空白（`WhitespaceEOL`）は、スキームを読むたびに nord の赤で定義し直す。プラグインが無いときは端末の赤。

### `LC_HAS_NERD_FONT`

ファイルツリーのアイコンを切り替える（[ADR-0004](docs/adr/0004-nerd-font-variable-lc-prefix.md)）。

- **読む側（Neovim）**: `1` はアイコンを出す。未設定か空なら、macOS の `local` だけ出す（Finder から開いた Neovide はシェルの変数を受け取らない）。それ以外の値は出さない。
- 出さないときは、ディレクトリの矢印を `▸` / `▾` にし、Nerd Font の字形はどこにも使わない。
- **設定する側（シェル）**: macOS の `local` の対話シェルが `1` を export する。値が空でなく設定済みなら変えない。zsh は `.zshrc`（`~/.zshrc-local` を読む前）、bash は `.bashrc-darwin`。どちらも `portable` でもリンクされるので、プロファイルファイルを読んで判定する。
- インストーラは `sshd` の設定を変えない。

### Neovide

`download-neovide.sh` は、DMG の checksum 確認の後、マウントの前に、Neovide の設定の `neovim-bin` を固定版の Neovim にする。マウントで止まっても設定は残る。

- **場所**: Finder から開いた Neovide が読む `$HOME/.config/neovide/config.toml`。GUI アプリはシェルの `XDG_CONFIG_HOME` を受け取らないので、`XDG_CONFIG_HOME` は無視する（`init.vim` の配置とは違う）。
- **値**: `$HOME/.local/bin/nvim` を展開した絶対パス（Neovide は `~` も `$HOME` も展開しない）。Neovim がまだ無くても書く。
- `neovim-bin` を設定する行は、有効でもコメントアウトでも利用者の決定とみなし、他の行は解釈しない。

| 設定ファイルの状態 | 動作 |
|--------------------|------|
| 無い | 説明コメントと `neovim-bin` の行だけで作る |
| 有効な行が期待値 | 何もしない |
| 有効な行が別の値 | 変えずに現在値と期待値を表示し、続行する |
| コメントアウトの行だけ | 何もしない（オプトアウト） |
| `neovim-bin` の行が無い | 説明コメントと行を先頭（どのテーブルより前）に足し、残りは変えない |
| symlink | 辿らず置き換えず、手で足す行を表示し、続行する |
| 読めない、書けない | パス、原因、次にすることを表示して非ゼロで止める |

- 書き込みは同じディレクトリの一時ファイルから rename し、中断しても元の内容が残る。

`nvim/neovide.vim` の `guifont` は、未設定なら MesloLGS Nerd Font Mono を先頭、Menlo を代わりにする。利用者が設定済みのフォントはそれより優先する。Neovim の `guifont` には空でない既定値があるので、未設定かどうかは値でなく `was_set` で判定する。

### `nvim/init.vim`

- `portable` ではプラグインを読まない。`vim -N -u` でも読める（Vim 8.0.1630 以降）。別の vimrc は作らない。
- Lua のプラグイン（nord.nvim、ファイルツリー、mini.diff、Neogit）は、`Plug` の列挙も設定も `has('nvim')` の中に置く。Vim に Lua を実行させない。設定は `nvim/tree.lua` と `nvim/git.lua` に置き、`neovide.vim` と同じくリンクせず、`init.vim` の実体と同じディレクトリから読む。
- Neovide 専用の設定は `nvim/neovide.vim` に置き、`g:neovide` があるときだけ読む。`neovide.vim` はリンクせず、`init.vim` の実体と同じディレクトリから読む。
- Neovide 専用のプラグインも、`g:neovide` で絞らずに列挙する。インストーラの headless な PlugInstall には `g:neovide` が無い。
- tmux の中の Neovim は（`portable` 以外）、自分のペインのオプション `@nvim_server` に `v:servername` を非同期で書く。`~/.tmux.conf` のダブルクリックはこれで Neovim を探す。
- 外部コマンドを呼ぶ `!` マップは `g:dotfiles_profile` や `has('unix')` でガードする。
- コマンドを実行するマップに素の矢印キーを使わない。`mouse=` では、ターミナルがスクロールを矢印キーとして送ることがある。
- 配色（nord）は `nvim/colors.vim` に置き、プラグインが揃っているときだけ読む。`tree.lua` と同じくリンクしない。ほかのプラグインが無くても読める（テストがこれだけを読み込む）。
- lint は ALE に任せ、保存時だけ走らせる。`perl -c` はファイル内のコードを実行するので、開いただけでは走らせない。
- CloudFormation テンプレートはファイル名でなく中身で判定する。YAML の最上位に `AWSTemplateFormatVersion` / `Resources` / `Transform` のいずれかがあるもの（JSON は対象外）。`cfn-lint` が無いマシンでは判定しない。
