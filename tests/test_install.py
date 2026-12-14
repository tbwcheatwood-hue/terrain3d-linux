import json
import os
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
INSTALL_SH = REPO_ROOT / "install.sh"
DOCTOR_SH = REPO_ROOT / "doctor.sh"
UNINSTALL_SH = REPO_ROOT / "uninstall.sh"

# The offline tests need a real Godot 4.7.2 binary and an unpacked Terrain3D
# checkout. Point TERRAIN3D_GODOT and TERRAIN3D_PROJECT at them; the defaults
# below are the developer machine's paths, so CI and other machines skip.
DEFAULT_GODOT = Path("/home/livingroom/JAWBS/living-atlas/.tools/Godot_v4.7.2-stable_linux.x86_64")
DEFAULT_PROJECT = Path("/home/livingroom/JAWBS/Terrain3D/project")

LOCAL_GODOT = Path(os.environ.get("TERRAIN3D_GODOT", str(DEFAULT_GODOT))).expanduser()
LOCAL_PROJECT = Path(os.environ.get("TERRAIN3D_PROJECT", str(DEFAULT_PROJECT))).expanduser()

SKIP_REASON = (
    "Offline install test needs a Godot 4.7.2 binary and a Terrain3D checkout: "
    f"TERRAIN3D_GODOT={LOCAL_GODOT} (file: {LOCAL_GODOT.is_file()}), "
    f"TERRAIN3D_PROJECT={LOCAL_PROJECT} (dir: {LOCAL_PROJECT.is_dir()})"
)


def local_install_parts_available() -> bool:
    return LOCAL_GODOT.is_file() and os.access(LOCAL_GODOT, os.X_OK) and LOCAL_PROJECT.is_dir()


requires_local_install = pytest.mark.skipif(not local_install_parts_available(), reason=SKIP_REASON)


def _isolated_env(tmp_path: Path) -> dict[str, str]:
    home = tmp_path / "home"
    data_home = home / ".local" / "share"
    state_home = home / ".local" / "state"
    desktop = home / "Desktop"
    local_bin = home / ".local" / "bin"
    for d in (home, data_home, state_home, desktop, local_bin):
        d.mkdir(parents=True, exist_ok=True)

    env = os.environ.copy()
    env["HOME"] = str(home)
    env["XDG_DATA_HOME"] = str(data_home)
    env["XDG_STATE_HOME"] = str(state_home)
    env["XDG_DESKTOP_DIR"] = str(desktop)
    env["PATH"] = f"{local_bin}:{env.get('PATH', '')}"
    return env


@requires_local_install
def test_isolated_install_doctor_and_uninstall(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    home = Path(env["HOME"])
    prefix = Path(env["XDG_DATA_HOME"]) / "terrain3d"
    launcher = home / ".local" / "bin" / "terrain3d"
    menu_entry = Path(env["XDG_DATA_HOME"]) / "applications" / "terrain3d.desktop"
    desktop_shortcut = Path(env["XDG_DESKTOP_DIR"]) / "Terrain3D.desktop"
    icons_dir = Path(env["XDG_DATA_HOME"]) / "icons" / "hicolor"

    # 1. Install into isolated HOME
    res = subprocess.run(
        [
            "bash",
            str(INSTALL_SH),
            "--godot",
            str(LOCAL_GODOT),
            "--source-project",
            str(LOCAL_PROJECT),
        ],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert res.returncode == 0, f"install.sh failed:\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"

    assert (prefix / "godot-bin").is_file()
    assert os.access(prefix / "godot-bin", os.X_OK)
    assert (prefix / "project" / "project.godot").is_file()
    assert (prefix / "project" / "addons" / "terrain_3d" / "bin" / "libterrain.linux.debug.x86_64.so").is_file()
    assert (prefix / "project" / "addons" / "terrain_3d" / "bin" / "libterrain.linux.release.x86_64.so").is_file()

    manifest_path = prefix / "install-manifest.json"
    assert manifest_path.is_file()
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert manifest["app_name"] == "Terrain3D"
    assert manifest["terrain3d_version"] == "v1.1.0-stable"
    assert manifest["godot_version"].startswith("4.7.2")
    assert manifest["source_mode"] == "source-project"
    # The install records which git build it came from.
    assert manifest["terrain3d_commit"], "manifest must record the source commit"
    assert len(manifest["terrain3d_commit"]) >= 7
    assert manifest["terrain3d_branch"]

    # 2. Launcher CLI checks
    assert launcher.is_file() and os.access(launcher, os.X_OK)
    ver = subprocess.run([str(launcher), "--version"], env=env, capture_output=True, text=True, check=True)
    assert "Terrain3D v1.1.0-stable" in ver.stdout
    assert "4.7.2" in ver.stdout
    assert f"Source: {manifest['terrain3d_branch']} @ {manifest['terrain3d_commit']}" in ver.stdout

    hlp = subprocess.run([str(launcher), "--help"], env=env, capture_output=True, text=True, check=True)
    assert "--editor" in hlp.stdout
    assert "--code-demo" in hlp.stdout
    assert "--nav-demo" in hlp.stdout

    # 3. Desktop entries & icons
    assert menu_entry.is_file()
    assert desktop_shortcut.is_file()
    desktop_text = desktop_shortcut.read_text(encoding="utf-8")
    assert "Actions=Editor;CodeDemo;NavDemo;" in desktop_text
    assert "[Desktop Action Editor]" in desktop_text
    assert (icons_dir / "scalable" / "apps" / "terrain3d.svg").is_file()
    assert (icons_dir / "128x128" / "apps" / "terrain3d.png").is_file()

    # 4. Doctor check passes cleanly
    doc = subprocess.run(["bash", str(DOCTOR_SH)], env=env, capture_output=True, text=True, check=False)
    assert doc.returncode == 0, f"doctor.sh failed:\n{doc.stdout}\n{doc.stderr}"
    assert "[FAIL]" not in doc.stdout
    assert "Headless Godot ClassDB registered Terrain3D & Terrain3DData" in doc.stdout

    # 5. Uninstall removes all artifacts cleanly
    uninst = subprocess.run(["bash", str(UNINSTALL_SH), "--purge-logs"], env=env, capture_output=True, text=True, check=False)
    assert uninst.returncode == 0, f"uninstall.sh failed:\n{uninst.stdout}\n{uninst.stderr}"
    assert not prefix.exists()
    assert not launcher.exists()
    assert not menu_entry.exists()
    assert not desktop_shortcut.exists()
    assert not (icons_dir / "scalable" / "apps" / "terrain3d.svg").exists()
    assert not (icons_dir / "128x128" / "apps" / "terrain3d.png").exists()
