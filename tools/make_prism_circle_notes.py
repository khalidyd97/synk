"""SYNK mode's Prism Circle notes, built from the designer's top-down circles.

Source art: assets/synk_mode/source/prism_circle (top_down/ the circles from straight above, sprites/ the
designer's own flattened frames, used here for the flick's road chevrons).
Each note is a thick round glass piece lying on the road: its face is the top-down circle seen from the
stage's height, and its near side shows the glass's thickness. No border: the cut-outs' dark edge is
cropped off. The game leans it with its lane (reference_note_body.gdshaderinc road_lean).

python tools/make_prism_circle_notes.py    writes assets/synk_mode/prism_circle/*.png
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent / "assets/synk_mode"
SOURCE, OUT = ROOT / "source/prism_circle", ROOT / "prism_circle"
# The designer's brightness steps against the resting frame 6 (frame 2 is the beat).
GAIN = [1.117, 1.356, 1.216, 1.126, 1.057, 1.0]
CROP = 494.0          # the top-down circle's radius without its dark cut-out edge (of 512)
# In 3 px per frame unit (the 212 x 116 note frame drawn at 636 x 348):
FACE = (540.0, 306.0)  # the face as seen: 57% as tall as it is wide
WALL = 27.0            # how much of the glass's side shows below it


def load(name):
    return np.asarray(Image.open(SOURCE / name).convert("RGBA")).astype(float)


def edge_distance(dx, dy, rx, ry):
    """About how many pixels outside an ellipse a point is (negative inside)."""
    k0 = np.hypot(dx / rx, dy / ry)
    k1 = np.maximum(np.hypot(dx / rx**2, dy / ry**2), 1e-9)
    return k0 * (k0 - 1.0) / k1


def cover(d):
    return np.clip(0.5 - d, 0.0, 1.0)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def over(rgb, a, top, ta):
    out = ta + a * (1.0 - ta)
    rgb = (top * ta[..., None] + rgb * (a * (1.0 - ta))[..., None]) / np.maximum(out, 1e-6)[..., None]
    return rgb, out


def glass(size, centre, face, wall, art, gain):
    """One round glass piece. centre: the whole piece's middle; art: its face, a square seen from above."""
    w, h = size
    rx, ry = face[0] / 2.0, face[1] / 2.0
    cx, cy = centre[0], centre[1] - wall / 2.0
    y, x = np.mgrid[0:h, 0:w]
    dx, dy = x + 0.5 - cx, y + 0.5 - cy
    # The face, fitted to its ellipse.
    fw, fh = int(round(face[0])) + 4, int(round(face[1])) + 4
    half = CROP * (fw / face[0])
    fitted = Image.fromarray(art[..., :3].astype(np.uint8)).resize((fw, fh), Image.LANCZOS, box=(512 - half, 512 - half, 512 + half, 512 + half))
    fitted = np.asarray(fitted).astype(float)
    u = np.clip(np.floor(dx + fw / 2.0).astype(int), 0, fw - 1)
    v = np.clip(np.floor(dy + fh / 2.0).astype(int), 0, fh - 1)
    top = fitted[v, u]
    r = np.hypot(dx / rx, dy / ry)
    # Domed: it falls away softly toward its edge, more on the near side, and catches light on the far one.
    near = dy / ry
    # As a power, not a factor, so pale glass deepens to its own colour instead of turning grey.
    deepen = 1.0 + 0.75 * smooth(0.55, 1.0, r) * smooth(-0.2, 1.0, near) - 0.15 * smooth(0.2, 1.0, -near)
    top = 255.0 * (top / 255.0) ** deepen[..., None]
    # The side: the face's colour at its near edge, deep, with light gathering low in the middle.
    rim_y = ry * np.sqrt(np.clip(1.0 - (dx / rx) ** 2, 0.0, 1.0))
    rv = np.clip(np.round(rim_y * 0.90 + fh / 2.0).astype(int), 0, fh - 1)
    rim = 255.0 * (fitted[rv, u] / 255.0) ** 1.9
    down = np.clip((dy - rim_y) / wall, 0.0, 1.0)
    across = 1.0 - smooth(0.25, 0.95, np.abs(dx) / rx)
    lit = 0.62 - 0.30 * down + 0.42 * across * smooth(0.45, 0.85, down) * (1.0 - smooth(0.88, 1.0, down))
    side = rim * lit[..., None]
    # Solid between the face and the same ellipse one thickness lower.
    column = np.maximum(np.abs(dx) - rx, np.maximum(-dy, dy - wall))
    side_a = np.maximum(cover(edge_distance(dx, dy - wall, rx, ry)), cover(column))
    rgb, a = over(np.zeros((h, w, 3)), np.zeros((h, w)), side, side_a)
    rgb, a = over(rgb, a, top, cover(edge_distance(dx, dy, rx, ry)))
    return np.clip(rgb * gain, 0, 255), a


def save(name, rgb, a):
    Image.fromarray(np.clip(np.dstack([rgb, a * 255.0]) + 0.5, 0, 255).astype(np.uint8), "RGBA").save(OUT / (name + ".png"))


tap, hold, tail, flick = (load("top_down/%s.png" % k) for k in ("tap", "hold", "tail", "flick"))
k = 396.0 / 636.0     # the tail's frame is the same note, drawn smaller
for i, gain in enumerate(GAIN):
    n = str(i + 1)
    save("tap" + n, *glass((636, 348), (318.0, 174.0), FACE, WALL, tap, gain))
    save("hold" + n, *glass((636, 348), (318.0, 174.0), FACE, WALL, hold, gain))
    save("tail" + n, *glass((396, 216), (198.0, 108.0), (FACE[0] * k, FACE[1] * k), WALL * k, tail, gain))
    rgb, a = glass((768, 768), (384.0, 553.0), FACE, WALL, flick, gain)
    # The chevrons on the road ahead: the designer's own, spaced out to the rounder view.
    ahead = Image.fromarray(load("sprites/flick%s.png" % n).astype(np.uint8), "RGBA").crop((0, 100, 768, 385))
    sx, sy = FACE[0] / 630.0, 1.2
    ahead = ahead.resize((int(768 * sx), int(285 * sy)), Image.LANCZOS)
    left, up = int(384 - 384 * sx), int(round(553.0 - WALL / 2 - (553.5 - 100) * sy))
    layer = Image.new("RGBA", (768, 768)); layer.paste(ahead, (left, up)); layer = np.asarray(layer).astype(float)
    layer[380:, :, 3] = 0.0
    save("flick" + n, *over(rgb, a, layer[..., :3], layer[..., 3] / 255.0))

# The connector where a slide bends: a plain white dot lying on the band (its 132 x 72 frame at 3 px a unit).
DOT = 40.0
y, x = np.mgrid[0:216, 0:396]
r = edge_distance(x + 0.5 - 198.0, y + 0.5 - 108.0, DOT * 1.5, DOT * 1.5 * FACE[1] / FACE[0])
save("collar", np.full((216, 396, 3), 255.0), np.maximum(cover(r), 0.30 * np.exp(-np.maximum(r, 0.0) / 5.0) * (r < 30.0)))

# The hit mark: the note's face lying on the bar, a faint fill with no line.
y, x = np.mgrid[0:116, 0:212]
inside = cover(edge_distance(x + 0.5 - 106.0, y + 0.5 - 58.0, FACE[0] / 6.0, FACE[1] / 6.0) / 1.5)
save("guide", np.broadcast_to(np.array([199.0, 199.0, 209.0]), (116, 212, 3)), inside * 60.0 / 255.0)
print("wrote", len(list(OUT.glob("*.png"))), "sprites")
