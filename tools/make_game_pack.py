"""Make one SYNK game pack from a SuperStar game: its songs, their details, its look and its icon.

Drop the game's folder (or its `files` folder and its app, .xapk / .apk / a folder of split .apks) on
make-game-pack.bat. The pack is a .zip in the import layout the app already reads, plus a _synk_pack folder:
  <Game>/seq/C_4|7|13.seq, <Game>/music/C.ogg, <Game>/cover/C.png, <Game>/background/C.png  the songs
  <Game>/emblem/G.png              each group's emblem, by the group code in details.csv
  _synk_pack/synk_game_pack.json   game name, videos, art and colours
  _synk_pack/details.csv           id, title, artist, album, group (decrypted from the game's tables)
  _synk_pack/icon.png              the app's icon (the game's tile)
  _synk_pack/select_*.ogv          the song list videos (video_easy/normal/hard.webm, as Theora)
  _synk_pack/art/N.png             the game's versions of SYNK's SuperStar sprites (tools/ssrg_art_sources.json)
In SYNK: Games > Add game > pick the pack: the game, its look and icon are set and its songs open for import.
A review sheet of the art (built-in | this game's) is saved beside the pack.

Usage:
    python tools/make_game_pack.py "E:/YG/YG" --name "SuperStar YG"
    python tools/make_game_pack.py "E:/YG/YG/files" "C:/Downloads/SUPERSTAR YG.xapk"
    python tools/make_game_pack.py "E:/YG/YG" --no-songs        (look only)

Needs: pip install UnityPy opencv-python-headless numpy pillow imageio-ffmpeg pycryptodome
The app is only read as data; nothing in it is installed or run.
"""
import argparse
import io
import json
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

FORMAT = 2
PACK = "_synk_pack/"
ROOT = Path(__file__).resolve().parent.parent
SOURCES = Path(__file__).parent / "ssrg_art_sources.json"
# The colours SYNK's SSRG screens took from SuperStar KANG DANIEL, by role: the pack carries the other game's
# colour for each (read from the same UI objects in its app).
THEME_ROLES = {
    "accent": (1.0, 0.145, 0.647),        # difficulty circles and titles, score and menu highlights
    "start_text": (0.443, 0.075, 0.413),  # the Start / Music Select captions
    "group_text": (0.38, 0.0, 0.349),     # the Groups button text
    "heart_on": ((1.0, 0.753, 0.937), "Heart"),  # a favourite's heart (the Heart object; Empty shares the colour)
    "info": (0.114, 0.0, 0.481),          # the song list's bottom info block
    # The top bar (TopView, in the scene holding its BgOption object):
    "panel": ((0.031, 0.035, 0.082), "BgOption", "BgOption"),     # the menu block and the menu's tiles
    "topbar": ((0.141, 0.0, 0.078), "Bg", "BgOption"),            # the top bar's background
    "topbar_left": ((0.0, 0.004, 0.059), "Info", "BgOption"),     # its darker left panel
    "menu_icon": ((1.0, 0.753, 0.937), "Minus", "BgOption"),      # the ≡ (set from the accent, see game_colors)
    "tile_a": ((0.149, 0.043, 0.141), "Box", "BgOption"),         # the menu's tiles, in two alternating shades
    "tile_b": ((0.074, 0.02, 0.071), "Box", "BgOption"),
}
# Roles SYNK draws white text on: a game colour for them must be dark enough.
BACKGROUND_ROLES = ("info", "panel", "topbar", "topbar_left", "tile_a", "tile_b")
# SYNK sprites drawn with SKD's tint baked in: recoloured with the game's colour for that role.
TINTED = {"res://assets/ssrg_ui/skd/menu_button.png": "menu_icon"}
# SKD textures some games dropped, and the texture those games use on the same UI objects instead
# (found by matching which sprite each app puts on the same object; SuperStar YG puts btnBg04 on the bg
# objects SKD gives btnBg05 / btnBg06_2, and its accent buttons use btnBg02 where SKD has btnBg08).
FALLBACKS = {
    "00_common_L_bottom_btnBg05": ["00_common_L_bottom_btnBg04"],
    "00_common_L_bottom_btnBg06_2": ["00_common_L_bottom_btnBg04"],
    "00_common_L_bottom_btnBg08": ["00_common_L_bottom_btnBg02"],
}
# Difficulty name in the game's files -> the pack's file name.
CLIPS = {"easy": "select_easy.ogv", "normal": "select_normal.ogv", "hard": "select_hard.ogv"}


