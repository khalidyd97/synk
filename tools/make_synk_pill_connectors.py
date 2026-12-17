"""Draws the Pill design's slide connector (its bend and end marker): a flush collar.

Each frame shares the tail cap's 132x72 layout (drawn at 4x for sharpness), centred on the
tail pill's middle (y 36). In game the cap is scaled 1.5x, so one frame pixel is 1.5 note
units and the 148-unit Pill beam spans about 99 px.

  collar.png  a thin cream band exactly as wide as the beam, lying flat across it
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets/synk_mode/pill"
S = 4                      # supersampling
W, H, CY = 132, 72, 36
BEAM = 148 / 1.5           # beam width in frame pixels
CREAM = (255, 243, 196)
GOLD = (255, 194, 58)


def layer():
    return Image.new("L", (W * S, H * S), 0)


def stadium(draw, cx, cy, w, h, fill=None, outline=None, width=0, radius=None):
    r = h / 2 if radius is None else radius
    box = [(cx - w / 2) * S, (cy - h / 2) * S, (cx + w / 2) * S, (cy + h / 2) * S]
    draw.rounded_rectangle(box, radius=r * S, fill=fill, outline=outline, width=int(width * S))


def compose(core, glow_radius, glow_strength):
    """Cream core over a soft gold halo, returned as an RGBA frame at 1x."""
    glow = core.filter(ImageFilter.GaussianBlur(glow_radius * S))
    c = np.asarray(core, np.float32) / 255
    g = np.clip(np.asarray(glow, np.float32) / 255 * glow_strength, 0, 1)
    alpha = np.clip(c + g * (1 - c), 0, 1)
    rgb = np.zeros((H * S, W * S, 3), np.float32)
    for i in range(3):
        mix = c * CREAM[i] + g * (1 - c) * GOLD[i]
        rgb[..., i] = np.where(alpha > 0, mix / np.maximum(alpha, 1e-6), 0)
    img = np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(img, "RGBA").resize((W, H), Image.LANCZOS)


def collar():
    core = layer(); d = ImageDraw.Draw(core)
    stadium(d, W / 2, CY, BEAM + 2, 9, fill=255, radius=3)
    return compose(core, 2.0, .9)


if __name__ == "__main__":
    for name, frame in (("collar", collar()),):
        frame.save(OUT / f"{name}.png")
        print("wrote", OUT / f"{name}.png", frame.getchannel("A").getbbox())
