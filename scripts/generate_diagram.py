#!/usr/bin/env python3
"""Generate the install-architecture.png diagram for terrain3d-linux."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT_PATH = Path(__file__).resolve().parent.parent / "docs" / "images" / "install-architecture.png"
ICON_PATH = Path(__file__).resolve().parent.parent / "docs" / "images" / "terrain3d-icon.png"

W, H = 1280, 620
BG = (15, 18, 25)
CARD = (24, 29, 40)
CARD_ALT = (29, 36, 50)
BORDER = (52, 64, 88)
ACCENT_TEAL = (45, 212, 191)
ACCENT_BLUE = (96, 165, 250)
ACCENT_AMBER = (251, 191, 36)
ACCENT_GREEN = (52, 211, 153)
TEXT = (241, 245, 249)
MUTED = (148, 163, 184)


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def rounded_box(draw: ImageDraw.ImageDraw, xy: tuple[int, int, int, int], fill, outline, radius: int = 14, width: int = 2) -> None:
    draw.rounded_rectangle(xy, radius=radius, fill=fill, outline=outline, width=width)


def arrow_right(draw: ImageDraw.ImageDraw, x1: int, y: int, x2: int, color) -> None:
    draw.line([(x1, y), (x2 - 8, y)], fill=color, width=3)
    draw.polygon([(x2, y), (x2 - 12, y - 6), (x2 - 12, y + 6)], fill=color)


def main() -> None:
    img = Image.new("RGBA", (W, H), BG)
    draw = ImageDraw.Draw(img)

    f_title = load_font(26, bold=True)
    f_sub = load_font(14)
    f_head = load_font(16, bold=True)
    f_body = load_font(13)
    f_code = load_font(12)
    f_tag = load_font(12, bold=True)

    # Header bar
    if ICON_PATH.exists():
        icon = Image.open(ICON_PATH).convert("RGBA").resize((46, 46), Image.Resampling.LANCZOS)
        img.paste(icon, (36, 26), icon)
    draw.text((96, 24), "Terrain3D Linux — Rootless Per-User Install & Launch Pipeline", font=f_title, fill=TEXT)
    draw.text((96, 58), "Zero sudo  •  SHA256-verified upstream artifacts  •  Vulkan Forward+ with automatic Compatibility fallback", font=f_sub, fill=MUTED)

    # Column headers
    draw.text((40, 102), "1. VERIFIED INPUTS", font=f_tag, fill=ACCENT_BLUE)
    draw.text((415, 102), "2. INSTALLER & VALIDATION", font=f_tag, fill=ACCENT_TEAL)
    draw.text((820, 102), "3. PER-USER TARGETS (~/.local & Desktop)", font=f_tag, fill=ACCENT_GREEN)

    # Column 1: Inputs
    rounded_box(draw, (36, 130, 350, 295), CARD, ACCENT_BLUE)
    draw.text((54, 146), "TokisanGames/Terrain3D", font=f_head, fill=TEXT)
    draw.text((54, 170), "Release: v1.1.0-stable", font=f_body, fill=ACCENT_BLUE)
    draw.text((54, 194), "• Prebuilt GDExtension (.so) x86_64", font=f_body, fill=MUTED)
    draw.text((54, 216), "• Demo.tscn, CodeGenerated, NavDemo", font=f_body, fill=MUTED)
    draw.text((54, 238), "• Bundled project.godot + icons", font=f_body, fill=MUTED)
    draw.text((54, 264), "SHA256: 51b78bc7...f15b243", font=f_code, fill=ACCENT_AMBER)

    rounded_box(draw, (36, 325, 350, 495), CARD, ACCENT_BLUE)
    draw.text((54, 341), "Godot Engine", font=f_head, fill=TEXT)
    draw.text((54, 365), "Pinned: 4.7.2-stable (Linux x86_64)", font=f_body, fill=ACCENT_BLUE)
    draw.text((54, 389), "• Auto-detects local binary or downloads", font=f_body, fill=MUTED)
    draw.text((54, 411), "• Atomic swap via godot-bin.new", font=f_body, fill=MUTED)
    draw.text((54, 433), "• Vulkan 1.4 Forward+ + GL Compat", font=f_body, fill=MUTED)
    draw.text((54, 462), "SHA256: cadd3204...35329e4", font=f_code, fill=ACCENT_AMBER)

    # Arrows 1 -> 2
    arrow_right(draw, 352, 215, 410, ACCENT_BLUE)
    arrow_right(draw, 352, 410, 410, ACCENT_BLUE)

    # Column 2: Installer
    rounded_box(draw, (412, 130, 756, 560), CARD_ALT, ACCENT_TEAL)
    draw.text((432, 148), "install.sh  &  doctor.sh", font=f_head, fill=TEXT)
    draw.text((432, 172), "Rootless XDG setup into user home", font=f_body, fill=ACCENT_TEAL)

    steps = [
        ("Stage Project & Engine", "~/.local/share/terrain3d/{godot-bin, project/}"),
        ("Headless Asset Import", "godot-bin --headless --import (.godot cache)"),
        ("GDExtension Verification", "ClassDB.class_exists('Terrain3D' & 'Terrain3DData')"),
        ("Shared Library Check", "ldd verifies libterrain.linux.*.x86_64.so"),
        ("Write Install Manifest", "install-manifest.json (versions, SHA256, mode)"),
        ("Desktop & Icon Integration", "desktop-file-validate + gio metadata::trusted"),
    ]
    y = 208
    for title, desc in steps:
        rounded_box(draw, (430, y, 738, y + 48), CARD, BORDER, radius=8, width=1)
        draw.text((442, y + 7), title, font=f_tag, fill=TEXT)
        draw.text((442, y + 26), desc, font=f_code, fill=MUTED)
        y += 56

    # Arrows 2 -> 3
    arrow_right(draw, 758, 195, 816, ACCENT_GREEN)
    arrow_right(draw, 758, 325, 816, ACCENT_GREEN)
    arrow_right(draw, 758, 465, 816, ACCENT_GREEN)

    # Column 3: Targets
    rounded_box(draw, (818, 130, 1244, 248), CARD, ACCENT_GREEN)
    draw.text((836, 146), "~/.local/bin/terrain3d", font=f_head, fill=TEXT)
    draw.text((836, 170), "CLI launcher with Forward+ -> GL Compat fallback", font=f_body, fill=ACCENT_GREEN)
    draw.text((836, 194), "terrain3d [--demo | --editor | --code-demo | --nav-demo]", font=f_code, fill=MUTED)
    draw.text((836, 216), "Logs: ~/.local/state/terrain3d/launch.log", font=f_code, fill=MUTED)

    rounded_box(draw, (818, 268, 1244, 386), CARD, ACCENT_GREEN)
    draw.text((836, 284), "~/.local/share/applications/", font=f_head, fill=TEXT)
    draw.text((836, 306), "terrain3d.desktop", font=f_tag, fill=ACCENT_GREEN)
    draw.text((836, 326), "XDG Application Menu Entry + Hicolor Icons", font=f_body, fill=TEXT)
    draw.text((836, 346), "Icons: scalable SVG + 16..256 px PNG", font=f_code, fill=MUTED)
    draw.text((836, 364), "Categories: Graphics;3DGraphics", font=f_code, fill=MUTED)

    rounded_box(draw, (818, 406, 1244, 560), CARD, ACCENT_AMBER)
    draw.text((836, 422), "~/Desktop/Terrain3D.desktop", font=f_head, fill=TEXT)
    draw.text((836, 446), "GNOME Trusted Desktop Shortcut (metadata::trusted=true)", font=f_body, fill=ACCENT_AMBER)
    draw.text((836, 472), "Right-click Quick Actions:", font=f_tag, fill=TEXT)
    draw.text((836, 494), "• Open in Godot Editor      (--editor)", font=f_code, fill=MUTED)
    draw.text((836, 514), "• Launch Code-Generated     (--code-demo)", font=f_code, fill=MUTED)
    draw.text((836, 534), "• Launch Navigation Demo    (--nav-demo)", font=f_code, fill=MUTED)

    # Footer
    draw.text((36, 584), "Verified on Ubuntu 26.04.1 LTS (GNOME Wayland) • Dual NVIDIA GeForce RTX 3050 • Godot 4.7.2-stable • Terrain3D v1.1.0-stable", font=f_code, fill=MUTED)

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGB").save(OUT_PATH, "PNG")
    print(f"Saved {OUT_PATH}")


if __name__ == "__main__":
    main()
