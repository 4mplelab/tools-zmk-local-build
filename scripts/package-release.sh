#!/usr/bin/env bash
# リリースの zip を作る（GitHub Actions の release.yml から呼ぶ。手元でも動く）。
#
#   PRODUCT=lism PRODUCT_NAME="LisM" TAG=v2.0.0 DOCS_URL=https://… \
#     bash tools/scripts/package-release.sh dist
#
# dist/ にある .uf2（build.yaml の artifact-name の名前）に版を付け、書き込み方の README.txt と、
# 設定リポジトリ直下の THIRD-PARTY-LICENSES.txt（make licenses で作る）を添えて、
# dist/<PRODUCT>-<TAG>.zip にまとめる。ライセンス一覧がない・古いときは止める。
set -euo pipefail

DIST="$(cd "${1:?dist directory required}" && pwd)"
: "${PRODUCT:?PRODUCT required (e.g. lism)}"
: "${PRODUCT_NAME:?PRODUCT_NAME required (e.g. LisM)}"
: "${TAG:?TAG required (e.g. v2.0.0)}"
: "${DOCS_URL:?DOCS_URL required}"
ROOT_DIR="${ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
LICENSES="${ROOT_DIR}/THIRD-PARTY-LICENSES.txt"

# ライセンス一覧は、いまの west.yml と build.yaml から作ったものでなければならない。
[ -f "${LICENSES}" ] || { echo "❌ THIRD-PARTY-LICENSES.txt がありません。make licenses で作ってコミットしてください。"; exit 1; }
bash "$(dirname "${BASH_SOURCE[0]}")/licenses-check.sh" "${ROOT_DIR}"

shopt -s nullglob
uf2s=("${DIST}"/*.uf2)
[ "${#uf2s[@]}" -gt 0 ] || { echo "❌ ${DIST} に .uf2 がありません"; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE}"' EXIT

# 名前の部品（- 区切り）を言葉にする。例: lism-right-cen-trackball-studio
describe() {
  local base="$1" ja="" en=""
  base="${base#"${PRODUCT}"-}"
  if [ "${base}" = "settings-reset" ]; then
    echo "設定を消す（キーマップ・登録した接続先などをすべて消します）|Clears all settings (keymap, paired devices and more)"
    return
  fi
  local rest="-${base}-"
  [[ "${rest}" == *-right-* ]] && { ja+="右手"; en+="Right half"; }
  [[ "${rest}" == *-left-* ]] && { ja+="左手"; en+="Left half"; }
  [[ "${rest}" == *-cen-* ]] && { ja+="・セントラル（パソコンとつながる側）"; en+=", central (connects to the computer)"; }
  [[ "${rest}" == *-per-* ]] && { ja+="・ペリフェラル"; en+=", peripheral"; }
  [[ "${rest}" == *-non-trackball-* ]] && { ja+="・トラックボール以外のモジュール"; en+=", modules other than a trackball"; }
  [[ "${rest}" == *-trackball-* && "${rest}" != *-non-trackball-* ]] && { ja+="・トラックボール"; en+=", trackball"; }
  [[ "${rest}" == *-4waystick-* ]] && { ja+="・4way スティック"; en+=", 4-way stick"; }
  [[ "${rest}" == *-studio-* ]] && { ja+="・ZMK Studio 対応"; en+=", ZMK Studio"; }
  echo "${ja}|${en}"
}

lines_ja="" lines_en=""
for f in "${uf2s[@]}"; do
  base="$(basename "${f}" .uf2)"
  name="${base}-${TAG}.uf2"
  cp "${f}" "${STAGE}/${name}"
  IFS='|' read -r ja en <<<"$(describe "${base}")"
  lines_ja+="  ${name}"$'\n'"    ${ja}"$'\n'
  lines_en+="  ${name}"$'\n'"    ${en}"$'\n'
done

cp "${LICENSES}" "${STAGE}/THIRD-PARTY-LICENSES.txt"
cat > "${STAGE}/README.txt" <<EOF
${PRODUCT_NAME} ファームウェア ${TAG}

書き込むファイル
${lines_ja}
書き込み方：${DOCS_URL}
THIRD-PARTY-LICENSES.txt：このファームウェアに入っているソフトウェアと、そのライセンスです。

----

${PRODUCT_NAME} firmware ${TAG}

Files to flash
${lines_en}
How to flash: ${DOCS_URL}
THIRD-PARTY-LICENSES.txt: the software in this firmware and its licences.
EOF

ZIP="${PRODUCT}-${TAG}.zip"
rm -f "${DIST}/${ZIP}"
(cd "${STAGE}" && zip -q -X "${DIST}/${ZIP}" ./*)
echo "✅ ${DIST}/${ZIP}"
unzip -l "${DIST}/${ZIP}"
