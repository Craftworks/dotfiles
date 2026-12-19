# Neovim の LSP / 補完スタック

vim-lsp、denops、ddc などの LSP / 補完のプラグインは、`nvim/init.vim` に入れない。

## Why this is out of scope

コードの大半は別の道具が書く。Neovim はコードを読む、変更をレビューする、少し直すための道具で、LSP や補完が要るほどの編集はしない。`portable` を含む、どのマシンでもすぐ起動することを優先する。
