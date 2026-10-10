#!/usr/bin/env bash
set -euo pipefail

# 設定リポジトリのルート（このリポジトリは設定リポジトリの tools/ に置く）
ROOT_DIR="${ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
WEST_WS="${ROOT_DIR}/_west"
CONFIG_DIR="${ROOT_DIR}/config"
OUTPUT_DIR="${ROOT_DIR}/firmware_builds"

command -v west >/dev/null 2>&1 || { echo "west not found"; exit 1; }
command -v yq >/dev/null 2>&1 || { echo "yq not found"; exit 1; }

# ワークスペース確認
if [ ! -d "${WEST_WS}/.west" ]; then
  echo "West workspace not initialized at ${WEST_WS}. Run 'make setup-west'."
  exit 1
fi

mkdir -p "${OUTPUT_DIR}"

# ローカル開発用の設定（コミットしない）。例: ZMK_LOCAL_MODULES
LOCAL_ENV_FILE="${ROOT_DIR}/.env.local-build"
if [ -f "${LOCAL_ENV_FILE}" ]; then
  # shellcheck disable=SC1090
  . "${LOCAL_ENV_FILE}"
fi

# ZMK_EXTRA_MODULES: 設定リポジトリ自身＋ローカルのモジュール（; 区切り）
EXTRA_MODULES="${ROOT_DIR}${ZMK_LOCAL_MODULES:+;${ZMK_LOCAL_MODULES}}"
if [ -n "${ZMK_LOCAL_MODULES:-}" ]; then
  echo "ℹ Local modules: ${ZMK_LOCAL_MODULES}"
fi

export ROOT_DIR WEST_WS CONFIG_DIR OUTPUT_DIR EXTRA_MODULES
