"""Cut the SBTS (SuperStar BTS) skin's art into SYNK's SSRG sprite slots.

The SBTS skin dresses the SSRG stage like the Old (STAYC) skin does: each image keeps the
size of the SKD sprite it replaces, so only the artwork changes. SBTS uses SKD's own sprite
names and sizes; the boxes below are its atlas table (NGUI sprite rects, top-left origin).

Source: Resources/atlas/ingame_1_object.png from an AssetRipper export of the SuperStar BTS
APK (1.9.6). The hit flashes need nothing: SBTS's ingame_3_hit_one frames are SKD's
Effect_A / Effect_B frames.

    python tools/make_sbts_art.py <folder holding SBTS's Resources/atlas PNGs>

Writes assets/ssrg/sbts/:
  tap1-6    na1-6   blue gem taps (212x116)
  hold1-6   nb1-6   gold gem long-note heads (212x116)
  tail1-6   nc1-6   small gold long-note ends (128x70, drawn in SKD's 132x72 slot)
  guide.png         note_guide 01, the lane ring (212x116)
  board1-5          press_board_1-5, the judgment bar per rave level (1136x136):
                    blue-violet, blue, purple, gold, rainbow
  glow_l/glow_r     the rails' coloured side light (Main_side_light, blue on the left, pink on the right),
                    added over the rails by ssrg_rail_glow.gdshader as SBTS draws it additively
  rail_l/rail_r     SBTS's rails, built from its own sprites as its scene draws them (two thin white lines,
                    Main_bg_line and Main_side_line, with Main_side_light's glow between them: blue on the
                    left, pink on the right), laid onto SKD's half-road art (720x578, rail_original.png's
                    layout) where SKD has one thick silver rail. The inner line and glow stop at the
                    judgment bar's top edge; the outer line runs on to the bottom
  beam1-5           press line_1-5, the touch beam per rave level (295x640):
                    light blue, blue, teal, purple, pink
  hud/...           the SBTS version of each SKD HUD sprite SYNK draws in play (judgement words, combo
                    and score digits, rave gauge and labels, rave bonus), at the SKD sprite's own path
                    under assets/ssrg/imported and its own size; tools/sbts_hud_sprites.json maps each
                    to its SBTS name and box in ingame_5_hud. scripts/ssrg_sbts_art.gd lists them for
                    SsrgGameArt.use_skin.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/ssrg/sbts"

SPRITES = {
    "na1": (866, 1869, 212, 116), "na2": (1079, 1869, 212, 116), "na3": (1292, 1869, 212, 116),
    "na4": (1505, 1869, 212, 116), "na5": (1718, 1869, 212, 116), "na6": (294, 1851, 212, 116),
    "nb1": (507, 1851, 212, 116), "nb2": (0, 1758, 212, 116), "nb3": (720, 1752, 212, 116),
    "nb4": (933, 1752, 212, 116), "nb5": (1146, 1752, 212, 116), "nb6": (1359, 1752, 212, 116),
    "nc1": (720, 1897, 128, 70), "nc2": (1572, 1798, 128, 70), "nc3": (1701, 1798, 128, 70),
    "nc4": (1830, 1798, 128, 70), "nc5": (213, 1780, 128, 70), "nc6": (342, 1780, 128, 70),
    "ns1": (1572, 1681, 212, 116), "ns2": (1785, 1681, 212, 116), "ns3": (213, 1663, 212, 116),
    "ns4": (0, 1641, 212, 116), "ns5": (684, 1635, 212, 116), "ns6": (897, 1635, 212, 116),
    "note_guide 01": (471, 1734, 212, 116),
    "press line_1": (1110, 1111, 295, 640), "press line_2": (1406, 1040, 295, 640),
    "press line_3": (1702, 1040, 295, 640), "press line_4": (213, 1022, 295, 640),
    "press line_5": (509, 994, 295, 640),
    "press_board_1": (805, 903, 1136, 136), "press_board_2": (0, 766, 1136, 136),
    "press_board_3": (0, 629, 1136, 136), "press_board_4": (0, 492, 1136, 136),
    "press_board_5": (0, 355, 1136, 136),
}


def main():
    folder = Path(sys.argv[1])
    atlas = Image.open(folder / "ingame_1_object.png").convert("RGBA")
    OUT.mkdir(parents=True, exist_ok=True)
    for stale in OUT.rglob("*.png"):
        stale.unlink()

    def cut(name):
        x, y, w, h = SPRITES[name]
        return atlas.crop((x, y, x + w, y + h))

    # Slides use the gold hold gem (nb) like holds; SBTS's purple ns gems are not used.
    for prefix, out in (("na", "tap"), ("nb", "hold")):
        for i in range(1, 7):
            cut(f"{prefix}{i}").save(OUT / f"{out}{i}.png")
    for i in range(1, 7):
        cut(f"nc{i}").resize((132, 72), Image.LANCZOS).save(OUT / f"tail{i}.png")
    cut("note_guide 01").save(OUT / "guide.png")
    for i in range(1, 6):
        cut(f"press_board_{i}").save(OUT / f"board{i}.png")
        cut(f"press line_{i}").save(OUT / f"beam{i}.png")
    make_rail(atlas)
    sheets = {name: Image.open(folder / f"{name}.png").convert("RGBA") for name in
              ("ingame_1_object", "ingame_2_particle", "ingame_3_hit_one", "ingame_5_hud", "ingame_6_etc_one")}
    cut_hud(sheets)
    print("wrote", OUT)


# SKD's rail band in rail_original.png (fitted to its pixels): the silver starts at x = 689.24 - 1.0313 y and
# its shadow ends at x = 701.96 - 0.9353 y; left of the band is clear, right of it is the road (0,0,0,153).
RAIL_OUTER = (689.24, -1.0313)
RAIL_END = (701.96, -0.9353)
# SBTS's left rail, from its IngameScene (level9) track/side and track_bg_line_l widgets: three of the atlas's
# 1136x20 strips stretched onto the same corner points (UI units, origin at the centre, y up), drawn in this
# order: Main_bg_line (white, 14 units further out at the near end), Main_side_light (blue on the left rail,
# pink on the right) and Main_side_line (white). The two white strips are the rail's two thin lines and the
# coloured glow fills the gap between them. Corners: LT, LB (the near end), RT, RB (the far end).
SBTS_RAIL = [
    ("Main_bg_line", None, ((-596, -72), (-596, -90), (-38, 492), (-20, 492))),
    ("Main_side_light", "glow", ((-582, -72), (-582, -90), (-38, 488), (-20, 488))),
    ("Main_side_line", None, ((-582, -72), (-582, -90), (-38, 488), (-20, 488))),
]
SBTS_STRIPS = {"Main_bg_line": (887, 2028, 1136, 20), "Main_side_light": (866, 2007, 1136, 20),
               "Main_side_line": (866, 1986, 1136, 20)}
SBTS_BAR_TOP = -187   # the top edge of SBTS's judgment bar (bottom0-5: 1136x136 centred at y -255)
SBTS_RAIL_GLOW = {"l": (0.267, 0.784, 1.0), "r": (1.0, 0.412, 0.945)}   # side_l_eff / side_r_eff colours
# The rail's footprint on SBTS's canvas (outer edge from Main_bg_line, inner edge from Main_side_line), mapped
# onto SKD's band so the rail stays where SYNK's road and lanes are: far outer, far inner, near outer, near inner.
SBTS_FOOTPRINT = ((-38, 492), (-20, 488), (-596, -72), (-582, -90))


def homography(src, dst):
    rows = []
    for (x, y), (u, v) in zip(src, dst):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y, -u], [0, 0, 0, x, y, 1, -v * x, -v * y, -v]]
    m = np.linalg.svd(np.array(rows, dtype=float))[2][-1]
    return m.reshape(3, 3) / m[-1]


# SBTS's rails meet its judgment bar's slanted ends (its gameplay): the inner line runs into the bar's top corner
# and on down along the bar's slanted end, under the bar (drawn over the rails), so the bar's bright edge carries
# it on and it seems to come out of the bar; the outer line, 14 units outside the corner (SBTS's track_bg_line offset), runs beside the bar's
# slanted end down to the bottom. The SBTS bar (board art, 1136x136 centred at (0,-255)) has its left top corner at UI
# (-465,-194) and its slanted end reaching x -568 at y -300; that edge extended meets the road's far end
# (x about -26 at y 258), so both lines are straight from the far end (FAR_POINT) to the bar.
# Rail-art pixels: x = UI x + 720, y = 258 - UI y.
SBTS_FAR_POINT = (695.0, 0.0)
SBTS_BAR_CORNER = (-465.0 + 720.0, 258.0 + 194.0)
SBTS_OUTER_GAP = 14.0
SBTS_FAR_GAP = 6.0
SBTS_BAR_FOOT = (-568.0 + 720.0, 258.0 + 300.0)   # where the bar's slanted end reaches its full width
SBTS_GLOW_BOOST = 1.8
SBTS_GLOW_SPAN = 30.0
SBTS_STRIP_SPAN = 18.0   # the strips' thickness across the rail on SBTS's canvas


def make_rail(atlas):
    built_in = Image.open(ROOT / "assets/ssrg/imported/rail_original.png").convert("RGBA")
    w, h = built_in.size
    yy = np.arange(h, dtype=float)[:, None]
    xx = np.arange(w, dtype=float)[None, :] + 0.5
    fx, fy = SBTS_FAR_POINT
    cx, cy = SBTS_BAR_CORNER
    bx, by = SBTS_BAR_FOOT
    to_corner = fx + (cx - fx) * (yy - fy) / (cy - fy)
    along_bar = cx + (bx - cx) * (yy - cy) / (by - cy)
    inner = np.where(yy <= cy, to_corner, along_bar)
    # The outer line keeps its own far end, SBTS_FAR_GAP further out, so the gap between the lines stays open
    # up to the far end of the road instead of closing to a point there.
    ofx = fx - SBTS_FAR_GAP
    outer = np.where(yy <= cy, ofx + (cx - SBTS_OUTER_GAP - ofx) * (yy - fy) / (cy - fy), along_bar - SBTS_OUTER_GAP)
    above_bar = np.ones((h, 1, 1))
    # Along the rail: the far end keeps the strips' own fade (their last quarter); the rest is their middle.
    def sample(name, centre, span=SBTS_STRIP_SPAN):
        x, y, sw, sh = SBTS_STRIPS[name]
        strip = np.asarray(atlas.crop((x, y, x + sw, y + sh))).astype(float) / 255
        column = (sw // 2 + (sw // 2 - 1) * np.clip(1 - yy / 150.0, 0, 1)).astype(int)
        across = (xx - centre) * (sh / span) + sh / 2 - 0.5
        row0 = np.clip(np.floor(across), 0, sh - 1).astype(int); row1 = np.clip(row0 + 1, 0, sh - 1)
        t = np.clip(across - np.floor(across), 0, 1)[..., None]
        inside = ((across > -1) & (across < sh))[..., None]
        col = np.broadcast_to(column, across.shape)
        pixel = strip[row0, col] * (1 - t) + strip[row1, col] * t
        return np.where(inside, pixel, 0)
    # The glow ends just under the bar's top corner (the bar covers the inner line below it).
    glow_cut = np.clip((cy + 14.0 - yy) / 14.0, 0, 1)[..., None]
    for side, glow in SBTS_RAIL_GLOW.items():
        # 1. rail_<side>.png, alpha-blended (ssrg_stage.gdshader): SBTS's two thin white lines, each a white
        # core in its own soft white halo, over SKD's dark see-through road.
        rgb = np.zeros((h, w, 3)); alpha = np.zeros((h, w, 1))
        for name, centre in (("Main_bg_line", outer), ("Main_side_line", inner)):
            layer = sample(name, centre)
            a = layer[..., 3:4]
            rgb = layer[..., :3] * a + rgb * (1 - a); alpha = a + alpha * (1 - a)
        road = np.clip(xx - (inner + SBTS_STRIP_SPAN * 0.25) + 0.5, 0, 1)[..., None] * (153 / 255)
        out_a = alpha + road * (1 - alpha)
        out_rgb = np.where(out_a > 0, rgb / np.maximum(out_a, 1e-6), 0)
        Image.fromarray(np.dstack([out_rgb * 255, out_a * 255]).astype(np.uint8), "RGBA").save(OUT / f"rail_{side}.png")
        # 2. glow_<side>.png, added on top (ssrg_rail_glow.gdshader), as SBTS draws its side light additively:
        # Main_side_light in the side's colour around the inner line, and the outer line's halo in it too.
        light = np.zeros((h, w, 3))
        # Main_side_light is a white sprite tinted by its widget colour, so all of it is glow; the outer line
        # adds only its halo (not its white core). The glow is laid a little wider than the lines' strips.
        side_light = sample("Main_side_light", inner, SBTS_GLOW_SPAN)[..., 3:4]
        bg = sample("Main_bg_line", outer)
        bg_halo = bg[..., 3:4] * (bg[..., 3:4] < 0.9)
        light = light + np.array(glow) * (side_light * SBTS_GLOW_BOOST + bg_halo * .5)
        light *= glow_cut
        level = np.clip(light.max(axis=2, keepdims=True), 0, 1)
        colour = np.where(level > 0, np.clip(light / np.maximum(level, 1e-6), 0, 1), 0)
        Image.fromarray(np.dstack([colour * 255, level * 255]).astype(np.uint8), "RGBA").save(OUT / f"glow_{side}.png")


# Every other SKD sprite SYNK draws in SSRG play, and SBTS's own version of it (sheet, box), so the SBTS skin
# shows nothing but SBTS's art. Hit flashes: ingame_3_hit_one's cyan and star frames, matched to SKD's
# Effect_A / Effect_B frame order by brightness (each SBTS frame equals one SKD frame). Rail light ball:
# SideBallSprNames[0] in SBTS's IngameScene is 'Main_side light_C'.
A_FRAMES = [(1182, 838), (1493, 838), (0, 722), (311, 722), (622, 722), (933, 651), (1244, 651), (1555, 651),
            (0, 535), (311, 535), (622, 535)]
B_FRAMES = [(933, 464), (1244, 464), (1555, 464), (0, 348), (311, 348), (622, 348), (933, 277), (1244, 277),
            (1555, 277), (0, 161), (311, 161)]
EXTRA = {f"assets/ssrg/imported/Effect_A_{i + 1:02d}.png": ("ingame_3_hit_one", (x, y, 310, 186)) for i, (x, y) in enumerate(A_FRAMES)}
EXTRA.update({f"assets/ssrg/imported/Effect_B_{i + 1:02d}.png": ("ingame_3_hit_one", (x, y, 310, 186)) for i, (x, y) in enumerate(B_FRAMES)})
EXTRA.update({
    "assets/ssrg/imported/background/D-1.png": ("ingame_2_particle", (0, 90, 300, 4)),
    "assets/ssrg/imported/background/D-1g.png": ("ingame_2_particle", (0, 77, 304, 12)),
    "assets/ssrg/imported/presentation/card_beam.png": ("ingame_1_object", (9, 1875, 284, 173)),
    "assets/ssrg/imported/presentation/Main_side_light_EM.png": ("ingame_6_etc_one", (0, 147, 255, 255)),
    "assets/ssrg/imported/presentation/Fever_L_Energy.png": ("ingame_6_etc_one", (0, 403, 43, 109)),
})
EXTRA.update({f"assets/ssrg/imported/presentation/Fever_bg_{i + 1}.png": ("ingame_1_object", (294 + 143 * i, 1968, 142, 80)) for i in range(4)})
EXTRA.update({f"assets/ssrg/imported/presentation/Fever_L_Fever_{i}.png": ("ingame_6_etc_one", (44 + 44 * i, 403, 43, 109)) for i in range(5)})


# ingame_5_hud sprites drawn at their own size by the SBTS HUD layout: the "S SCORE" caption and the divider
# beside the pause button.
NATIVE_HUD = {"text_score": (772, 232, 100, 32), "UI_score_line": (1016, 898, 2, 72)}
# The newer SBTS HUD (its gameplay screenshot) writes "SCORE" and the rave level in its font beside these icons.
HUD_ICONS = {"icon_score": (772, 232, 100, 32), "icon_rave": (766, 810, 228, 42), "icon_energy": (773, 982, 228, 42)}


def cut_hud(sheets):
    hud = sheets["ingame_5_hud"]
    table = json.loads((ROOT / "tools/sbts_hud_sprites.json").read_text())
    rects, mapping = table["rects"], table["map"]
    listed = []
    jobs = [(path, hud, rects[name]) for path, name in mapping.items()]
    jobs += [(path, sheets[sheet], box) for path, (sheet, box) in EXTRA.items()]
    for path, sheet, (x, y, w, h) in sorted(jobs, key=lambda job: job[0]):
        sprite = sheet.crop((x, y, x + w, y + h))
        built_in = Image.open(ROOT / path)
        if sprite.size != built_in.size:
            # Fit inside the SKD sprite's size, centred, keeping the SBTS proportions.
            scale = min(built_in.width / w, built_in.height / h)
            fitted = sprite.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)
            sprite = Image.new("RGBA", built_in.size, (0, 0, 0, 0))
            sprite.alpha_composite(fitted, ((built_in.width - fitted.width) // 2, (built_in.height - fitted.height) // 2))
        rel = path.removeprefix("assets/ssrg/imported/")
        target = OUT / "hud" / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        sprite.save(target)
        listed.append(rel)
    # SBTS's own HUD sprites at their own sizes, for its HUD layout (ssrg_score_hud.gd draw_sbts_hud).
    native = OUT / "hud_native"
    native.mkdir(parents=True, exist_ok=True)
    for name, (x, y, w, h) in NATIVE_HUD.items():
        hud.crop((x, y, x + w, y + h)).save(native / f"{name}.png")
    # The round icons alone (the first solid run of columns in each label), for labels written in SBTS's font.
    for name, (x, y, w, h) in HUD_ICONS.items():
        label = np.asarray(hud.crop((x, y, x + w, y + h)))
        solid = np.where(label[..., 3].max(axis=0) > 40)[0]
        start = solid[0]
        end = start
        while end + 1 < w and label[:, end + 1, 3].max() > 40:
            end += 1
        rows = np.where(label[:, start:end + 1, 3].max(axis=1) > 40)[0]
        Image.fromarray(label[rows[0]:rows[-1] + 1, start:end + 1]).save(native / f"{name}.png")
    lines = ["# Generated by tools/make_sbts_art.py: the SBTS skin's HUD art (SsrgGameArt.use_skin).",
             "# Each assets/ssrg/imported/<path> is swapped for assets/ssrg/sbts/hud/<path> during SBTS play.",
             'const BUILT_IN = "res://assets/ssrg/imported/"', 'const FOLDER = "res://assets/ssrg/sbts/hud/"', "const ART = ["]
    lines += ['\t"%s",' % rel for rel in listed] + ["]"]
    (ROOT / "scripts/ssrg_sbts_art.gd").write_text("\n".join(lines) + "\n", newline="\n")


if __name__ == "__main__":
    main()
