#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CALLER_DIR="$(pwd)"

TERRAIN3D_VERSION="v1.1.0-stable"
TERRAIN3D_ZIP_URL="https://github.com/TokisanGames/Terrain3D/releases/download/${TERRAIN3D_VERSION}/Terrain3D_${TERRAIN3D_VERSION}.zip"
TERRAIN3D_ZIP_SHA256="51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243"

GODOT_VERSION="4.7.2-stable"
GODOT_BIN_NAME="Godot_v${GODOT_VERSION}_linux.x86_64"
GODOT_ZIP_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/${GODOT_BIN_NAME}.zip"
GODOT_ZIP_SHA256="cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4"

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
PREFIX="$DATA_HOME/terrain3d"
GODOT_PATH=""
SOURCE_PROJECT=""
ZIP_PATH=""
INSTALL_MENU=1
INSTALL_DESKTOP=1

usage() {
  cat <<'EOF'
Usage: install.sh [OPTIONS]

Rootless per-user installer for TokisanGames/Terrain3D (v1.1.0-stable) on Godot 4.7.2-stable.

Options:
  --prefix DIR           Install directory (default: $XDG_DATA_HOME/terrain3d or ~/.local/share/terrain3d)
  --godot PATH           Path to an existing Godot 4.7.2 Linux x86_64 binary
  --source-project DIR   Path to an existing unpacked Terrain3D project/ directory
  --zip PATH             Path to a local Terrain3D_v1.1.0-stable.zip archive
  --no-menu              Skip installing ~/.local/share/applications/terrain3d.desktop
  --no-desktop           Skip installing ~/Desktop/Terrain3D.desktop
  -h, --help             Show this help message and exit
EOF
}

resolve_abs() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$CALLER_DIR/$1" ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix)
      [[ $# -ge 2 ]] || { echo "Missing value for --prefix" >&2; exit 2; }
      PREFIX="$(resolve_abs "$2")"
      shift 2
      ;;
    --godot)
      [[ $# -ge 2 ]] || { echo "Missing value for --godot" >&2; exit 2; }
      GODOT_PATH="$(resolve_abs "$2")"
      shift 2
      ;;
    --source-project)
      [[ $# -ge 2 ]] || { echo "Missing value for --source-project" >&2; exit 2; }
      SOURCE_PROJECT="$(resolve_abs "$2")"
      shift 2
      ;;
    --zip)
      [[ $# -ge 2 ]] || { echo "Missing value for --zip" >&2; exit 2; }
      ZIP_PATH="$(resolve_abs "$2")"
      shift 2
      ;;
    --no-menu)
      INSTALL_MENU=0
      shift
      ;;
    --no-desktop)
      INSTALL_DESKTOP=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -n "$SOURCE_PROJECT" && -n "$ZIP_PATH" ]]; then
  echo "Specify at most one of --source-project or --zip" >&2
  exit 2
fi

PREFIX="$(realpath -m -- "$PREFIX" 2>/dev/null || printf '%s\n' "$PREFIX")"
case "$PREFIX" in
  ""|"/")
    echo "Refusing to install to '$PREFIX'" >&2
    exit 2
    ;;
esac

sha256_of() {
  sha256sum "$1" | awk '{print $1}'
}

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$PREFIX"

# 1. Resolve or download Godot 4.7.2-stable binary
GODOT_ZIP_USED_SHA256=""
if [[ -n "$GODOT_PATH" ]]; then
  if [[ ! -x "$GODOT_PATH" ]]; then
    echo "Godot binary not executable: $GODOT_PATH" >&2
    exit 1
  fi
