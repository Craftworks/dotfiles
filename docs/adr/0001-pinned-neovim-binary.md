# PATH 上の nvim は使わず、ピンした公式バイナリを使う

macOS / Linux では、Homebrew やパッケージマネージャで入れた nvim が既にあっても使わず、`install-pins.env` でピンした公式 tarball を `~/.local/nvim/<version>/` に展開して使う。どのマシンでも同じバージョンの Neovim で `init.vim` が動くようにするため。パッケージマネージャ版は、マシンごとにバージョンが違い、古いものも多い。

## Considered Options

- PATH 上の nvim があればそれを使う: 手間は少ないが、バージョンがマシンごとに違う。
