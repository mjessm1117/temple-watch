#!/usr/bin/env python3
"""Make the 12-panel phone playability contact sheet from captured PNGs."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "docs/screenshots/local/2026-12-05-audit"
DEST = Path("/home/jess/projects/tw-logs/w52/audit/contact-sheet.jpg")
SHOTS = [
    "briefing-decision-844x390.png",
    "battle-more-956x440.png",
    "battle-overlay-portrait-390x844.png",
    "shoot-selected-956x440.png",
    "debrief-decisions-956x440.png",
    "temple-rooms-844-844x390.png",
    "temple-research-portrait-390x844.png",
    "temple-roster-956x440.png",
    "temple-build-956x440.png",
    "mission-select-portrait-390x844.png",
    "mission-briefing-panel-956x440.png",
    "room-war-956x440.png",
]


def main():
    DEST.parent.mkdir(parents=True, exist_ok=True)
    tile_w, tile_h, gap, label_h = 560, 300, 16, 32
    sheet = Image.new("RGB", (gap + 3 * (tile_w + gap), gap + 4 * (tile_h + label_h + gap)), "#10151d")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for index, name in enumerate(SHOTS):
        with Image.open(SOURCE / name) as original:
            image = original.convert("RGB")
            image.thumbnail((tile_w, tile_h))
        x = gap + (index % 3) * (tile_w + gap)
        y = gap + (index // 3) * (tile_h + label_h + gap)
        draw.rectangle((x, y, x + tile_w, y + tile_h), fill="#202a36")
        sheet.paste(image, (x + (tile_w - image.width) // 2, y + (tile_h - image.height) // 2))
        draw.text((x + 4, y + tile_h + 5), f"{index + 1:02d} {name}", fill="white", font=font)
    sheet.save(DEST, quality=87, subsampling=0)
    print(DEST)


if __name__ == "__main__":
    main()
