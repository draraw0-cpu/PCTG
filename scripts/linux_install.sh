#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

case "${SCRIPT_DIR}" in
  *$'\n'*|*$'\r'*)
    echo "ERROR: Installation directory path contains unsupported newline characters." >&2
    exit 1
    ;;
esac

RUN_SCRIPT="${SCRIPT_DIR}/run.sh"
if [ ! -f "${RUN_SCRIPT}" ]; then
  echo "ERROR: Launcher script not found: ${RUN_SCRIPT}" >&2
  exit 1
fi
if [ ! -x "${RUN_SCRIPT}" ]; then
  chmod +x -- "${RUN_SCRIPT}"
fi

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
  *$'\n'*|*$'\r'*)
    echo "ERROR: XDG_DATA_HOME contains unsupported newline characters." >&2
    exit 1
    ;;
  /)
    echo "ERROR: Refusing to install directly into filesystem root." >&2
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
ICON_SRC_BASE="${SCRIPT_DIR}/hicolor"
ICON_DEST_BASE="${DATA_HOME}/icons/hicolor"
APPS_DIR="${DATA_HOME}/applications"
DESKTOP_FILE="${APPS_DIR}/${ICON_NAME}.desktop"

# Install hicolor icons (48, 64, 128, 256, 512)
INSTALLED_SIZES=()
for size in 48x48 64x64 128x128 256x256 512x512; do
  src="${ICON_SRC_BASE}/${size}/apps/${ICON_NAME}.png"
  if [ -f "${src}" ]; then
    dest="${ICON_DEST_BASE}/${size}/apps/${ICON_NAME}.png"
    install -Dm644 -- "${src}" "${dest}"
    INSTALLED_SIZES+=("${size}")
  fi
done

if [ "${#INSTALLED_SIZES[@]}" -eq 0 ]; then
  if [ -f "${SCRIPT_DIR}/icon.png" ]; then
    install -Dm644 -- "${SCRIPT_DIR}/icon.png" "${ICON_DEST_BASE}/512x512/apps/${ICON_NAME}.png"
    INSTALLED_SIZES+=("512x512")
  else
    echo "WARNING: No icon files found under ${ICON_SRC_BASE} or ${SCRIPT_DIR}/icon.png." >&2
  fi
fi

# Escape RUN_SCRIPT for Desktop Entry Exec= (double-quoted arg + % field code escaping)
# Note: .desktop applies general string unescaping (\\ -> \) before Exec= quote unescaping (\\ -> \),
# so a literal backslash must be quadrupled (\\\\).
exec_escaped="${RUN_SCRIPT}"
exec_escaped="${exec_escaped//\\/\\\\\\\\}"
exec_escaped="${exec_escaped//\"/\\\"}"
exec_escaped="${exec_escaped//\`/\\\`}"
exec_escaped="${exec_escaped//\$/\\\$}"
exec_escaped="${exec_escaped//%/%%}"

# Escape SCRIPT_DIR for Desktop Entry string value (Path=)
path_escaped="${SCRIPT_DIR//\\/\\\\}"

mkdir -p -- "${APPS_DIR}"
cat > "${DESKTOP_FILE}" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Co Tran Huy Chau
GenericName=3D Ancient Water Town Map
Comment=Huizhou Ancient Water Town 3D Interactive Map
Exec="${exec_escaped}"
Path=${path_escaped}
Icon=${ICON_NAME}
Terminal=false
Categories=Game;Simulation;
StartupNotify=true
StartupWMClass=Co Tran Huy Chau
EOF
chmod 644 -- "${DESKTOP_FILE}"

if command -v gtk-update-icon-cache >/dev/null 2>&1 && [ -d "${ICON_DEST_BASE}" ]; then
  gtk-update-icon-cache -f -t "${ICON_DEST_BASE}" >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1 && [ -d "${APPS_DIR}" ]; then
  update-desktop-database "${APPS_DIR}" >/dev/null 2>&1 || true
fi

echo "Installed desktop entry: ${DESKTOP_FILE}"
echo "Exec target: ${RUN_SCRIPT}"
if [ "${#INSTALLED_SIZES[@]}" -gt 0 ]; then
  echo "Installed hicolor icons (${ICON_DEST_BASE}): ${INSTALLED_SIZES[*]}"
fi
echo "To remove later, run: \"${SCRIPT_DIR}/uninstall.sh\""
