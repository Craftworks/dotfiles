# Neovide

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
