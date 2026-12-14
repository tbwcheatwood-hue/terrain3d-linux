#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CALLER_DIR="$(pwd)"

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
PREFIX="$DATA_HOME/terrain3d"
REPO_DIR="${TERRAIN3D_REPO:-}"
GODOT_PATH=""
SCONS_BIN=""
SKIP_BUILD=0
ROLLBACK=0
JOBS="$(nproc 2>/dev/null || echo 4)"

usage() {
  cat <<'EOF'
Usage: update.sh [OPTIONS]

Refresh an existing per-user Terrain3D install from a local Terrain3D checkout.
Rebuilds the debug and release libraries, then reinstalls and verifies.

Options:
  --repo DIR             Terrain3D checkout (default: $TERRAIN3D_REPO, else ../Terrain3D)
  --prefix DIR           Install directory (default: $XDG_DATA_HOME/terrain3d or ~/.local/share/terrain3d)
  --godot PATH           Path to a Godot 4.7.2 Linux binary (default: <prefix>/godot-bin)
  --scons PATH           Path to scons (default: <repo>/.venv-build/bin/scons, else PATH)
  --jobs N               Parallel build jobs (default: number of CPUs)
  --skip-build           Use the libraries already built in the checkout
  --rollback             Restore the previous install (kept as project.prev)
  -h, --help             Show this help message and exit
EOF
}

resolve_abs() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$CALLER_DIR/$1" ;;
  esac
}

