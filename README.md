# tools-zmk-local-build

ZMK の設定リポジトリ（zmk-config-LisM / LisM Pro / LisM Air など）を手元でビルドするための共通スクリプトです。各設定リポジトリに git submodule `tools/` として取り込み、Makefile とビルドスクリプトを共有します。

GitHub Actions のビルドには使いません。Actions は ZMK 公式の `build-user-config.yml` が `build.yaml` と `config/west.yml` を直接読むため、このリポジトリがなくても動きます。

## 中身

| ファイル | 役割 |
|---|---|
| `zmk-config.mk` | Makefile 本体（`make all` / `all_p` / `all_studio` / `all_studio_p` / `single` / `setup-west` / `clean`） |
| `setup-west.sh` | `_west/` に west ワークスペースを作り、`config/west.yml` の依存を取得する |
| `scripts/build-matrix.sh` | `build.yaml` の全構成をビルドし、`firmware_builds/` にコピーする |
| `scripts/build-single.sh` | `build.yaml` から1つ選んでビルドする |
| `env.local-build.example` | ローカルのモジュールを使うときの設定例 |
| `scripts/licenses.sh` | `make licenses`：build.yaml の全部のビルドを Zephyr の `west spdx` で調べ、`THIRD-PARTY-LICENSES.txt`（FW に入っているソフトウェアとライセンス）を作る |
| `scripts/licenses-check.sh` | `THIRD-PARTY-LICENSES.txt` が、いまの `config/west.yml`・`build.yaml` から作ったものか確かめる（Actions で使う） |
| `scripts/package-release.sh` | リリースの zip（`<製品>-<版>.zip`：版を付けた .uf2、README.txt、THIRD-PARTY-LICENSES.txt）を作る（Actions の release.yml で使う） |

## 設定リポジトリへの取り込み

```sh
git submodule add https://github.com/4mplelab/tools-zmk-local-build.git tools
```

設定リポジトリ直下の `Makefile` は次の入口だけにします。

```make
-include tools/zmk-config.mk
ifeq ($(wildcard tools/zmk-config.mk),)
$(error tools/ がありません。git submodule update --init を実行してください)
endif
```

`.devcontainer/devcontainer.json` では、コンテナ作成時に submodule を取得してから west を準備します。

```json
"postCreateCommand": "git config --global --add safe.directory '*' && git submodule update --init && bash tools/setup-west.sh"
```

clone するときは `git clone --recursive` を使います。`--recursive` なしで clone した場合は `git submodule update --init` を実行してください（devcontainer で開けば自動で取得します）。

## 使い方（devcontainer 内）

```sh
make setup-west   # 初回と、config/west.yml を変えた後（ブランチ切り替え後も）
make all          # artifact-name に studio を含まない構成をすべてビルド
make all_studio   # すべての構成をビルド
make single       # 1つ選んでビルド
```

出力は設定リポジトリの `firmware_builds/` です。並列数は `PARALLEL=4 make all_p` のように指定できます。

## ローカルのモジュールを使う（開発用）

west.yml のモジュールの代わりに、手元で編集中のモジュールでビルドできます。設定はコミットしないファイルに書きます。

1. ホストの環境変数 `ZMK_LOCAL_MODULES_DIR` に、モジュールを置いたフォルダを設定する（例: `~/.zshrc` に `export ZMK_LOCAL_MODULES_DIR="$HOME/Documents/Source/Keyboards/zmk-modules"`）。VS Code を起動し直し、devcontainer を作り直すと `/workspaces/local-modules` に見える。設定しない場合は空のフォルダ（`/tmp/zmk-local-modules`）が見える。
2. 設定リポジトリのルートに `env.local-build.example` を `.env.local-build` としてコピーし、`ZMK_LOCAL_MODULES` に使うモジュールのコンテナ内パスを `;` 区切りで書く。
3. いつもどおり `make all` などでビルドする。使ったローカルモジュールはビルドの最初に表示される。

devcontainer.json 側の設定:

```json
"initializeCommand": "mkdir -p /tmp/zmk-local-modules",
"mounts": [
  "source=${localEnv:ZMK_LOCAL_MODULES_DIR:/tmp/zmk-local-modules},target=/workspaces/local-modules,type=bind"
]
```

同じモジュールが `config/west.yml` にもある場合は、west.yml 側と重複します。その場合の扱いは未確認です。

## ライセンス

MIT

## ライセンス一覧（make licenses）

FW を配るときは、FW に入っているソフトウェア（ZMK、Zephyr、各モジュールなど）のライセンス文を一緒に渡します。
`make licenses` は build.yaml の全部のビルドを `west spdx` 付きでビルドし、実際に FW に使われたファイルから一覧を作ります。

- `config/west.yml` か `build.yaml` を変えたら、`make licenses` で作り直してコミットします。古いままだと Actions のチェックとリリースが止まります。
- `west spdx` は、west.yml の全部のプロジェクトが `_west/` にあり、`west update` した印（`manifest-rev`）を持つことを求めます。手元のリポジトリを使うときは、そのリポジトリで `git branch manifest-rev` を付けてください。
- ツールチェーンからつながる C の標準ライブラリ（picolibc）は `west spdx` に出てこないので、そのライセンスを足しています。
