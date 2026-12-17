"""SYNK mode's Pill notes: cut from the painted sheet assets/synk_mode/source/pill_sheet.png
(on black) into assets/synk_mode/pill/: tap1-6 (white), hold1-6 (gold), tail1-6 (small gold),
flick1-6 (orange with a chevron); guide.png (the lane mark) is drawn to the same outline.

Taps, holds and the guide go in SKD's 212x116 slots, tails in 132x72, flicks in a 768 px square
with the pill centred at y 553 and 623 px wide (where the disc flick sits). Each pill keeps its
shape and is centred in its slot. The black ground becomes transparency; the pill's dark glassy
middle stays mostly opaque so the road doesn't show through it.

python tools/make_synk_pill_notes.py            (Pill)
python tools/make_synk_pill_notes.py circle     (Circle: the oval gem set, same pieces, DESIGNS below)
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHEET = ROOT / "assets/synk_mode/source/pill_sheet.png"
OUT = ROOT / "assets/synk_mode/pill"

# Rows of the sheet (y ranges) and how many frames each holds.
ROWS = {"tap": (38, 170), "hold": (174, 311), "tail": (312, 411), "flick": (411, 547)}
THRESHOLD = 14      # brighter than this counts as part of a sprite
PAD = 4             # glow kept around each sprite's bounding box
BODY_ALPHA = .8     # least opacity inside the pill's outline
# The sheet's frames change brightness a lot across the beat, and the dim ones looked dim in play.
# Every frame is lifted to GAIN times the brightest frame, keeping a gentle PULSE: the sheet's
# dimmest frame ends up PULSE darker than its brightest.
GAIN = 1.15
PULSE = .08
# Lifts the dark glass inside each pill (applied after GAIN; below 1 brightens the darks most).
LIFT = .9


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
    """The sprite scaled to `width` (keeping its shape, and no taller than its slot), centred at x
    mid and `centre_y`."""
    scale = min(width / sprite.width, (size[1] - 2) / sprite.height)
    scaled = sprite.resize((round(sprite.width * scale), round(sprite.height * scale)), Image.LANCZOS)
    frame = Image.new("RGBA", size, (0, 0, 0, 0))
    frame.alpha_composite(scaled, (round((size[0] - scaled.width) / 2), round(centre_y - scaled.height / 2)))
    return frame


def draw_guide() -> Image.Image:
    """The lane mark on the judgment line, drawn rather than cut (the sheet's ring was rough): the
    pill's outline as a fine bright crystal line, a fainter line just inside it, a soft glow out
    and a frosted glass fill (more solid than see-through), lit more along its top edge. Same size as the notes'
    outline (x 6-205, 66 px tall), centred like SKD's guide ring."""
    scale = 4
    w, h = 212 * scale, 116 * scale
    y, x = (np.mgrid[0:h, 0:w] + .5) / scale
    radius = 33.0
    # Centred at y 67, where SKD's guide frames put the ring's middle (the game places it there).
    cx0, cx1, cy = 6 + radius, 205 - radius, 67.0
    d = np.hypot(x - np.clip(x, cx0, cx1), y - cy) - radius      # signed distance to the outline
    top = np.clip((cy - y) / radius, -1, 1)                        # 1 at the top edge, -1 at the bottom
    light = 1 + .45 * top
    rim = np.exp(-(d / 1.3) ** 2)
    inner = np.exp(-((d + 4.5) / .8) ** 2) * .75
    glow = np.exp(-(np.maximum(d, 0) / 3.5) ** 2) * (d > 0) * .6
    fill = (d < 0) * (.24 + .14 * np.exp(d / 6))
    alpha = np.clip((rim + inner) * light + glow + fill, 0, 1)
    colour = np.array([.90, .96, 1.0]) * 255
    # The lines are near white; the glow and fill keep a cool tint.
    white = np.clip(rim * light, 0, 1)[..., None]
    rgb = colour * (1 - white) + 255 * white
    image = Image.fromarray(np.dstack([rgb, alpha[..., None] * 255]).round().astype(np.uint8), "RGBA")
    return image.resize((212, 116), Image.LANCZOS)


# The HD set (assets/synk_mode/source/pill_hd/): one 768x320 image per frame, on black, at about
# three times the sheet's detail. Used in place of the sheet when it is there, and written at HD
# times the slot sizes: the frames keep SKD's layout (so the notes are drawn the same size), with
# three times the pixels.
HD_DIR = ROOT / "assets/synk_mode/source/pill_hd"
HD_FILES = {"tap": "tap_{:02d}.png", "hold": "hold_head_{:02d}.png", "tail": "hold_tail_{:02d}.png",
            "flick": "flick_{:02d}.png"}
HD = 3
HD_PAD = 12


def hd_crop(path: Path) -> np.ndarray:
    """One HD frame cut to its pill and glow (stray single-pixel glints ignored)."""
    rgb = np.asarray(Image.open(path).convert("RGB")).astype(float)
    lit = rgb.max(2) > THRESHOLD
    cols = np.where(lit.sum(0) >= 3)[0]
    rows = np.where(lit.sum(1) >= 3)[0]
    y0, y1 = max(0, rows[0] - HD_PAD), min(rgb.shape[0], rows[-1] + 1 + HD_PAD)
    x0, x1 = max(0, cols[0] - HD_PAD), min(rgb.shape[1], cols[-1] + 1 + HD_PAD)
    return rgb[y0:y1, x0:x1]


# The flick from two pieces: six plain orange bases (flick_base_01-06.png, dimmest first) and one
# crystal arrow (flick_arrow.png) floating above each, like the disc flick's chevron over its disc:
# ARROW_WIDTH of the pill's width, centred, its bottom ARROW_GAP px above the pill's glow, drawn as
# painted. Both are RGBA; the bases are put on black first, which also drops any nearly clear specks.
FLICK_BASES = HD_DIR / "flick_base_{:02d}.png"
FLICK_ARROW = HD_DIR / "flick_arrow.png"
ARROW_WIDTH = .62
ARROW_GAP = 6


def on_black(path: Path) -> np.ndarray:
    image = Image.open(path).convert("RGBA")
    ground = Image.new("RGBA", image.size, (0, 0, 0, 255))
    ground.alpha_composite(image)
    return np.asarray(ground.convert("RGB")).astype(float)


def crop_lit(rgb: np.ndarray) -> np.ndarray:
    lit = rgb.max(2) > THRESHOLD
    cols = np.where(lit.sum(0) >= 3)[0]
    rows = np.where(lit.sum(1) >= 3)[0]
    y0, y1 = max(0, rows[0] - HD_PAD), min(rgb.shape[0], rows[-1] + 1 + HD_PAD)
    x0, x1 = max(0, cols[0] - HD_PAD), min(rgb.shape[1], cols[-1] + 1 + HD_PAD)
    return rgb[y0:y1, x0:x1]


def flick_bases() -> list[np.ndarray]:
    return [crop_lit(on_black(Path(str(FLICK_BASES).format(i + 1)))) for i in range(6)]


def has_flick_pieces() -> bool:
    return FLICK_ARROW.exists() and Path(str(FLICK_BASES).format(1)).exists()


def add_arrow(frame: Image.Image) -> Image.Image:
    """The crystal arrow floating above the pill in a finished 768 px flick frame."""
    arrow = Image.open(FLICK_ARROW)
    # An arrow painted on black (no transparency of its own): its light becomes its opacity.
    arrow = arrow.convert("RGBA") if arrow.mode == "RGBA" else Image.fromarray(
        to_rgba(np.asarray(arrow.convert("RGB")).astype(float), False), "RGBA")
    arrow = arrow.crop(arrow.getchannel("A").point(lambda a: 255 if a > 2 else 0).getbbox())
    scale = ARROW_WIDTH * 623 / arrow.width
    arrow = arrow.resize((round(arrow.width * scale), round(arrow.height * scale)), Image.LANCZOS)
    pill_top = frame.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()[1]
    frame.alpha_composite(arrow, ((frame.width - arrow.width) // 2, pill_top - ARROW_GAP - arrow.height))
    return frame


def sources() -> dict[str, list[np.ndarray]]:
    """Each kind's six frames, from the HD set if present, else cut from the sheet."""
    if HD_DIR.is_dir():
        pieces = has_flick_pieces()
        crops = {kind: [hd_crop(HD_DIR / name.format(i + 1)) for i in range(6)]
                 for kind, name in HD_FILES.items() if not (kind == "flick" and pieces)}
        if pieces:
            crops["flick"] = flick_bases()
        return crops
    sheet = np.asarray(Image.open(SHEET).convert("RGB")).astype(float)
    crops = {}
    for kind, rows in ROWS.items():
        boxes = cells(sheet, rows)
        assert len(boxes) == 6, f"{kind}: found {len(boxes)} sprites, expected 6"
        crops[kind] = [sheet[y0:y1, x0:x1] for x0, y0, x1, y1 in boxes]
    return crops


# Each gem design's own set: its HD folder (frames on black, the same file names), how many times
# the slot sizes its frames are written at, the glow kept around each, its arrow's width and its
# lane mark (a painted ring file, or None: the game draws Pill's and Circle's marks itself).
DESIGNS = {
    "pill": {"dir": "pill_hd", "out": "pill", "k": 3, "pad": 12, "arrow": .62, "guide": None},
    "circle": {"dir": "circle_hd", "out": "circle", "k": 2, "pad": 6, "arrow": .5, "guide": None},
}


def use_design(name: str) -> dict:
    global OUT, HD_DIR, HD, HD_PAD, FLICK_BASES, FLICK_ARROW, ARROW_WIDTH
    design = DESIGNS[name]
    OUT = ROOT / "assets/synk_mode" / design["out"]
    HD_DIR = ROOT / "assets/synk_mode/source" / design["dir"]
    HD, HD_PAD, ARROW_WIDTH = design["k"], design["pad"], design["arrow"]
    FLICK_BASES = HD_DIR / "flick_base_{:02d}.png"
    FLICK_ARROW = HD_DIR / "flick_arrow.png"
    return design


def painted_guide(path: Path, k: int) -> Image.Image:
    """A painted lane ring on black: clear in the middle, its light as opacity, in the guide slot."""
    sprite = Image.fromarray(to_rgba(crop_lit(on_black(path)), False), "RGBA")
    # Lane marks sit lower in their frame than notes (SKD's guide rings centre at y 67 of 116), so
    # the ring fits the 49 px below that centre.
    sprite = sprite.resize((round(sprite.width * 96 * k / sprite.height), 96 * k), Image.LANCZOS)
    return place(sprite, (212 * k, 116 * k), min(210 * k, sprite.width), 67 * k)


def main() -> None:
    import sys
    design = use_design(sys.argv[1] if len(sys.argv) > 1 else "pill")
    OUT.mkdir(parents=True, exist_ok=True)
    hd = HD_DIR.is_dir()
    k = HD if hd else 1
    pad = HD_PAD if hd else PAD
    for kind, crops in sources().items():
        level = [c.max(2)[c.max(2) > THRESHOLD].mean() for c in crops]
        for index, crop in enumerate(crops):
            top, low = max(level), min(level)
            target = top * GAIN * (1 - PULSE * (top - level[index]) / max(top - low, 1e-6))
            crop = np.clip(crop * target / level[index], 0, 255)
            crop = 255 * (crop / 255) ** LIFT
            sprite = Image.fromarray(to_rgba(crop), "RGBA")
            if kind == "tail":
                frame = place(sprite, (132 * k, 72 * k), 130 * k, 36 * k)
            elif kind == "flick":
                # The flick keeps its 768 px square (the disc flick's layout); it is already HD.
                frame = place(sprite, (768, 768), 623 * sprite.width / (sprite.width - 2 * pad), 553)
                if hd and has_flick_pieces():
                    frame = add_arrow(frame)
            else:
                frame = place(sprite, (212 * k, 116 * k), 210 * k, 58 * k)
            frame.save(OUT / f"{kind}{index + 1}.png")
    if design["guide"]:
        painted_guide(HD_DIR / design["guide"], k).save(OUT / "guide.png")
    else:
        draw_guide().save(OUT / "guide.png")
    print("wrote", OUT, "(HD)" if hd else "")


if __name__ == "__main__":
    main()
