#!/usr/bin/env python3
"""Export the TesOu artwork at Android launcher sizes (requires Pillow)."""

from pathlib import Path
from math import hypot

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
BRANDING = ROOT / "assets/branding"
RES = ROOT / "android/app/src/main/res"
SOURCE = BRANDING / "TesOu-Icone-0.30.2-source.png"


def main():
    art = Image.open(SOURCE).convert("RGB")
    if art.width != art.height:
        raise ValueError("The source artwork must be square")
    background = art.getpixel((0, 0))
    difference = ImageChops.difference(
        art, Image.new("RGB", art.size, background)
    ).convert("L")
    ink = difference.point(lambda value: 255 if value > 30 else 0)
    bounds = ink.getbbox()
    if bounds is None:
        raise ValueError("No artwork found")
    left, top, right, bottom = bounds
    centre_x, centre_y = (left + right) / 2, (top + bottom) / 2
    radius = max(
        hypot(index % art.width - centre_x, index // art.width - centre_y)
        for index, value in enumerate(ink.tobytes())
        if value
    )
    def frame(size, target_radius):
        scale = target_radius / radius
        content = art.resize(
            (round(art.width * scale), round(art.height * scale)),
            Image.Resampling.LANCZOS,
        )
        canvas = Image.new("RGB", (size, size), background)
        canvas.paste(
            content,
            (round(size / 2 - centre_x * scale), round(size / 2 - centre_y * scale)),
        )
        return canvas

    for density, size in (
        ("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
        ("xxhdpi", 144), ("xxxhdpi", 192),
    ):
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        frame(size, size * 0.43).save(folder / "ic_launcher.png", optimize=True)

    # 108 dp layers at 4 px/dp. Keep all visible ink inside a 62 dp circle,
    # within Android's 66 dp safe area, including diagonal extremities.
    drawable = RES / "drawable-nodpi"
    drawable.mkdir(parents=True, exist_ok=True)
    frame(432, 31 * 4).save(drawable / "tesou_launcher_art.png", optimize=True)
    values = RES / "values"
    values.mkdir(parents=True, exist_ok=True)
    colour = "#" + "".join(f"{part:02X}" for part in background)
    (values / "tesou_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        f'    <color name="tesou_launcher_background">{colour}</color>\n'
        '</resources>\n', encoding="utf-8"
    )
    frame(512, 512 * 0.43).save(
        BRANDING / "TesOu-Icone-0.30.2.png", optimize=True
    )
    print("Exported 5 legacy icons, the adaptive layer and a 512 px preview")


if __name__ == "__main__":
    main()
