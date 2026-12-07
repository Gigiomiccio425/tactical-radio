#!/usr/bin/env python3
"""Generate Android and iOS launcher icons from the master artwork.

The master is a 1024x1024 PNG (no alpha needed) in app/assets/branding.
Run with a Python that has Pillow installed:

    python3 tools/generate_app_icons.py
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "app"
MASTER = APP / "assets" / "branding" / "app_icon.png"
ANDROID_RES = APP / "android" / "app" / "src" / "main" / "res"
IOS_ICONS = APP / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"

ANDROID_DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

ADAPTIVE_DENSITIES = {
    "mdpi": 108,
    "hdpi": 162,
    "xhdpi": 216,
    "xxhdpi": 324,
    "xxxhdpi": 432,
}


def load_master() -> Image.Image:
    image = Image.open(MASTER).convert("RGB")
    if image.size != (1024, 1024):
        raise SystemExit(f"master must be 1024x1024, got {image.size}")
    # Keep a real PNG master next to the generated artwork.
    image.save(APP / "assets" / "branding" / "app_icon.png", "PNG", optimize=True)
    return image


def resized(image: Image.Image, size: int, *, round_corners: bool = False) -> Image.Image:
    out = image.resize((size, size), Image.LANCZOS)
    if round_corners:
        # iOS does not round icons itself in the asset catalog; the system does.
        return out
    return out


def write_android(image: Image.Image) -> None:
    for density, size in ANDROID_DENSITIES.items():
        folder = ANDROID_RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        resized(image, size).save(folder / "ic_launcher.png", "PNG", optimize=True)

    # Adaptive icon: full-bleed artwork as background, transparent foreground.
    anydpi = ANDROID_RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    adaptive = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(adaptive, encoding="utf-8")

    # Android 13 themed icons: il monochrome vive in una risorsa v33 separata.
    anydpi33 = ANDROID_RES / "mipmap-anydpi-v33"
    anydpi33.mkdir(parents=True, exist_ok=True)
    adaptive_mono = adaptive.replace(
        "</adaptive-icon>",
        "    <monochrome android:drawable=\"@mipmap/ic_launcher_mono\" />\n</adaptive-icon>",
    )
    (anydpi33 / "ic_launcher.xml").write_text(adaptive_mono, encoding="utf-8")

    for density, size in ADAPTIVE_DENSITIES.items():
        folder = ANDROID_RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        resized(image, size).save(
            folder / "ic_launcher_background.png", "PNG", optimize=True
        )
        transparent = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        transparent.save(folder / "ic_launcher_foreground.png", "PNG", optimize=True)
        mono = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        draw = ImageDraw.Draw(mono)
        # Simple monochrome silhouette: rounded radio body + antenna.
        scale = size / 108.0
        body = (
            int(34 * scale),
            int(38 * scale),
            int(74 * scale),
            int(88 * scale),
        )
        draw.rounded_rectangle(body, radius=int(6 * scale), fill=(255, 255, 255, 255))
        draw.rounded_rectangle(
            (
                int(56 * scale),
                int(18 * scale),
                int(64 * scale),
                int(42 * scale),
            ),
            radius=int(4 * scale),
            fill=(255, 255, 255, 255),
        )
        draw.rectangle(
            (
                int(41 * scale),
                int(47 * scale),
                int(67 * scale),
                int(60 * scale),
            ),
            fill=(0, 0, 0, 255),
        )
        mono.save(folder / "ic_launcher_mono.png", "PNG", optimize=True)


def write_ios(image: Image.Image) -> None:
    contents = json.loads((IOS_ICONS / "Contents.json").read_text(encoding="utf-8"))
    for entry in contents["images"]:
        filename = entry.get("filename")
        if not filename:
            continue
        base = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].rstrip("x"))
        pixels = round(base * scale)
        resized(image, pixels).save(IOS_ICONS / filename, "PNG", optimize=True)


def main() -> None:
    image = load_master()
    write_android(image)
    write_ios(image)
    print("Icons generated for Android and iOS.")


if __name__ == "__main__":
    main()
