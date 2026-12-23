# シェル

## zsh

- `.zshenv` / `.zprofile` / `.zshrc` / `.lscolors` は macOS / Linux の `portable` / `local` でリンクする。`server` には入れない。ログインシェルは変えない。
- bash のファイルは読まない。OS の違いは `.zshrc` の中で `$OSTYPE` で分ける。
- **`.zshenv`**: PATH だけを設定する。何も出力せず、外部コマンドを実行しない（`zsh -c` を遅くしないため）。brew はファイルの存在で探し、その `bin` / `sbin` を足す。
- **`.zshenv` の上書き**: 最後に `~/.zshenv-local` があれば読む。中身にも `.zshenv` の制約が適用され、ログインシェルでは 2 回読まれる。ここで PATH の先頭に足すと、下の順番の保証から外れる。
- **`.zprofile`**: `brew shellenv` を実行してから `.zshenv` を読み直す。
- どの種類のシェルでも、PATH の先頭は `~/.local/bin`、次が brew。macOS の `path_helper` が並べ替えた後もこの順になる。
- **`.zshrc`**: 環境変数のうち PATH は設定しない。`~/.lscolors` があれば読んで `LS_COLORS` を決める（無ければ未設定）。最後に `~/.zshrc-local` があれば読む。

## bash

- **`~/.bash_aliases`**: 読むのは `.bashrc` だけで、どの OS でも 1 回。
- **bash の上書き**: `.bashrc` が最後に `~/.bashrc-local` があれば読むので、それまでの変数、エイリアス、`PS1` をすべて上書きできる。無ければ何も出力せず、`.bashrc` の終了ステータスも 0 のまま。bash の上書きファイルはこれだけで、`~/.bash_aliases-local` は無い。
- **`.bashrc` のプロンプト**: `__git_ps1` が定義されているときだけ、`PS1` にブランチの表示（`$(__git_ps1)`）を入れる。定義するのは `~/.git-prompt.sh` で、リンクするのは `local` だけ。`portable` / `server` では、システムの bash-completion が定義していない限りブランチ無しのプロンプトになり、エラーは出ない。
- **`.bashrc-snowleopard`**: 自分の `PS1` に `$(__git_ps1)` を持つが、ガードしない。`.bashrc` が `.bashrc-darwin` 経由で読んだ後に `PS1` を代入し直すので、この `PS1` は使われない。

## PowerShell

- `$PROFILE.CurrentUserAllHosts` に `powershell/profile.ps1` を dot-source する 1 行を追記する。
- 実行ポリシーは変更せず、読めない場合は警告と解除コマンドを出す。
