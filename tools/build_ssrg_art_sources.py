"""Record where each of SYNK's SSRG sprites came from in SuperStar KANG DANIEL (run once; output is committed).

Writes tools/ssrg_art_sources.json: for every PNG under assets/ssrg and assets/ssrg_ui/skd, either
  {"tex": "<Texture2D name>"}                                   the whole texture, or
  {"atlas": "<sheet name>", "rect": [x, y, w, h]}               a piece cut from an atlas sheet.
Sprites SYNK drew itself (no match) are left out. make_game_pack.py --app uses this map to find another
SuperStar game's version of each sprite.

Usage: python tools/build_ssrg_art_sources.py D:/SKD/apk/com.dalcomsoft.kangdaniel/base.apk
"""
import hashlib
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from superstar_art import SuperStarArt, difference, find_exact  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FOLDERS = ["assets/ssrg", "assets/ssrg_ui/skd"]
OUT = Path(__file__).parent / "ssrg_art_sources.json"
SHEET_AREA = 256 * 256


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    art = SuperStarArt(sys.argv[1])
    files = sorted(p for folder in FOLDERS for p in (ROOT / folder).rglob("*.png"))
    by_size = {}
    for name in art.names():
        by_size.setdefault(art.size(name), []).append(name)
    sheets = [n for n in art.names() if art.size(n)[0] * art.size(n)[1] >= SHEET_AREA]
    sources, missing = {}, []
    for index, path in enumerate(files):
        rel = path.relative_to(ROOT).as_posix()
        piece = Image.open(path).convert("RGBA")
        found = None
        for name in by_size.get(piece.size, []):
            if difference(art.image(name), piece) < 2.0:
                found = {"tex": name}
                break
        if found is None and piece.width >= 4 and piece.height >= 4:
            best = None
            for name in sheets:
                at, error = find_exact(art.image(name), piece)
                if at is not None and (best is None or error < best[0]):
                    best = (error, name, at)
            if best and best[0] < 20.0:
                found = {"atlas": best[1], "rect": [best[2][0], best[2][1], piece.width, piece.height]}
        if found:
            sources["res://" + rel] = found
        else:
            missing.append(rel)
        if index % 25 == 0:
            print(f"{index}/{len(files)}  matched {len(sources)}")
    OUT.write_text(json.dumps({"source_app": Path(sys.argv[1]).name, "sprites": sources}, indent=1, sort_keys=True))
    print(f"Wrote {OUT}: {len(sources)} sprites traced, {len(missing)} drawn by SYNK or not found")
    return 0


if __name__ == "__main__":
    sys.exit(main())
