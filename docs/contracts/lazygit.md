# lazygit

`lazygit` セッティングは `local` と `server` にあり、macOS でも Linux でも本体を取得する。取得は、リンクと vim-plug とフォントと Linux の tmux の後に行う。

- **本体**: 公式のリリースアーカイブから `lazygit` だけを取り出す。アーキテクチャ、展開、再利用、リンクの扱いは [installer.md](installer.md) の「本体のダウンロード」。
- **設定**: `lazygit/config.yml` を、lazygit が読む場所にファイルとしてリンクする。`XDG_CONFIG_HOME` があれば `$XDG_CONFIG_HOME/lazygit/`、無ければ macOS は `~/Library/Application Support/lazygit/`、Linux は `~/.config/lazygit/`。lazygit は同じディレクトリに `state.yml` を書くので、ディレクトリはリンクしない。
- 設定に書くのは `update.days: 0`（更新を確かめない。版はピンで決める）と `os.editPreset: nvim`（編集のキーが `vim` を起動しないように）だけ。
- 呼び出し元の `PATH` の git が 2.32 より古い（無い、版を出さないを含む）ときも lazygit は入れ、起動しないことを警告して 0 で終了する。最低版 2.32 は `install.sh` の 1 か所で決める。
