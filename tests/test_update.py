import hashlib
import json
import os
import subprocess
from pathlib import Path

import pytest

from test_install import (
    DOCTOR_SH,
    INSTALL_SH,
    LOCAL_GODOT,
    LOCAL_PROJECT,
    REPO_ROOT,
    _isolated_env,
    requires_local_install,
)

UPDATE_SH = REPO_ROOT / "update.sh"


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _run(args, env, **kwargs):
    return subprocess.run(
        ["bash", *[str(a) for a in args]],
        env=env,
        capture_output=True,
        text=True,
        check=False,
        **kwargs,
    )


def test_update_help_lists_options() -> None:
    res = _run([UPDATE_SH, "--help"], os.environ.copy())
    assert res.returncode == 0
    assert "--repo" in res.stdout
    assert "--skip-build" in res.stdout


def test_update_fails_without_an_existing_install(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    # A minimal checkout keeps this test independent of the machine's paths:
    # the repo check passes, then the missing install is reported.
    fake_repo = tmp_path / "Terrain3D"
    (fake_repo / "project").mkdir(parents=True)
    (fake_repo / "SConstruct").write_text("", encoding="utf-8")
    res = _run([UPDATE_SH, "--repo", fake_repo, "--skip-build"], env)
    assert res.returncode == 1
    assert "No existing install" in res.stderr


def test_update_fails_on_a_bad_checkout(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    res = _run([UPDATE_SH, "--repo", tmp_path / "not-terrain3d"], env)
    assert res.returncode == 1
    assert "Terrain3D checkout not found" in res.stderr


@requires_local_install
def test_update_rebuilds_both_targets_and_reinstalls(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    prefix = Path(env["XDG_DATA_HOME"]) / "terrain3d"
    repo = LOCAL_PROJECT.parent
    bin_dir = repo / "project" / "addons" / "terrain_3d" / "bin"

    installed = _run(
        [INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT],
        env,
    )
    assert installed.returncode == 0, installed.stderr

    # A stub scons keeps the test fast and records what the update asked for.
    stub_dir = tmp_path / "stub-bin"
    stub_dir.mkdir()
    log = tmp_path / "scons-calls.log"
    stub = stub_dir / "scons"
    stub.write_text('#!/usr/bin/env bash\nprintf "%s\\n" "$*" >> "$SCONS_STUB_LOG"\nexit 0\n', encoding="utf-8")
    stub.chmod(0o755)
    env["SCONS_STUB_LOG"] = str(log)
    env["PATH"] = f"{stub_dir}:{env['PATH']}"

    res = _run(
        [
            UPDATE_SH,
            "--repo",
            repo,
            "--godot",
            LOCAL_GODOT,
            "--scons",
            stub,
            "--jobs",
            "2",
        ],
        env,
    )
    assert res.returncode == 0, f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"

    calls = log.read_text(encoding="utf-8").strip().splitlines()
    assert any("template_debug" in c and "platform=linux" in c for c in calls), calls
    assert any("template_release" in c and "platform=linux" in c for c in calls), calls

    for target in ("debug", "release"):
        name = f"libterrain.linux.{target}.x86_64.so"
        assert _sha256(bin_dir / name) == _sha256(prefix / "project" / "addons" / "terrain_3d" / "bin" / name)

    assert "[OK]   installed debug library matches the build" in res.stdout
    assert "[OK]   installed release library matches the build" in res.stdout
    assert "Update complete" in res.stdout

    doc = _run([DOCTOR_SH], env)
    assert doc.returncode == 0, doc.stdout
    assert "[FAIL]" not in doc.stdout

    launcher = Path(env["HOME"]) / ".local" / "bin" / "terrain3d"
    version = subprocess.run([str(launcher), "--version"], env=env, capture_output=True, text=True, check=True)
    assert "v1.1.0-stable" in version.stdout


@requires_local_install
def test_update_defaults_to_the_sibling_checkout(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    installed = _run(
        [INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT],
        env,
    )
    assert installed.returncode == 0, installed.stderr

    res = _run([UPDATE_SH, "--skip-build"], env)
    assert res.returncode == 0, f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
    assert str(LOCAL_PROJECT.parent) in res.stdout


@requires_local_install
def test_rollback_restores_the_previous_install(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    prefix = Path(env["XDG_DATA_HOME"]) / "terrain3d"
    repo = LOCAL_PROJECT.parent

    installed = _run(
        [INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT],
        env,
    )
    assert installed.returncode == 0, installed.stderr

    updated = _run([UPDATE_SH, "--repo", repo, "--skip-build"], env)
    assert updated.returncode == 0, updated.stderr
    assert (prefix / "project.prev").is_dir()

    # Mark the "bad" install, then roll back: the mark must disappear.
    marker = prefix / "project" / "demo" / "src" / "GraphicsPanel.gd"
    marker.write_text(marker.read_text(encoding="utf-8") + "\n# bad build\n", encoding="utf-8")

    res = _run([UPDATE_SH, "--rollback"], env)
    assert res.returncode == 0, f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
    assert "Rolled back" in res.stdout
    assert "# bad build" not in marker.read_text(encoding="utf-8")
    assert "# bad build" in (prefix / "project.prev" / "demo" / "src" / "GraphicsPanel.gd").read_text(encoding="utf-8")

    doc = _run([DOCTOR_SH], env)
    assert doc.returncode == 0, doc.stdout


@requires_local_install
def test_rollback_restores_the_matching_commit_stamp(tmp_path: Path) -> None:
    """The commit stamp sits at the prefix root, so a rollback must swap it too.
    Otherwise --version and the manifest name the install that was replaced."""
    env = _isolated_env(tmp_path)
    prefix = Path(env["XDG_DATA_HOME"]) / "terrain3d"
    repo = LOCAL_PROJECT.parent
    manifest_path = prefix / "install-manifest.json"
    stamp_path = prefix / "install-source.txt"
    launcher = Path(env["HOME"]) / ".local" / "bin" / "terrain3d"

    installed = _run([INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT], env)
    assert installed.returncode == 0, installed.stderr

    # Stand in for the commit the kept install came from.
    old_commit = "0123456789ab"
    old_branch = "old-build"
    old_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    old_manifest["terrain3d_commit"] = old_commit
    old_manifest["terrain3d_branch"] = old_branch
    manifest_path.write_text(json.dumps(old_manifest, indent=2) + "\n", encoding="utf-8")
    stamp_path.write_text(f"Source: {old_branch} @ {old_commit}\n", encoding="utf-8")

    updated = _run([UPDATE_SH, "--repo", repo, "--skip-build"], env)
    assert updated.returncode == 0, updated.stderr

    # The update stamps the new commit.
    new_commit = json.loads(manifest_path.read_text(encoding="utf-8"))["terrain3d_commit"]
    assert new_commit != old_commit
    before = subprocess.run([str(launcher), "--version"], env=env, capture_output=True, text=True, check=True)
    assert f"@ {new_commit}" in before.stdout

    res = _run([UPDATE_SH, "--rollback"], env)
    assert res.returncode == 0, f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"

    rolled = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert rolled["terrain3d_commit"] == old_commit
    assert rolled["terrain3d_branch"] == old_branch
    assert stamp_path.read_text(encoding="utf-8") == f"Source: {old_branch} @ {old_commit}\n"

    after = subprocess.run([str(launcher), "--version"], env=env, capture_output=True, text=True, check=True)
    assert f"Source: {old_branch} @ {old_commit}" in after.stdout
    assert new_commit not in after.stdout

    # A second rollback swaps the stamps back with the installs.
    again = _run([UPDATE_SH, "--rollback"], env)
    assert again.returncode == 0, again.stderr
    assert json.loads(manifest_path.read_text(encoding="utf-8"))["terrain3d_commit"] == new_commit
    back = subprocess.run([str(launcher), "--version"], env=env, capture_output=True, text=True, check=True)
    assert f"@ {new_commit}" in back.stdout


def test_rollback_without_a_previous_install_fails(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    res = _run([UPDATE_SH, "--rollback"], env)
    assert res.returncode == 1
    assert "No previous install" in res.stderr


@pytest.mark.skipif(
    not (LOCAL_GODOT.is_file() and LOCAL_PROJECT.is_dir()),
    reason="Local Godot 4.7.2 binary and Terrain3D checkout required for offline update test",
)
def test_update_succeeds_for_an_install_without_shortcuts(tmp_path: Path) -> None:
    """install.sh --no-menu --no-desktop is documented, so update.sh must not
    fail on the shortcut state it deliberately leaves alone."""
    env = _isolated_env(tmp_path)
    installed = _run(
        [INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT, "--no-menu", "--no-desktop"],
        env,
    )
    assert installed.returncode == 0, installed.stderr

    res = _run([UPDATE_SH, "--repo", LOCAL_PROJECT.parent, "--skip-build"], env)
    assert res.returncode == 0, f"STDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}"
    assert "[OK]   Godot loads Terrain3D and Terrain3DData" in res.stdout
    assert "Update complete" in res.stdout


@pytest.mark.skipif(
    not (LOCAL_GODOT.is_file() and LOCAL_PROJECT.is_dir()),
    reason="Local Godot 4.7.2 binary and Terrain3D checkout required for offline update test",
)
def test_rollback_refuses_an_incomplete_previous_install(tmp_path: Path) -> None:
    env = _isolated_env(tmp_path)
    prefix = Path(env["XDG_DATA_HOME"]) / "terrain3d"

    installed = _run([INSTALL_SH, "--godot", LOCAL_GODOT, "--source-project", LOCAL_PROJECT], env)
    assert installed.returncode == 0, installed.stderr
    updated = _run([UPDATE_SH, "--repo", LOCAL_PROJECT.parent, "--skip-build"], env)
    assert updated.returncode == 0, updated.stderr

    # Break the kept copy: a rollback to it would leave a broken install.
    (prefix / "project.prev" / "addons" / "terrain_3d" / "bin" / "libterrain.linux.release.x86_64.so").unlink()

    res = _run([UPDATE_SH, "--rollback"], env)
    assert res.returncode == 1
    assert "missing its release library" in res.stderr
    # The working install must still be in place.
    assert (prefix / "project" / "addons" / "terrain_3d" / "bin" / "libterrain.linux.release.x86_64.so").is_file()
