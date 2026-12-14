#!/usr/bin/env bash
set -euo pipefail

PREFIX=""
PURGE_LOGS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix)
      [[ $# -ge 2 ]] || { echo "Missing value for --prefix" >&2; exit 2; }
      PREFIX="$2"
      shift 2
      ;;
    --purge-logs)
      PURGE_LOGS=1
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: uninstall.sh [--prefix DIR] [--purge-logs]

Removes the per-user Terrain3D installation, CLI launcher, desktop entries,
and hicolor icons. Pass --purge-logs to also delete launch logs.
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
PREFIX="${PREFIX:-$DATA_HOME/terrain3d}"
APPS_DIR="$DATA_HOME/applications"
ICONS_DIR="$DATA_HOME/icons/hicolor"
LAUNCHER="$HOME/.local/bin/terrain3d"

DESKTOP_DIR="${XDG_DESKTOP_DIR:-}"
if [[ -z "$DESKTOP_DIR" ]] && command -v xdg-user-dir >/dev/null 2>&1; then
  DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
fi
if [[ -z "$DESKTOP_DIR" || "$DESKTOP_DIR" == "$HOME" ]]; then
  DESKTOP_DIR="$HOME/Desktop"
fi

rm -rf "$PREFIX"
rm -f "$LAUNCHER"
rm -f "$APPS_DIR/terrain3d.desktop"
rm -f "$DESKTOP_DIR/Terrain3D.desktop"
rm -f "$ICONS_DIR/scalable/apps/terrain3d.svg"

for size in 16 32 48 64 128 256; do
  rm -f "$ICONS_DIR/${size}x${size}/apps/terrain3d.png"
done

if [[ "$PURGE_LOGS" -eq 1 ]]; then
  rm -rf "$STATE_HOME/terrain3d"
fi

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$ICONS_DIR" >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APPS_DIR" >/dev/null 2>&1 || true
fi

echo "Removed Terrain3D installation from $PREFIX"
