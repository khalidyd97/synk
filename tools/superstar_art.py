"""Read the Unity art inside a SuperStar app (.apk, split .apks, .xapk, or a folder of them).

Shared by tools/build_ssrg_art_sources.py (which records where each of SYNK's SSRG sprites came from in
SuperStar KANG DANIEL) and tools/make_game_pack.py (which pulls another game's versions of those sprites).
The app is only read as data: nothing in it is installed or run.

Needs: pip install UnityPy opencv-python-headless numpy pillow
"""
import io
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

UNITY_DATA = "assets/bin/Data/"


def _apk_blobs(path: Path):
    """Yields (name, zipfile) for every .apk inside the given app file or folder."""
    if path.is_dir():
        for apk in sorted(path.glob("*.apk")):
            yield apk.name, zipfile.ZipFile(apk)
        return
    outer = zipfile.ZipFile(path)
    inner = [n for n in outer.namelist() if n.lower().endswith(".apk")]
    if not inner:  # a plain .apk
        yield path.name, outer
        return
    for name in inner:  # .xapk / .apks bundle: the base and its splits
        yield name, zipfile.ZipFile(io.BytesIO(outer.read(name)))


class SuperStarArt:
    """Texture2D objects by name, decoded on first use."""

    def __init__(self, app_path):
        import UnityPy

        self.env = UnityPy.Environment()
        files = 0
        for _, apk in _apk_blobs(Path(app_path)):
            for name in apk.namelist():
                if name.startswith(UNITY_DATA) and not name.endswith("/"):
                    try:
                        self.env.load_file(apk.read(name), name=name)
                        files += 1
                    except Exception:
                        pass
        if files == 0:
            raise ValueError(f"No Unity game data in {app_path} (is it a SuperStar app?)")
        self.objects = {}
        for obj in self.env.objects:
            if obj.type.name == "Texture2D":
                try:
                    data = obj.read()
                except Exception:
                    continue
                # Keep the largest texture of a name (atlases sometimes have small duplicates).
                previous = self.objects.get(data.m_Name)
                if previous is None or data.m_Width * data.m_Height > previous[1]:
                    self.objects[data.m_Name] = (obj, data.m_Width * data.m_Height)
        self.cache = {}

    def names(self):
        return list(self.objects)

    def size(self, name):
        obj = self.objects[name][0].read()
        return obj.m_Width, obj.m_Height

    def image(self, name) -> Image.Image:
        if name not in self.cache:
            self.cache[name] = self.objects[name][0].read().image.convert("RGBA")
        return self.cache[name]


def premultiplied(image: Image.Image) -> np.ndarray:
    """RGB times alpha, as float32 (so fully transparent pixels compare equal whatever their colour)."""
    pixels = np.asarray(image.convert("RGBA"), dtype=np.float32)
    return pixels[:, :, :3] * (pixels[:, :, 3:4] / 255.0)


def difference(a: Image.Image, b: Image.Image) -> float:
    """Mean premultiplied difference per channel (0 = identical); inf when the sizes differ."""
    if a.size != b.size:
        return float("inf")
    return float(np.abs(premultiplied(a) - premultiplied(b)).mean())


def find_exact(sheet: Image.Image, piece: Image.Image):
    """Where piece sits in sheet: ((x, y), mean squared error per channel value)."""
    import cv2

    if piece.width > sheet.width or piece.height > sheet.height:
        return None, float("inf")
    result = cv2.matchTemplate(premultiplied(sheet), premultiplied(piece), cv2.TM_SQDIFF)
    low, _, at, _ = cv2.minMaxLoc(result)
    return at, low / (piece.width * piece.height * 3)


def find_shape(sheet: Image.Image, piece: Image.Image):
    """Where a piece of the same outline sits (alpha correlation): ((x, y), score 0..1)."""
    import cv2

    if piece.width > sheet.width or piece.height > sheet.height:
        return None, 0.0
    a = np.asarray(sheet.getchannel("A"), dtype=np.float32)
    b = np.asarray(piece.getchannel("A"), dtype=np.float32)
    if b.std() < 1e-3:
        return None, 0.0
    result = cv2.matchTemplate(a, b, cv2.TM_CCOEFF_NORMED)
    _, high, _, at = cv2.minMaxLoc(result)
    return at, float(high)


def alpha_overlap(a: Image.Image, b: Image.Image) -> float:
    """Intersection over union of the visible pixels of two same-size images."""
    x = np.asarray(a.getchannel("A")) > 24
    y = np.asarray(b.getchannel("A")) > 24
    union = np.logical_or(x, y).sum()
    return float(np.logical_and(x, y).sum() / union) if union else 1.0


