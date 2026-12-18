"""Build the Horizon road's inlay judgment bar (assets/synk_mode/horizon_bar/) from three flat,
top-down source images of the same framing: the bar's art (RGBA), its rim mask (white = rim) and
its height map (rim high, panel low).

  bar_albedo.png  the art, cropped to the bar
  bar_maps.png    red = rim mask, green = height (synk_horizon_floor.gdshader lights the bar from them)

The bar keeps only its top and bottom rims: at each end the side rim and its rounded corners are
replaced by the straight section just inside them, so the rims run straight to the road's edges and
the road's own edge lines close the bar there.

Run: python tools/make_horizon_bar.py <art> <rim mask> <height map>
"""
import os
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "synk_mode", "horizon_bar")
ROWS = (254, 410)   # the bar's rows in the sources, with a little room for its antialiased edges
END = 24            # the side rim and its corner curve run this far in from each end


def drop_side_rims(img):
    """Replace END columns at each end with the straight section just inside them."""
    a = np.array(img)
    w = a.shape[1]
    a[:, :END] = a[:, END:2 * END]
    a[:, w - END:] = a[:, w - 2 * END:w - END]
    return Image.fromarray(a)


def main(art_path, rim_path, height_path):
    top, bottom = ROWS
    art = Image.open(art_path).convert("RGBA")
    width = art.size[0]
    art = art.crop((0, top, width, bottom))
    rim = np.asarray(Image.open(rim_path).convert("L").crop((0, top, width, bottom)))
    height = np.asarray(Image.open(height_path).convert("L").crop((0, top, width, bottom)))
    maps = np.zeros((bottom - top, width, 4), np.uint8)
    maps[..., 0] = rim
    maps[..., 1] = height
    maps[..., 3] = 255
    os.makedirs(OUT, exist_ok=True)
    drop_side_rims(art).save(os.path.join(OUT, "bar_albedo.png"))
    drop_side_rims(Image.fromarray(maps, "RGBA")).save(os.path.join(OUT, "bar_maps.png"))
    print("bar", width, "x", bottom - top)


if __name__ == "__main__":
    main(*sys.argv[1:4])
