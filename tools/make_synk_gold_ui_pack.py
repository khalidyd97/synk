"""Draw the "SYNK gold" look into the game: a complete custom look for every SSRG screen.

Every sprite the SSRG song list, HUD, pause, result and flow screens draw (assets/ssrg_ui/** and
assets/ssrg/imported/{hud,presentation,result,flow}) is redrawn in SYNK mode's palette (near-black,
amber, gold and cream): words and numbers are set again in Fira Sans, plates and buttons are drawn
fresh, icons and effects are turned to gold. Fira Sans becomes the screens' font, and three looping
difficulty backgrounds (select_easy/normal/hard.ogv) play behind the song list. Gameplay notes are left alone.

    python tools/make_synk_gold_ui_pack.py [--preview folder] [--no-video]

It writes assets/ssrg_gold/ and scripts/ssrg_gold_look.gd; Settings > Unified UI switches the look on.
"""

import argparse
import io
import json
import math
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
GAME = "SYNK Unified UI"
PACK = "_synk_pack/"
FONT = str(ASSETS / "fonts" / "FiraSans-Regular.ttf")
FONT_BOLD = str(ASSETS / "fonts" / "FiraSans-Bold.ttf")

# SYNK mode's palette.
INK = (12, 9, 10)
DARK = (28, 21, 24)
DARK2 = (44, 33, 38)
EDGE = (92, 70, 58)
GOLD = (232, 180, 90)
AMBER = (255, 154, 60)
CREAM = (246, 238, 221)
CORAL = (255, 107, 74)
ROSE = (176, 120, 128)
# Rave levels, calm to wild: energy, then RAVE ... ULTRA RAVE.
LEVELS = [CREAM, (255, 196, 110), AMBER, (255, 122, 69), CORAL, (232, 72, 64)]

FOLDERS = ["ssrg_ui", "ssrg_ui/skd", "ssrg_ui/result", "ssrg/imported/hud", "ssrg/imported/presentation",
           "ssrg/imported/result", "ssrg/imported/flow"]
# The combo counter (hud/combo) and the judgement words over the highway (S·PERFECT, PERFECT, GOOD,
# MISS) keep SKD's own art and colours.
KEEP = {"Text_perpect_super"}
SKIP_PREFIX = ("ns1", "ns2", "ns3", "ns4", "ns5", "nsi")  # gameplay notes


# ---------------------------------------------------------------- helpers

def font(size, bold=True):
    return ImageFont.truetype(FONT_BOLD if bold else FONT, max(4, int(size)))


def alpha_box(image, threshold=24):
    box = image.getchannel("A").point(lambda a: 255 if a > threshold else 0).getbbox()
    return box or (0, 0, image.width, image.height)


def gradient(size, top, bottom, mid=None):
    w, h = size
    t = np.linspace(0, 1, max(h, 1))[:, None]
    top, bottom = np.array(top, float), np.array(bottom, float)
    if mid is not None:
        mid = np.array(mid, float)
        col = np.where(t < .5, top + (mid - top) * (t / .5), mid + (bottom - mid) * ((t - .5) / .5))
    else:
        col = top + (bottom - top) * t
    arr = np.repeat(col[:, None, :], w, axis=1)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def text_mask(text, size, bold=True, slant=0.0, spacing=0.0, line_gap=.12):
    """White-on-transparent text, cropped to its ink."""
    f = font(size, bold)
    lines = text.split("\n")
    widths = []
    for line in lines:
        w = sum(f.getlength(ch) for ch in line) + spacing * size * max(len(line) - 1, 0)
        widths.append(w)
    lh = size * (1 + line_gap)
    W = int(max(widths) + size * 2)
    H = int(lh * len(lines) + size * 2)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    for i, line in enumerate(lines):
        x = size + (max(widths) - widths[i]) / 2
        for ch in line:
            d.text((x, size + i * lh), ch, font=f, fill=255)
            x += f.getlength(ch) + spacing * size
    if slant:
        mask = mask.transform(mask.size, Image.AFFINE, (1, slant, -slant * H / 2, 0, 1, 0), Image.BICUBIC)
    box = mask.getbbox() or (0, 0, 1, 1)
    return mask.crop(box)


def fit(mask, box_w, box_h):
    s = min(box_w / mask.width, box_h / mask.height)
    return mask.resize((max(1, round(mask.width * s)), max(1, round(mask.height * s))), Image.LANCZOS)


def paint(mask, fill):
    """Colour a mask: fill is a colour or a (top, bottom[, mid]) gradient."""
    if isinstance(fill, tuple) and len(fill) in (2, 3) and isinstance(fill[0], tuple):
        layer = gradient(mask.size, *fill).convert("RGBA")
    else:
        layer = Image.new("RGBA", mask.size, tuple(fill[:3]) + (255,))
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
    return layer


def edge_fade(size, margin):
    """1 inside, falling to 0 at the canvas edge over `margin` px."""
    W, H = size
    y, x = np.mgrid[0:H, 0:W].astype(float)
    d = np.minimum(np.minimum(x + .5, W - .5 - x), np.minimum(y + .5, H - .5 - y))
    return np.clip(d / max(margin, 1), 0, 1)


def glow(image, radius, colour, strength=1.0):
    a = image.getchannel("A").filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: min(255, int(v * strength)))
    a = Image.fromarray((np.asarray(a).astype(float) * edge_fade(image.size, radius * 1.5)).astype(np.uint8), "L")
    g = Image.new("RGBA", image.size, tuple(colour) + (0,))
    g.putalpha(a)
    return Image.alpha_composite(g, image)