# Some games keep the stage clips only under numbers in files/asiudgasg/soidhskd (video): 1 is the main
# lobby clip, 2 / 3 / 4 are easy / normal / hard (SuperStar YG has both, the same files by size).
NUMBERED = {"easy": "2", "normal": "3", "hard": "4"}


def find_clips(root: Path) -> dict:
    found = {}
    for level in CLIPS:
        matches = sorted(root.rglob(f"video_{level}.webm"))
        if matches:
            found[level] = matches[0]
    if not found:
        for folder in sorted(p for p in root.rglob("soidhskd*") if p.is_dir()):
            for level, number in NUMBERED.items():
                clip = folder / f"{number}.a.webm"
                if clip.exists() and level not in found:
                    found[level] = clip
    return found


def convert(ffmpeg: str, source: Path, target: Path) -> None:
    # No sound (the song list plays its own preview); quality 7 keeps each 12.6 s loop near 4 MB.
    command = [ffmpeg, "-v", "error", "-y", "-i", str(source), "-an", "-c:v", "libtheora", "-q:v", "7", "-g", "24", str(target)]
    subprocess.run(command, check=True)


def game_art(app_path: str, scratch: Path):
    """The game's own versions of SYNK's SuperStar sprites: {res path: (file name, image)} plus a review list."""
    sys.path.insert(0, str(Path(__file__).parent))
    from PIL import Image
    from superstar_art import SuperStarArt, alpha_overlap, difference, find_exact, find_shape, fit_canvas

    sources = json.loads(SOURCES.read_text())["sprites"]
    print(f"Reading {Path(app_path).name} ...")
    app = SuperStarArt(app_path)
    found, review, same, missing = {}, [], 0, 0
    absent = []  # sprites this game does not have: recoloured later, not left in SKD's pink
    for path, source in sorted(sources.items()):
        built_in_file = ROOT / path.replace("res://", "")
        if not built_in_file.exists():
            continue
        built_in = Image.open(built_in_file).convert("RGBA")
        version = None
        if "tex" in source:
            name = next((n for n in [source["tex"]] + FALLBACKS.get(source["tex"], []) if n in app.objects), None)
            if name is None:
                missing += 1
                absent.append(path)
                continue
            version = app.image(name)
        else:
            if source["atlas"] not in app.objects:
                missing += 1
                absent.append(path)
                continue
            sheet = app.image(source["atlas"])
            at, error = find_exact(sheet, built_in)
            if at is not None and error < 20.0:
                same += 1  # the same art, maybe moved within the sheet
                continue
            x, y, w, h = source["rect"]
            at, score = find_shape(sheet, built_in)
            spot = sheet.crop((x, y, x + w, y + h)) if x + w <= sheet.width and y + h <= sheet.height else None
            if at is not None and score >= 0.9:
                version = sheet.crop((at[0], at[1], at[0] + w, at[1] + h))
            elif spot is not None and alpha_overlap(spot, built_in) >= 0.5:
                version = spot  # redrawn in place (e.g. a different lettering)
            elif at is not None and score >= 0.8:
                version = sheet.crop((at[0], at[1], at[0] + w, at[1] + h))
            else:
                missing += 1
                absent.append(path)
                continue
        version = fit_canvas(version, built_in.size)
        if difference(version, built_in) < 3.0:
            same += 1
            continue
        name = f"art/{len(found)}.png"
        version.save(scratch / f"{len(found)}.png")
        found[path] = name
        review.append((path, built_in, version))
    print(f"Art: {len(found)} sprites differ from SYNK's, {same} are the same, {missing} not found in this app")
    return found, review, absent


