"""A SuperStar game's songs and their details, from its downloaded `files` folder and its app.

The song list (msd) and the text table (lcd) in files/.../sdisgkdc are encrypted:
    file = gzip( base64( AES-256-ECB / PKCS7 ( UTF-8 JSON ) ) )
with a 32-byte key kept in the game's own libssnative.so (D:/SKD/README.md, "Table encryption"). The key is
found by trying the printable 32-byte runs of that library on the song table, so nothing game-specific is
stored here. Details follow the tables: title = localeName, artist = localeDisplayGroupName,
album = albumName (Korean text, English when missing), group = groupData. Pictures (album cover, in-game
background) are found through the url table (url.bin), by exact size: see songs().

Needs: pip install pycryptodome
"""
import base64
import gzip
import io
import json
import re
import zipfile
from pathlib import Path

LANGUAGES = ("koKR", "enUS")
# Folder name prefixes inside files/asiudgasg (the extracted copies add " (label)" after them).
FOLDERS = {"seq": "aweid", "sound": "dslkjfsdalhh", "image": "asodhsg", "data": "sdisgkdc",
           "cover": "woeiurty", "background": "hcxjx", "emblem": "aweoijs"}


def child(folder: Path, prefix: str):
    """The subfolder whose name is prefix or starts with "prefix " (e.g. "aweid (seq)")."""
    if folder is None or not folder.is_dir():
        return None
    for entry in folder.iterdir():
        if entry.is_dir() and (entry.name == prefix or entry.name.startswith(prefix + " ")):
            return entry
    return None


def game_folder(files: Path):
    """files/asiudgasg (the game's downloads), from the files folder or anything above or inside it."""
    for candidate in [files, *files.glob("*"), *files.glob("*/*")]:
        if candidate.is_dir() and (candidate.name == "asiudgasg" or candidate.name.startswith("asiudgasg ")):
            return candidate
    return None


def _decrypt(data: bytes, key: bytes):
    from Crypto.Cipher import AES

    try:
        raw = AES.new(key, AES.MODE_ECB).decrypt(base64.b64decode(gzip.decompress(data)))
        text = raw[: -raw[-1]].decode("utf-8")
        return json.loads(text)
    except Exception:
        return None


def native_libraries(app_path: Path):
    """The bytes of every libssnative.so in the app (.apk, .xapk/.apks bundle, or folder of .apks)."""
    def scan(apk: zipfile.ZipFile):
        for name in apk.namelist():
            if name.endswith("libssnative.so"):
                yield apk.read(name)

    if app_path.is_dir():
        for apk in sorted(app_path.glob("*.apk")):
            yield from scan(zipfile.ZipFile(apk))
        return
    outer = zipfile.ZipFile(app_path)
    inner = [n for n in outer.namelist() if n.lower().endswith(".apk")]
    if not inner:
        yield from scan(outer)
    for name in inner:
        yield from scan(zipfile.ZipFile(io.BytesIO(outer.read(name))))


def table_key(app_path: Path, sample: bytes):
    """The table key: the 32-byte run of the app's libssnative.so that opens the song table."""
    for library in native_libraries(app_path):
        for match in re.finditer(rb"[\x21-\x7e]{32,}", library):
            run = match.group(0)
            for start in range(len(run) - 31):
                key = run[start:start + 32]
                if _decrypt(sample, key) is not None:
                    return key
    return None


def app_icon(app_path: Path):
    """The app's launcher icon as PNG bytes (an .xapk's icon.png, else the largest ic_launcher), or None."""
    def best(apk: zipfile.ZipFile):
        icons = [n for n in apk.namelist() if re.search(r"res/mipmap[^/]*/(ic_launcher|app_icon)[^/]*\.png$", n)]
        return max(icons, key=lambda n: apk.getinfo(n).file_size, default=None)

    if app_path.is_dir():
        for apk in sorted(app_path.glob("*.apk")):
            z = zipfile.ZipFile(apk)
            name = best(z)
            if name:
                return z.read(name)
        return None
    outer = zipfile.ZipFile(app_path)
    if "icon.png" in outer.namelist():
        return outer.read("icon.png")
    name = best(outer)
    return outer.read(name) if name else None


