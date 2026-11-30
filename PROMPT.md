# PROMPT.md

## 非目標

- OS 別の git ブランチ。
- Cursor の rules / skills をこのリポに含めること。
- Neovim の LSP / 補完スタック（vim-lsp、denops、ddc など）。LSP は Cursor 側。
- `portable` / `server` への Neovide などの GUI エディタ。
- macOS / Windows の `server` プロファイル。
- Windows で WSL / Git Bash / Make を必須にすること。

## 実装の契約

### リポジトリ

- リポ内に symlink を置かない。ホームからリポ内ファイルへのリンクはインストーラが作る。
- `.gitignore` はこのリポ専用で、`~/.gitignore` にリンクしない。
- マシン固有の上書きは gitignore 済みの `*-local` と `powershell/profile.local.ps1`。

### プロファイルファイル

- `~/.dotfiles-profile` に `portable` / `local` / `server` のいずれか 1 行だけを書く。OS は書かない。
- インストーラは OS を聞かずに判定し、プロファイルだけを聞く。`server` を linux 以外で選んだら中止する。

### ピン留め

- `install-pins.env` は `KEY='value'` 行のみ。両インストーラとも評価せずに読み、値をスクリプトに複製しない。
- `latest` やブランチ追従はしない。

### Neovim のブートストラップ

- **macOS / Linux**: 全プロファイルで公式 tarball を `~/.local/nvim/<version>/` に展開し、`~/.local/bin/nvim` から symlink する。PATH 上の既存 nvim（Homebrew、パッケージマネージャ）は使わない。
- **macOS**: CPU の本来のアーキテクチャで tar.gz を選ぶ。`sysctl.proc_translated=1` なら arm64。
- **`~/.local/bin/vi`**: `~/.local/bin/nvim` と同じ実体への symlink。無ければ作り、正しければ何もしない。壊れた symlink、別の実体への symlink、通常ファイルは、何があるか（symlink なら指し先）を表示して置き換えるか確認する。断られたとき、または stdin が端末でないときは、置き換えずに非ゼロで止める。
- **git のエディタ**: `.gitconfig` に `core.editor` を書かない。git 既定の `vi` がこの Neovim になる。
- **Windows**: win64 zip をユーザー書き込み可能な場所に展開し、`bin` を PATH に追加する。権限で symlink が作れないときは、`init.vim` を `source` するスタブを書いて、その旨を出力する。

### vim-plug

`local` / `server` だけで、次の順に実行する。

1. `init.vim` のリンク後に、`plug.vim` を `stdpath('data')/site/autoload/` に置く。checksum が合わなければ上書きする。
2. `nvim --headless "+PlugInstall --sync" +qa`
3. `g:plugs` の各ディレクトリの存在を確認する（Neovim は clone 失敗でも 0 を返し得る）。
4. どこかで失敗したら非ゼロで終了し、再実行できることを表示する。

### PowerShell

- `$PROFILE.CurrentUserAllHosts` に `powershell/profile.ps1` を dot-source する 1 行を追記する。
- 実行ポリシーは変更せず、読めない場合は警告と解除コマンドを出す。

### `nvim/init.vim`

- `portable` ではプラグインを読まない。`vim -N -u` でも読める（Vim 8.0.1630 以降）。別の vimrc は作らない。
- 外部コマンドを呼ぶ `!` マップは `g:dotfiles_profile` や `has('unix')` でガードする。

## 進捗

- [x] README の手順が SPEC と一致。
- [x] `main` を公開し、`darwin` / `ubuntu` はタグを打って削除。
- [ ] 対話インストールが SPEC のプロファイル一覧どおりに動く。
- [x] `nvim/init.vim` から LSP / 補完スタックを削除。
- [x] `local` / `server` で vim-plug と PlugInstall を自動化（Unix / Windows）。
- [x] Windows で Neovim の zip ブートストラップと PowerShell profile の有効化。
- [x] macOS の tar.gz ブートストラップ（Intel / Apple Silicon 判別）。
- [x] macOS で `vi` が Neovim を起動する（`~/.local/bin/vi`）。
- [ ] Linux で全プロファイル tarball 化と `~/.local/bin/vi` を実機確認する。
- [ ] Windows で `vi` が Neovim を起動する（`vi.cmd`）。
- [ ] `local` で Cursor の settings / keybindings をリンク（`cursor/` がまだ無い）。
- [ ] macOS / Windows の `local` で、Neovide を入れるかどうかをインストーラが質問する（現状は macOS のみ `download-neovide.sh` を別途実行、Windows は手段なし）。

### legacy の削除条件

`_install.sh` / `_uninstall.sh` / `Makefile` は次をすべて満たすまで削除しない。

- [ ] `install.sh` が `.my.cnf` をプロファイルに応じてリンクする。
- [ ] `install.sh` / `Install-Dotfiles.ps1` に uninstall がある。