def game_colors(app_path: str) -> dict:
    """The game's theme colours for THEME_ROLES, compared with SuperStar KANG DANIEL's (needs its app:
    D:/SKD/apk/com.dalcomsoft.kangdaniel/base.apk, or set SKD_APP to its path)."""
    import os

    sys.path.insert(0, str(Path(__file__).parent))
    from superstar_art import scene_with, theme_colors, ui_colors

    reference = os.environ.get("SKD_APP", "D:/SKD/apk/com.dalcomsoft.kangdaniel/base.apk")
    if not Path(reference).exists():
        print(f"Theme colours skipped: SuperStar KANG DANIEL's app not found at {reference} (set SKD_APP).")
        return {}
    print("Reading theme colours ...")
    def base(role):
        spec = THEME_ROLES[role]
        return spec[0] if isinstance(spec[0], (tuple, list)) else spec
    source = ui_colors(reference)
    # The song select scene: the one holding the bottom info block's colour (used nowhere else).
    colors = theme_colors(source, ui_colors(app_path), THEME_ROLES, scene_with(source, base("info")))
    changed = {role: rgba for role, rgba in colors.items() if any(abs(a - b) > 0.01 for a, b in zip(rgba[:3], base(role)))}
    # Some games colour these parts with their sprites and leave the tint white; SYNK draws white text on
    # its backgrounds and on the accent, so colours it cannot use are dropped (the built-in one stays).
    def light(rgba):
        return 0.2126 * rgba[0] + 0.7152 * rgba[1] + 0.0722 * rgba[2]
    for role in list(changed):
        rgba = changed[role]
        if role in BACKGROUND_ROLES and light(rgba) > 0.45:
            print(f"Theme colour {role} {tuple(round(v, 3) for v in rgba[:3])} is too light for a background; kept SYNK's")
            del changed[role]
        elif role in ("accent", "heart_on") and min(rgba[:3]) > 0.85:
            print(f"Theme colour {role} is near white; kept SYNK's")
            del changed[role]
    # The top bar's icon tint read from the apps is the same orange in every SuperStar game checked (YG, FNC,
    # P NATION, The SuperStar): it says nothing about the game. The ≡ takes the game's accent instead.
    changed.pop("menu_icon", None)
    if "accent" in changed:
        changed["menu_icon"] = changed["accent"]
    if ("tile_a" in changed) != ("tile_b" in changed):  # the menu tiles alternate: both or neither
        changed.pop("tile_a", None)
        changed.pop("tile_b", None)
    print("Theme colours: " + (", ".join(f"{role} {tuple(round(v, 3) for v in rgba)}" for role, rgba in changed.items()) or "same as SYNK's"))
    return changed


