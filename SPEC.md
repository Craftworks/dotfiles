# Dotfiles 仕様書

Craftworks 個人用 dotfiles。**リポジトリ1本・trunk 1本・依存最小**。自分の Mac / Windows / Linux サーバーだけでなく、ネットカフェや緊急時に借りたマシンでも、慣れた環境を最短で再現することを目的とする。

本書は設計・実装の**契約**である。README は入口だけ（目的、インストールの実行方法、本書へのリンク）。

## 目的（Goals）

- 制御できない OS 上でも、**前提を最小限**（clone + インストーラ実行）にして、慣れた環境を素早く再現する。
- 自分のマシンでは **同じリポジトリ**のまま、リッチなプロファイル（`local`）を使う。OS ごとにブランチを分けない。
- **ターミナル Neovim** の操作感を、macOS ターミナル・Cursor 統合ターミナル・Linux の SSH/screen で揃える。
- **Cursor** を主 IDE とし、rules / skills は **別リポジトリ**で管理する。

## やらないこと（Non-goals）

- OS 別 git ブランチ（`darwin` / `ubuntu` / `windows`）の新設・復活。
- このリポに Cursor の rules / skills を含めること。
- ターミナル Neovim で IDE と同等の体験（dotfiles に LSP 一式は載せない。LSP は Cursor 側）。
- `portable` / `server` で Neovide（および GUI エディタ一般）を入れること。
- macOS / Windows で `server` プロファイルをサポートすること（`server` は **Linux のみ**）。
- Windows で WSL や Git Bash を**必須**にすること（Windows のシェルは **PowerShell**）。

## リポジトリと git

| 項目 | 決定 |
|------|------|
| trunk | 現代化したツリーを初公開するときに `master` → `main` へリネーム |
| レガシーブランチ | リモートの `darwin` / `ubuntu` にタグ（例: `archive/darwin-2026`）を打ってから削除 |
| 未公開分 | かつてローカルが古い `origin/master` より約31コミット先行していた。`main` への初 push を新しい基準とする |
| ドキュメント | 拡張子は `.md`（`README.mkdn` → `README.md` など） |
| リポ**内**の symlink | 追跡しない。インストーラが **ホーム → リポ内ファイル** のリンクを作る |
| リポの `.gitignore` | **このリポジトリ専用**。`~/.gitignore` にはリンクしない。業務リポの除外は各プロジェクトの `.gitignore` で管理する |
| 秘密情報 | コミットしない。マシン固有の上書きは、必要なら gitignore 済みの `*-local` 等 |

## インストールモデル

### 2つの軸

1. **OS** — インストーラが自動判定（`darwin` / `linux` / `windows`）。**OS は聞かない**。
2. **プロファイル** — 対話で選択: `portable` / `local` / `server`。

### プロファイルファイル（Vim 挙動の SSOT）

- パス: **`~/.dotfiles-profile`**（名前・場所は固定）。
- 内容: **1行だけ**。プロファイル名のみ（`portable` / `local` / `server`）。
- OS はこのファイルに書かない。インストーラ・スクリプトが実行時に OS を判定する。

### 対話フロー（概念）

```
OS を検出
  → portable | local | server を質問
  → 検証（server は OS が linux のときだけ可）
  → ~/.dotfiles-profile を書き込み
  → プロファイルに応じて OS 別のリンク / ブートストラップを実行
```

### プロファイル一覧

| プロファイル | 想定 | Linux | macOS | Windows |
|--------------|------|-------|-------|---------|
| `portable` | 借り物・緊急・一時 | 最小 shell + Neovim 確保 + プラグインなし設定 | 同上 | PowerShell を dot-source + Neovim zip |
| `local` | 自分の常用機 | linux 用断片 + screen + Neovim + プラグイン + Cursor 設定 | darwin 断片 + brew/muse/claude + screen + Neovim + Neovide（任意）+ Cursor | PowerShell + git + Cursor + Neovim（なければ zip）+ プラグイン |
| `server` | EC2・コンテナ・SSH デバッグ | screen + 最小 bash + Neovim + プラグイン（LSP なし）、Cursor なし | **不可**（警告または中止） | **不可** |

### OS ごとのシェル・ツール

- **Linux / macOS**: `bash` のディスパッチャ（`.bashrc` が `.bashrc-linux` / `.bashrc-darwin` を読む）。エイリアスは `.bash_aliases` + OS 断片。
- **Windows**: **PowerShell** を第一級（`Install-Dotfiles.ps1`、repo 内の profile 断片）。既定経路で Make / bash を要求しない。
  - 断片 `powershell/profile.ps1` は、`$PROFILE.CurrentUserAllHosts` に追記する dot-source 1 行で読み込む。
  - 実行ポリシーで profile が読めない場合、インストーラは変更せずに警告と解除コマンドを出す。
- **brew / muse / Claude 関連**: OS 断片内に残し、OS 検出で切り替える（ブランチは使わない）。

### 任意のローカル上書き

