"""Measure road alignment from frames written by godot_tests/capture_road_alignment.gd.

Every element is isolated by differencing two frames that differ only in that element, so the
measurements are of what is actually drawn (after the shader projection), in screen pixels:
  note        line_L vs line_L_nonote       (and dNN_L vs dNN_L_nonote up the road)
  hit mark    line_L_nonote vs empty, in a window round the note
  bar         empty vs nobar
  rails       thin bright lines in the empty road, found outward from the outer lanes
Checks per look: notes on their hit marks, evenly spaced lanes, outer notes inside the rails with
equal margins, each lane at the same share of the road width at every depth, lane lines meeting
the rails' vanishing point, and the bar's place relative to the hit line.

Run:  python tools/verify_road_alignment.py   (after the capture). Exit code 1 on any failure.
Writes recordings/road_alignment/<look>_annotated.png and report.json.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..", "recordings", "road_alignment")

# Tolerances, in screen pixels at the capture's 1600x900 unless noted.
NOTE_RING_PX = 3.0        # note centre vs hit-mark centre
SPACING_PX = 2.0          # lane centres off an even spacing
MARGIN_SYM_PX = 4.0       # left vs right gap between the outer notes and the rails
REL_SHARE = 0.015         # a lane's share of the road width, line vs up the road (1.5%)
VANISH_SHARE = 0.02       # lane lines vs the rails' vanishing point, share of road width at the line


def load(look, name):
    return np.asarray(Image.open(os.path.join(ROOT, look, name + ".png")).convert("RGB"), dtype=np.float32) / 255.0


def diff(a, b):
    return np.abs(a - b).max(axis=2)


def centroid(weight, threshold):
    mask = weight > threshold
    if not mask.any():
        return None
    ys, xs = np.nonzero(mask)
    w = weight[mask]
    return {
        "x": float((xs * w).sum() / w.sum()),
        "y": float((ys * w).sum() / w.sum()),
        "left": int(xs.min()), "right": int(xs.max()), "top": int(ys.min()), "bottom": int(ys.max()),
        "pixels": int(mask.sum()),
    }


def luma(img):
    return img @ np.array([0.299, 0.587, 0.114], dtype=np.float32)


def highpass(row, radius=12):
    kernel = np.ones(2 * radius + 1, dtype=np.float32) / (2 * radius + 1)
    return row - np.convolve(row, kernel, mode="same")


def rail_edge(lum_row, start_x, step):
    """First thin bright line outward from start_x (step -1 left, +1 right); returns its inner edge x."""
    hp = highpass(lum_row)
    x = int(round(start_x))
    w = lum_row.shape[0]
    while 2 <= x < w - 2:
        if lum_row[x] > 0.22 and hp[x] > 0.05:
            return float(x)
        x += step
    return None


def fit_line(points):
    """x = a*y + b, robust: refit without points more than 5 px off (a stray glow past a faint rail)."""
    ys = np.array([p[0] for p in points], dtype=np.float64)
    xs = np.array([p[1] for p in points], dtype=np.float64)
    keep = np.ones(len(ys), dtype=bool)
    for _ in range(6):
        a, b = np.polyfit(ys[keep], xs[keep], 1)
        err = np.abs(xs - (a * ys + b))
        new = err < max(5.0, 3.0 * float(np.median(err[keep])))
        if (new == keep).all(): break
        keep = new
    resid = float(err[keep].max())
    return float(a), float(b), resid, int(keep.sum()), len(ys)


def analyse(look, meta):
    lanes = meta["lanes"]
    depths = meta.get("depths", [])
    empty = load(look, "empty")
    nobar = load(look, "nobar")
    report = {"look": look, "fail": []}

    # Notes and hit marks at the judgment line. Centres are geometric: the note's box, and the hit
    # mark's own edges measured along the note's centre row (left/right) and centre column
    # (top/bottom). A mark lying on the road is a slanted shape off-centre, so its box would mislead.
    line_notes, rings = [], []
    for lane in range(lanes):
        with_note = load(look, "line_%d" % lane)
        no_note = load(look, "line_%d_nonote" % lane)
        note = centroid(diff(with_note, no_note), 0.08)
        ring = None
        if note:
            note["cx"] = (note["left"] + note["right"]) / 2
            note["cy"] = (note["top"] + note["bottom"]) / 2
            w, h = note["right"] - note["left"], note["bottom"] - note["top"]
            y0, y1 = max(0, int(note["top"] - .6 * h)), min(empty.shape[0], int(note["bottom"] + .6 * h))
            x0, x1 = max(0, int(note["left"] - .25 * w)), min(empty.shape[1], int(note["right"] + .25 * w))
            m = diff(no_note, empty) > 0.03   # low enough that the mark's faint fill joins its outline

            def run_through(line, centre):
                """Ends of the mask run holding `centre`, bridging small gaps (the mark's thin outline
                and its fill), so a rail lighting up beside an outer lane is not counted."""
                idx = np.nonzero(line)[0]
                if not len(idx): return None
                groups, start = [], idx[0]
                for a_, b_ in zip(idx[:-1], idx[1:]):
                    if b_ - a_ > 6: groups.append((start, a_)); start = b_
                groups.append((start, idx[-1]))
                for g in groups:
                    if g[0] <= centre <= g[1]: return g          # a filled mark: one run across
                # An outline-only mark: the nearest edge on each side of the centre.
                left = [g for g in groups if g[1] < centre]
                right = [g for g in groups if g[0] > centre]
                if left and right: return (max(left, key=lambda g: g[1])[0], min(right, key=lambda g: g[0])[1])
                return None

            row = run_through(m[int(note["cy"]), x0:x1], note["cx"] - x0)
            col = run_through(m[y0:y1, int(note["cx"])], note["cy"] - y0)
            if row and col:
                ring = {"left": x0 + int(row[0]), "right": x0 + int(row[1]), "top": y0 + int(col[0]), "bottom": y0 + int(col[1])}
        line_notes.append(note)
        rings.append(ring)
    report["line"] = [{"lane": l, "note": n, "ring": r} for l, (n, r) in enumerate(zip(line_notes, rings))]

    offsets = []
    for lane, (n, r) in enumerate(zip(line_notes, rings)):
        if not n:
            report["fail"].append("lane %d: note not found at the line" % lane); continue
        if not r:
            report["fail"].append("lane %d: hit mark not found" % lane); continue
        dx = n["cx"] - (r["left"] + r["right"]) / 2
        dy = n["cy"] - (r["top"] + r["bottom"]) / 2
        r["gaps"] = [n["left"] - r["left"], r["right"] - n["right"], n["top"] - r["top"], r["bottom"] - n["bottom"]]
        offsets.append((lane, dx, dy))
        if abs(dx) > NOTE_RING_PX or abs(dy) > NOTE_RING_PX:
            report["fail"].append("lane %d: note off its hit mark by (%.1f, %.1f) px (gaps L/R/T/B %s)" % (lane, dx, dy, r["gaps"]))
    report["note_vs_ring_max"] = {
        "dx": max((abs(o[1]) for o in offsets), default=None),
        "dy": max((abs(o[2]) for o in offsets), default=None),
    }
    report["note_vs_ring"] = offsets

    # Even lane spacing at the line.
    xs = np.array([n["cx"] for n in line_notes if n], dtype=np.float64)
    ls = np.array([l for l, n in enumerate(line_notes) if n], dtype=np.float64)
    a, b = np.polyfit(ls, xs, 1)
    spacing_resid = float(np.abs(xs - (a * ls + b)).max())
    report["lane_step_px"] = float(a)
    report["spacing_resid_px"] = spacing_resid
    if spacing_resid > SPACING_PX:
        report["fail"].append("lanes unevenly spaced at the line: %.1f px off" % spacing_resid)
    line_y = float(np.mean([n["cy"] for n in line_notes if n]))
    report["hit_line_y"] = line_y

    # Notes up the road.
    up = {}
    for depth in depths:
        tag = "d%02d" % round(depth * 100)
        up[tag] = []
        for lane in range(lanes):
            n = centroid(diff(load(look, "%s_%d" % (tag, lane)), load(look, "%s_%d_nonote" % (tag, lane))), 0.08)
            up[tag].append(n)

    # Bar: where it was drawn.
    bar = centroid(diff(empty, nobar), 0.05)
    report["bar"] = bar
    # The frame lines of a painted bar: bright rows in the bar's middle columns.
    if bar:
        cx = int(round(xs.mean()))
        col = luma(empty)[bar["top"]:bar["bottom"] + 1, cx - 40:cx + 40].mean(axis=1)
        peaks = [i for i in range(1, len(col) - 1) if col[i] >= col[i - 1] and col[i] >= col[i + 1] and col[i] > col.mean() + 0.12]
        report["bar_bright_rows"] = [bar["top"] + p for p in peaks[:6]]

    # Rails: inner edges, fitted over the road between the upper notes and the bar.
    lum = luma(empty)
    far_y = min(n["y"] for tag in up for n in up[tag] if n) if up else line_y - 300
    bar_top = bar["top"] if bar else int(line_y) - 30
    y_from, y_to = int(far_y), int(bar_top) - 6
    # Lane 0 / 12 centre lines, from the line and the lowest depth, to start each search inside the road.
    tag0 = sorted(up)[0] if up else None

    def lane_x(lane, y):
        n = line_notes[lane]
        if tag0 and up[tag0][lane]:
            m = up[tag0][lane]
            return n["x"] + (m["x"] - n["x"]) * (y - n["y"]) / (m["y"] - n["y"])
        return n["x"]

    left_pts, right_pts = [], []
    for y in range(y_from, y_to, 4):
        lx = rail_edge(lum[y], lane_x(0, y), -1)
        rx = rail_edge(lum[y], lane_x(lanes - 1, y), +1)
        if lx is not None: left_pts.append((y, lx))
        if rx is not None: right_pts.append((y, rx))
    la, lb, lres, lkeep, ln = fit_line(left_pts)
    ra, rb, rres, rkeep, rn = fit_line(right_pts)
    report["rails"] = {"left": [la, lb, lres, lkeep, ln], "right": [ra, rb, rres, rkeep, rn], "rows": [y_from, y_to]}
    # The road must be mirror-symmetric about the middle lane: rails equally far from lane 6 at every row.
    mid_lane = lanes // 2
    sym = []
    for y in range(y_from, y_to, 20):
        lx, rx = la * y + lb, ra * y + rb
        sym.append(abs((lx + rx) / 2 - lane_x(mid_lane, y)))
    report["rail_centre_vs_mid_lane_px"] = max(sym)
    if max(sym) > MARGIN_SYM_PX:
        report["fail"].append("road not centred on the middle lane: %.1f px off" % max(sym))

    def rail_at(y):
        return la * y + lb, ra * y + rb

    # Outer notes inside the rails, equal margins (at the line and up the road).
    def margins(notes_row, y):
        lx, rx = rail_at(y)
        return notes_row[0]["left"] - lx, rx - notes_row[-1]["right"]

    lm, rm = margins(line_notes, line_y)
    report["margins_line"] = [lm, rm]
    if lm < 0 or rm < 0:
        report["fail"].append("outer notes cross the rails at the line (margins %.1f / %.1f px)" % (lm, rm))
    if abs(lm - rm) > MARGIN_SYM_PX:
        report["fail"].append("notes not centred between the rails at the line (margins %.1f / %.1f px)" % (lm, rm))

    # Each lane's share of the road width, at the line and up the road.
    def share(n):
        lx, rx = rail_at(n["y"])
        return (n["x"] - lx) / (rx - lx)

    line_share = [share(n) for n in line_notes]
    report["share_line"] = line_share
    for tag, notes in up.items():
        worst = 0.0
        for lane, n in enumerate(notes):
            if not n:
                report["fail"].append("%s lane %d: note not found" % (tag, lane)); continue
            worst = max(worst, abs(share(n) - line_share[lane]))
        report["share_drift_" + tag] = worst
        if worst > REL_SHARE:
            report["fail"].append("%s: lanes drift %.1f%% of the road width from their place at the line" % (tag, worst * 100))

    # Vanishing point: rails meet at y_v; every lane line should pass through it too.
    if abs(la - ra) > 1e-6:
        y_v = (rb - lb) / (la - ra)
        x_v = la * y_v + lb
        road_w = rail_at(line_y)[1] - rail_at(line_y)[0]
        worst = 0.0
        for lane in range(lanes):
            n = line_notes[lane]
            m = up[tag0][lane] if tag0 else None
            if not n or not m: continue
            x_at = n["x"] + (m["x"] - n["x"]) * (y_v - n["y"]) / (m["y"] - n["y"])
            worst = max(worst, abs(x_at - x_v))
        report["vanishing"] = {"x": x_v, "y": y_v, "lane_spread_px": worst, "share": worst / road_w}
        if worst / road_w > VANISH_SHARE:
            report["fail"].append("lane lines miss the rails' vanishing point by %.0f px (%.1f%% of road)" % (worst, 100 * worst / road_w))

    # Annotated picture.
    img = Image.open(os.path.join(ROOT, look, "empty.png")).convert("RGB")
    draw = ImageDraw.Draw(img)
    h = img.size[1]
    for (a_, b_) in [(la, lb), (ra, rb)]:
        y0 = report.get("vanishing", {}).get("y", 0)
        draw.line([(a_ * y0 + b_, y0), (a_ * h + b_, h)], fill=(0, 255, 255), width=1)
    if "vanishing" in report:
        v = report["vanishing"]
        for lane in range(lanes):
            n = line_notes[lane]
            if n: draw.line([(v["x"], v["y"]), (n["cx"], n["cy"])], fill=(255, 230, 0), width=1)
    for tag, notes in up.items():
        for n in notes:
            if n: draw.ellipse([n["x"] - 4, n["y"] - 4, n["x"] + 4, n["y"] + 4], outline=(255, 120, 0), width=2)
    for n, r in zip(line_notes, rings):
        if r:
            draw.rectangle([r["left"], r["top"], r["right"], r["bottom"]], outline=(0, 255, 80), width=1)
            rx, ry = (r["left"] + r["right"]) / 2, (r["top"] + r["bottom"]) / 2
            draw.ellipse([rx - 6, ry - 6, rx + 6, ry + 6], outline=(0, 255, 80), width=2)
        if n:
            draw.line([(n["cx"] - 7, n["cy"]), (n["cx"] + 7, n["cy"])], fill=(255, 40, 40), width=2)
            draw.line([(n["cx"], n["cy"] - 7), (n["cx"], n["cy"] + 7)], fill=(255, 40, 40), width=2)
    for row in report.get("bar_bright_rows", []):
        draw.line([(0, row), (40, row)], fill=(255, 0, 255), width=2)
    img.save(os.path.join(ROOT, look + "_annotated.png"))
    return report


def main():
    metas = json.load(open(os.path.join(ROOT, "meta.json")))
    reports = {}
    failed = False
    for look, meta in metas.items():
        r = analyse(look, meta)
        reports[look] = r
        nr = r["note_vs_ring_max"]
        print("== %s" % look)
        print("  note vs hit mark (max)  dx %.2f px, dy %.2f px" % (nr["dx"] or 0, nr["dy"] or 0))
        print("  lane step %.1f px, spacing off by %.2f px" % (r["lane_step_px"], r["spacing_resid_px"]))
        rl, rr = r["rails"]["left"], r["rails"]["right"]
        print("  rails fit residual L %.1f px (%d/%d rows) / R %.1f px (%d/%d rows); road centre vs middle lane %.1f px" % (rl[2], rl[3], rl[4], rr[2], rr[3], rr[4], r["rail_centre_vs_mid_lane_px"]))
        print("  outer-note margins to rails at the line  L %.1f / R %.1f px" % tuple(r["margins_line"]))
        for k in sorted(x for x in r if x.startswith("share_drift_")):
            print("  lane share drift %s: %.2f%% of road width" % (k[-3:], r[k] * 100))
        if "vanishing" in r:
            print("  lane lines vs vanishing point: %.1f px (%.2f%% of road)" % (r["vanishing"]["lane_spread_px"], r["vanishing"]["share"] * 100))
        if r.get("bar"):
            b = r["bar"]
            print("  hit line y %.1f; bar drawn y %d..%d; bright rows %s" % (r["hit_line_y"], b["top"], b["bottom"], r.get("bar_bright_rows")))
        for f in r["fail"]:
            print("  FAIL", f)
        failed = failed or bool(r["fail"])
    json.dump(reports, open(os.path.join(ROOT, "report.json"), "w"), indent=1)
    print("RESULT:", "FAIL" if failed else "PASS")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
