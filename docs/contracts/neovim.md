# Neovim

## Neovim のブートストラップ

- **macOS / Linux**: 全プロファイルで公式 tarball（tar.gz）を使う。展開、再利用、リンクの扱いは [installer.md](installer.md) の「本体のダウンロード」。PATH 上の既存 nvim は使わない（[ADR-0001](../adr/0001-pinned-neovim-binary.md)）。
- **`~/.local/bin/vi`**: `~/.local/bin/nvim` と同じ実体への symlink。無ければ作り、正しければ何もせず、別の版へのリンクは張り替える（[installer.md](installer.md) の「本体のダウンロード」の「ピンを変えたとき」）。それ以外の壊れた symlink、別の実体への symlink、通常ファイルは、何があるか（symlink なら指し先）を表示して置き換えるか確認する。断られたとき、または stdin が端末でないときは、置き換えずに非ゼロで止める。
- **git のエディタ**: `.gitconfig` に `core.editor = vi` を書き、git にこの Neovim を開かせる。git の既定には任せない。パッケージによって違い、Ubuntu では `vi` でなく `editor` になる。
- **Windows**: win64 zip をユーザー書き込み可能な場所に展開し、`bin` を PATH に追加する。権限で symlink が作れないときは、`init.vim` を `source` するスタブを書いて、その旨を出力する。

## vim-plug

`local` / `server` だけで、次の順に実行する。

1. `init.vim` のリンク後に、`plug.vim` を `stdpath('data')/site/autoload/` に置く。checksum が合わなければ上書きする。
2. `nvim --headless "+PlugInstall! --sync" +qa`。`!` が無いと、ピンを変えてもインストール済みのプラグインは動かない。
3. headless の Neovim で `nvim/check-plugins.vim` を読み、`g:plugs` の各ディレクトリがあり、`commit` を指定したプラグインの HEAD がピンと同じことを確かめる（clone やピンへの移動に失敗しても PlugInstall は 0 を返し得る）。違うプラグインは名前を表示する。プラグイン内のローカルの変更は捨てない。
4. どこかで失敗したら非ゼロで終了し、再実行できることを表示する。

## `nvim/init.vim`

- `portable` ではプラグインを読まない。`vim -N -u` でも読める（Vim 8.0.1630 以降）。別の vimrc は作らない。
- Lua のプラグイン（nord.nvim、ファイルツリー、mini.diff、Neogit）は、`Plug` の列挙も設定も `has('nvim')` の中に置く。Vim に Lua を実行させない。設定は `nvim/tree.lua` と `nvim/git.lua` に置き、`neovide.vim` と同じくリンクせず、`init.vim` の実体と同じディレクトリから読む。
- Neovide 専用の設定は `nvim/neovide.vim` に置き、`g:neovide` があるときだけ読む。`neovide.vim` はリンクせず、`init.vim` の実体と同じディレクトリから読む。
- Neovide 専用のプラグインも、`g:neovide` で絞らずに列挙する。インストーラの headless な PlugInstall には `g:neovide` が無い。
- tmux の中の Neovim は（`portable` 以外）、自分のペインのオプション `@nvim_server` に `v:servername` を非同期で書く。`~/.tmux.conf` のダブルクリックはこれで Neovim を探す。
- 外部コマンドを呼ぶ `!` マップは `g:dotfiles_profile` や `has('unix')` でガードする。
- コマンドを実行するマップに素の矢印キーを使わない。`mouse=` では、ターミナルがスクロールを矢印キーとして送ることがある。
- 個人のスニペットはリポに入れない。置き場は、Neovim では `stdpath('config')` の `snippets`、Vim では `~/.vim/snippets`。無くても作らず、起動時に何も表示しない。
- 配色（nord）は `nvim/colors.vim` に置き、プラグインが揃っているときだけ読む。`tree.lua` と同じくリンクしない。ほかのプラグインが無くても読める（テストがこれだけを読み込む）。
- lint は ALE に任せ、保存時だけ走らせる。`perl -c` はファイル内のコードを実行するので、開いただけでは走らせない。
- CloudFormation テンプレートはファイル名でなく中身で判定する。YAML の最上位に `AWSTemplateFormatVersion` / `Resources` / `Transform` のいずれかがあるもの（JSON は対象外）。`cfn-lint` が無いマシンでは判定しない。

## ファイルツリー（`nvim/tree.lua`）