- brew / muse / claude の**既定**は repo の断片に置く。
- マシン固有のパスは、gitignore した `*-local` や `powershell/profile.local.ps1` で上書き（README に記載）。

## Cursor

| このリポに含める | このリポに含めない |
|------------------|-------------------|
| ユーザー設定の断片、キーバインド、rules 以外のエディタ設定 | Cursor の **rules** と **skills** |

`local`（および該当する `portable`）で、ユーザー Cursor 設定ディレクトリへ symlink するか、パスを README で示す。`server` では Cursor 関連ファイルを入れない。

## GNU screen

- **macOS の `local`**: `.screenrc` を入れる（タブはリモート切断後も残る session の代替にならない。Mac でも同じ運用を続ける）。
- **Linux の `server`**: `.screenrc` は**必須**。

## エディタ方針

### 決定: 設定の正本は Neovim。NeoVide は自分のデスクトップでのみ任意

**標準構成**

- **Neovim** と**共通の init** 1本（vimscript の `init.vim`。旧 `.vimrc` から移行）。
- 設定の置き場: `~/.config/nvim/init.vim` → リポ内の正本へ symlink（インストーラが作成）。
  - Windows は `stdpath('config')`（通常 `%LOCALAPPDATA%\nvim`）。symlink が権限で作れない場合は、正本を `source` するだけのスタブを書き、その旨を出力する。
- **NeoVide** は macOS / Windows の `local` で、インストール時にユーザーが選んだ場合のみ（旧 MacVim / gVim の代わり。**`.gvimrc` は別管理しない**）。

**廃止するもの**

- MacVim とリポ内 `.gvimrc` のメンテ。
- vim-lsp、vim-lsp-settings、denops、ddc、pum など LSP / 補完スタック（dotfiles からは LSP を外す）。

**Neovim に残すもの（`portable` 以外）**

- syntax / filetype（`filetype.vim` のロジック含む）。
- カラースキーム **molokai**（vim-plug）。**server の Linux でも入れる**。
- **neosnippet** + snippets ディレクトリ（使う場合）。
- 外部ツールがある環境での **ALE**（lint）。
- 必要なら **perldoc-vim**、**xslate-vim**。
- hadolint / cfn-lint / perl・prove など filetype 用の `!` マップは、`g:dotfiles_profile` や `has('unix')` でガード。

**`portable` のエディタ**

- 可能ならインストーラで Neovim バイナリを確保。**vim-plug も Neovim 用プラグインも入れない**（設定・マップ・文字コード程度の最小 init）。
- `vi` / `vim` しか無い場合は、同じ `nvim/init.vim` を `vim -N -u` で読む（Vim 8.0.1630 以降、README で説明）。別の極小 vimrc は用意しない。

### vim-plug と Neovim プラグイン（インストーラの責務）

| プロファイル | インストーラ |
|--------------|----------------|
| `portable` | **実行しない** |
| `local` / `server` | **実行する**（`git` と HTTPS が必要） |

手順の契約（Unix の `install.sh`。Windows の `Install-Dotfiles.ps1` も同じ意味で揃える）:

1. **Neovim の symlink 後**に行う（`nvim/init.vim` が読めること）。
2. `plug.vim` を **`~/.local/share/nvim/site/autoload/plug.vim`**（`$XDG_DATA_HOME` 尊重。Windows は `stdpath('data')`、通常 `%LOCALAPPDATA%\nvim-data`）へ配置する。コミットと sha256 は **`install-pins.env` だけ**が正本（`latest` や master 追従は禁止）。既存の `plug.vim` がありピン留め checksum と一致しない場合は**上書き**する（`~/bin/nvim` の衝突チェックより緩い）。
3. `nvim --headless "+PlugInstall --sync" +qa` で、`init.vim` に列挙したプラグインを取得する。
4. `PlugInstall` のあと、headless で **`g:plugs` の各ディレクトリが存在するか**を確認し、欠けていれば **終了コード非ゼロ**（Neovim は clone 失敗でも 0 を返し得るため）。
5. `git` が無い、検証に失敗した、または上記が失敗した場合は **明確に終了コード非ゼロ**とし、**再実行可能**であることをメッセージに書く。`~/.dotfiles-profile` と symlink はステップ 4 済みのため残り得る。

プラグイン一覧の正本は **`nvim/init.vim` のみ**。README や SPEC に一覧を重複しない。

### 他の「流派」を選ばない理由（要約）

| 候補 | 採用しない理由 |
|------|----------------|
| MacVim / gVim | GUI 用設定（`.gvimrc`）が分岐する。Mac と Windows で製品が別 |
| LazyVim / AstroNvim 等の配布版 | 重い・固定観念が強い。portable / 最小依存と逆 |
| Helix / Kakoune | Vim 互換でない。snippet・vim-plug・肌肉記憶が使えない |
| Cursor だけ（ターミナルエディタ無し） | SSH / screen / コンテナ・エディタ無しホストで困る |
| Emacs | 全面移行になり、スコープ外 |

