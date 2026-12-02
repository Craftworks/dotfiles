# Neovim の LSP / 補完スタック

vim-lsp、denops、ddc などの LSP / 補完のプラグインは、`nvim/init.vim` に入れない。

## Why this is out of scope

コードの編集は Cursor でする。LSP は Cursor 側にあり、Neovim は軽い編集のための道具として使う。`portable` を含む、どのマシンでもすぐ起動することを優先する。