- 幅は 18 桁で固定する。`winwidth`（既定 20）は今いるウィンドウを広げ、ツリーは 19 桁になるので、同じ 18 にする。切れる名前は `renderer.full_name` で、カーソルを合わせた行だけ全体を重ねて出す。
- ルートの行はディレクトリ名だけを出す（フルパスはツリーの幅で切れる）。
- netrw は無効にする。起動時にツリーを開くのは、Neovim にディレクトリを渡したときだけ。そのディレクトリをカレントにし、空の編集ウィンドウの横に開く。
- 開閉の状態は Neovim のタブ間で揃える。ツリーのウィンドウを `:q` で閉じても、全タブで閉じる。
- タブの最後のファイルのウィンドウ（フローティングでなく `buftype` が空のもの。ツリー、help、quickfix、ターミナルは数えない。判定は `nvim/tabline.lua` の `file_windows` だけに置く）を quit するときは、そのタブのツリーだけを閉じてから Neovim に処理させる。quit が拒否されたか取り消されたら、ツリーを戻す。これは `QuitPre` で行うので、閉じるキーは `:close` でなく `:quit` 系にする（Neovide の ⌘W / Ctrl+F4 は `:confirm quit`）。
- `<Space>e` と Neovide の ⌘B は、ツリーを読み込んだときだけ定義する。
- キーは nvim-tree の既定のまま。リポの `<C-k><C-k>` がツリー内でも効くように、ツリーの `<C-k>`（info）は `nowait` を外す。
- dotfile と git が無視するファイルは表示し、`.git` は隠す。
- git の状態は文字（`M` 変更、`S` ステージ済み、`U` 未追跡、`D` 削除、`R` 改名、`!` 衝突、`I` 無視）で出す。`termguicolors` は強制しない。

## タブ行（`nvim/tabline.lua`）

- `tree.lua` が読み込み、ファイルツリーを使うところだけで `tabline` を設定する。Vim と `portable` は既定のタブ行のまま。`showtabline` は変えない。プラグインが無くても読める（テストがこれだけを読み込む）。
- タブの名前は、今のウィンドウのもの。それがツリーなら、同じタブのファイルのウィンドウ（定義は「ファイルツリー」）の名前にする。直前に使っていたものがファイルのウィンドウならそれ、でなければ最初のもの。1 つも無ければ、ツリーの名前のまま。選択中のタブもほかのタブも同じ規則。
- ほかの見た目は既定のタブ行に合わせる: ウィンドウの数、変更ありの `+`、縮めたディレクトリ、名前の無いバッファの表示、幅を超える名前は左から切る、ハイライト、マウスが有効なところでのクリックと右端の `X`。タブの幅の分け方と、入りきらないタブを右で切ることも同じで、`X` はタブがいくつあっても残る。
- 右で切る位置が全角の文字の途中に当たると、既定はその左半分を `X` の横に残すが、こちらは空白にする。
- 自前のタブ行では、Neovim がハイライトを `TabLineFill` に重ねて描く。`TabLine` に背景色の無い 24 ビット色の nord では、選択していないタブの背景が、既定（通常の背景色）と違って空き部分と同じ色になる。256 色では既定と同じ。

## mini.diff と Neogit（`nvim/git.lua`）

- mini.diff は `view = { style = "sign" }`。比べる相手は git の index なので、印はステージしていない変更だけに付き、未追跡のファイルには付かない。
- `<Space>d` は `MiniDiff.toggle_overlay` を呼ぶ。mini.diff が追っていないバッファ（ファイルツリーなど）では何もしない（`toggle_overlay` はそこではエラーになる）。
- mini.diff の既定のキー（`gh` / `gH`、`[h` `]h` `[H` `]H`）は変えない。
- `<Space>g` は `:Neogit`。開き方は Neogit の既定（`kind = "tab"`）のまま。
- 任意の連携（diff viewer、log pager、picker）のプラグインは入れない。
- mini.diff は git 2.38 以降が要る。インストーラは git の版を確かめない。

## 配色（`nvim/colors.vim`）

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

## `LC_HAS_NERD_FONT`

ファイルツリーのアイコンを切り替える（[ADR-0004](../adr/0004-nerd-font-variable-lc-prefix.md)）。

- **読む側（Neovim）**: `1` はアイコンを出す。未設定か空なら、macOS の `local` だけ出す（Finder から開いた Neovide はシェルの変数を受け取らない）。それ以外の値は出さない。
- 出さないときは、ディレクトリの矢印を `▸` / `▾` にし、Nerd Font の字形はどこにも使わない。
- **設定する側（シェル）**: macOS の `local` の対話シェルが `1` を export する。値が空でなく設定済みなら変えない。zsh は `.zshrc`（`~/.zshrc-local` を読む前）、bash は `.bashrc-darwin`。どちらも `portable` でもリンクされるので、プロファイルファイルを読んで判定する。
- インストーラは `sshd` の設定を変えない。
