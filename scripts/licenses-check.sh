#!/usr/bin/env bash
# THIRD-PARTY-LICENSES.txt が、いまの config/west.yml と build.yaml から作ったものか確かめる（リリース前のチェック）。
# 使い方: bash tools/scripts/licenses-check.sh [設定リポジトリ]
set -euo pipefail
ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
F="${ROOT}/THIRD-PARTY-LICENSES.txt"
[ -f "${F}" ] || { echo "❌ THIRD-PARTY-LICENSES.txt がありません。make licenses で作ってください。"; exit 1; }
sum() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
for pair in "west.yml:${ROOT}/config/west.yml" "build.yaml:${ROOT}/build.yaml"; do
  key="${pair%%:*}" file="${pair#*:}"
  want="$(sed -n "s/^${key}: //p" "${F}" | head -1)"
  have="$(sum "${file}")"
  if [ "${want}" != "${have}" ]; then
    echo "❌ ${key} が THIRD-PARTY-LICENSES.txt を作ったあとに変わっています。make licenses で作り直してコミットしてください。"
    exit 1
  fi
done
echo "✅ THIRD-PARTY-LICENSES.txt は west.yml・build.yaml と合っています"
