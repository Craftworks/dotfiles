# Nerd Font の有無は `LC_HAS_NERD_FONT` で渡し、`sshd` の設定は変えない

アイコンを描くのは手元のターミナルなので、Nerd Font があるかどうかは、SSH 先の Neovim には手元から伝えるしかない。変数名に `LC_` を付けるのは、`ssh` がロケール用の `LC_*` をそのまま運ぶ構成が多いため。macOS の `ssh` は既定で `LC_*` を送り（`/etc/ssh/ssh_config` の `SendEnv`）、Debian と Ubuntu の `sshd` は既定で受け取る。どちらの設定も変えずに、SSH 先でもアイコンが出る。

## Considered Options

- `LC_` の無い名前にして、`SendEnv` と `sshd` の `AcceptEnv` を足す: 名前は素直だが、接続先ごとに root 権限で `sshd` の設定を変える必要がある。インストーラは `sshd` の設定を変えない。
- 変数を使わず、SSH 先では常にアイコンなし: 手元にフォントがあってもアイコンが出ない。
- SSH 先でも常にアイコンあり: フォントの無いターミナルから繋ぐと文字化けする。

## Consequences

- ロケールの変数ではないものが `LC_` の名前を持つ。
- `AcceptEnv` に変数名を列挙する構成（RHEL 9）には届かない。Amazon Linux 2023 の既定は未確認。届かないホストではアイコンが出ないだけで、そのホストで変数を設定すれば出る。
