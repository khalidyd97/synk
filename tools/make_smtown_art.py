"""Cut the SMTOWN skin's art: SuperStar SMTOWN's version of every SKD stage sprite SYNK draws in SSRG play.

SuperStar SMTOWN (3.33.1) is built on the same engine as SKD and names its in-game sprites as SKD does
(na1..6, nb1..6, nc1..6, ns11.., Main_Floor_2, Main_black BG3, note_guide 01, Main_side light_*, Effect_A_01..,
s0..9, ...), at the same sizes. So the SMTOWN skin is SYNK's SKD stage with each sprite's pixels swapped for
SMTOWN's (SsrgGameArt.use_skin("smtown")). Slides wear the gold hold gem, as in SKD.

Unlike SKD/PLEDIS (1.x), this modern build renders its gameplay score/combo/judgement HUD with TextMeshPro
fonts, not sprite digits, so it ships no UI_score_*/good_*/perfect_*/super_* art. Those slots are simply not
found and are left as the Current (SKD) HUD, exactly as the Old (STAYC) skin borrows another skin's HUD.

Source: the game's Unity data. The gameplay atlases and loose note textures ship built-in inside
base_assets.apk (assets/bin/Data, split into 1 MB parts and reassembled). Pass the reassembled Unity data
folder (the one UnityPy.load can read):

    python tools/make_smtown_art.py <folder with reassembled assets/bin/Data>

Writes assets/ssrg/smtown/: art/<path> for every assets/ssrg/imported/<path> it has a sprite for (fitted to
that sprite's size) and scripts/ssrg_smtown_art.gd listing them.
"""
import re
import shutil
import sys
from pathlib import Path

import numpy as np
import UnityPy
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BUILT_IN = ROOT / "assets/ssrg/imported"
OUT = ROOT / "assets/ssrg/smtown"
# The top HUD (score/combo/rave gauge) wears PLEDIS's design: SMTOWN 3.33.1 draws its own HUD with fonts, so
# every HUD slot SMTOWN has no sprite for is filled from PLEDIS's art, as the Old skin borrows PLEDIS's HUD.
PLEDIS_ART = ROOT / "assets/ssrg/pledis/art"

# SYNK file name -> SMTOWN sprite name, where they differ. (Spaces/hyphens normalise in key(), so
# "Main black BG3" etc. match without an entry here.)
RENAMED = {
    "rail_original": "Main_Floor_2",
    "guide_original": "note_guide 01",
    "beam_original": "press line_6",
    # SMTOWN's own judgement words (white; SYNK tints them). The super PERFECT keeps SMTOWN's Text_perpect_super.
    "Text_perpect": "img_result_text_pf",
    "Text_good": "img_result_text_gd",
    "Text_miss": "img_result_text_ms",
}

# Slots left as the built-in SKD art even though SMTOWN has them: the judgment bar stays SKD's gold bar.
EXCLUDE_STEMS = {"judgment_Main_black_BG3", "Main_black BG3"}

# SMTOWN's HUD sits on a near-black backdrop (its gameplay screenshot): the score panel, the rave gauge
# frame and the pause box borrowed from PLEDIS are darkened to near-black, their bright edges kept, like the
# Old skin darkens PLEDIS's panels.
DARK_PANELS = {"hud/UI_max_combo.png", "hud/Fever_G_BG.png", "presentation/UI_pause.png"}
PANEL_DARKNESS = 0.2


def darken_panel(src, dst):
    img = Image.open(src).convert("RGBA")
    arr = np.asarray(img).astype(np.float32)
    rgb = arr[:, :, :3]
    # Keep fully transparent pixels and near-white edges; darken the coloured fill.
    mask = (arr[:, :, 3] > 0) & (rgb.min(axis=2) <= 0.75 * 255)
    rgb[mask] *= PANEL_DARKNESS
    Image.fromarray(arr.clip(0, 255).astype(np.uint8), "RGBA").save(dst)


# SMTOWN's rave gauge is purple with a blue leading section (its screenshot), where PLEDIS's borrowed plasma is
# pink. Recolour each plasma frame to a target hue, keeping every pixel's brightness and saturation so the white
# electric streaks and the soft edges stay white: the lower phases and the back fill go purple, the top phase and
# the fill-head tails go blue.
import colorsys  # noqa: E402

# SMTOWN's exact rave-gauge tier hues, sampled from ingame_5_hud's fill bands (#ac53ed / #248fdb).
GAUGE_PURPLE = colorsys.hsv_to_rgb(275 / 360.0, 1.0, 1.0)
GAUGE_BLUE = colorsys.hsv_to_rgb(205 / 360.0, 1.0, 1.0)


def gauge_hue_rgb(rel):
    if not rel.startswith("presentation/"):
        return None
    name = rel.split("/")[-1]
    if name.startswith("Fever_G_Fever_4") or name.startswith("Fever_L_"):
        return GAUGE_BLUE
    if name.startswith("Fever_G_Fever_") or name in ("Fever_G_Energy.png",):
        return GAUGE_PURPLE
    return None


