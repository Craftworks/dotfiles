# macOS の tmux はピンせず、Homebrew の tmux 3.5 以降を使う

macOS では tmux をダウンロードせず、`PATH` 上の tmux（Homebrew で入れたもの）が 3.5 以降かだけを確かめる。Linux では、Neovim と同じく tmux-builds の静的バイナリをピンして使う。macOS は、どのマシンでも同じバージョンを使うという [ADR-0001](0001-pinned-neovim-binary.md) の例外になる。

ピンできる tmux-builds の macOS 版は jemalloc を使わずにビルドされている。macOS のシステムのアロケータでは、コピーモードに入ったときに tmux サーバーが異常終了することがあり（[tmux#5385](https://github.com/tmux/tmux/issues/5385)）、tmux 3.7c から macOS では jemalloc が既定になった。サーバーが落ちると、その中のプロセスがすべて止まり、tmux の中でプロセスを動かし続けるという目的に反する。Homebrew の tmux は jemalloc とリンクされている。

## Considered Options

- tmux-builds の macOS 版をピンする: どのマシンでも同じバージョンになるが、上の異常終了が起こり得る。macOS 15 以降も要る。
- jemalloc 入りでソースからビルドする: コンパイラ、libevent、jemalloc が要る。
- インストーラが `brew install tmux` を実行する: インストーラが Homebrew に依存する。

## Consequences

- macOS の tmux のバージョンはマシンごとに違い、`brew upgrade` で変わる。
- `~/.tmux.conf` は最低版 3.5 で読める構文にとどめ、新しい構文を使うときは最低版の確認を上げる。
- macOS の tmux は利用者が Homebrew で入れ、上げる。インストーラは確かめるだけ（[CONTRACTS.md](../../CONTRACTS.md) の tmux）。
