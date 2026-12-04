# インストーラの絞り込みは処理ごとでなくセッティングごとにする

`install.sh` に渡す引数は、`nvim` / `zsh` / `bash` / `screen` / `git` / `cursor` のようなセッティングの名前にする。バイナリの取得、リンク、PlugInstall のような処理の名前にはしない。利用者は「zsh を入れる」「nvim を入れ直す」のように道具の単位で考えるため。また、プラグインは `init.vim` のリンクが無いと入らないので、同じ `nvim` にまとめておけば、セッティングの間に順序の依存が生じない。

## Considered Options

- 処理ごと（`nvim` = バイナリだけ、`links`、`plugins`）: PlugInstall だけを回せる。ただし `plugins` が `links` に依存するので、組み合わせの順序を利用者が知っている必要がある。