def outline(image, px, colour, alpha=220):
    a = image.getchannel("A").filter(ImageFilter.MaxFilter(px * 2 + 1)).point(lambda v: min(alpha, v))
    o = Image.new("RGBA", image.size, tuple(colour) + (0,))
    o.putalpha(a)
    return Image.alpha_composite(o, image)


GOLD_TEXT = (CREAM, GOLD)


def word(size, text, box=None, fill=GOLD_TEXT, slant=-.18, bold=True, spacing=.04, halo=None, edge=True,
         align="center", pad=0):
    """Text filling `box` (x0, y0, x1, y1) of a canvas `size`."""
    W, H = size
    x0, y0, x1, y1 = box or (0, 0, W, H)
    x0 += pad; y0 += pad; x1 -= pad; y1 -= pad
    mask = fit(text_mask(text, 200, bold, slant, spacing), max(1, x1 - x0), max(1, y1 - y0))
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    px = x0 if align == "left" else (x1 - mask.width if align == "right" else x0 + (x1 - x0 - mask.width) // 2)
    py = y0 + (y1 - y0 - mask.height) // 2
    full = Image.new("L", size, 0)
    full.paste(mask, (px, py))
    canvas = paint(full, fill)
    if edge:
        canvas = outline(canvas, max(1, round(min(W, H) / 40)), INK, 170)
    if halo:
        canvas = glow(canvas, max(2, min(W, H) / 10), halo, 1.4)
    return canvas


def same_place(path, image_size, inset=0):
    """The built-in sprite's ink box, so redrawn words sit where the old ones did."""
    built = Image.open(path).convert("RGBA")
    x0, y0, x1, y1 = alpha_box(built)
    return (max(0, x0 - inset), max(0, y0 - inset), min(image_size[0], x1 + inset), min(image_size[1], y1 + inset))


def rounded(size, radius, fill, border=None, border_w=1, inset=0):
    W, H = size
    s = 4
    big = Image.new("RGBA", (W * s, H * s), (0, 0, 0, 0))
    mask = Image.new("L", big.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((inset * s, inset * s, W * s - 1 - inset * s, H * s - 1 - inset * s),
                                           radius * s, fill=255)
    if isinstance(fill, tuple) and isinstance(fill[0], tuple):
        layer = gradient(big.size, *fill).convert("RGBA")
    else:
        layer = Image.new("RGBA", big.size, tuple(fill[:3]) + (fill[3] if len(fill) > 3 else 255,))
    la = layer.getchannel("A")
    layer.putalpha(ImageChops.multiply(la, mask))
    if border:
        ring = Image.new("L", big.size, 0)
        b = border_w * s
        ImageDraw.Draw(ring).rounded_rectangle((inset * s, inset * s, W * s - 1 - inset * s, H * s - 1 - inset * s),
                                               radius * s, outline=255, width=b)
        col = Image.new("RGBA", big.size, tuple(border[:3]) + (0,))
        col.putalpha(ring.point(lambda v: v * (border[3] if len(border) > 3 else 255) // 255))
        layer = Image.alpha_composite(layer, col)
    return layer.resize(size, Image.LANCZOS)


def remap(image, ramp, keep_alpha=True, boost=1.0):
    """Luminance through a colour ramp [(pos, colour)...], alpha kept: turns any effect to gold."""
    arr = np.asarray(image.convert("RGBA")).astype(float)
    lum = (arr[..., 0] * .299 + arr[..., 1] * .587 + arr[..., 2] * .114) / 255
    lum = np.clip(lum * boost, 0, 1)
    pos = np.array([p for p, _ in ramp])
    cols = np.array([c for _, c in ramp], float)
    out = np.zeros(arr.shape[:2] + (3,))
    for ch in range(3):
        out[..., ch] = np.interp(lum, pos, cols[:, ch])
    res = np.dstack([out, arr[..., 3]]) if keep_alpha else np.dstack([out, np.full(lum.shape, 255)])
    return Image.fromarray(np.clip(res, 0, 255).astype(np.uint8), "RGBA")


GOLD_RAMP = [(0, INK), (.35, (120, 70, 30)), (.65, AMBER), (.85, GOLD), (1, CREAM)]
SOFT_RAMP = [(0, DARK), (.5, (150, 110, 70)), (.8, GOLD), (1, CREAM)]


def level_ramp(colour):
    c = np.array(colour, float)
    return [(0, INK), (.4, tuple((c * .45).astype(int))), (.8, colour), (1, CREAM)]


def tint(image, colour):
    """White line art in a colour (alpha and shading kept)."""
    return remap(image, [(0, tuple(int(v * .35) for v in colour)), (1, colour)])


# ---------------------------------------------------------------- backgrounds

def stage_backdrop(size, seed=3, warmth=1.0, rays=True, glow_colour=(120, 62, 26), dust=(GOLD, AMBER, CREAM)):
    W, H = size
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:H, 0:W].astype(float)
    cx, cy = W * .5, H * .62
    r = np.hypot((x - cx) / W, (y - cy) / H)
    base = np.array(INK, float)[None, None, :] * np.ones((H, W, 1))
    glow_c = np.array(glow_colour, float) * warmth
    base += glow_c[None, None, :] * np.exp(-(r / .42) ** 2)[..., None]
    base += np.array([60, 30, 14], float)[None, None, :] * np.exp(-((y - H) / (H * .35)) ** 2)[..., None]
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    if rays:
        ray = Image.new("L", size, 0)
        d = ImageDraw.Draw(ray)
        for i in range(7):
            a = -math.pi / 2 + (i - 3) * .22
            tip = (W * .5, -H * .1)
            l, w = H * 1.3, .05
            p1 = (tip[0] + math.cos(a - w) * l, tip[1] - math.sin(a - w) * l * -1)
            p2 = (tip[0] + math.cos(a + w) * l, tip[1] - math.sin(a + w) * l * -1)
            d.polygon([tip, p1, p2], fill=26)
        ray = ray.filter(ImageFilter.GaussianBlur(W / 60))
        light = Image.new("RGBA", size, GOLD + (0,))
        light.putalpha(ray)
        img = Image.alpha_composite(img, light)
    specks = dust
    dust = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(dust)
    for _ in range(int(W * H / 9000)):
        px, py = rng.uniform(0, W), rng.uniform(0, H)
        rr = rng.choice([1, 1, 1.5, 2, 3, 6, 10]) * W / 1280
        col = specks[rng.integers(0, len(specks))]
        d.ellipse((px - rr, py - rr, px + rr, py + rr), fill=col + (int(rng.uniform(40, 160) / (1 + rr / 4)),))
    dust = dust.filter(ImageFilter.GaussianBlur(W / 900))
    return Image.alpha_composite(img, dust)


# ---------------------------------------------------------------- badges

def shield(size, letter, rim=GOLD, face=(DARK2, INK), letter_fill=GOLD_TEXT, wings=True, small=False):
    W, H = size
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    s = 4
    big = Image.new("RGBA", (W * s, H * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    cx = W * s / 2
    top, bot = H * s * .14, H * s * .86
    hw = W * s * .30
    pts = [(cx, top), (cx + hw, top + H * s * .1), (cx + hw, bot - H * s * .28), (cx, bot), (cx - hw, bot - H * s * .28),
           (cx - hw, top + H * s * .1)]
    if wings:
        for side in (-1, 1):
            for k in range(3):
                ox = cx + side * (hw + W * s * (.04 + .05 * k))
                d.polygon([(cx + side * hw * .8, H * s * (.36 + .06 * k)), (ox, H * s * (.30 + .08 * k)),
                           (cx + side * hw * .8, H * s * (.48 + .06 * k))], fill=rim + (150 - 40 * k,))
    d.polygon(pts, fill=rim + (255,))
    inner = [(cx + (px - cx) * .86, top + (py - top) * .9 + H * s * .02) for px, py in pts]
    mask = Image.new("L", big.size, 0)
    ImageDraw.Draw(mask).polygon(inner, fill=255)
    fill = gradient(big.size, *face).convert("RGBA")
    fill.putalpha(mask)
    big = Image.alpha_composite(big, fill)
    img = big.resize(size, Image.LANCZOS)
    img = glow(img, W / 18, rim, .9)
    tb = (int(W * .26), int(H * (.3 if small else .28)), int(W * .74), int(H * (.66 if small else .7)))
    img = Image.alpha_composite(img, word(size, letter, tb, fill=letter_fill, slant=-.12, edge=False, spacing=0))
    return img


# ---------------------------------------------------------------- the sprite set

def judge_bar(size, label, colour):
    W, H = size
    img = rounded(size, H // 2 - 2, (DARK2 + (235,), INK + (235,)), border=colour + (200,), border_w=2, inset=2)
    chip = rounded((int(W * .36), H - 4), (H - 4) // 2, (tuple(min(255, int(c * 1.0)) for c in colour),
                                                       tuple(int(c * .7) for c in colour)))
    img.alpha_composite(chip, (2, 2))
    img.alpha_composite(word(size, label, (int(W * .05), int(H * .24), int(W * .31), int(H * .76)), fill=(INK, INK),
                             edge=False))
    return img


def label_plate(size, text):
    W, H = size
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    s = 4
    big = Image.new("RGBA", (W * s, H * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    sl = H * s * .35
    d.polygon([(sl, 2 * s), (W * s - 2 * s, 2 * s), (W * s - sl, H * s - 2 * s), (2 * s, H * s - 2 * s)],
              fill=DARK + (230,), outline=GOLD + (255,), width=2 * s)
    img = big.resize(size, Image.LANCZOS)
    img.alpha_composite(word(size, text, (int(W * .14), int(H * .2), int(W * .86), int(H * .8))))
    return img


def build_sprites():
    """res:// path -> Image, for every sprite this look replaces."""
    out = {}
    paths = []
    for folder in FOLDERS:
        for p in sorted((ASSETS / folder).glob("*.png")):
            if p.name.startswith(SKIP_PREFIX):
                continue
            paths.append(p)
    paths = [p for p in paths if p.stem not in KEEP]

    for p in paths:
        rel = p.relative_to(ASSETS).as_posix()
        name = p.stem
        built = Image.open(p).convert("RGBA")
        size = built.size
        W, H = size
        img = None
        try:
            img = draw(rel, name, built, size, W, H, p)
        except Exception as error:  # a sprite that fails keeps a gold remap rather than breaking the pack
            print(f"  {rel}: {error}; gold remap instead")
        if img is None:
            img = remap(built, GOLD_RAMP)
        if img.size != size:
            img = img.resize(size, Image.LANCZOS)
        if is_additive(built):
            img = keep_black(img)
        out["res://assets/" + rel] = img
    return out


def is_additive(image):
    """SKD's additive light sprites (rail lights, side light) sit on opaque black: black adds nothing on screen."""
    w, h = image.size
    corners = [image.getpixel(p) for p in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]]
    return all(c[3] == 255 and max(c[:3]) <= 4 for c in corners)


def keep_black(image):
    """The gold ramps start at INK; on an additive sprite INK would add a faint square round the light, so the
    colours are lowered by INK (INK becomes black, the brightest stay)."""
    arr = np.asarray(image.convert("RGBA")).astype(float)
    ink = np.array(INK, float)
    arr[..., :3] = np.clip((arr[..., :3] - ink) * 255 / (255 - ink), 0, 255)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


DIGIT_SETS = {  # name prefix -> (style)
    "UI_score_": "hud", "UI_max_": "hud", "ui_mission_": "hud_small", "ui_rave_T_": "rave",
    "number_": "plain", "s_number_": "glow", "pause_": "count",
    "super_back_": "combo_back", "super_": "combo", "perfect_": "combo", "good_": "combo_good",
}


def digit_char(name):
    tail = name.split("_")[-1]
    if name.startswith(("number_", "s_number_")) and not name.endswith("comma"):
        tail = name.split("_")[-2] if name.startswith("number_") and name.count("_") == 2 else tail
    if tail in ("com", "comma"):
        return ","
    if tail == "plus":
        return "+"
    return tail


def digit(size, ch, ref_box, **kw):
    """A digit at the height of the set's "0" (so 1 is as tall as 8), centred in the canvas."""
    W, H = size
    x0, y0, x1, y1 = ref_box
    zero = text_mask("0", 200, kw.get("bold", True), kw.get("slant", -.2), 0)
    scale = (y1 - y0) / zero.height
    mask = text_mask(ch, 200, kw.get("bold", True), kw.get("slant", -.2), 0)
    w = min(W - 2, max(1, round(mask.width * scale)))
    h = max(1, round(mask.height * scale)) if ch not in ",+" else max(1, round(mask.height * scale))
    cx = (W - w) // 2
    top = y0 if ch not in ",+" else (y1 - h if ch == "," else y0 + ((y1 - y0) - h) // 2)
    return word(size, ch, (cx, top, cx + w, top + h), **{k: v for k, v in kw.items()})


def zero_box(p, prefix):
    """The ink box of the set's "0" sprite."""
    folder = p.parent
    for candidate in (prefix + "0", prefix + "0_0"):
        f = folder / (candidate + ".png")
        if f.exists():
            return alpha_box(Image.open(f).convert("RGBA"))
    return (0, 0) + Image.open(p).size


def draw(rel, name, built, size, W, H, p):
    box = same_place(p, size)

    # --- digits and counters
    for prefix, style in DIGIT_SETS.items():
        if name.startswith(prefix) and name[len(prefix):].replace("_0", "").replace("com", "").replace("comma", "").replace("plus", "").isdigit() or (
                name.startswith(prefix) and name[len(prefix):] in ("com", "comma", "plus")):
            if prefix == "pause_" and not name[6:].isdigit():
                break
            ch = digit_char(name)
            if prefix == "number_":
                ch = name[len(prefix):].split("_")[0]
                ch = "," if ch == "comma" else ch
            if prefix in ("super_back_", "super_", "perfect_", "good_"):
                ch = name[len(prefix):]
            if style == "combo_back":  # the additive glow behind the S·PERFECT combo
                soft = digit(size, ch, ref, fill=(AMBER, AMBER), slant=0, edge=False)
                soft = soft.filter(ImageFilter.GaussianBlur(max(1, H / 14)))
                return Image.fromarray((np.asarray(soft).astype(float) * [1, 1, 1, .8]).astype(np.uint8), "RGBA")
            if style == "combo_good":
                return digit(size, ch, ref, fill=(CREAM, AMBER), slant=0, edge=True)
            if prefix == "s_number_":
                ch = name[len(prefix):]
                ch = "," if ch == "comma" else ch
            ref = zero_box(p, prefix)
            if ref[2] > W or ref[3] > H:  # a comma or plus on its own smaller canvas
                ref = box
            if prefix == "ui_rave_T_":
                return digit(size, ch, ref, fill=(CREAM, AMBER), slant=-.2, halo=AMBER, edge=False)
            if style == "glow":
                return digit(size, ch, ref, fill=(CREAM, GOLD), slant=0, halo=GOLD, edge=False, bold=False)
            if style == "plain":
                return digit(size, ch, ref, fill=(CREAM, CREAM), slant=0, edge=False, bold=False)
            if style == "combo":
                return digit(size, ch, ref, fill=(CREAM, GOLD), slant=0, edge=True)
            if style == "count":
                return digit(size, ch, ref, fill=(CREAM, GOLD), slant=0, halo=AMBER, edge=True)
            return digit(size, ch, ref, fill=(CREAM, GOLD), slant=-.2, edge=True)

    words = {
        "Text_perpect_super": ("S·PERFECT", (CREAM, GOLD), 0, GOLD),
        "text_score": ("SCORE", (CREAM, GOLD), -.18, None),
        "rave_bonus_x2": ("X2", (CREAM, AMBER), -.2, AMBER), "rave_bonus_x3": ("X3", (CREAM, AMBER), -.2, AMBER),
        "rave_bonus_x4": ("X4", (CREAM, CORAL), -.2, CORAL),
        "ingametext_cancel": ("CANCEL", (CREAM, CREAM), 0, None), "ingametext_ok": ("OK", (INK, INK), 0, None),
        "ingametext_en": ("Stop Gameplay\nand Go back to LOBBY now?", (CREAM, CREAM), 0, None),
        "text_pause": ("PAUSE", (CREAM, GOLD), 0, AMBER),
        "try_again_lobby_text": ("LOBBY", (CREAM, CREAM), 0, None),
        "try_again_musicselect_text": ("MUSIC SELECT", (CREAM, CREAM), 0, None),
        "try_again_retry_text": ("RETRY", (CREAM, CREAM), 0, None),
        "stage_cleared": ("CLEARED", (CREAM, GOLD, AMBER), -.16, AMBER),
        "Text_good": ("GOOD", (CREAM, AMBER), 0, AMBER), "Text_miss": ("MISS", (ROSE, (120, 80, 88)), 0, None),
        "Text_perpect": ("PERFECT", (CREAM, GOLD), 0, GOLD),
        "text_gd": ("GOOD", (AMBER, AMBER), 0, None), "text_ms": ("MISS", (ROSE, ROSE), 0, None),
        "text_pf": ("PERFECT", (CREAM, GOLD), 0, None), "text_superpf": ("SUPER PERFECT", (CREAM, CREAM), 0, GOLD),
        "text_bomb": ("BOMB", (CREAM, CORAL), -.16, CORAL), "text_item_lv1": ("Lv 1", (CREAM, AMBER), -.16, AMBER),
        "text_item_lv2": ("Lv 2", (CREAM, AMBER), -.16, AMBER),
        "text_item_lv_up": ("LEVEL\nUP", (CREAM, GOLD, AMBER), -.16, GOLD),
        "ui_mission": ("MISSION", (CREAM, GOLD), -.18, None), "ui_rave_T": ("RAVE BONUS", (CREAM, AMBER), -.18, AMBER),
    }
    if name in words:
        text, fill, slant, halo = words[name]
        edge = fill[0] != INK
        return word(size, text, box, fill=fill, slant=slant, halo=halo, edge=edge, bold=name != "ingametext_en")

    # --- rave level labels (icon + word) and bars
    fever_t = {"Fever_T_Energy": ("ENERGY", 0), "Fever_T_Fever_1": ("RAVE", 1), "Fever_T_Fever_2": ("SUPER RAVE", 2),
               "Fever_T_Fever_3": ("HYPER RAVE", 3), "Fever_T_Fever_4": ("ULTRA RAVE", 4)}
    if name in fever_t:
        text, lv = fever_t[name]
        colour = LEVELS[lv]
        img = Image.new("RGBA", size, (0, 0, 0, 0))
        x0, y0, x1, y1 = box
        d = H * .62
        cy = (y0 + y1) / 2
        dot = rounded((int(d), int(d)), int(d) // 2, (CREAM, colour))
        img.alpha_composite(dot, (int(x0), int(cy - d / 2)))
        mark = Image.new("RGBA", (int(d) * 4, int(d) * 4), (0, 0, 0, 0))
        md = ImageDraw.Draw(mark)
        D = d * 4
        if lv == 0:
            md.ellipse((D * .22, D * .28, D * .52, D * .56), fill=INK + (255,))
            md.ellipse((D * .48, D * .28, D * .78, D * .56), fill=INK + (255,))
            md.polygon([(D * .24, D * .48), (D * .76, D * .48), (D * .5, D * .78)], fill=INK + (255,))
        else:
            md.polygon([(D * .56, D * .16), (D * .3, D * .54), (D * .48, D * .54), (D * .42, D * .84), (D * .7, D * .44),
                        (D * .52, D * .44)], fill=INK + (255,))
        img.alpha_composite(mark.resize((int(d), int(d)), Image.LANCZOS), (int(x0), int(cy - d / 2)))
        img.alpha_composite(word(size, text, (int(x0 + d * 1.2), y0, x1, y1), fill=(CREAM, colour), slant=-.16,
                                 align="left"))
        return img
    if name.startswith(("Fever_G_", "Fever_L_", "Fever_bg_")):
        key = name.replace("Fever_G_", "").replace("Fever_L_", "").replace("Fever_bg_", "")
        lv = 0 if "Energy" in key or key == "BG" else min(5, int(key.replace("Fever_", "").split("-")[0] or 0) + (
            1 if name.startswith("Fever_bg_") else 0)) if key.replace("Fever_", "").split("-")[0].isdigit() else 0
        if key == "BG":
            return remap(built, [(0, INK), (1, DARK2)])
        return remap(built, level_ramp(LEVELS[lv]), boost=1.15)

    # --- result badges and labels
    ranks = {"rank_a": "A", "rank_b": "B", "rank_c": "C", "rank_d": "D", "rank_s": "S", "rank_ss": "SS"}
    if name in ranks:
        rim = {"S": GOLD, "SS": CREAM, "A": AMBER, "B": (200, 140, 90), "C": (150, 120, 100), "D": ROSE}[ranks[name]]
        return shield(size, ranks[name], rim=rim)
    if name == "all_perfect":
        return shield(size, "ALL\nPERFECT", rim=CREAM, small=True)
    if name == "full_combo":
        return shield(size, "FULL\nCOMBO", rim=GOLD, small=True)
    if name.startswith("judge_"):
        label, colour = {"judge_good": ("GOOD", AMBER), "judge_miss": ("MISS", ROSE),
                         "judge_perfect": ("PERFECT", GOLD), "judge_sperfect": ("S-PERFECT", CREAM)}[name]
        return judge_bar(size, label, colour)
    if name.startswith("label_"):
        return label_plate(size, {"label_accuracy": "ACCURACY", "label_max_combo": "MAX COMBO", "label_rank": "RANK",
                                  "label_score": "SCORE"}[name])
    if name == "bonus":
        return label_plate(size, "BONUS")
    if name == "new_best":
        img = Image.new("RGBA", size, (0, 0, 0, 0))
        plate = rounded((int(W * .9), int(H * .5)), 6, (CREAM, GOLD), border=INK + (200,), border_w=2)
        plate = plate.rotate(6, expand=True, resample=Image.BICUBIC)
        img.alpha_composite(plate, ((W - plate.width) // 2, (H - plate.height) // 2))
        img.alpha_composite(word(size, "NEW BEST!", (int(W * .12), int(H * .3), int(W * .88), int(H * .7)),
                                 fill=(INK, INK), edge=False).rotate(6, resample=Image.BICUBIC))
        return glow(img, 6, AMBER, .8)
    if name == "note_title":
        img = Image.new("RGBA", size, (0, 0, 0, 0))
        img.alpha_composite(rounded((W, H // 2 - 2), 3, (GOLD, AMBER)), (0, 0))
        img.alpha_composite(word(size, "HIT", (4, 2, W - 4, H // 2 - 4), fill=(INK, INK), slant=0, edge=False,
                                 align="left"))
        img.alpha_composite(word(size, "SCORE", (2, H // 2 + 2, W - 2, H - 2), fill=(CREAM, GOLD), slant=0,
                                 align="left"))
        return img
    if name == "image_rehearsalMode":
        img = rounded(size, 4, CREAM + (235,))
        img.alpha_composite(word(size, "REHEARSAL MODE", (8, 8, W - 8, H - 8), fill=(INK, INK), slant=0, edge=False,
                                 bold=False))
        return img
    if name in ("record_my", "record_world"):
        img = Image.new("RGBA", size, (0, 0, 0, 0))
        s = 4
        big = Image.new("RGBA", (W * s, H * s), (0, 0, 0, 0))
        sl = H * s * .3
        ImageDraw.Draw(big).polygon([(sl, 0), (W * s, 0), (W * s - sl, H * s), (0, H * s)],
                                    fill=(GOLD if name == "record_world" else CREAM) + (255,))
        img = big.resize(size, Image.LANCZOS)
        img.alpha_composite(word(size, "WR" if name == "record_world" else "MR", (6, 3, W - 6, H - 3), fill=(INK, INK),
                                 edge=False, slant=-.1))
        return img

    # --- pause and try-again screens
    if name in ("pause_button_1", "pause_button_2", "pause_button", "pause_button_active"):
        img = Image.new("RGBA", size, (0, 0, 0, 0))
        arr = np.asarray(built)
        rows = np.where(arr[..., 3].max(axis=1) > 30)[0]
        # the icon is the upper block of ink, the caption the lower one
        gaps = np.where(np.diff(rows) > 2)[0]
        icon_end = rows[gaps[0]] + 1 if len(gaps) else int(H * .6)
        icon = built.crop((0, 0, W, icon_end))
        img.alpha_composite(tint(icon, GOLD), (0, 0))
        below = built.crop((0, icon_end + 1, W, H))
        bx0, by0, bx1, by1 = alpha_box(below)
        cap_box = (bx0, icon_end + 1 + by0, bx1, icon_end + 1 + by1)
        caption = "RESUME" if name in ("pause_button_1", "pause_button") else "LOBBY"
        img.alpha_composite(word(size, caption, cap_box, fill=(CREAM, CREAM), slant=0, edge=False, bold=False))
        return img
    if name in ("try_again_bg", "pause_panel"):
        img = stage_backdrop(size, seed=11, warmth=.6, rays=False)
        img.alpha_composite(word(size, "TRY AGAIN", (int(W * .3), int(H * .36), int(W * .7), int(H * .5)),
                                 fill=(CREAM, GOLD), slant=0, halo=AMBER))
        img.alpha_composite(word(size, "YOU NEED MORE PRACTICE", (int(W * .36), int(H * .52), int(W * .64), int(H * .57)),
                                 fill=(GOLD, GOLD), slant=0, edge=False, bold=False, spacing=.12))
        return img
    if name in ("select_stage", "bg_vn", "shelf_background"):
        return stage_backdrop(size, seed=len(name), warmth=1.0 if name != "bg_vn" else .7)

    # --- plates and panels
    cream_plates = {"start_plate", "btn_bg06", "bottom_btn_bg02", "button_gold", "start_button",
                    "group_button", "toolbar_pill_active", "button_cyan"}
    dark_plates = {"blue_btn_bg", "bottom_btn_bg01", "score_strip", "sort_button", "button_dark", "button_dark_alt", "group_card",
                   "info_block", "topbar_bg", "popup_win_bg", "pause_popup", "panel_center", "panel_left",
                   "panel_right", "result_panel", "panel_bottom_bar", "toolbar_pill", "result_score_bg",
                   "pill_background", "member_frame"}
    radius = {"blue_btn_bg": 40, "bottom_btn_bg01": 36, "bottom_btn_bg02": 36, "popup_win_bg": 40, "button_gold": 18,
              "button_cyan": 18, "button_dark": 18, "button_dark_alt": 18, "start_button": 40, "toolbar_pill": 30,
              "toolbar_pill_active": 30, "pill_background": 26, "pause_popup": 24, "panel_center": 18, "panel_left": 18,
              "panel_right": 18, "result_panel": 24, "panel_bottom_bar": 18, "member_frame": 12, "group_card": 10}
    if name in cream_plates:
        r = radius.get(name, 2)
        fill = (CREAM, (236, 214, 170)) if name != "button_cyan" else ((255, 200, 120), AMBER)
        return rounded(size, r, fill, border=GOLD + (255,), border_w=2 if r > 4 else 1)
    if name in dark_plates:
        r = radius.get(name, 2)
        if name == "member_frame" or name == "pill_background":
            return rounded(size, r, (0, 0, 0, 0), border=GOLD + (230,), border_w=3)
        if name == "result_score_bg":
            return remap(built, [(0, INK), (1, DARK2)])
        if name == "pause_popup":
            img = rounded(size, r, (DARK2 + (245,), INK + (245,)), border=EDGE + (255,), border_w=2)
            line = Image.new("RGBA", (W - 40, 2), GOLD + (200,))
            img.alpha_composite(line, (20, int(H * .27)))
            return img
        edge = GOLD if name == "blue_btn_bg" else EDGE
        return rounded(size, r, (DARK2 + (240,), INK + (240,)), border=edge + (255,), border_w=2 if r > 4 else 1)
    if name in ("card_frame_selected", "song_card_selected_glow"):
        r = 14 if name == "card_frame_selected" else 30
        return glow(rounded(size, r, (0, 0, 0, 0), border=GOLD + (255,), border_w=2, inset=3), 3, AMBER, 1.2)
    if name in ("card_line", "group_line", "line_1", "box", "line2px"):
        return tint(built, GOLD)
    if name == "song_card_frame":
        img = rounded(size, 16, (DARK2, INK), border=EDGE + (255,), border_w=2)
        return img
    if name in ("difficulty_pill_easy", "difficulty_pill_normal", "difficulty_pill_hard"):
        return rounded(size, H // 2 - 2, (DARK2, INK), border=GOLD + (255,), border_w=3, inset=2)
    if name.endswith("_selected") and name.startswith("difficulty_pill"):
        return rounded(size, H // 2 - 2, (CREAM, GOLD), border=GOLD + (255,), border_w=3, inset=2)
    if name == "card_version_tag":
        return rounded(size, H // 2 - 1, (CREAM, (236, 214, 170)))
    if name in ("bar_fill",):
        return rounded(size, H // 2 - 4, ((255, 210, 140), AMBER), inset=4)
    if name in ("bar_track",):
        return rounded(size, H // 2 - 4, (DARK2, INK), inset=4)
    if name == "cover_frame":
        return glow(rounded(size, 12, (0, 0, 0, 0), border=GOLD + (255,), border_w=3, inset=6), 4, AMBER, .9)

    # --- stars keep their meaning: per difficulty, and the rainbow one stays rainbow
    if name in ("star_prism", "star_3"):
        return built
    if name in ("star_easy", "star_0"):
        return remap(built, level_ramp(AMBER), boost=1.2)
    if name in ("star_normal", "star_1"):
        return remap(built, level_ramp(CREAM), boost=1.2)
    if name in ("star_hard", "star_2", "star_full"):
        return remap(built, GOLD_RAMP, boost=1.25)
    if name in ("star_empty",):
        return remap(built, [(0, INK), (1, EDGE)], boost=1.6)

    # --- line icons in cream or gold
    if name in ("close_x", "go_first", "heart_empty", "heart_ring", "icon_setting", "icon_sort", "sort_arrow",
                "shelf_arrow_left", "shelf_arrow_right", "headphone", "icon_note", "icon_hp", "difficulty_ring",
                "pause_circle", "UI_pause", "menu_button"):
        return tint(built, CREAM if name in ("close_x", "go_first", "shelf_arrow_left", "shelf_arrow_right") else GOLD)
    if name in ("heart_full",):
        return tint(built, CORAL)
    if name in ("difficulty_fill", "btn_circle"):
        return tint(built, CREAM)
    if name in ("icon_rave", "icon_score", "detail_button", "profile_face", "collect_icon", "icon_bluetooth"):
        return remap(built, GOLD_RAMP, boost=1.1)
    if name in ("UI_max_combo",):
        return remap(built, [(0, INK), (1, DARK2)])
    return None  # everything else: a gold remap


# ---------------------------------------------------------------- videos

def make_video(path, seed, warmth, speed, count, glow_colour, dust, size=(960, 540), seconds=6, fps=30):
    """A seamless loop: gold dust drifting up through a warm glow, light rays breathing."""
    import imageio_ffmpeg
    W, H = size
    rng = np.random.default_rng(seed)
    base = np.asarray(stage_backdrop(size, seed=seed, warmth=warmth, rays=False, glow_colour=glow_colour, dust=dust).convert("RGB")).astype(float)
    frames = seconds * fps
    px = rng.uniform(0, W, count)
    py = rng.uniform(0, H, count)
    pr = rng.choice([1.0, 1.5, 2, 3, 5, 9, 14], count) * W / 960
    loops = rng.integers(1, 3, count)  # whole trips per loop, so the loop is seamless
    sway = rng.uniform(4, 18, count)
    phase = rng.uniform(0, 2 * math.pi, count)
    cols = np.array(dust, float)[rng.integers(0, len(dust), count)]
    alpha = rng.uniform(.25, .9, count) / (1 + pr / 6)
    y, x = np.mgrid[0:H, 0:W].astype(float)
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    proc = subprocess.Popen([ffmpeg, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                             "-r", str(fps), "-i", "-", "-an", "-pix_fmt", "yuv420p", "-c:v", "libtheora", "-q:v", "7", "-g", str(fps),
                             str(path)], stdin=subprocess.PIPE)
    for f in range(frames):
        t = f / frames
        img = Image.fromarray(base.astype(np.uint8), "RGB").convert("RGBA")
        # breathing rays
        ray = Image.new("L", size, 0)
        d = ImageDraw.Draw(ray)
        for i in range(6):
            a = (i - 2.5) * .2 + .06 * math.sin(2 * math.pi * (t * speed + i * .17))
            tip = (W * .5, -H * .15)
            l = H * 1.4
            d.polygon([tip, (tip[0] + math.sin(a - .05) * l, tip[1] + math.cos(a - .05) * l),
                       (tip[0] + math.sin(a + .05) * l, tip[1] + math.cos(a + .05) * l)],
                      fill=int(16 + 10 * (1 + math.sin(2 * math.pi * (t + i / 6))) * warmth))
        ray = ray.filter(ImageFilter.GaussianBlur(W / 50))
        light = Image.new("RGBA", size, tuple(dust[0]) + (0,))
        light.putalpha(ray)
        img = Image.alpha_composite(img, light)
        layer = Image.new("RGBA", size, (0, 0, 0, 0))
        dd = ImageDraw.Draw(layer)
        cy = (py - (t * loops * speed) * (H + 60)) % (H + 60) - 30
        cx = px + sway * np.sin(2 * math.pi * t * loops + phase)
        tw = .6 + .4 * np.sin(2 * math.pi * t * loops * 2 + phase)
        for i in range(count):
            r = pr[i]
            dd.ellipse((cx[i] - r, cy[i] - r, cx[i] + r, cy[i] + r),
                       fill=tuple(int(v) for v in cols[i]) + (int(255 * alpha[i] * tw[i]),))
        layer = layer.filter(ImageFilter.GaussianBlur(1.2))
        img = Image.alpha_composite(img, layer)
        proc.stdin.write(np.asarray(img.convert("RGB")).tobytes())
    proc.stdin.close()
    proc.wait()


# ---------------------------------------------------------------- install

GOLD_DIR = ASSETS / "ssrg_gold"
LOOK_SCRIPT = ROOT / "scripts" / "ssrg_gold_look.gd"


def main() -> int:
    parser = argparse.ArgumentParser(description="Draw the SYNK gold look into the game (assets/ssrg_gold).")
    parser.add_argument("--preview", help="also save every sprite as PNG in this folder")
    parser.add_argument("--no-video", action="store_true", help="keep the backgrounds already in place")
    args = parser.parse_args()

    print("Drawing sprites...")
    sprites = build_sprites()
    art = []
    for path, image in sorted(sprites.items()):
        rel = path.replace("res://assets/", "")
        target = GOLD_DIR / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target, "PNG", optimize=True)
        art.append(rel)
        if args.preview:
            shown = Path(args.preview) / rel
            shown.parent.mkdir(parents=True, exist_ok=True)
            image.save(shown)

    def rgba(c, a=1.0):
        return [round(c[0] / 255, 4), round(c[1] / 255, 4), round(c[2] / 255, 4), a]

    colors = {"accent": rgba(GOLD), "heart_on": rgba(CORAL), "menu_icon": rgba(GOLD), "start_text": rgba(INK),
              "group_text": rgba(INK), "difficulty_text": rgba(INK), "result_panel": rgba(DARK),
              "result_retry": rgba(DARK2), "result_slot": rgba(INK), "result_lobby": rgba(INK),
              "result_context": rgba(GOLD), "flow_text": [1, 1, 1, 1], "flow_cancel_text": [1, 1, 1, 1],
              "topbar": rgba(DARK), "topbar_left": rgba(DARK), "panel": rgba(DARK),
              "info": rgba(DARK)}
    if not args.no_video:
        print("Making difficulty backgrounds...")
        # Easy: calm champagne. Normal: SYNK gold. Hard: ember red, faster and busier.
        for file_name, seed, warmth, speed, count, glow_colour, dust in [
                ("select_easy.ogv", 21, .9, 1, 70, (96, 84, 66), [CREAM, (230, 214, 180), (200, 190, 170)]),
                ("select_normal.ogv", 22, 1.0, 1, 110, (120, 62, 26), [GOLD, AMBER, CREAM]),
                ("select_hard.ogv", 23, 1.2, 2, 170, (150, 34, 18), [CORAL, AMBER, (255, 70, 50)])]:
            make_video(GOLD_DIR / file_name, seed, warmth, speed, count, glow_colour, dust)

    lines = ["# Generated by tools/make_synk_gold_ui_pack.py: the SYNK gold look (Settings > Unified UI).",
             "# Each sprite in ART has a gold version at FOLDER + the same path; COLORS are its theme colours.",
             'const FOLDER = "res://assets/ssrg_gold/"',
             'const FONT = "res://assets/fonts/FiraSans-Regular.ttf"',
             'const FONT_BOLD = "res://assets/fonts/FiraSans-Bold.ttf"',
             "const COLORS = {"]
    lines += [f'\t"{role}": {json.dumps(value)},' for role, value in colors.items()]
    lines += ["}", "const ART = ["]
    lines += [f'\t"{rel}",' for rel in art]
    lines += ["]", ""]
    LOOK_SCRIPT.write_text("\r\n".join(lines), encoding="utf-8", newline="")
    print(f"Wrote {len(art)} sprites to {GOLD_DIR} and {LOOK_SCRIPT.name}"
          + ("" if args.no_video else ", plus 3 backgrounds"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
