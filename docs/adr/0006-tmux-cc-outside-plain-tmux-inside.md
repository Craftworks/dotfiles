# iTerm2 は 1 つのアカウントの tmux に `-CC` で接続し、ほかのアカウントの素の tmux には ssh で入る

macOS の `local` では、iTerm2 が `tmux-project` を実行するアカウントの tmux に `tmux -CC` で接続し、その tmux のウィンドウを iTerm2 のタブにする。そのアカウントで直接動くのは、ウィンドウ `repo` のシェルだけにする。ほかのアカウントでの作業は、各ウィンドウから `ssh -t <account>@localhost 'tmux new -A -s <project>'` で入った、そのアカウントの素の tmux の中で動かす。理由は次のとおり。

- 中のプロセスは、そのアカウントの tmux サーバーの下で動くので、ssh の接続が切れても止まらない。ウィンドウのシェルの履歴から入り直せる。
- パスのダブルクリックで Neovim に開く割り当ては、素の tmux のマウスの割り当てである。`-CC` ではマウスを iTerm2 が扱うので、この割り当てに届かない。
- 全画面のプログラム（TUI）は素の tmux が描き、control mode を通らない。どのプログラムも、`server` と同じ条件で動く。

セッションは既定の tmux サーバー（`-L` なし）にプロジェクトごとに 1 つ作る。iTerm2 のプロファイルは 1 つで、プロジェクトは接続ごとの全画面の Space で見分ける。`~/.tmux.conf` は、`-CC` で接続されるアカウントもほかのアカウントも同じ 1 つのファイルにする。

## Considered Options

- 素の tmux だけ（`-CC` を使わない）: iTerm2 のタブ、スクロール、検索がそのまま使えない。tmux のウィンドウを tmux のステータス行で切り替えることになる。
- `-CC` だけ（各アカウントで `tmux -CC` に直接つなぐ）: ダブルクリックの割り当てが届かず、TUI はすべて control mode を通って描かれる。接続が切れたときの入り直しも、アカウントごとに iTerm2 から行う。
- プロジェクトごとに別の tmux サーバー（`-L <project>`）: tmux の外から実行するコマンド（一覧、設定の読み直し、終了）のすべてに `-L` が要る。

## Consequences

- `-CC` で接続されるアカウントで `tmux new -A -s <project>` を実行すると、`-CC` で表示しているセッションそのものに入る。README はこれを注意として書く。
- ほかのアカウントの作成、リモートログイン、ssh の鍵は、インストーラでなく利用者が用意する（[.out-of-scope/installer-prepares-accounts.md](../../.out-of-scope/installer-prepares-accounts.md)）。
- `~/.tmux.conf` の、素の tmux のための設定（プレフィックス、ステータス行、マウス）は、`-CC` で接続されるアカウントでも読まれる。`-CC` の下では iTerm2 がこれらを使わないことを前提にする。
- ベルのフックは control mode のクライアントの tty に書かない。