def main_color(image):
    """The image's strongest colour: the mean of its most saturated visible pixels (None if it is grey)."""
    import colorsys

    image = image.convert("RGBA").resize((64, 64))
    pixels = [p for p in image.getdata() if p[3] > 128]
    rated = sorted(((colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)[1] * (max(r, g, b) / 255), (r, g, b)) for r, g, b, a in pixels), reverse=True)
    top = [rgb for score, rgb in rated[: max(1, len(rated) // 5)] if score > 0.3]
    if not top:
        return None
    return tuple(sum(c[i] for c in top) / len(top) / 255 for i in range(3)) + (1.0,)


def recolored(image, rgba):
    """SKD's pink art in another colour: every coloured pixel takes the colour's hue; brightness, white and
    grey parts stay, so gradients and highlights keep their shape."""
    import colorsys
    from PIL import Image

    hue, saturation, _ = colorsys.rgb_to_hsv(*rgba[:3])
    out = Image.new("RGBA", image.size)
    pixels = []
    for r, g, b, a in image.convert("RGBA").getdata():
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        if s > 0.08:
            r, g, b = (round(c * 255) for c in colorsys.hsv_to_rgb(hue, s, v))
        pixels.append((r, g, b, a))
    out.putdata(pixels)
    return out


def pinkish(image) -> bool:
    """True when the sprite is coloured with SKD's pink/magenta (hue 280-350 degrees)."""
    import colorsys

    image = image.convert("RGBA").resize((48, 48))
    hsv = [colorsys.rgb_to_hsv(r / 255, g / 255, b / 255) for r, g, b, a in image.getdata() if a > 128]
    hues = [h for h, s, v in hsv if s > 0.15 and v > 0.15]
    return len(hues) > 20 and sum(1 for h in hues if 0.77 <= h <= 0.98) > len(hues) * 0.6


def tinted(path: Path, rgba):
    """The sprite's shape (alpha and brightness) in the given colour."""
    from PIL import Image

    image = Image.open(path).convert("RGBA")
    light = image.convert("L")
    top = max(1, max(light.getdata()))
    out = Image.new("RGBA", image.size)
    pixels = [(round(rgba[0] * 255 * v / top), round(rgba[1] * 255 * v / top), round(rgba[2] * 255 * v / top), a)
              for v, a in zip(light.getdata(), image.getchannel("A").getdata())]
    out.putdata(pixels)
    return out


def recolor_absent(art, review, absent, colors, scratch: Path) -> None:
    from PIL import Image

    # No readable accent (P NATION colours it with sprites): the game's own Start button says it.
    plate = art.get("res://assets/ssrg_ui/skd/start_plate.png")
    if "accent" not in colors and plate:
        accent = main_color(Image.open(scratch / plate))
        if accent:
            colors["accent"] = colors["menu_icon"] = accent
            print(f"Theme colour accent taken from the Start button: {tuple(round(v, 3) for v in accent)}")
    if "accent" not in colors:
        return
    colors.setdefault("heart_on", colors["accent"])  # a liked song's heart: the game's colour, not SKD's pink
    # Sprites the game does not have would stay in SKD's pink: they take the game's accent instead.
    for path in absent:
        built_in = Image.open(ROOT / path.replace("res://", "")).convert("RGBA")
        if not pinkish(built_in):
            continue
        file_name = f"art/{len(art)}.png"
        version = recolored(built_in, colors["accent"])
        version.save(scratch / file_name)
        art[path] = file_name
        review.append((path, built_in, version))
        print(f"Recoloured {path.replace('res://assets/', '')} (not in this game) with its accent")


def review_sheet(review, out: Path) -> None:
    from PIL import Image, ImageDraw

    if not review:
        return
    cell = 160
    rows = len(review)
    sheet = Image.new("RGBA", (cell * 2 + 360, rows * (cell + 8)), (38, 30, 48, 255))
    draw = ImageDraw.Draw(sheet)
    for index, (path, built_in, version) in enumerate(review):
        top = index * (cell + 8)
        for column, image in enumerate((built_in, version)):
            preview = image.copy()
            preview.thumbnail((cell, cell))
            sheet.alpha_composite(preview, (column * cell + (cell - preview.width) // 2, top + (cell - preview.height) // 2))
        draw.text((cell * 2 + 12, top + cell // 2 - 6), path.replace("res://assets/", ""), fill=(230, 220, 240, 255))
    sheet.save(out)


def find_inputs(sources):
    """(files folder, app path) from what was dropped: a game folder, its files folder and/or its app."""
    files = app = None
    queue = [Path(source) for source in sources]
    for path in list(queue):
        if path.is_dir():
            queue += [p for p in path.iterdir()]
    for path in queue:
        if not path.exists():
            continue
        if path.is_file() and path.suffix.lower() in (".xapk", ".apk", ".apks"):
            app = app or path
        elif path.is_dir() and any(p.suffix.lower() == ".apk" for p in path.glob("*.apk")):
            app = app or path
        elif path.is_dir() and (path.name.lower() == "files" or any(c.name.startswith("asiudgasg") for c in path.iterdir() if c.is_dir())):
            files = files or path
    return files, app


def main() -> int:
    parser = argparse.ArgumentParser(description="Make one SYNK game pack (.zip): songs, details, look and icon.")
    parser.add_argument("sources", nargs="+", help="the game's folder, or its files folder and its app (.xapk / .apk / folder of .apks)")
    parser.add_argument("--name", help="game name (default: the game's folder name)")
    parser.add_argument("--out", help="pack file to write (default: <name> game pack.zip beside the game)")
    parser.add_argument("--no-songs", action="store_true", help="only the look (videos, art, colours, icon)")
    args = parser.parse_args()
    files, app = find_inputs(args.sources)
    if files is None and app is None:
        print("Found neither the game's files folder nor its app (.xapk / .apk).")
        return 1
    print(f"Files folder: {files or '(none)'}\nApp: {app or '(none)'}")
    base = files.parent if files is not None else app.parent
    name = args.name or base.name
    out = Path(args.out) if args.out else base.parent / f"{name} game pack.zip"

    sys.path.insert(0, str(Path(__file__).parent))
    song_list = []
    if files is not None and not args.no_songs:
        from superstar_songs import songs

        song_list = songs(files, app)
        print(f"Songs: {len(song_list)} with music and charts" + ("" if not song_list or song_list[0].get("title") else " (no details)"))
    clips = find_clips(files) if files is not None else {}
    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        videos = {}
        if clips:
            import imageio_ffmpeg

            ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
            for level, source in clips.items():
                print(f"Converting {source.name} ...")
                convert(ffmpeg, source, scratch / CLIPS[level])
                videos[level] = CLIPS[level]
        art, review, colors, icon = ({}, [], {}, None)
        if app is not None:
            from superstar_songs import app_icon

            (scratch / "art").mkdir()
            art, review, absent = game_art(str(app), scratch / "art")
            colors = game_colors(str(app))
            recolor_absent(art, review, absent, colors, scratch)
            for path, role in TINTED.items():
                if role in colors:
                    from PIL import Image
                    file_name = f"art/{len(art)}.png"
                    built_in_file = ROOT / path.replace("res://", "")
                    version = tinted(built_in_file, colors[role])
                    version.save(scratch / file_name)
                    art[path] = file_name
                    review.append((path, Image.open(built_in_file).convert("RGBA"), version))
            icon = app_icon(app)
        if not (videos or art or song_list or icon):
            print("Nothing to pack.")
            return 1
        manifest = {"synk_game_pack": FORMAT, "game": name, "videos": videos, "art": art, "colors": colors,
                    "icon": "icon.png" if icon else "", "details": "details.csv" if song_list else "", "songs": len(song_list)}
        out.parent.mkdir(parents=True, exist_ok=True)
        # Stored, not deflated: Ogg, Theora and PNG are already compressed, and the phone unpacks faster.
        with zipfile.ZipFile(out, "w", zipfile.ZIP_STORED) as pack:
            pack.writestr(PACK + "synk_game_pack.json", json.dumps(manifest, indent=1, ensure_ascii=False))
            for file_name in videos.values():
                pack.write(scratch / file_name, PACK + file_name)
            for file_name in art.values():
                pack.write(scratch / file_name, PACK + file_name)
            if icon:
                pack.writestr(PACK + "icon.png", icon)
            if song_list:
                import csv as csv_module

                table = io.StringIO()
                writer = csv_module.writer(table)
                writer.writerow(["id", "title", "artist", "album", "group"])
                for song in song_list:
                    writer.writerow([song["code"], song.get("title", ""), song.get("artist", ""), song.get("album", ""), song.get("group", "")])
                pack.writestr(PACK + "details.csv", table.getvalue().encode("utf-8"))
                emblems = set()
                for index, song in enumerate(song_list):
                    group = str(song.get("group", ""))
                    if song.get("emblem") and group and group not in emblems:
                        pack.write(song["emblem"], f"{name}/emblem/{group}.png")
                        emblems.add(group)
                    code = song["code"]
                    for keys, chart in song["charts"].items():
                        pack.write(chart, f"{name}/seq/{code}_{keys}.seq")
                    pack.write(song["music"], f"{name}/music/{code}.ogg")
                    for kind in ("cover", "background"):
                        if song.get(kind):
                            pack.write(song[kind], f"{name}/{kind}/{code}.png")
                    if index % 50 == 0:
                        print(f"Packing songs {index}/{len(song_list)} ...")
    if review:
        sheet = out.with_name(out.stem + " - art review.png")
        review_sheet(review, sheet)
        print(f"Review sheet (built-in | {name}): {sheet}")
    groups = {str(s.get("group")) for s in song_list if s.get("group")}
    with_emblem = {str(s.get("group")) for s in song_list if s.get("group") and s.get("emblem")}
    if groups:
        print(f"Emblems: {len(with_emblem)} of {len(groups)} groups" + (f" (none for {', '.join(sorted(groups - with_emblem))})" if groups - with_emblem else ""))
    print(f"Wrote {out} ({out.stat().st_size / 1e6:.1f} MB): {len(song_list)} songs, {len(videos)} videos, {len(art)} sprites" + (", icon" if icon else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
