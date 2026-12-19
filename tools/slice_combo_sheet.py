"""Cuts tools/art/combo_sheet.png (flat-coloured HUD pieces on black) into transparent PNGs
in assets/hud/combo/.

Each piece is one flat colour on black, so a pixel is colour * coverage: coverage becomes
alpha and the piece's own colour becomes RGB, which leaves clean edges with no dark fringe.
Rows of the sheet, top to bottom: solid digits 0-9, outline digits 0-9, the five grade words,
COMBO, the bar track, the bar fill, the milestone ring.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "tools" / "art" / "combo_sheet.png"
OUT = ROOT / "assets" / "hud" / "combo"
THRESHOLD = 24  # brightness that counts as part of a piece when finding bounds
PAD = 4


def runs(mask: np.ndarray, gap: int) -> list:
    """Index runs where mask is true, merging runs closer than gap."""
    idx = np.where(mask)[0]
    if idx.size == 0:
        return []
    result = []
    start = prev = idx[0]
    for i in idx[1:]:
        if i - prev > gap:
            result.append((start, prev))
            start = i
        prev = i
    result.append((start, prev))
    return result


def cut(rgb: np.ndarray, top: int, bottom: int, left: int, right: int) -> Image.Image:
    top, left = max(0, top - PAD), max(0, left - PAD)
    bottom, right = min(rgb.shape[0] - 1, bottom + PAD), min(rgb.shape[1] - 1, right + PAD)
    piece = rgb[top:bottom + 1, left:right + 1].astype(np.float32)
    level = piece.max(axis=2)
    # The piece's colour: the mean of its fully covered pixels.
    solid = level >= np.percentile(level[level > THRESHOLD], 80)
    colour = piece[solid].mean(axis=0)
    alpha = np.clip(level / max(colour.max(), 1.0), 0.0, 1.0)
    out = np.zeros(piece.shape[:2] + (4,), np.uint8)
    out[..., :3] = np.clip(colour, 0, 255).astype(np.uint8)
    out[..., 3] = (alpha * 255).round().astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main() -> int:
    rgb = np.asarray(Image.open(SOURCE).convert("RGB")).astype(np.int32)
    lit = rgb.max(axis=2) > THRESHOLD
    bands = runs(lit.any(axis=1), 8)
    if len(bands) != 7:
        print(f"expected 7 rows, found {len(bands)}: {bands}")
        return 1
    OUT.mkdir(parents=True, exist_ok=True)

    def pieces(band, gap):
        top, bottom = band
        return [(top, bottom, l, r) for l, r in runs(lit[top:bottom + 1].any(axis=0), gap)]

    # Digits share their row's height so they line up on one baseline.
    for row, prefix in ((0, "digit"), (1, "digit_outline")):
        found = pieces(bands[row], 20)
        if len(found) != 10:
            print(f"row {row}: expected 10 digits, found {len(found)}")
            return 1
        for n, box in enumerate(found):
            cut(rgb, *box).save(OUT / f"{prefix}_{n}.png")
    words = pieces(bands[2], 40)
    names = ["perfect_plus", "perfect", "great", "good", "miss"]
    if len(words) != 5:
        print(f"expected 5 words, found {len(words)}")
        return 1
    for name, box in zip(names, words):
        cut(rgb, *box).save(OUT / f"word_{name}.png")
    singles = {3: "combo", 4: "bar_track", 5: "bar_fill", 6: "ring"}
    for row, name in singles.items():
        found = pieces(bands[row], 60)
        top, bottom = bands[row]
        cut(rgb, top, bottom, found[0][2], found[-1][3]).save(OUT / f"{name}.png")
    print(f"wrote {len(list(OUT.glob('*.png')))} images to {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
