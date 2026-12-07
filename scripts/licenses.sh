#!/usr/bin/env bash
# make licenses: build.yaml の全部のビルドを west spdx 付きでビルドし、THIRD-PARTY-LICENSES.txt を作る。
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/build-helpers.sh"
SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# west spdx は、west.yml の全部のプロジェクトが _west にあり、west update した印（manifest-rev）を持つことを求める。
missing=0
while IFS='|' read -r name path; do
  if [ ! -d "${path}" ]; then
    echo "❌ ${name} が ${path} にありません（west update するか、手元のリポジトリをここに置いてください）"; missing=1
  elif ! git -C "${path}" rev-parse -q --verify manifest-rev >/dev/null; then
    echo "❌ ${name} に manifest-rev がありません（west update で取ってくるか、git -C ${path} branch manifest-rev で今の版に付けてください）"; missing=1
  fi
done < <(cd "${WEST_WS}" && west list -f "{name}|{abspath}" | tail -n +2)
[ "${missing}" -eq 0 ] || exit 1

DIRS_FILE="$(mktemp)"
SPDX=1 SPDX_DIRS_FILE="${DIRS_FILE}" FILTER_MODE=all bash "${SCRIPTS}/build-matrix.sh" ${PARALLEL:+--parallel=${PARALLEL}}
mapfile -t BUILDS < "${DIRS_FILE}"

PROJECTS="$(mktemp)"
(cd "${WEST_WS}" && west list -f "{abspath}|{url}|{revision}") > "${PROJECTS}"

# C の標準ライブラリは、ツールチェーンに入っているもの（ビルド済み）を使うので west spdx に出てこない。
EXTRA=()
PICOLIBC="$(find "${WEST_WS}/modules/lib/picolibc" -maxdepth 1 -name 'COPYING.picolibc' 2>/dev/null | head -1)"
[ -n "${PICOLIBC}" ] && grep -q '^CONFIG_PICOLIBC=y' "${BUILDS[0]}/zephyr/.config" && EXTRA+=( --extra "picolibc (the C library, linked in from the toolchain; BSD-style licences, per file)=${PICOLIBC}" )

python3 "${SCRIPTS}/licenses.py" --root "${ROOT_DIR}" --projects "${PROJECTS}" --out "${ROOT_DIR}/THIRD-PARTY-LICENSES.txt" "${EXTRA[@]}" "${BUILDS[@]}"