else
  if [[ -x "$PREFIX/godot-bin" ]]; then
    GODOT_PATH="$PREFIX/godot-bin"
  elif command -v godot4 >/dev/null 2>&1; then
    GODOT_PATH="$(command -v godot4)"
  elif [[ -x "/home/livingroom/JAWBS/living-atlas/.tools/${GODOT_BIN_NAME}" ]]; then
    GODOT_PATH="/home/livingroom/JAWBS/living-atlas/.tools/${GODOT_BIN_NAME}"
  else
    echo "Downloading Godot ${GODOT_VERSION}..."
    curl -fL --retry 3 -o "$TMP_DIR/godot.zip" "$GODOT_ZIP_URL"
    actual_godot_sha="$(sha256_of "$TMP_DIR/godot.zip")"
    if [[ "$actual_godot_sha" != "$GODOT_ZIP_SHA256" ]]; then
      echo "Godot zip SHA256 mismatch: expected $GODOT_ZIP_SHA256, got $actual_godot_sha" >&2
      exit 1
    fi
    GODOT_ZIP_USED_SHA256="$actual_godot_sha"
    unzip -o -q "$TMP_DIR/godot.zip" -d "$TMP_DIR/godot"
    GODOT_PATH="$TMP_DIR/godot/${GODOT_BIN_NAME}"
    chmod +x "$GODOT_PATH"
  fi
fi

# Atomically install godot-bin (avoid copying onto itself if $GODOT_PATH == $PREFIX/godot-bin)
if [[ "$(realpath -m -- "$GODOT_PATH")" != "$(realpath -m -- "$PREFIX/godot-bin")" ]]; then
  cp "$GODOT_PATH" "$PREFIX/godot-bin.new"
  chmod +x "$PREFIX/godot-bin.new"
  mv -f "$PREFIX/godot-bin.new" "$PREFIX/godot-bin"
fi

GODOT_REPORTED_VERSION="$("$PREFIX/godot-bin" --version | head -n 1 | tr -d '\r')"
echo "Using Godot: $GODOT_REPORTED_VERSION ($PREFIX/godot-bin)"

# 2. Populate $PREFIX/project
SOURCE_MODE=""
TERRAIN3D_ZIP_USED_SHA256=""
rm -rf "$PREFIX/project"
mkdir -p "$PREFIX/project"

if [[ -n "$SOURCE_PROJECT" ]]; then
  if [[ ! -d "$SOURCE_PROJECT" ]]; then
    echo "Source project directory not found: $SOURCE_PROJECT" >&2
    exit 1
  fi
  SOURCE_MODE="source-project"
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --exclude '.godot' --exclude '.git' "$SOURCE_PROJECT/" "$PREFIX/project/"
  else
    tar -C "$SOURCE_PROJECT" --exclude=.godot --exclude=.git -cf - . | tar -C "$PREFIX/project" -xf -
  fi
else
  if [[ -n "$ZIP_PATH" ]]; then
    if [[ ! -f "$ZIP_PATH" ]]; then
      echo "Zip archive not found: $ZIP_PATH" >&2
      exit 1
    fi
    SOURCE_MODE="local-zip"
    TERRAIN3D_ZIP_USED_SHA256="$(sha256_of "$ZIP_PATH")"
    unzip -o -q "$ZIP_PATH" -d "$PREFIX/project"
  else
    SOURCE_MODE="release-download"
    echo "Downloading Terrain3D ${TERRAIN3D_VERSION}..."
    curl -fL --retry 3 -o "$TMP_DIR/terrain3d.zip" "$TERRAIN3D_ZIP_URL"
    actual_t3d_sha="$(sha256_of "$TMP_DIR/terrain3d.zip")"
    if [[ "$actual_t3d_sha" != "$TERRAIN3D_ZIP_SHA256" ]]; then
      echo "Terrain3D zip SHA256 mismatch: expected $TERRAIN3D_ZIP_SHA256, got $actual_t3d_sha" >&2
      exit 1
    fi
    TERRAIN3D_ZIP_USED_SHA256="$actual_t3d_sha"
    unzip -o -q "$TMP_DIR/terrain3d.zip" -d "$PREFIX/project"
  fi
fi

# Ensure project.godot and icon.png exist (release zip contains addons/ and demo/ only)
if [[ ! -f "$PREFIX/project/project.godot" ]]; then
  cp "$SCRIPT_DIR/assets/project.godot" "$PREFIX/project/project.godot"
