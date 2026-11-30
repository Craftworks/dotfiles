# AGENTS.md

## rules

変更の種類に応じて、[Craftworks/dotfiles-ai](https://github.com/Craftworks/dotfiles-ai) の `.claude/rules/` から該当する rule を読んでから作業する。

| 変更 | 読む rule |
|------|-----------|
| インストーラ（ダウンロード、リンク、再実行、失敗時の扱い） | `robustness.md` |
| ピン留め値、プロファイルファイルなどの正本 | `ssot-contracts.md` |
| ディレクトリ構成、スクリプトの分け方 | `architecture.md` |
| README / SPEC / PROMPT / この文書 | `change-discipline.md` |
| 非目標に触れる変更 | `product-spine.md` |

## 作業の進め方

- 作業前に [PROMPT.md](PROMPT.md) を読む。実装の契約、非目標、進捗はそこにある。
- 挙動を変えたら、同じコミットで PROMPT.md の契約と進捗、[SPEC.md](SPEC.md) の記述を直す。
- インストール手順が変わったら [README.md](README.md) を直す。

## 文書に書くこと

- **SPEC.md**: 公開用。何が入るかだけ。実装の規則、経緯、選定理由、非目標は書かない。
- **README.md**: インストールの入口だけ。
- **PROMPT.md**: 開発の方向性（非目標、実装の契約）と進捗。

バージョンと sha256 の正本は `install-pins.env`、Neovim のプラグイン一覧の正本は `nvim/init.vim`。どの文書にも書き写さない。
