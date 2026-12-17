"""SYNK mode's Pill notes: cut from the painted sheet assets/synk_mode/source/pill_sheet.png
(on black) into assets/synk_mode/pill/: tap1-6 (blue), hold1-6 (gold), tail1-6 (small gold),
flick1-6 (orange with a chevron) and guide.png (the clear lane ring).

Taps, holds and the guide go in SKD's 212x116 slots, tails in 132x72, flicks in a 768 px square
with the pill centred at y 553 and 623 px wide (where the disc flick sits). Each pill keeps its
shape and is centred in its slot. The black ground becomes transparency; the pill's dark glassy
middle stays mostly opaque so the road doesn't show through it.

python tools/make_synk_pill_notes.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHEET = ROOT / "assets/synk_mode/source/pill_sheet.png"
OUT = ROOT / "assets/synk_mode/pill"

# Rows of the sheet (y ranges) and how many frames each holds.
ROWS = {"tap": (40, 166), "hold": (176, 306), "tail": (314, 408), "flick": (414, 546), "guide": (554, 690)}
THRESHOLD = 14      # brighter than this counts as part of a sprite
PAD = 4             # glow kept around each sprite's bounding box
BODY_ALPHA = .8     # least opacity inside the pill's outline


def cells(sheet: np.ndarray, rows: tuple[int, int]) -> list[tuple[int, int, int, int]]:
    """Bounding boxes (x0, y0, x1, y1) of the sprites in one row, left to right."""
    y0, y1 = rows
    lit = sheet[y0:y1].max(2) > THRESHOLD
    columns = lit.any(0)
    boxes, x = [], 0
    while x < columns.size:
        if not columns[x]:
            x += 1
            continue
        start = x
        while x < columns.size and columns[x]:
            x += 1
        if x - start < 40:      # a stray spark, not a sprite
            continue
        ys = np.where(lit[:, start:x].any(1))[0]
        boxes.append((max(0, start - PAD), y0 + max(0, ys[0] - PAD), x + PAD, y0 + ys[-1] + 1 + PAD))
    return boxes


def to_rgba(rgb: np.ndarray, solid: bool = True) -> np.ndarray:
    """Sprite on black -> RGBA. Light becomes opacity; the inside of the rim stays solid glass
    unless `solid` is off (the guide ring is clear in the middle)."""
    value = rgb.max(2) / 255.0
    if not solid:
        alpha = value
        return np.dstack([np.clip(rgb / np.maximum(alpha, 1e-3)[..., None], 0, 255), alpha * 255]).round().astype(np.uint8)
    rim = rgb.max(2) > 60
    # Grow the outside in from the edges until the rim stops it; what is left is the pill.
    outside = np.zeros_like(rim)
    outside[0, :] = outside[-1, :] = outside[:, 0] = outside[:, -1] = True
    outside &= ~rim
    while True:
        grown = outside.copy()
        grown[1:] |= outside[:-1]; grown[:-1] |= outside[1:]
        grown[:, 1:] |= outside[:, :-1]; grown[:, :-1] |= outside[:, 1:]
        grown &= ~rim
        if (grown == outside).all():
            break
        outside = grown
    inside = ~outside
    alpha = np.where(inside, np.maximum(value, BODY_ALPHA), value)
    colour = np.clip(rgb / np.maximum(alpha, 1e-3)[..., None], 0, 255)
    return np.dstack([colour, alpha * 255]).round().astype(np.uint8)


def place(sprite: Image.Image, size: tuple[int, int], width: float, centre_y: float) -> Image.Image:
    """The sprite scaled to `width` (keeping its shape), centred at x mid and `centre_y`."""
    scale = width / sprite.width
    scaled = sprite.resize((round(sprite.width * scale), round(sprite.height * scale)), Image.LANCZOS)
    frame = Image.new("RGBA", size, (0, 0, 0, 0))
    frame.alpha_composite(scaled, (round((size[0] - scaled.width) / 2), round(centre_y - scaled.height / 2)))
    return frame


def main() -> None:
    sheet = np.asarray(Image.open(SHEET).convert("RGB")).astype(float)
    OUT.mkdir(parents=True, exist_ok=True)
    for kind, rows in ROWS.items():
        boxes = cells(sheet, rows)
        expected = 1 if kind == "guide" else 6
        assert len(boxes) == expected, f"{kind}: found {len(boxes)} sprites, expected {expected}"
        for index, (x0, y0, x1, y1) in enumerate(boxes):
            sprite = Image.fromarray(to_rgba(sheet[y0:y1, x0:x1], kind != "guide"), "RGBA")
            if kind == "tail":
                frame = place(sprite, (132, 72), 130, 36)
            elif kind == "flick":
                frame = place(sprite, (768, 768), 623 * sprite.width / (sprite.width - 2 * PAD), 553)
            else:
                frame = place(sprite, (212, 116), 210, 58)
            name = "guide.png" if kind == "guide" else f"{kind}{index + 1}.png"
            frame.save(OUT / name)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