fi
if [[ ! -f "$PREFIX/project/icon.png" ]]; then
  cp "$SCRIPT_DIR/assets/terrain3d-icon.png" "$PREFIX/project/icon.png"
fi

# 3. Build Godot import cache & verify GDExtension registration
echo "Importing Godot project assets into $PREFIX/project/.godot..."
"$PREFIX/godot-bin" --headless --path "$PREFIX/project" --import >/dev/null

cat > "$TMP_DIR/verify_terrain3d.gd" <<'EOF'
extends SceneTree

func _init() -> void:
	var has_t3d := ClassDB.class_exists(&"Terrain3D")
	var has_data := ClassDB.class_exists(&"Terrain3DData")
	var has_demo := ResourceLoader.exists("res://demo/Demo.tscn")
	print("Terrain3D=", has_t3d, " Terrain3DData=", has_data, " Demo=", has_demo)
	quit(0 if (has_t3d and has_data and has_demo) else 1)
EOF

if ! "$PREFIX/godot-bin" --headless --path "$PREFIX/project" --script "$TMP_DIR/verify_terrain3d.gd" >/dev/null; then
  echo "GDExtension verification failed: Terrain3D classes did not register in Godot." >&2
  exit 1
fi
echo "Verified Terrain3D GDExtension registration in Godot."

# 4. Write install-manifest.json
INSTALLED_AT="$(date -Is)"

# Record which git build the source project came from (empty for release zips).
T3D_COMMIT=""
T3D_BRANCH=""
if [[ -n "$SOURCE_PROJECT" ]] && command -v git >/dev/null 2>&1 \
  && git -C "$SOURCE_PROJECT" rev-parse --git-dir >/dev/null 2>&1; then
  T3D_COMMIT="$(git -C "$SOURCE_PROJECT" rev-parse --short=12 HEAD 2>/dev/null || true)"
  T3D_BRANCH="$(git -C "$SOURCE_PROJECT" branch --show-current 2>/dev/null || true)"
  if [[ -n "$T3D_COMMIT" ]] && ! git -C "$SOURCE_PROJECT" diff --quiet HEAD -- 2>/dev/null; then
    T3D_COMMIT="$T3D_COMMIT-dirty"
  fi
fi

python3 - "$PREFIX/install-manifest.json" "$TERRAIN3D_VERSION" "$GODOT_REPORTED_VERSION" "$PREFIX" "$SOURCE_MODE" "$TERRAIN3D_ZIP_USED_SHA256" "$GODOT_ZIP_USED_SHA256" "$INSTALLED_AT" "$T3D_COMMIT" "$T3D_BRANCH" <<'PYEOF'
import json, sys

out_path, t3d_ver, godot_ver, prefix, source_mode, t3d_sha, godot_sha, installed_at, commit, branch = sys.argv[1:]
manifest = {
    "app_name": "Terrain3D",
    "terrain3d_version": t3d_ver,
    "godot_version": godot_ver,
    "prefix": prefix,
    "source_mode": source_mode,
    "terrain3d_commit": commit or None,
    "terrain3d_branch": branch or None,
    "terrain3d_zip_sha256": t3d_sha or None,
    "godot_zip_sha256": godot_sha or None,
    "installed_at": installed_at,
}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2)
    f.write("\n")
PYEOF

# 5. Install CLI launcher ~/.local/bin/terrain3d
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/terrain3d"
mkdir -p "$BIN_DIR"

cat > "$LAUNCHER" <<EOF
#!/usr/bin/env bash
set -euo pipefail

PREFIX="$PREFIX"
GODOT_BIN="\$PREFIX/godot-bin"
PROJECT_DIR="\$PREFIX/project"
LOG_DIR="\${XDG_STATE_HOME:-\$HOME/.local/state}/terrain3d"
LOG_FILE="\$LOG_DIR/launch.log"

