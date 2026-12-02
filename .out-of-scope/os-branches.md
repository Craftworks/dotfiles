# OS 別の git ブランチ

OS ごとにブランチ（`darwin` / `ubuntu`）を分けることはしない。`main` 1 本にする。

## Why this is out of scope

ブランチを分けると、共通の変更を毎回すべてのブランチに入れ直すことになり、ブランチ同士がずれていく。OS ごとの違いは `.bashrc-darwin` / `.bashrc-linux` のように、OS の名前を付けたファイルで分ける。

過去の `darwin` / `ubuntu` ブランチは、タグを打って削除した。