Neovim を中心にするのは、**init 1本**でターミナル・Cursor 内ターミナル・Linux サーバー・Windows（zip 後）をカバーしつつ、既存の vimscript と vim-plug を活かせるため。

### Neovim のブートストラップ（インストーラの責務）

| OS | `nvim` / `vim` が無いとき |
|----|---------------------------|
| Windows | GitHub Releases の **Neovim win64 zip**（バージョン固定）を取得し、書き込み可能な場所（例: `%USERPROFILE%\.local\nvim` や repo の `vendor/`）に展開。`...\Neovim\bin` を PATH（ユーザーまたはセッション）に追加 |
| macOS（portable 等） | CPU アーキテクチャを判定し、**Intel（x86_64）か Apple Silicon（arm64）か**に応じた **Neovim macOS 公式 tar.gz** を取得して展開し、`bin` を PATH に追加（カフェ Mac では **NeoVide は入れない**） |
| Linux | `local` / `server` ではパッケージマネージャを優先。`portable` では公式バイナリ tarball を README / スクリプトで明示 |

バージョンと sha256 は **`install-pins.env` だけ**に固定し（SSOT）、常に latest にはしない。`install.sh` と `Install-Dotfiles.ps1` は同じ規則（`KEY='value'` 行のみ、評価しない）で読み、値をスクリプトに複製しない。

**macOS のアーキテクチャ判定**（インストーラの責務）:

- `uname -m`（または同等）で `x86_64` / `arm64` を判別する。
- それぞれに対応する公式バイナリ（Intel 用 / Apple Silicon 用の tar.gz）を選び、誤ったアーキテクチャの zip を落とさない。
- Rosetta 上の x86_64 シェルで動いている場合も、**CPU の本来のアーキテクチャ**に合わせて選ぶ（例: `sysctl.proc_translated=1` のとき arm64 の tarball）。シェルが報告する `uname -m` だけを信頼しない。

### GUI（NeoVide）

| プロファイル | NeoVide |
|--------------|---------|
| `portable` | **入れない**（例: カフェ Mac は Neovim tar.gz のみ） |
| `server` | **入れない** |
| `local` | インストール時の質問で**任意**。portable / server では不要 |

## レガシーなインストール手段

- `_install.sh` / `Makefile` は **削除しない**。`install.sh` がまだ Makefile の代替になりきっていないため。
- **legacy を残す条件**（満たすまで削除しない）:
  - `install.sh` が `.my.cnf` をプロファイルに応じてリンクしていない
  - 統合 uninstall（`/ _uninstall.sh` 相当）が `install.sh` / `Install-Dotfiles.ps1` に無い
  - README の legacy 1 行で新規環境は `install.sh` 優先と明記する
- 将来: `install.sh`（Unix）と `Install-Dotfiles.ps1`（Windows）が、プロファイル名と `~/.dotfiles-profile` の意味を共有する。

## 想定するリポジトリ構成（実装目標）

```
README.md
SPEC.md
install.sh
Install-Dotfiles.ps1
install-pins.env    # 両インストーラ共通のバージョン / sha256
nvim/
  init.vim          # .vimrc から移行。~/.dotfiles-profile を読む
powershell/
  profile.ps1       # 断片。リンクまたは dot-source
cursor/
  settings.json
  keybindings.json
.bashrc
.bashrc-linux
.bashrc-darwin
.bash_aliases
.bash_aliases-linux
.bash_aliases-darwin
.screenrc
.gitconfig
Makefile            # 薄いラッパ、または install.sh に置き換え
```

ファイル名は実装時に調整してよい。**挙動は本 SPEC に合わせる**。

## 完了条件（実装マイルストーン）

- [ ] README の手順が本 SPEC と一致（3 プロファイル、OS 自動判定）。
- [ ] `main` を公開。レガシーブランチはタグのうえで origin から削除。
- [ ] 対話インストールが `~/.dotfiles-profile` を書き、プロファイル × OS の表どおりに動く。
- [ ] Neovim の SSOT は `nvim/init.vim`。LSP / ddc / denops を削除。非 portable では molokai + ALE + snippet 等を維持。
- [ ] `local` / `server` で install が vim-plug と `PlugInstall` まで自動化。`portable` では実行しない。
- [ ] Windows で Neovim が無ければ zip で確保。PowerShell profile を `local` / `portable` で有効化。
- [ ] macOS で tar.gz ブートストラップ（Intel / Apple Silicon 判別付き）を実装・文書化（NeoVide なし）。
- [ ] `local` で Cursor の keybindings / settings を入れる。rules / skills は別 repo のまま。
- [ ] MacVim / `.gvimrc` を削除するか、メンテしない旨を README に明記。

## 経緯

リモートの `origin/master` は、おおよそ 2013 年頃の OS 別ブランチ運用を反映していた。上記の契約は、**trunk 1本 + プロファイル別インストーラ**に置き換える。