usage() {
  cat <<'USAGE'
Usage: terrain3d [MODE] [GODOT_ARGS...]

Launch TokisanGames/Terrain3D (v1.1.0-stable) on Godot 4.7.2-stable.

Modes:
  (default), --demo     Run res://demo/Demo.tscn (Forward+ with Compatibility fallback)
  --editor, editor      Open the Terrain3D project in the Godot 4.7.2 editor
  --code-demo           Run res://demo/CodeGeneratedDemo.tscn
  --nav-demo            Run res://demo/NavigationDemo.tscn
  --compatibility       Force --rendering-method gl_compatibility
  --version             Show installed Godot and Terrain3D versions
  -h, --help            Show this help message
USAGE
}

MODE="demo"
RENDER_METHOD="forward_plus"
FORCE_COMPAT=0
PASS_ARGS=()

while [[ \$# -gt 0 ]]; do
  case "\$1" in
    --demo)
      MODE="demo"
      shift
      ;;
    --editor|editor)
      MODE="editor"
      shift
      ;;
    --code-demo)
      MODE="code-demo"
      shift
      ;;
    --nav-demo)
      MODE="nav-demo"
      shift
      ;;
    --compatibility)
      FORCE_COMPAT=1
      RENDER_METHOD="gl_compatibility"
      shift
      ;;
    --version)
      echo "Terrain3D v1.1.0-stable (Godot \$("\$GODOT_BIN" --version | head -n 1))"
      if [[ -f "\$PREFIX/install-manifest.json" ]]; then
        COMMIT="\$(sed -n 's/.*"terrain3d_commit": "\\([^"]*\\)".*/\\1/p' "\$PREFIX/install-manifest.json")"
        BRANCH="\$(sed -n 's/.*"terrain3d_branch": "\\([^"]*\\)".*/\\1/p' "\$PREFIX/install-manifest.json")"
        if [[ -n "\$COMMIT" && "\$COMMIT" != "null" ]]; then
          echo "Source: \${BRANCH:+\$BRANCH @ }\$COMMIT"
        fi
      fi
      exit 0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      PASS_ARGS+=("\$1")
      shift
      ;;
  esac
done

if [[ ! -x "\$GODOT_BIN" ]]; then
  echo "Godot binary missing: \$GODOT_BIN" >&2
  exit 1
fi

mkdir -p "\$LOG_DIR"

if [[ "\$MODE" == "editor" ]]; then
  exec "\$GODOT_BIN" --editor --path "\$PROJECT_DIR" --rendering-method "\$RENDER_METHOD" "\${PASS_ARGS[@]}"
fi

SCENE="res://demo/Demo.tscn"
case "\$MODE" in
  demo) SCENE="res://demo/Demo.tscn" ;;
  code-demo) SCENE="res://demo/CodeGeneratedDemo.tscn" ;;
  nav-demo) SCENE="res://demo/NavigationDemo.tscn" ;;
esac

if [[ "\$FORCE_COMPAT" -eq 1 ]]; then
  exec "\$GODOT_BIN" --path "\$PROJECT_DIR" --rendering-method gl_compatibility "\$SCENE" "\${PASS_ARGS[@]}"
fi

echo "start (\$(date -Is)): \$SCENE" >> "\$LOG_FILE"
"\$GODOT_BIN" --path "\$PROJECT_DIR" --rendering-method forward_plus "\$SCENE" "\${PASS_ARGS[@]}" >> "\$LOG_FILE" 2>&1 &
pid=\$!
sleep 5
if kill -0 "\$pid" 2>/dev/null; then
  wait "\$pid"
  exit \$?
fi
wait "\$pid"
code=\$?
if [[ "\$code" -ne 0 ]]; then
  echo "Forward+ failed (exit \$code); retrying with Compatibility renderer." | tee -a "\$LOG_FILE" >&2
  exec "\$GODOT_BIN" --path "\$PROJECT_DIR" --rendering-method gl_compatibility "\$SCENE" "\${PASS_ARGS[@]}"
fi
exit 0
EOF
chmod +x "$LAUNCHER"

# 6. Install hicolor icons
ICONS_DIR="$DATA_HOME/icons/hicolor"
if [[ "$INSTALL_MENU" -eq 1 || "$INSTALL_DESKTOP" -eq 1 ]]; then
  mkdir -p "$ICONS_DIR/scalable/apps"
  cp "$SCRIPT_DIR/assets/terrain3d.svg" "$ICONS_DIR/scalable/apps/terrain3d.svg"

  for size in 16 32 48 64 128 256; do
    dest_dir="$ICONS_DIR/${size}x${size}/apps"
    mkdir -p "$dest_dir"
    if python3 -c "import PIL" >/dev/null 2>&1; then
      python3 - "$SCRIPT_DIR/assets/terrain3d-icon.png" "$dest_dir/terrain3d.png" "$size" <<'PYEOF'
import sys
from PIL import Image
src, dst, sz = sys.argv[1], sys.argv[2], int(sys.argv[3])
with Image.open(src) as im:
    im.convert("RGBA").resize((sz, sz), Image.Resampling.LANCZOS).save(dst, "PNG")
PYEOF
    else
      cp "$SCRIPT_DIR/assets/terrain3d-icon.png" "$dest_dir/terrain3d.png"
    fi
  done
fi

# 7. Write desktop entries
write_desktop_entry() {
  local exec_cmd
  case "$LAUNCHER" in
    *" "*) exec_cmd="\"$LAUNCHER\"" ;;
    *) exec_cmd="$LAUNCHER" ;;
  esac
  cat <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Terrain3D
