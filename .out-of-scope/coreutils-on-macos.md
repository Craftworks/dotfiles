# macOS への coreutils のインストール

インストーラは、macOS に GNU coreutils（`gls`）を入れない。`gls` が無い Mac の `ls` では、リンク切れが正常なリンクと同じ色で出る。

## Why this is out of scope

違いが出るのは `ls` の色だけで、Tab 補完の一覧ではリンク切れを区別できる。そのためにインストーラを Homebrew に依存させない。`brew install` を実行しないのは、起動に必要な tmux でも同じ（[ADR-0005](../docs/adr/0005-homebrew-tmux-on-macos.md)）。Homebrew が無い Mac や、Homebrew を別のアカウントが管理している Mac もある。

区別したい利用者は `brew install coreutils` で入れる。`.zshrc` は `gls` があれば使うので、ほかの設定は要らない。
