# zsh の PATH は `.zshenv` で決め、`.zprofile` で決め直す

zsh の PATH は、`zsh -c` を含むどのシェルでも読まれる `.zshenv` で設定する。`~/.local/bin`（ピンした Neovim）を先頭に、brew を次に置く。`.zshenv` は外部コマンドを実行せず、brew の場所はファイルの存在で調べて `bin` / `sbin` だけを足す。ログインシェルでは、macOS の `/etc/zprofile` の `path_helper` と `brew shellenv` が PATH を並べ替えるので、`.zprofile` で `brew shellenv` を実行した後に `.zshenv` を読み直し、順番を戻す。エディタやエージェントが起動する非対話シェルでも、対話シェルと同じ nvim と brew のコマンドを使えるようにするため。

## Considered Options

- `.zprofile` が `.zshrc` を読む（bash の `.bash_profile` と同じ形）: 非対話シェルは `.zprofile` を読まないので PATH が通らない。対話のログインシェルでは `.zshrc` が 2 回実行される。
- `.zshenv` で `brew shellenv` を実行する: brew の知識を書き写さずに済むが、`zsh -c` のたびに brew を起動する。
- `.zshenv` の中で起動の種類（`-o interactive` / `-o login`）を見て分岐する: 判別はできるが、zsh がファイルを読む順番で分けるほうが分岐が要らない。
- PATH を `.zprofile` だけで設定する: macOS の Terminal はログインシェルなので普段は困らないが、非対話シェルで `~/.local/bin` が通らない。

## Consequences

- `.zshenv` は、brew が `bin` / `sbin` を使うことを決め打ちしている。brew が配置を変えたら直す。
- `.zshrc` で PATH を足すと、この順番の保証から外れる。
