# AGENTS.md

## rules

変更の種類に応じて、[Craftworks/dotfiles-ai](https://github.com/Craftworks/dotfiles-ai) の `.claude/rules/` から該当する rule を読んでから作業する。

| 変更 | 読む rule |
|------|-----------|
| インストーラ（ダウンロード、リンク、再実行、失敗時の扱い） | `robustness.md` |
| ピン留め値、プロファイルファイルなどの正本 | `ssot-contracts.md` |
| ディレクトリ構成、スクリプトの分け方 | `architecture.md` |
| README / SPEC / CONTRACTS / この文書 | `change-discipline.md` |
| 非目標（`.out-of-scope/`）に触れる変更 | `product-spine.md` |

## 作業の進め方

- 作業前に [CONTRACTS.md](CONTRACTS.md) を読む。実装の契約はそこにある。
- 原因が依存先（プラグイン、外部ツール）にある挙動は直さない。回避コードを書かず、PR に制限として書く。回避が必要だと考えたら、着手前に聞く。
- 挙動を変えたら、同じコミットで CONTRACTS.md と [SPEC.md](SPEC.md) の記述を直す。未実装だった機能ができたら、SPEC の「未実装」の注記を外す。
- インストール手順が変わったら [README.md](README.md) を直す。
- 進捗は GitHub Issues で管理し、文書には書かない。

## 文書に書くこと

- **SPEC.md**: 公開用。何が入るかだけ。実装の規則、経緯、選定理由、非目標は書かない。
- **README.md**: インストールの入口だけ。
- **CONTRACTS.md**: 実装の契約。
- **.out-of-scope/**: やらないことと、その理由。
- **docs/adr/**: 決定とその理由。
- **GLOSSARY.md**: 用語。
- **docs/agents/**: Matt Pocock ワークフローのスキル用設定（issue tracker、triage ラベル、用語・ADR の置き場の指定）。製品の事実、実装の契約、進捗は書かない。

バージョンと sha256 の正本は `install-pins.env`、Neovim のプラグイン一覧とプラグインのピン（commit hash）の正本は `nvim/init.vim`。どの文書にも書き写さない。

## Agent skills

### Issue tracker

Issues live in GitHub Issues for Craftworks/dotfiles (`gh` CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-label vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
