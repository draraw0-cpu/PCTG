#!/usr/bin/env bash
set -euo pipefail

if [ -n "${XDG_DATA_HOME:-}" ]; then
  DATA_HOME="${XDG_DATA_HOME}"
else
  if [ -z "${HOME:-}" ]; then
    echo "ERROR: Neither XDG_DATA_HOME nor HOME is set." >&2
    exit 1
  fi
  DATA_HOME="${HOME}/.local/share"
fi

case "${DATA_HOME}" in
  /)
    echo "ERROR: Refusing to operate on filesystem root." >&2
    exit 1
    ;;
  /*)
    ;;
  *)
    echo "ERROR: XDG_DATA_HOME must be an absolute path (got: ${DATA_HOME})." >&2
    exit 1
    ;;
esac

ICON_NAME="cotranhuychau"
ICON_DEST_BASE="${DATA_HOME}/icons/hicolor"
APPS_DIR="${DATA_HOME}/applications"
DESKTOP_FILE="${APPS_DIR}/${ICON_NAME}.desktop"

REMOVED=0

if [ -f "${DESKTOP_FILE}" ] || [ -L "${DESKTOP_FILE}" ]; then
  rm -f -- "${DESKTOP_FILE}"
  echo "Removed: ${DESKTOP_FILE}"
  REMOVED=$((REMOVED + 1))
fi

for size in 48x48 64x64 128x128 256x256 512x512; do
  icon_file="${ICON_DEST_BASE}/${size}/apps/${ICON_NAME}.png"
  if [ -f "${icon_file}" ] || [ -L "${icon_file}" ]; then
    rm -f -- "${icon_file}"
    echo "Removed: ${icon_file}"
    REMOVED=$((REMOVED + 1))
  fi
done

if command -v gtk-update-icon-cache >/dev/null 2>&1 && [ -d "${ICON_DEST_BASE}" ]; then
  gtk-update-icon-cache -f -t "${ICON_DEST_BASE}" >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1 && [ -d "${APPS_DIR}" ]; then
  update-desktop-database "${APPS_DIR}" >/dev/null 2>&1 || true
fi

if [ "${REMOVED}" -eq 0 ]; then
  echo "No installed desktop entry or hicolor icons found for ${ICON_NAME}."
else
  echo "Uninstalled ${REMOVED} file(s)."
fi
echo "Note: The extracted application folder and saved settings were not removed."