# True when the given prefix loads the Terrain3D extension classes in Godot.
verify_classes() {
  local prefix="$1"
  local godot="$prefix/godot-bin"
  if [[ ! -x "$godot" ]]; then
    return 1
  fi
  local tmpdir script rc=0
  tmpdir="$(mktemp -d)"
  script="$tmpdir/verify_terrain3d.gd"
  cat >"$script" <<'GD'
extends SceneTree

func _init() -> void:
	var ok := ClassDB.class_exists(&"Terrain3D") and ClassDB.class_exists(&"Terrain3DData")
	quit(0 if ok else 1)
GD
  "$godot" --headless --path "$prefix/project" --script "$script" >/dev/null 2>&1 || rc=$?
  rm -rf "$tmpdir"
  return $rc
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      [[ $# -ge 2 ]] || { echo "Missing value for --repo" >&2; exit 2; }
      REPO_DIR="$(resolve_abs "$2")"
      shift 2
      ;;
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
    --scons)
      [[ $# -ge 2 ]] || { echo "Missing value for --scons" >&2; exit 2; }
      SCONS_BIN="$(resolve_abs "$2")"
      shift 2
      ;;
    --jobs)
      [[ $# -ge 2 ]] || { echo "Missing value for --jobs" >&2; exit 2; }
      JOBS="$2"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    --rollback)
      ROLLBACK=1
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

PREFIX="$(realpath -m -- "$PREFIX" 2>/dev/null || printf '%s\n' "$PREFIX")"

# The commit stamp sits at the prefix root, not inside project/, so it needs its
# own kept copy. Without it a rollback would leave --version naming the install
# it just replaced.
MANIFEST="$PREFIX/install-manifest.json"
SOURCE_STAMP="$PREFIX/install-source.txt"
MANIFEST_KEPT="$PREFIX/install-manifest.prev.json"
SOURCE_STAMP_KEPT="$PREFIX/install-source.prev.txt"

# Swaps two paths. A path missing on one side stays missing.
swap_paths() {
  local a="$1" b="$2" tmp="$1.tmp.$$"
  if [[ -e "$a" ]]; then mv "$a" "$tmp"; fi
  if [[ -e "$b" ]]; then mv "$b" "$a"; fi
  if [[ -e "$tmp" ]]; then mv "$tmp" "$b"; fi
}

# Swaps the install with its kept copy, commit stamp included.
swap_install() {
  swap_paths "$PREFIX/project" "$PREFIX/project.prev"
  swap_paths "$MANIFEST" "$MANIFEST_KEPT"
  swap_paths "$SOURCE_STAMP" "$SOURCE_STAMP_KEPT"
}

if [[ $ROLLBACK -eq 1 ]]; then
  if [[ ! -d "$PREFIX/project.prev" ]]; then
    echo "No previous install to roll back to in $PREFIX." >&2
    echo "Each update keeps one copy as project.prev." >&2
    exit 1
  fi
  if [[ ! -f "$PREFIX/project.prev/project.godot" ]]; then
    echo "The kept copy in $PREFIX/project.prev is incomplete; not rolling back." >&2
    exit 1
  fi
  for target in debug release; do
    if [[ ! -f "$PREFIX/project.prev/addons/terrain_3d/bin/libterrain.linux.$target.x86_64.so" ]]; then
      echo "The kept copy is missing its $target library; not rolling back." >&2
      exit 1
    fi
  done
  swap_install
  if ! verify_classes "$PREFIX"; then
    echo "The previous install does not load Terrain3D; putting the current one back." >&2
    swap_install
    exit 1
  fi
  echo "Rolled back to the previous install in $PREFIX/project."
  echo "The rejected install is kept in $PREFIX/project.prev; run --rollback again to swap back."
  exit 0
fi
REPO_DIR="${REPO_DIR:-${TERRAIN3D_REPO:-$SCRIPT_DIR/../Terrain3D}}"
REPO_DIR="$(realpath -m -- "$REPO_DIR" 2>/dev/null || printf '%s\n' "$REPO_DIR")"

if [[ -z "$REPO_DIR" || ! -d "$REPO_DIR" ]]; then
  echo "Terrain3D checkout not found: ${REPO_DIR:-<none>}" >&2
  echo "Pass --repo DIR or set TERRAIN3D_REPO." >&2
  exit 1
fi
if [[ ! -f "$REPO_DIR/SConstruct" || ! -d "$REPO_DIR/project" ]]; then
  echo "Not a Terrain3D checkout: $REPO_DIR (expected SConstruct and project/)" >&2
  exit 1
fi
PROJECT_DIR="$REPO_DIR/project"
BIN_DIR="$PROJECT_DIR/addons/terrain_3d/bin"

if [[ ! -f "$PREFIX/project/project.godot" ]]; then
  echo "No existing install in $PREFIX." >&2
  echo "Run ./install.sh first." >&2
  exit 1
fi

if [[ -z "$GODOT_PATH" ]]; then
  if [[ -x "$PREFIX/godot-bin" ]]; then
    GODOT_PATH="$PREFIX/godot-bin"
  else
    echo "Godot binary not found in $PREFIX/godot-bin; pass --godot PATH." >&2
    exit 1
  fi
fi
if [[ ! -x "$GODOT_PATH" ]]; then
  echo "Godot binary not executable: $GODOT_PATH" >&2
  exit 1
fi

if [[ $SKIP_BUILD -eq 0 && -z "$SCONS_BIN" ]]; then
  if [[ -x "$REPO_DIR/.venv-build/bin/scons" ]]; then
    SCONS_BIN="$REPO_DIR/.venv-build/bin/scons"
  elif command -v scons >/dev/null 2>&1; then
    SCONS_BIN="$(command -v scons)"
  else
    echo "scons not found for $REPO_DIR." >&2
    echo "Create the build venv (python3 -m venv .venv-build && .venv-build/bin/pip install scons)" >&2
    echo "or pass --scons PATH, or --skip-build to reuse the existing libraries." >&2
    exit 1
  fi
fi

# 1. Rebuild the debug and release libraries from the checkout
if [[ $SKIP_BUILD -eq 0 ]]; then
  export SCONS_CACHE="${SCONS_CACHE:-$REPO_DIR/../.scons-cache-terrain3d}"
  for target in template_debug template_release; do
    echo "Building $target..."
    if ! ( cd "$REPO_DIR" && "$SCONS_BIN" -j"$JOBS" platform=linux target="$target" ); then
      echo "Build failed for $target." >&2
      exit 1
    fi
  done
fi

for target in debug release; do
  if [[ ! -f "$BIN_DIR/libterrain.linux.$target.x86_64.so" ]]; then
    echo "Missing library after build: $BIN_DIR/libterrain.linux.$target.x86_64.so" >&2
    exit 1
  fi
done

# 2. Reinstall from the checkout, keeping the existing shortcuts
echo "Installing from $PROJECT_DIR into $PREFIX..."
if [[ -d "$PREFIX/project" ]]; then
  # Copy first, then rename: an interrupted or failed copy must not replace the
  # good backup with a partial one.
  rm -rf "$PREFIX/project.prev.tmp.$$" "$PREFIX/project.prev"
  cp -a "$PREFIX/project" "$PREFIX/project.prev.tmp.$$"
  mv "$PREFIX/project.prev.tmp.$$" "$PREFIX/project.prev"
  if [[ -f "$MANIFEST" ]]; then cp -a "$MANIFEST" "$MANIFEST_KEPT"; else rm -f "$MANIFEST_KEPT"; fi
  if [[ -f "$SOURCE_STAMP" ]]; then cp -a "$SOURCE_STAMP" "$SOURCE_STAMP_KEPT"; else rm -f "$SOURCE_STAMP_KEPT"; fi
  echo "Kept the current install as $PREFIX/project.prev"
fi
if ! bash "$SCRIPT_DIR/install.sh" \
  --prefix "$PREFIX" \
  --godot "$GODOT_PATH" \
  --source-project "$PROJECT_DIR" \
  --no-menu \
  --no-desktop; then
  echo "Update failed: the install in $PREFIX is incomplete." >&2
  echo "The previous install is kept in $PREFIX/project.prev." >&2
  echo "Restore it with: $SCRIPT_DIR/update.sh --rollback" >&2
  exit 1
fi

# 3. Verify the installed result
echo "Verifying the install..."
FAILED=0
for target in debug release; do
  src_sha="$(sha256sum "$BIN_DIR/libterrain.linux.$target.x86_64.so" | awk '{print $1}')"
  dst_sha="$(sha256sum "$PREFIX/project/addons/terrain_3d/bin/libterrain.linux.$target.x86_64.so" | awk '{print $1}')"
  if [[ "$src_sha" == "$dst_sha" ]]; then
    printf '[OK]   installed %s library matches the build (%s)\n' "$target" "${src_sha:0:12}"
  else
    printf '[FAIL] installed %s library does not match the build\n' "$target"
    FAILED=1
  fi
done

if verify_classes "$PREFIX"; then
  printf '[OK]   Godot loads Terrain3D and Terrain3DData from the new install\n'
else
  printf '[FAIL] Godot cannot load Terrain3D from the new install\n'
  FAILED=1
fi

# doctor.sh also checks shortcuts, which this update deliberately leaves alone
# (--no-menu --no-desktop). Show it, but do not fail on shortcut state.
echo "doctor.sh (informational):"
bash "$SCRIPT_DIR/doctor.sh" --prefix "$PREFIX" || true

if [[ -x "$HOME/.local/bin/terrain3d" ]]; then
  "$HOME/.local/bin/terrain3d" --version
fi

if [[ $FAILED -ne 0 ]]; then
  echo "Update failed verification." >&2
  exit 1
fi

echo "Update complete: $PREFIX now runs the libraries from $PROJECT_DIR"
