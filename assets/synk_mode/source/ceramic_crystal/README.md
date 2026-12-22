# SYNK — Ceramic Crystal
Original sculpted ceramic crystal note artwork, based on selected style C.

## Files
- sprites/: 26 individual RGBA PNGs; straight (unassociated) alpha, 8 bits per channel, embedded sRGB ICC profile.
- source/: each frame is an editable, layered SVG (sculpted ceramic body, domed crystal face, soft studio reflections, glazed rim, beat illumination, and ceramic chevron where applicable). Build scripts reproduce the PNGs, preview and PSD with Node.js, Inkscape and ImageMagick on Linux.
- SYNK_Ceramic_Crystal_Master.psd: layered resting-pose source atlas, with each material component as a named separate raster layer. The editable SVGs are the vector masters for all animated frames.
- preview/: a gameplay-size preview in colour and grayscale, plus 2× zoom.

## Sprite specifications
| File | Canvas | Anchor |
| --- | --- | --- |
| tap1–tap6.png | 636 × 348 | 318, 174 |
| hold1–hold6.png | 636 × 348 | 318, 174 |
| tail1–tail6.png | 396 × 216 | 198, 108 |
| flick1–flick6.png | 768 × 768 | 384, 553 (base center, not full sprite bounds) |
| collar.png | 132 × 72 | 66, 36 |
| guide.png | 212 × 116 | 106, 58 |

The flick's base is 630 pixels wide, matching the tap/hold base. Anchor on the base center; do not center using the visible chevron bounds. The guide uses low alpha intentionally. The tap, hold, and flick bases share the same 630 px width. For normal layering, draw the glowing hold band first, then the tail/head over it; use the already scaled collar only if the joint needs extra reinforcement. Align the band to the central notch, approximately 45–50% of the base width at the head and the tail. The preview band is illustrative, not a new required texture.

## Beat timing
Playback order: 2 → 3 → 4 → 5 → 6 (rest) → 1 (anticipation) → 2.
Suggested phase allocation: 2: 0–4%, 3: 4–8%, 4: 8–12%, 5: 12–16%, 6: 16–94%, 1: 94–100%. The last 6% is anticipation. At 120 BPM this is 20, 20, 20, 20, 390 and 30 ms respectively. Frame 2 has the brightest pulse; frames 3–6 progressively dim; no geometry or position changes.

## Verification
- All 26 files checked for exact canvas dimensions, RGBA mode and embedded sRGB profiles.
- All six frames of each type have identical nonzero-alpha bounding boxes and identical binary alpha masks at the 50% threshold.
- Tap and hold have 3 px visible side margins and matching centers. Flick base center is (384, 553).
- The preview compares 80 px and 160 px width notes; the grayscale view preserves the rounded, notched and chevron silhouettes. This was a visual review, not a timed human recognition experiment.
- The road preview is illustrative, not a screenshot from the live SYNK engine.
