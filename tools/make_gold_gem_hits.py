"""Cut the gold_gem hit-effect frames (assets/ssrg/hit_sets/gold_gem/Effect_A_01..11.png) from the
11-frame sprite sheet, for ssrg_highway.gd's SYNK hit sets.

Each frame is centred on its own bright core (frames 1-8 measured, 9-11 carried on at the same
spacing), cut 5:3, faded to a soft oval so its glow never ends in a straight edge, and scaled to
620x372. The sheet's crystal shards are small in its pixels, so scaled up they turned big and soft:
each shard is lifted out (the glow behind it filled back in), shrunk to SHARD_SCALE about its own
centre, scaled up on its own and sharpened, then added back where it was, keeping its flight path.

Run: python tools/make_gold_gem_hits.py <sheet image>
"""
import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ssrg", "hit_sets", "gold_gem")
CORES = [100.1, 279.8, 458.3, 646.5, 826.7, 1006.9, 1186.8, 1369.8]
SPACING = 181.0
CORE_Y = 326.0
W, H = 284, 170          # the cut, 5:3, tall enough for the shards
OUT_W, OUT_H = 620, 372
SHARD_SCALE = 0.5


def components(mask):
    """Connected regions of a boolean mask (4-neighbour), as lists of (y, x)."""
    seen = np.zeros_like(mask, dtype=bool)
    found = []
    for y, x in zip(*np.nonzero(mask)):
        if seen[y, x]:
            continue
        queue, pixels = deque([(y, x)]), []
        seen[y, x] = True
        while queue:
            cy, cx = queue.popleft()
            pixels.append((cy, cx))
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    queue.append((ny, nx))
        found.append(pixels)
    return found


def blur(arr, radius):
    img = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8)) if arr.ndim == 2 else None
    if img is not None:
        return np.asarray(img.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255
    return np.stack([blur(arr[..., c], radius) for c in range(arr.shape[2])], axis=-1)


def cut_frame(sheet, centre, left, right):
    x0 = int(round(centre - W / 2)); y0 = int(round(CORE_Y - H / 2))
    frame = np.zeros((H, W, 3), np.float32)
    sx0, sx1 = max(0, x0), min(sheet.shape[1], x0 + W)
    sy0, sy1 = max(0, y0), min(sheet.shape[0], y0 + H)
    frame[sy0 - y0:sy1 - y0, sx0 - x0:sx1 - x0] = sheet[sy0:sy1, sx0:sx1]
    ys, xs = np.mgrid[0:H, 0:W]
    dx = xs + x0 - centre
    dy = ys + y0 - CORE_Y
    # This frame only: its neighbours start past half the gap.
    hx = min(left, right) - 2.0
    frame *= (np.abs(dx) < hx)[..., None]

    # Shards: bright and nearly colourless, away from the core's white streak.
    mx = frame.max(2); mn = frame.min(2)
    sat = (mx - mn) / np.maximum(mx, 1e-3)
    core = (np.abs(dy) < 14) & (np.abs(dx) < hx * 0.9)
    seeds = (mx > 0.6) & (sat < 0.3) & ~core
    # A shard is a compact blob clearly above or below the core's line (not part of the core's bloom).
    shards = [c for c in components(seeds)
              if len(c) >= 8 and abs(np.mean([p[0] for p in c]) + y0 - CORE_Y) > 20]
    grown = np.zeros((H, W), np.float32)
    for c in shards:
        for y, x in c:
            grown[y, x] = 1.0
    grown = (blur(grown, 3.5) > 0.03).astype(np.float32)       # take their darker crystal edges too
    # The glow behind them: each hole filled smoothly in from the glow round its edge.
    hole = grown > 0.5
    clean = frame.copy()
    clean[hole] = 0.0
    for _ in range(400):
        avg = (np.roll(clean, 1, 0) + np.roll(clean, -1, 0) + np.roll(clean, 1, 1) + np.roll(clean, -1, 1)) / 4.0
        clean[hole] = avg[hole]
    light = np.clip(frame - clean, 0, None) * grown[..., None]

    # Each shard, shrunk about its own centre, scaled up on its own and sharpened.
    sx, sy = OUT_W / W, OUT_H / H
    shard_layer = Image.new("RGB", (OUT_W, OUT_H))
    labels = components(hole)
    for c in labels:
        ys_c = [p[0] for p in c]; xs_c = [p[1] for p in c]
        top, bottom, lft, rgt = min(ys_c), max(ys_c) + 1, min(xs_c), max(xs_c) + 1
        patch = light[top:bottom, lft:rgt]
        if patch.max() <= 0.02:
            continue
        ph, pw = patch.shape[:2]
        tw = max(2, int(round(pw * sx * SHARD_SCALE))); th = max(2, int(round(ph * sy * SHARD_SCALE)))
        img = Image.fromarray(np.clip(patch * 255, 0, 255).astype(np.uint8)).resize((tw, th), Image.LANCZOS)
        img = img.filter(ImageFilter.UnsharpMask(radius=1.2, percent=120, threshold=0))
        cxo = (lft + rgt) / 2 * sx; cyo = (top + bottom) / 2 * sy
        layer = np.asarray(shard_layer).astype(np.float32)
        px, py = int(round(cxo - tw / 2)), int(round(cyo - th / 2))
        add = np.asarray(img).astype(np.float32)
        ax0, ay0 = max(0, px), max(0, py); ax1, ay1 = min(OUT_W, px + tw), min(OUT_H, py + th)
        layer[ay0:ay1, ax0:ax1] = np.maximum(layer[ay0:ay1, ax0:ax1], add[ay0 - py:ay1 - py, ax0 - px:ax1 - px])
        shard_layer = Image.fromarray(layer.astype(np.uint8))

    # Soft oval edge, then the full size.
    r = np.sqrt((dx / hx) ** 2 + (dy / (H / 2.0)) ** 2)
    t = np.clip((r - 0.82) / 0.18, 0, 1)
    clean *= (1 - t * t * (3 - 2 * t))[..., None]
    out = np.asarray(Image.fromarray(np.clip(clean * 255, 0, 255).astype(np.uint8)).resize((OUT_W, OUT_H), Image.LANCZOS)).astype(np.float32)
    out = np.clip(out + np.asarray(shard_layer).astype(np.float32), 0, 255).astype(np.uint8)
    return Image.fromarray(out), len(shards)


def main(path):
    sheet = np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255
    centres = CORES + [CORES[-1] + SPACING * k for k in (1, 2, 3)]
    os.makedirs(OUT, exist_ok=True)
    for i, c in enumerate(centres):
        left = (c - centres[i - 1]) / 2 if i > 0 else 90.0
        right = (centres[i + 1] - c) / 2 if i + 1 < len(centres) else 90.0
        frame, n = cut_frame(sheet, c, left, right)
        frame.save(os.path.join(OUT, "Effect_A_%02d.png" % (i + 1)))
        print("frame %d: %d shards" % (i + 1, n))


if __name__ == "__main__":
    main(sys.argv[1])
