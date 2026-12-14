<div align="center">

<img src="docs/images/terrain3d-icon.png" alt="Terrain3D Icon" width="112" />

# Terrain3D for Linux

**Rootless per-user Linux installer, CLI launcher, GNOME desktop shortcut, diagnostic suite, and visual showcase for [TokisanGames/Terrain3D](https://github.com/TokisanGames/Terrain3D) (`v1.1.0-stable`) on Godot `4.7.2-stable`.**

[![Platform](https://img.shields.io/badge/platform-Ubuntu%20%2F%20Linux%20x86__64-4f46e5?style=flat)](https://ubuntu.com/)
[![Terrain3D](https://img.shields.io/badge/Terrain3D-v1.1.0--stable-2dd4bf?style=flat&labelColor=1b1e26)](https://github.com/TokisanGames/Terrain3D/releases/tag/v1.1.0-stable)
[![Godot](https://img.shields.io/badge/Godot-4.7.2--stable-478cbf?style=flat&labelColor=1b1e26)](https://godotengine.org/)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat)](LICENSE)

</div>

---

![Terrain3D v1.1.0 Demo running on Vulkan 1.4 Forward+ with NVIDIA RTX 3050](docs/images/terrain3d-demo-hero.png)

*Live capture on Ubuntu 26.04.1 LTS (GNOME Wayland) using Vulkan 1.4.329 Forward+ on NVIDIA GeForce RTX 3050: the default `Demo.tscn` spawn showcasing GPU clipmap terrain, slope-blended cliff rock & grass textures, GPU particle grass, distant ocean water, and the interactive HUD.*

---

## Why This Installer Exists

Installing `TokisanGames/Terrain3D` cleanly on a Linux desktop requires matching a compatible Godot 4 binary, assembling the `project.godot` wrapper around the `v1.1.0-stable` addon/demo release archive (which ships `addons/` and `demo/` without a root `project.godot`), pre-building the `.godot` import cache so GDScript `class_name` types resolve immediately, and registering desktop & menu shortcuts with proper GNOME trust metadata.

This repository packages all of that into a self-contained, zero-`sudo` XDG user installation:

- **One-Command Per-User Install (`install.sh`)**: Stages Godot `4.7.2-stable` and Terrain3D `v1.1.0-stable` into `~/.local/share/terrain3d` (with SHA256 verification for upstream downloads, or offline flags `--godot`, `--zip`, and `--source-project`), builds the `.godot` import cache headlessly, and verifies `ClassDB.class_exists(&"Terrain3D")` & `ClassDB.class_exists(&"Terrain3DData")`.
- **Smart CLI Launcher (`~/.local/bin/terrain3d`)**: Launches `Demo.tscn`, `CodeGeneratedDemo.tscn`, `NavigationDemo.tscn`, or the Godot 4.7.2 Editor (`--editor`). Automatically falls back from `forward_plus` to `gl_compatibility` if Vulkan initialization fails on startup.
- **Desktop & Application Menu Integration**: Installs scalable SVG + multi-resolution PNG hicolor icons (`16px`–`256px`), a validated `~/.local/share/applications/terrain3d.desktop` entry, and a GNOME-trusted `~/Desktop/Terrain3D.desktop` shortcut with right-click quick actions for **Open in Godot Editor**, **Launch Code-Generated Demo**, and **Launch Navigation Demo**.
- **Diagnostics & Clean Uninstall (`doctor.sh`, `uninstall.sh`)**: Checks `ldd` shared library dependencies, headless Godot GDExtension registration, `.desktop` validation, and GNOME trust metadata.

---

## Visual Tour

### 1. Coastal Ridge & Ocean Shader (`v1.1.0`)

![Terrain3D coastal cliffs and ocean mesh vista](docs/images/terrain3d-demo-ocean-vista.png)

*Elevated ridge view of `Demo.tscn` (HUD hidden via `F9`): `Terrain3D v1.1.0` introduces an integrated ocean mesh and default ocean shader (`M_ocean.tres`) alongside multi-region height/normal/control maps and slope-driven rock/grass blending.*

### 2. GPU Clipmap Adaptive Wireframe

![Terrain3D adaptive GPU clipmap LOD wireframe](docs/images/terrain3d-demo-wireframe.png)

*Same coastal vantage point with `DEBUG_DRAW_WIREFRAME` enabled (`F10` in the demo): Terrain3D's clipmap geometry concentrates high triangle density and tessellation near the camera (`clipmap_target`) while smoothly stepping down mesh density across distant ocean and mountain regions.*

### 3. Runtime Procedural Terrain (`CodeGeneratedDemo.tscn`)

![Terrain3D runtime code-generated terrain and instanced grass](docs/images/terrain3d-code-generated.png)

*`terrain3d --code-demo` builds a 2048×2048 32-bit float heightmap (`FastNoiseLite`) entirely in GDScript (`CodeGenerated.gd`), generates procedural albedo/normal/roughness `Terrain3DTextureAsset` layers, imports them into `Terrain3DData`, scatters instanced grass cards via `Terrain3D.instancer`, and bakes a runtime navigation mesh.*

### 4. Runtime Navigation (`NavigationDemo.tscn`)

![Terrain3D runtime navigation demo with player and enemy](docs/images/terrain3d-navigation-demo.png)

*`terrain3d --nav-demo` pairs `Terrain3D` with `NavigationRegion3D` (`nav_mesh.res`) and an AI `Enemy` agent tracking the `Player` across undulating terrain.*

### 5. Per-User Install & Launch Pipeline

![Terrain3D Linux per-user install and launch pipeline diagram](docs/images/install-architecture.png)

*How `install.sh` verifies upstream artifacts, stages the project under `~/.local/share/terrain3d/`, validates GDExtension loading headlessly, and wires up `~/.local/bin/terrain3d`, the XDG application menu, and `~/Desktop/Terrain3D.desktop`.*

---

## Quick Start

### Option A: Standalone Online Install (Downloads Verified Release Zips)

```bash
git clone https://github.com/tbwcheatwood-hue/terrain3d-linux.git
cd terrain3d-linux
./install.sh
./doctor.sh
```

`install.sh` automatically checks for an existing Godot binary (or downloads Godot `4.7.2-stable` with SHA256 verification) and downloads `Terrain3D_v1.1.0-stable.zip` with SHA256 verification.

### Option B: Offline Install Using Local Paths

```bash
./install.sh \
  --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 \
  --source-project /path/to/Terrain3D/project
```

You can also pass `--zip /path/to/Terrain3D_v1.1.0-stable.zip`, `--prefix DIR`, `--no-menu`, or `--no-desktop`.

### Option C: Update an Existing Install From Your Own Checkout

If you build Terrain3D from source, refresh the per-user install with one command:

```bash
./update.sh
./update.sh --repo /path/to/Terrain3D   # checkout in a non-default place
./update.sh --skip-build                # reuse the libraries already built
```

`update.sh` finds the checkout (`../Terrain3D` by default, or `$TERRAIN3D_REPO`), rebuilds `template_debug` and `template_release` with `scons`, reinstalls from the checkout while keeping the existing menu and desktop shortcuts, then verifies that both installed libraries match the build, that Godot loads `Terrain3D` and `Terrain3DData`, and prints the installed version. Use `--prefix DIR`, `--godot PATH`, `--scons PATH`, `--jobs N`, and `--skip-build` to override the defaults.

Each update keeps the previous install as `~/.local/share/terrain3d/project.prev`. If a build or install turns out bad, undo it with:

```bash
./update.sh --rollback
```

`--rollback` swaps `project` and `project.prev`, checks that Godot still loads Terrain3D, and puts the current install back if it does not. It also restores the kept commit stamp (`install-manifest.prev.json`, `install-source.prev.txt`), so `terrain3d --version` and the manifest name the commit that is really installed. Running it a second time swaps back. The kept copy is a full copy of the project, so expect free disk space of about the install size.

---

## Launching Terrain3D

### Desktop Shortcut & Application Menu

Double-click **`Terrain3D`** on your Desktop (or open it from your GNOME/desktop application launcher) to start the main interactive demo. Right-click the shortcut to access quick actions:

- **Open in Godot Editor** (`terrain3d --editor`)
- **Launch Code-Generated Demo** (`terrain3d --code-demo`)
- **Launch Navigation Demo** (`terrain3d --nav-demo`)

### CLI (`~/.local/bin/terrain3d`)

| Command | Action |
| :--- | :--- |
| `terrain3d` | Launch `res://demo/Demo.tscn` (Vulkan Forward+, auto-fallback to GL Compatibility) |
| `terrain3d --editor` | Open the installed Terrain3D project in the Godot `4.7.2-stable` editor |
| `terrain3d --code-demo` | Launch `res://demo/CodeGeneratedDemo.tscn` |
| `terrain3d --nav-demo` | Launch `res://demo/NavigationDemo.tscn` |
| `terrain3d --compatibility` | Force `--rendering-method gl_compatibility` |
| `terrain3d --version` | Print installed Terrain3D and Godot versions |
| `terrain3d --help` | Show CLI usage and available modes |

---

## Demo Controls

| Input | Action |
| :--- | :--- |
| `W A S D` / `E` / `Q` / `Space` + Mouse | Move and fly/jump relative to camera |
| Mouse Wheel / `+` `-` / `Shift` | Adjust movement speed (or hold `Shift` for 2× sprint) |
| `V` | Toggle first-person / third-person camera |
| `G` | Toggle gravity |
| `C` | Toggle terrain collision |
| `F6` | Toggle the graphics quality panel (presets Low/Medium/High/Ultra, SSAO, fog, triplanar, AA, live FPS) |
| `F9` | Cycle HUD visibility |
| `F10` | Cycle viewport debug draw mode (including wireframe) |
| `F11` | Toggle fullscreen / windowed |
| `Esc` / `F12` | Toggle mouse capture |
| `F8` | Quit demo |

### Graphics Quality Panel (`F6`)

Press `F6` in the demo to open a compact panel in the top-right corner. It starts on **High** and offers four presets — **Low**, **Medium**, **High** and **Ultra** — that set shadow cascades (1/2/4), shadow distance (128 m to 1024 m), SSAO strength, depth and height fog with aerial perspective, MSAA/FXAA/TAA, terrain mesh block size and cull margin. Single toggles for **Shadows**, **SSAO**, **Fog**, **Triplanar** and **AA** override the preset without changing it, and a live FPS readout shows the cost. The panel keeps `F9` free for the demo HUD.

---

## Verified Environment & Artifact Details

| Component | Verified Value |
| :--- | :--- |
| **OS & Kernel** | Ubuntu `26.04.1 LTS` (`resolute`), Linux `7.0.0-48-generic` (GNOME Wayland) |
| **GPU & Driver** | Dual NVIDIA GeForce RTX 3050 (`6144 MiB`), driver `595.112.07`, Vulkan `1.4.329` |
| **Upstream Addon** | `TokisanGames/Terrain3D` `v1.1.0-stable` |
| **Terrain3D Release ZIP SHA256** | `51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243` |
| **Godot Engine** | `4.7.2.stable.official.ed1daf0bf` (Linux `x86_64`) |
| **Godot Release ZIP SHA256** | `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4` |
| **GDExtension Shared Libs** | `libterrain.linux.debug.x86_64.so` & `libterrain.linux.release.x86_64.so` (`libm.so.6`, `libc.so.6`, `ld-linux-x86-64.so.2`) |
| **Install Prefix** | `~/.local/share/terrain3d` |
| **CLI Launcher** | `~/.local/bin/terrain3d` |
| **Menu & Desktop Entries** | `~/.local/share/applications/terrain3d.desktop`, `~/Desktop/Terrain3D.desktop` |

---

## Diagnostics, Testing & Uninstall

Run the health check at any time:

```bash
./doctor.sh
```

Run the isolated end-to-end installer test suite (installs into a temporary `HOME`/`XDG_DATA_HOME`, validates `doctor.sh`, and verifies clean removal with `uninstall.sh`):

```bash
python3 -m pytest -v
```

Remove the per-user installation, CLI launcher, desktop shortcuts, and hicolor icons:

```bash
./uninstall.sh              # pass --purge-logs to also remove ~/.local/state/terrain3d
```

---

## Upstream & License

- **Upstream Project**: [TokisanGames/Terrain3D](https://github.com/TokisanGames/Terrain3D) ([Documentation](https://terrain3d.readthedocs.io/)) — MIT License
- **Engine**: [Godot Engine](https://godotengine.org/) — MIT License
- **Installer & Scripts**: MIT License ([LICENSE](LICENSE))