def fit_canvas(image: Image.Image, size) -> Image.Image:
    """The image scaled to fit inside size (aspect kept) and centred on a transparent canvas of that size,
    so a sprite of a different size still drops into SYNK's layout."""
    if image.size == tuple(size):
        return image
    scale = min(size[0] / image.width, size[1] / image.height)
    scaled = image.resize((max(1, round(image.width * scale)), max(1, round(image.height * scale))), Image.LANCZOS)
    canvas = Image.new("RGBA", tuple(size), (0, 0, 0, 0))
    canvas.alpha_composite(scaled, ((size[0] - scaled.width) // 2, (size[1] - scaled.height) // 2))
    return canvas


def ui_colors(app_path):
    """Every Unity UI component's colour, by (scene file, object name), in order.

    uGUI Graphics store m_Color right after the MonoBehaviour header and m_Material; the header is read by
    hand because the shipped games strip the type trees. Rows whose colour is not four values in 0..1
    are skipped (other components), so only the order within one (file, object) pair is meaningful."""
    import struct
    import UnityPy

    env = UnityPy.Environment()
    for _, apk in _apk_blobs(Path(app_path)):
        for name in apk.namelist():
            if name.startswith(UNITY_DATA) and not name.endswith("/"):
                try:
                    env.load_file(apk.read(name), name=name)
                except Exception:
                    pass
    objects = {}
    for obj in env.objects:
        if obj.type.name == "GameObject":
            try:
                objects[(obj.assets_file.name, obj.path_id)] = obj.read().m_Name
            except Exception:
                pass
    rows = {}
    for obj in env.objects:
        if obj.type.name != "MonoBehaviour":
            continue
        try:
            raw = obj.get_raw_data()
        except Exception:
            continue
        if len(raw) < 64:
            continue
        file_id, path_id = struct.unpack_from("<iq", raw, 0)
        length = struct.unpack_from("<i", raw, 28)[0]
        if file_id != 0 or length < 0 or length > 200:
            continue
        offset = ((32 + length + 3) & ~3) + 12
        if offset + 16 > len(raw):
            continue
        color = struct.unpack_from("<4f", raw, offset)
        if not all(-0.001 <= c <= 1.001 for c in color):
            continue
        name = objects.get((obj.assets_file.name, path_id))
        if name:
            rows.setdefault((obj.assets_file.name, name), []).append(tuple(round(c, 4) for c in color))
    return rows


def theme_colors(source_rows, target_rows, wanted, prefer_file=None):
    """The target game's colour for each wanted source colour: where the source app uses that colour, the
    colour the target app uses on the same object (most common answer). wanted: {role: (r, g, b)} or
    {role: ((r, g, b), object name)} to ask only objects of that name.
    Objects in prefer_file (the scene SYNK's screen copies) are asked first; the whole app is the fallback."""
    from collections import Counter

    found = {}
    for role, spec in wanted.items():
        rgb, only = (spec[0], spec[1]) if isinstance(spec[0], (tuple, list)) else (spec, None)
        # A third item names an object that marks the scene to ask first (e.g. "BgOption", the top bar's).
        scene = scene_of(source_rows, spec[2]) if isinstance(spec[0], (tuple, list)) and len(spec) > 2 else prefer_file
        for scope in ([scene] if scene else []) + [None]:
            votes = _votes(source_rows, target_rows, rgb, scope, only)
            if votes:
                found[role] = list(votes.most_common(1)[0][0])
                break
    return found


def scene_of(rows, object_name):
    """The scene file holding an object of that name (the first one found), or None."""
    return next((file_name for (file_name, name) in rows if name == object_name), None)


def scene_with(rows, rgb):
    """The scene file whose objects use the given colour (the first one found), or None."""
    for (file_name, _), colors in rows.items():
        if any(all(abs(x - y) < 0.01 for x, y in zip(c[:3], rgb)) for c in colors):
            return file_name
    return None


def _votes(source_rows, target_rows, rgb, scope, only=None):
    from collections import Counter

    votes = Counter()
    for key, colors in source_rows.items():
        if (scope is not None and key[0] != scope) or (only is not None and key[1] != only):
            continue
        other = target_rows.get(key)
        if other is None or len(other) != len(colors):
            continue
        for a, b in zip(colors, other):
            if all(abs(x - y) < 0.01 for x, y in zip(a[:3], rgb)):
                votes[b] += 1
    return votes
