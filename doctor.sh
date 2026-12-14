#!/usr/bin/env bash
set -euo pipefail

PREFIX=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix)
      [[ $# -ge 2 ]] || { echo "Missing value for --prefix" >&2; exit 2; }
      PREFIX="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: doctor.sh [--prefix DIR]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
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

FAIL=0
pass() { printf '[OK]   %s\n' "$1"; }
warn() { printf '[WARN] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; FAIL=1; }

echo "=== Terrain3D Linux Doctor ==="

# 1. Godot binary
if [[ -x "$PREFIX/godot-bin" ]]; then
  godot_ver="$("$PREFIX/godot-bin" --version 2>/dev/null | head -n 1 | tr -d '\r' || true)"
  pass "Godot binary executable: $PREFIX/godot-bin ($godot_ver)"
else
  fail "Missing or non-executable Godot binary: $PREFIX/godot-bin"
fi

# 2. Project & GDExtension shared libs + ldd check
if [[ -f "$PREFIX/project/project.godot" ]]; then
  pass "Project config present: $PREFIX/project/project.godot"
else
  fail "Missing project.godot at $PREFIX/project/project.godot"
fi

for lib in libterrain.linux.debug.x86_64.so libterrain.linux.release.x86_64.so; do
  lib_path="$PREFIX/project/addons/terrain_3d/bin/$lib"
  if [[ -f "$lib_path" ]]; then
    if ldd "$lib_path" | grep -q "not found"; then
      fail "Missing shared library dependency for $lib"
    else
      pass "GDExtension binary OK (no missing ldd deps): $lib"
    fi
  else
    fail "Missing GDExtension binary: $lib_path"
  fi
done

# 3. Headless Godot ClassDB verification
if [[ -x "$PREFIX/godot-bin" && -f "$PREFIX/project/project.godot" ]]; then
  tmp_gd="$(mktemp --suffix=.gd)"
  cat > "$tmp_gd" <<'EOF'
extends SceneTree
func _init() -> void:
	var ok := ClassDB.class_exists(&"Terrain3D") and ClassDB.class_exists(&"Terrain3DData")
	quit(0 if ok else 1)
EOF
  if "$PREFIX/godot-bin" --headless --path "$PREFIX/project" --script "$tmp_gd" >/dev/null 2>&1; then
    pass "Headless Godot ClassDB registered Terrain3D & Terrain3DData"
  else
    fail "Headless Godot failed to register Terrain3D classes"
  fi
  rm -f "$tmp_gd"
fi

# 4. Manifest
if [[ -f "$PREFIX/install-manifest.json" ]]; then
  if python3 - "$PREFIX/install-manifest.json" <<'PYEOF'
import json, sys
m = json.load(open(sys.argv[1], encoding="utf-8"))
assert m.get("app_name") == "Terrain3D"
print(f"       Version: {m.get('terrain3d_version')} | Godot: {m.get('godot_version')} | Mode: {m.get('source_mode')}")
PYEOF
  then
    pass "Install manifest valid: $PREFIX/install-manifest.json"
  else
    fail "Install manifest invalid JSON: $PREFIX/install-manifest.json"
  fi
else
  fail "Missing install manifest: $PREFIX/install-manifest.json"
fi

# 5. CLI launcher & PATH
if [[ -x "$LAUNCHER" ]]; then
  pass "CLI launcher executable: $LAUNCHER"
else
  fail "Missing or non-executable CLI launcher: $LAUNCHER"
fi

case ":${PATH}:" in
  *":$HOME/.local/bin:"*) pass "~/.local/bin is in PATH" ;;
  *) warn "~/.local/bin is not in PATH (run via $LAUNCHER)" ;;
esac

# 6. Hicolor icons
if [[ -f "$ICONS_DIR/scalable/apps/terrain3d.svg" && -f "$ICONS_DIR/128x128/apps/terrain3d.png" ]]; then
  pass "Hicolor icons installed (SVG + 128x128 PNG)"
else
  fail "Missing hicolor icons under $ICONS_DIR"
fi

# 7. App menu entry
MENU_FILE="$APPS_DIR/terrain3d.desktop"
if [[ -f "$MENU_FILE" ]]; then
  if command -v desktop-file-validate >/dev/null 2>&1; then
    if desktop-file-validate "$MENU_FILE" >/dev/null 2>&1; then
      pass "App menu entry valid: $MENU_FILE"
    else
      fail "desktop-file-validate failed for $MENU_FILE"
    fi
  else
    pass "App menu entry present: $MENU_FILE"
  fi
else
  fail "Missing app menu entry: $MENU_FILE"
fi

# 8. Desktop shortcut
SHORTCUT="$DESKTOP_DIR/Terrain3D.desktop"
if [[ -f "$SHORTCUT" ]]; then
  if command -v desktop-file-validate >/dev/null 2>&1; then
    if desktop-file-validate "$SHORTCUT" >/dev/null 2>&1; then
      pass "Desktop shortcut valid: $SHORTCUT"
    else
      fail "desktop-file-validate failed for $SHORTCUT"
    fi
  else
    pass "Desktop shortcut present: $SHORTCUT"
  fi
  if command -v gio >/dev/null 2>&1; then
    trusted="$(gio info -a metadata::trusted "$SHORTCUT" 2>/dev/null | awk -F': ' '/metadata::trusted/{print $2}' || true)"
    if [[ "$trusted" == "true" ]]; then
      pass "Desktop shortcut marked trusted (metadata::trusted=true)"
    else
      warn "Desktop shortcut metadata::trusted is '${trusted:-unset}'"
    fi
  fi
else
  fail "Missing desktop shortcut: $SHORTCUT"
fi

# 9. GPU summary
if command -v nvidia-smi >/dev/null 2>&1; then
  gpus="$(nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>/dev/null | tr '\n' '; ' || true)"
  if [[ -n "$gpus" ]]; then
    pass "NVIDIA GPU(s): $gpus"
  else
    warn "nvidia-smi returned no GPUs"
  fi
else
  warn "nvidia-smi not found (using Mesa / OpenGL / Vulkan driver)"
fi

exit "$FAIL"
