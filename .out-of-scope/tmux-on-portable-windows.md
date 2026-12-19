# `portable` と Windows の tmux

`tmux` セッティングは `local` と `server` だけにあり、`portable` と Windows には入れない。

## Why this is out of scope

`portable` は借り物や一時的なマシンなので、入れるものを最小限にする。そこでの作業は素のターミナルで足りる。Windows では tmux がそのままでは動かず、WSL などが要る。Windows のインストールには WSL を求めない（[windows-posix-toolchain.md](windows-posix-toolchain.md)）。
