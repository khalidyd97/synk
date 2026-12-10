# Vinyl mode: ChatGPT prompts for the wooden record player

Art for SYNK's Vinyl mode, made as flat, top-down pieces that the game lays onto the stage at
the highway's own angle, so everything lines up with the lanes.

**How to use:** paste the shared style first in the ChatGPT chat, then send each asset prompt
as its own message. Save each image with the file name given and put it in
`assets/vinyl_mode/`.

---

## Shared style (paste once, first)

```
I'm making art for a rhythm game. Every image in this chat belongs to one set: a premium hi-fi record player made of oiled American walnut with brushed aluminium parts, from a 1970s Scandinavian design studio. Lighting is one warm lamp from the upper left, soft and low-contrast, with no harsh shine. The look is real product photography: rich but dark, warm amber highlights, deep shadows. No text, logos, brand names, people or hands. Draw each image exactly straight down from above (top-down, flat, no perspective) so it can be laid onto a 3D surface later.
```

---

## 1. Walnut deck

The wood the record sits on.

**File:** `wood_walnut.png` (2048 × 2048 px)

```
A seamless, tileable top-down texture of the turntable's walnut plinth top. Oiled American walnut with a straight, flowing grain running left to right, soft figure, fine open pores, and a satin oil finish with a very soft sheen. Dark and warm: average brightness about 25%, never orange or yellow. Even lighting across the whole tile, with no vignette or shadows, so it tiles without visible seams. Square, 2048 × 2048 px.
```

---

## 2. Platter rim

**File:** `platter_rim.png` (2048 × 256 px)

```
A seamless horizontal strip texture of a turntable platter's outer rim, seen from straight above as if unrolled flat. Brushed aluminium with fine brushing along the strip, and a row of small evenly spaced square strobe dots, alternating raised and recessed, running along the middle. Soft warm light from above. It must tile seamlessly left-to-right. 2048 × 256 px.
```

---

## 3. Controls on the deck

**File:** `controls.png` (2048 × 1365 px, transparent)

```
A set of separate record player controls on a fully transparent background, each seen from straight above, evenly spaced in a 3×2 grid with plenty of empty space around each one:
1. a large round start/stop button in brushed aluminium with a thin dark ring round it
2. two small square speed buttons side by side, one with a tiny warm amber indicator light glowing
3. a long pitch slider: a dark slot in the wood with an aluminium thumb at its centre and fine tick marks beside it
4. a round volume knob in knurled aluminium with a single white marker line
5. a small round power light in a chrome bezel, glowing soft red
6. an empty tonearm rest: a small aluminium post with a rubber cradle (no arm)
Transparent PNG, 2048 × 1365 px, no shadows on the background, no text.
```

---

## 4. Spare record label

Used for songs without cover art.

**File:** `label_blank.png` (1024 × 1024 px, transparent)

```
A round vinyl record label seen from straight above, filling the square image edge to edge on a transparent background. Deep oxblood red paper with a soft paper texture, a thin cream ring near the edge, a slightly darker inner circle, and a small round spindle hole in the exact centre. No text or logos. Transparent PNG, 1024 × 1024 px.
```

---

## 5. Brass hit line (optional)

**File:** `judgment_brass.png` (2048 × 128 px, transparent)

```
A long, thin horizontal bar of brushed brass, seen from straight above, on a transparent background: a slim strip with softly rounded ends and a fine bright line along its upper edge where it catches the warm lamp. Like a hi-fi fascia trim piece. Transparent PNG, 2048 × 128 px.
```

---

## Checklist before handing the files over

- Each file is saved in `assets/vinyl_mode/` with the exact name above.
- Files 3, 4 and 5 have a real transparent background (not white or a checkerboard pattern).
- The walnut and the platter rim repeat without a visible seam.
- No text, logos or watermarks anywhere.

To show the wood, the record will be drawn a little smaller, leaving a band of walnut round it
at the bottom and in the corners, with the controls in the bottom corners.