def songs(files: Path, app_path=None):
    """Every song with music and at least one chart: [{code, charts: {4|7|13: Path}, music, cover,
    background, title, artist, album, group, emblem}], details empty when the tables cannot be opened."""
    root = game_folder(files)
    if root is None:
        raise ValueError(f"No asiudgasg folder (the game's downloads) in {files}")
    seq_dir, sound_dir, image_dir = child(root, FOLDERS["seq"]), child(root, FOLDERS["sound"]), child(root, FOLDERS["image"])
    cover_dir, background_dir = child(image_dir, FOLDERS["cover"]), child(image_dir, FOLDERS["background"])
    emblem_dir = child(image_dir, FOLDERS["emblem"])
    data_dir = child(root, FOLDERS["data"])

    details = {}
    picture_refs = {}  # song code -> {"cover": url row, "background": url row}
    emblem_refs = {}  # group code -> url row of its emblem (grd.bin's emblemImage)
    if data_dir is not None and app_path is not None:
        song_table = (data_dir / "msd.bin").read_bytes() if (data_dir / "msd.bin").exists() else None
        key = table_key(Path(app_path), song_table) if song_table else None
        if key is None:
            print("Song details skipped: the app's table key was not found.")
        else:
            music = _decrypt(song_table, key)
            text = {row["code"]: row for row in _decrypt((data_dir / "lcd.bin").read_bytes(), key) or []}

            def word(code):
                row = text.get(int(code)) if str(code).lstrip("-").isdigit() else None
                return next((row.get(language) for language in LANGUAGES if row and row.get(language)), "")

            for row in music or []:
                details[str(row["code"])] = {"title": word(row.get("localeName")), "artist": word(row.get("localeDisplayGroupName")),
                                             "album": word(row.get("albumName")), "group": str(row.get("groupData", ""))}
            # The song table names its pictures by web address (most games) or by the url table's code (The
            # SuperStar); the url table gives each one's exact size, which tells the right file apart.
            urls = _decrypt((data_dir / "url.bin").read_bytes(), key) if (data_dir / "url.bin").exists() else None
            by_address = {str(u.get("url", "")).split("?")[0]: u for u in urls or []}
            by_code = {u.get("code"): u for u in urls or []}

            def entry(ref):
                if isinstance(ref, int):
                    return by_code.get(ref)
                return by_address.get(str(ref or "").split("?")[0])

            for row in music or []:
                picture_refs[str(row["code"])] = {"cover": entry(row.get("album")), "background": entry(row.get("image"))}
            groups = _decrypt((data_dir / "grd.bin").read_bytes(), key) if (data_dir / "grd.bin").exists() else None
            for row in groups or []:
                emblem_refs[str(row.get("code"))] = entry(row.get("emblemImage"))

    def own_file(folder, code):
        if folder is None:
            return None
        for name in (f"{code}.i.bytes.png", f"{code}.i.bytes", f"{code}.png"):
            if (folder / name).exists():
                return folder / name
        return None

    # A picture is downloaded once, under the code of the first song that uses it: songs sharing an album or
    # background have no file of their own. With the url table, each song's picture is the file of the same
    # exact size: its own number first, then the number of a song using the same picture.
    sharing = {}
    for code, refs in picture_refs.items():
        for kind, ref in refs.items():
            if ref:
                sharing.setdefault((kind, ref.get("code")), []).append(code)

    def image(folder, code, kind):
        ref = picture_refs.get(code, {}).get(kind)
        if ref is None or folder is None:
            return own_file(folder, code) if not picture_refs else None
        size = ref.get("size")
        for other in [code] + sharing.get((kind, ref.get("code")), []):
            candidate = own_file(folder, other)
            if candidate is not None and candidate.stat().st_size == size:
                return candidate
        return None

    # Emblems are saved under a group's code; event and sub-groups reuse another group's emblem (the same
    # address in grd.bin), found as the file of the exact size the url table gives.
    emblem_sharing = {}
    for group, ref in emblem_refs.items():
        if ref:
            emblem_sharing.setdefault(ref.get("code"), []).append(group)

    def emblem(group):
        if not group or emblem_dir is None:
            return None
        ref = emblem_refs.get(group)
        if ref is None:
            return own_file(emblem_dir, group)
        for other in [group] + emblem_sharing.get(ref.get("code"), []):
            candidate = own_file(emblem_dir, other)
            if candidate is not None and candidate.stat().st_size == ref.get("size"):
                return candidate
        return own_file(emblem_dir, group)

    found = []
    for sound in sorted(sound_dir.iterdir()) if sound_dir else []:
        match = re.fullmatch(r"(\d+)\.a\.bytes(\.ogg)?", sound.name)
        if not match:
            continue
        code = match.group(1)
        charts = {keys: seq_dir / f"{code}_{keys}.seq" for keys in (4, 7, 13) if seq_dir and (seq_dir / f"{code}_{keys}.seq").exists()}
        if not charts:
            continue
        found.append({"code": code, "charts": charts, "music": sound, "cover": image(cover_dir, code, "cover"),
                      "background": image(background_dir, code, "background"), **details.get(code, {})})
        found[-1]["emblem"] = emblem(found[-1].get("group", ""))
    return found