GenericName=Godot 3D Terrain Engine
Comment=High-performance GPU clipmap terrain system for Godot 4 (v1.1.0-stable)
Exec=${exec_cmd}
Path=${PREFIX}/project
Icon=terrain3d
Terminal=false
StartupNotify=true
Categories=Graphics;3DGraphics;
Keywords=terrain;godot;gdextension;3d;clipmap;sculpting;
Actions=Editor;CodeDemo;NavDemo;

[Desktop Action Editor]
Name=Open in Godot Editor
Exec=${exec_cmd} --editor

[Desktop Action CodeDemo]
Name=Launch Code-Generated Demo
Exec=${exec_cmd} --code-demo

[Desktop Action NavDemo]
Name=Launch Navigation Demo
Exec=${exec_cmd} --nav-demo
EOF
}

APPS_DIR="$DATA_HOME/applications"
if [[ "$INSTALL_MENU" -eq 1 ]]; then
  mkdir -p "$APPS_DIR"
  write_desktop_entry > "$APPS_DIR/terrain3d.desktop"
  chmod +x "$APPS_DIR/terrain3d.desktop"
  if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "$APPS_DIR/terrain3d.desktop"
  fi
  echo "App menu entry: $APPS_DIR/terrain3d.desktop"
fi

if [[ "$INSTALL_DESKTOP" -eq 1 ]]; then
  DESKTOP_DIR="${XDG_DESKTOP_DIR:-}"
  if [[ -z "$DESKTOP_DIR" ]] && command -v xdg-user-dir >/dev/null 2>&1; then
    DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
  fi
  if [[ -z "$DESKTOP_DIR" || "$DESKTOP_DIR" == "$HOME" ]]; then
    DESKTOP_DIR="$HOME/Desktop"
  fi
  if [[ -d "$DESKTOP_DIR" ]]; then
    write_desktop_entry > "$DESKTOP_DIR/Terrain3D.desktop"
    chmod +x "$DESKTOP_DIR/Terrain3D.desktop"
    if command -v desktop-file-validate >/dev/null 2>&1; then
      desktop-file-validate "$DESKTOP_DIR/Terrain3D.desktop"
    fi
    if command -v gio >/dev/null 2>&1; then
      gio set "$DESKTOP_DIR/Terrain3D.desktop" metadata::trusted true >/dev/null 2>&1 || true
    fi
    echo "Desktop shortcut: $DESKTOP_DIR/Terrain3D.desktop"
  else
    echo "Desktop directory not found ($DESKTOP_DIR); skipped desktop shortcut."
  fi
fi

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$ICONS_DIR" >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APPS_DIR" >/dev/null 2>&1 || true
fi

echo "Installed Terrain3D ${TERRAIN3D_VERSION} to $PREFIX"
echo "Launch with: $LAUNCHER"
