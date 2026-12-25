#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd -- "${SCRIPT_DIR}"

BIN="./CoTranHuyChau.x86_64"
if [ ! -f "${BIN}" ]; then
  echo "ERROR: Executable not found: ${SCRIPT_DIR}/CoTranHuyChau.x86_64" >&2
  exit 1
fi
if [ ! -x "${BIN}" ]; then
  echo "ERROR: Executable is not marked executable: ${SCRIPT_DIR}/CoTranHuyChau.x86_64" >&2
  echo "Run: chmod +x \"${SCRIPT_DIR}/CoTranHuyChau.x86_64\"" >&2
  exit 1
fi

exec "${BIN}" "$@"