def recolor(src, dst, hue_rgb):
    img = Image.open(src).convert("RGBA")
    arr = np.asarray(img).astype(np.float32) / 255.0
    rgb = arr[:, :, :3]
    v = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    s = np.where(v > 0, (v - mn) / np.where(v > 0, v, 1.0), 0.0)
    base = np.array(hue_rgb, dtype=np.float32)
    # HSV->RGB at the target hue, keeping this pixel's own s and v: white (s~0) stays white.
    out = (v[:, :, None] * ((1.0 - s[:, :, None]) + s[:, :, None] * base[None, None, :]))
    arr[:, :, :3] = out
    Image.fromarray((arr * 255.0).clip(0, 255).astype(np.uint8), "RGBA").save(dst)


def key(name):
    return re.sub(r"[ \-]", "_", name).lower()


def main():
    data = sys.argv[1]
    env = UnityPy.load(data)
    # key -> list of candidates {kind, obj, w, h}; textures preferred, then closest size.
    index = {}
    for obj in env.objects:
        if obj.type.name not in ("Texture2D", "Sprite"):
            continue
        try:
            d = obj.read()
            name = d.m_Name
            if not name:
                continue
            if obj.type.name == "Texture2D":
                w, h = int(d.m_Width), int(d.m_Height)
            else:
                rect = d.m_Rect
                w, h = int(round(rect.width)), int(round(rect.height))
            index.setdefault(key(name), []).append({"kind": obj.type.name, "obj": obj, "w": w, "h": h})
        except Exception:
            pass

    def pick(cands, target):
        tw, th = target
        # Texture2D first (native, unpacked), then the candidate whose size is closest to the slot.
        return sorted(cands, key=lambda c: (0 if c["kind"] == "Texture2D" else 1,
                                            abs(c["w"] - tw) + abs(c["h"] - th)))[0]

    for stale in OUT.rglob("*.png"):
        stale.unlink()
    listed = []
    missing = []
    for path in sorted(BUILT_IN.rglob("*.png")):
        rel = path.relative_to(BUILT_IN).as_posix()
        if path.stem in EXCLUDE_STEMS:
            missing.append(rel)
            continue
        name = RENAMED.get(path.stem, path.stem)
        cands = index.get(key(name))
        built_in = Image.open(path)
        if not cands:
            missing.append(rel)
            continue
        chosen = pick(cands, built_in.size)
        sprite = chosen["obj"].read().image.convert("RGBA")
        if sprite.size != built_in.size:
            scale = min(built_in.width / sprite.width, built_in.height / sprite.height)
            fitted = sprite.resize((max(1, round(sprite.width * scale)), max(1, round(sprite.height * scale))), Image.LANCZOS)
            sprite = Image.new("RGBA", built_in.size, (0, 0, 0, 0))
            sprite.alpha_composite(fitted, ((built_in.width - fitted.width) // 2, (built_in.height - fitted.height) // 2))
        target = OUT / "art" / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        sprite.save(target)
        listed.append(rel)

    # The HUD (and any stage slot SMTOWN lacks) wears PLEDIS's art: copy each PLEDIS sprite SMTOWN did not fill,
    # except the judgment bar (kept as SKD's gold bar).
    own = set(listed)
    borrowed = 0
    for path in sorted(PLEDIS_ART.rglob("*.png")):
        rel = path.relative_to(PLEDIS_ART).as_posix()
        if rel in own or path.stem in EXCLUDE_STEMS:
            continue
        target = OUT / "art" / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        gauge_rgb = gauge_hue_rgb(rel)
        if rel in DARK_PANELS:
            darken_panel(path, target)
        elif gauge_rgb is not None:
            recolor(path, target, gauge_rgb)
        else:
            shutil.copyfile(path, target)
        listed.append(rel)
        borrowed += 1
    listed.sort()

    lines = ['# Generated by tools/make_smtown_art.py: the SMTOWN skin\'s art (SsrgGameArt.use_skin("smtown")).',
             "# Each assets/ssrg/imported/<path> is swapped for assets/ssrg/smtown/art/<path> during SMTOWN play.",
             "# SMTOWN's own stage, notes and effects; its top HUD (score/combo/rave gauge) wears PLEDIS's design",
             "# (SMTOWN 3.33.1 draws its HUD with fonts); the judgment bar stays SKD's gold bar.",
             'const BUILT_IN = "res://assets/ssrg/imported/"', 'const FOLDER = "res://assets/ssrg/smtown/art/"', "const ART = ["]
    lines += ['\t"%s",' % rel for rel in listed] + ["]"]
    (ROOT / "scripts/ssrg_smtown_art.gd").write_text("\n".join(lines) + "\n", newline="\n")
    print(f"wrote {OUT}: {len(listed)} sprites ({borrowed} HUD sprites borrowed from PLEDIS)")


if __name__ == "__main__":
    main()
