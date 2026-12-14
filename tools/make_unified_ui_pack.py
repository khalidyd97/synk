"""Make a SYNK unified UI pack (.zip) from a folder of sprites (docs/unified-ui-chatgpt-prompt.md).

Every SSRG game shows this one look when Settings > Unified UI is on. The folder holds the 37 PNGs named
as in the prompt (start_plate.png, Fever_T_Fever_4.png, ...); each is scaled to the size of the sprite it
replaces. Missing files keep SYNK's built-in sprite. An optional colors.json in the folder sets the theme
colours ({"accent": "#B44CFF", ...}); otherwise the prompt's palette is used.

    python tools/make_unified_ui_pack.py "C:/path/to/sprites" [--out "SYNK unified UI pack.zip"]
"""

import argparse
import io
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = "SYNK Unified UI"  # SsrgGameArt.UNIFIED_ID
PACK = "_synk_pack/"
SPRITES = [
    "ssrg_ui/skd/topbar_bg.png", "ssrg_ui/skd/start_plate.png", "ssrg_ui/skd/info_block.png",
    "ssrg_ui/skd/group_button.png", "ssrg_ui/skd/sort_button.png", "ssrg_ui/skd/score_strip.png",
    "ssrg_ui/skd/group_card.png", "ssrg_ui/skd/card_frame_selected.png", "ssrg_ui/skd/detail_button.png",
    "ssrg_ui/skd/menu_button.png", "ssrg_ui/skd/record_world.png", "ssrg_ui/skd/record_my.png",
    "ssrg/imported/flow/pause_popup.png", "ssrg/imported/flow/popup_win_bg.png", "ssrg/imported/flow/text_pause.png",
    "ssrg/imported/flow/blue_btn_bg.png", "ssrg/imported/flow/bottom_btn_bg01.png",
    "ssrg/imported/flow/bottom_btn_bg02.png", "ssrg/imported/flow/pause_button_1.png",
    "ssrg/imported/hud/text_score.png", "ssrg/imported/hud/rave_bonus_x2.png", "ssrg/imported/hud/rave_bonus_x3.png",
    "ssrg/imported/hud/rave_bonus_x4.png", "ssrg/imported/presentation/ui_rave_T.png",
    "ssrg/imported/presentation/ui_mission.png", "ssrg/imported/presentation/Fever_T_Energy.png",
    "ssrg/imported/presentation/Fever_T_Fever_1.png", "ssrg/imported/presentation/Fever_T_Fever_2.png",
    "ssrg/imported/presentation/Fever_T_Fever_3.png", "ssrg/imported/presentation/Fever_T_Fever_4.png",
    "ssrg/imported/result/stage_cleared.png", "ssrg/imported/result/note_title.png",
    "ssrg/imported/result/text_superpf.png", "ssrg/imported/result/text_pf.png", "ssrg/imported/result/text_gd.png",
    "ssrg/imported/result/text_ms.png", "ssrg/imported/result/btn_bg06.png",
]
# The prompt's palette as theme colours (roles as in make_game_pack.THEME_ROLES).
COLORS = {"accent": "#B44CFF", "heart_on": "#FF4FA3", "menu_icon": "#B44CFF", "start_text": "#FFFFFF",
          "group_text": "#FFFFFF", "topbar": "#14121F", "topbar_left": "#14121F", "panel": "#1E1B2E", "info": "#14121F"}
TINTED = {"ssrg_ui/skd/menu_button.png": "menu_icon"}  # drawn white, shown in the theme colour


def rgba(value: str):
    value = value.lstrip("#")
    parts = [int(value[i:i + 2], 16) / 255 for i in range(0, len(value), 2)]
    return [round(v, 4) for v in parts] + ([1.0] if len(parts) == 3 else [])


def main() -> int:
    from PIL import Image

    parser = argparse.ArgumentParser(description="Make a SYNK unified UI pack from a folder of sprites.")
    parser.add_argument("folder", help="folder with the PNGs named as in docs/unified-ui-chatgpt-prompt.md")
    parser.add_argument("--out", help="pack to write (default: SYNK unified UI pack.zip beside the folder)")
    args = parser.parse_args()
    folder = Path(args.folder)
    out = Path(args.out) if args.out else folder.parent / "SYNK unified UI pack.zip"
    colors = dict(COLORS)
    if (folder / "colors.json").exists():
        colors.update(json.loads((folder / "colors.json").read_text(encoding="utf-8")))
    theme = {role: rgba(value) for role, value in colors.items()}
    files = {p.name.lower(): p for p in folder.glob("*.png")}
    art, images, missing = {}, {}, []
    for sprite in SPRITES:
        name = Path(sprite).name
        source = files.get(name.lower())
        if source is None:
            missing.append(name)
            continue
        built_in = Image.open(ROOT / "assets" / sprite)
        image = Image.open(source).convert("RGBA")
        if image.getextrema()[3][0] == 255:
            print(f"Note: {name} has no see-through pixels (fine for a solid panel; wrong if ChatGPT drew a checkerboard)")
        ratio = (image.width / image.height) / (built_in.width / built_in.height)
        if abs(ratio - 1) > 0.08:
            print(f"Warning: {name} is {image.width}x{image.height}; expected the shape of {built_in.width}x{built_in.height} (it will be stretched)")
        image = image.resize(built_in.size, Image.LANCZOS)
        if sprite in TINTED and TINTED[sprite] in theme:
            r, g, b, _ = theme[TINTED[sprite]]
            light = image.convert("L")
            top = max(1, max(light.getdata()))
            image.putdata([(round(r * 255 * v / top), round(g * 255 * v / top), round(b * 255 * v / top), a)
                           for v, a in zip(light.getdata(), image.getchannel("A").getdata())])
        file_name = f"art/{len(art)}.png"
        buffer = io.BytesIO()
        image.save(buffer, "PNG")
        images[file_name] = buffer.getvalue()
        art["res://assets/" + sprite] = file_name
    if not art:
        print("No sprites found: name the PNGs as in docs/unified-ui-chatgpt-prompt.md.")
        return 1
    manifest = {"synk_game_pack": 2, "game": GAME, "unified_ui": True, "videos": {}, "art": art,
                "colors": theme, "icon": "", "details": "", "songs": 0}
    with zipfile.ZipFile(out, "w", zipfile.ZIP_STORED) as pack:
        pack.writestr(PACK + "synk_game_pack.json", json.dumps(manifest, indent=1))
        for file_name, data in images.items():
            pack.writestr(PACK + file_name, data)
    print(f"Wrote {out}: {len(art)} of {len(SPRITES)} sprites" + (f"; built-in kept for: {', '.join(missing)}" if missing else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
