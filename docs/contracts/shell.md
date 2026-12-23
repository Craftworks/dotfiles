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
- **bash の上書き**: `.bashrc` は、すべての設定の後に `~/.bashrc-local` があれば読むので、それまでの変数、エイリアス、`PS1` をすべて上書きできる。後に残るのは、下の「足りないときの表示」だけ。無ければ何も出力しない。どちらでも `.bashrc` の終了ステータスは 0。bash の上書きファイルはこれだけで、`~/.bash_aliases-local` は無い。
- **git の補完とプロンプトの読み込み**: リポジトリに写しを置かず、`PATH` 上の git に付属するファイルを使う。対話シェルだけが、システムの補完の設定（Homebrew、`/etc/bash_completion`）の後に、まだ無いものだけを読む。定義済みのものは置き換えない。
  - 探す場所は `git --exec-path` からの相対パスで、候補は `.bashrc` の `_dotfiles_git_file` にだけ書く。`git --exec-path` が失敗するか何も出さなければ、何も読まず、エラーも出さない。
  - 補完を先に読む。git 1.7.12 より前は、`__git_ps1` が補完のファイルにある。
  - 補完は、`complete -p git` か `complete -p -D` が成功すれば「ある」とみなす。bash-completion 2 は、既定の補完（`-D`）を通じて、最初の Tab で git の補完を読む。
  - Command Line Tools も Xcode も無い Mac の `/usr/bin/git` は、実行するとインストールのダイアログを開くスタブ。`xcode-select -p` が成功しない限り実行せず、git が無いものとして扱う。
- **`.bashrc` のプロンプト**: `__git_ps1` があるかをプロンプトを出すたびに調べ、あればブランチと印を、無ければ何も出さない。エラーは出ない。
- **プロンプトの印**: `GIT_PS1_SHOWDIRTYSTATE`、`GIT_PS1_SHOWSTASHSTATE`、`GIT_PS1_SHOWUNTRACKEDFILES` を `1`、`GIT_PS1_SHOWUPSTREAM` を `auto` にする。export しないシェル変数で、`~/.bashrc-local` より前に置くので、そこで変えられる。大きいリポジトリで遅ければ、そのリポジトリで `git config bash.showDirtyState false` と `git config bash.showUntrackedFiles false` を実行して止める。
- **足りないときの表示**: `~/.bashrc-local` を読んだ後も補完か `__git_ps1` が無ければ、それぞれについて `[WARN]` を stderr に出し、何が無いかと、パッケージを入れるか `~/.bashrc-local` で読むことを示す。bash を呼ぶプログラムに見せないため、次のすべてを満たすときだけ出す: 対話のログインシェル、`-c` での起動でない、stderr が端末、git がある（スタブは無いものとする）。
- **`.bashrc-snowleopard`**: 自分の `PS1` に `$(__git_ps1)` を持つが、ガードしない。`.bashrc` が `.bashrc-darwin` 経由で読んだ後に `PS1` を代入し直すので、この `PS1` は使われない。

## PowerShell

- `$PROFILE.CurrentUserAllHosts` に `powershell/profile.ps1` を dot-source する 1 行を追記する。
- 実行ポリシーは変更せず、読めない場合は警告と解除コマンドを出す。
