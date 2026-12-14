# ChatGPT prompt: SYNK unified SSRG UI sprites

Paste the **Style brief** first, then ask for the images one group at a time (four messages). Ask for each
image on its own transparent PNG. ChatGPT can't hit these exact pixel sizes, so ask for the size shown in
"Make at" (4× the game size, same shape). `tools/make_unified_ui_pack.py` scales each file to its game size.

Save each image with the **file name** given (e.g. `start_plate.png`), all in one folder.

---

## Style brief (send this first)

> You are designing the in-game UI sprites for a K-pop rhythm game called SYNK, in the style of the
> SuperStar rhythm games (SuperStar SMTOWN / JYP / YG): sleek, glossy, modern mobile-game UI.
>
> **Palette (use only these):**
> - Accent: electric violet #B44CFF, with a pink highlight #FF4FA3 for gradients
> - Highlight gold: #FFD257
> - Dark panels: near-black navy #14121F, raised panels #1E1B2E
> - Text and light parts: white #FFFFFF; muted grey #A7A3B8
>
> **Rules for every image:**
> - Transparent background (real alpha, no checkerboard, no drop shadow onto a background colour).
> - Flat front view, no perspective, no mock-up, no device frame, no extra objects or watermark.
> - Crisp edges; soft glows stay inside the image bounds.
> - Panels and buttons marked **(9-slice)** get stretched: keep the corners in the outer quarter of the
>   image, and make the middle plain enough to stretch without visible repeats.
> - Text sprites: bold italic geometric sans-serif (like Gotham / Montserrat Black Italic), white with a
>   subtle violet glow unless stated. The text fills the image width with a few pixels of margin.
> - All images belong to one family: same corner radius (small, about 8% of the short side), same gloss
>   (a soft top highlight), same glow colour.
>
> I'll now ask for the images in groups. Make each one a separate transparent PNG at the size I give.

---

## Group 1: song list (send as one message)

> Make these song-list sprites, each a separate transparent PNG:
>
> 1. `topbar_bg.png`, 552×552: **(9-slice)** the top bar's background, a dark navy (#14121F) panel with a
>    very faint violet sheen along the bottom edge. Square, mostly plain.
> 2. `start_plate.png`, 408×408: **(9-slice)** the big Start button's plate: a bright violet-to-pink
>    vertical gradient with a glossy white highlight across the top third. No text.
> 3. `info_block.png`, 320×320: **(9-slice)** the song info panel behind the bottom bar: a vertical gradient
>    from transparent dark at the top to deep violet at the bottom.
> 4. `group_button.png`, 280×280: **(9-slice)** the "Groups" toggle button: soft violet-pink gradient with
>    a faint diamond/bokeh pattern, rounded corners. No text.
> 5. `sort_button.png`, 320×320: **(9-slice)** the sort selector button: dark raised panel (#1E1B2E) with a
>    1-pixel light grey border. No text.
> 6. `score_strip.png`, 320×332: **(9-slice)** a white-to-light-grey vertical gradient strip, behind
>    score numbers.
> 7. `group_card.png`, 864×1248: a portrait card for an artist group: dark navy body with a bold diagonal
>    violet-to-pink band across the top-right corner and a black lower third. No text, no photo.
> 8. `card_frame_selected.png`, 192×192: **(9-slice)** the outline that marks the selected song card: a
>    thin glowing white-violet border with a transparent centre.
> 9. `detail_button.png`, 220×228: a round button with a magnifying-glass icon: white icon and ring on a
>    dark circle, violet glow around the ring.
> 10. `menu_button.png`, 160×132: a hamburger menu icon (three rounded horizontal bars), pure white on
>     transparent (the game tints it).
> 11. `record_world.png`, 184×92: a small slanted parallelogram badge reading "WR", violet fill, white
>     bold italic text.
> 12. `record_my.png`, 184×92: the same badge reading "MR", white fill, dark navy text.

---

## Group 2: pause and popups

> Make these pause-screen sprites, each a separate transparent PNG:
>
> 1. `pause_popup.png`, 2248×1048: the pause window: a dark navy (#14121F) wide panel with a header band
>    across the top fifth, the header lit from its centre by a violet-pink glow, and a thin glowing line
>    under the header. No text.
> 2. `popup_win_bg.png`, 448×448: **(9-slice)** a general popup window background: dark navy with a 1-pixel
>    violet border and soft rounded corners.
> 3. `text_pause.png`, 524×132: the word "PAUSE", white, clean uppercase (not italic), soft violet glow.
> 4. `blue_btn_bg.png`, 1072×368: **(9-slice)** a wide primary button: violet-to-pink horizontal gradient,
>    glossy top highlight. No text.
> 5. `bottom_btn_bg01.png`, 320×332: **(9-slice)** a white button tile with a light grey bottom gradient
>    (a secondary button).
> 6. `bottom_btn_bg02.png`, 320×320: **(9-slice)** the same button tile in the accent: pale pink-violet
>    gradient with a soft glow at the bottom.
> 7. `pause_button_1.png`, 456×400: a Resume control: a circle with a play triangle on top and the word
>    "RESUME" below it, both in gold (#FFD257), transparent elsewhere.

---

## Group 3: in-game HUD

> Make these in-game HUD text sprites, each a separate transparent PNG, bold italic, white with a cyan-violet
> glow unless stated:
>
> 1. `text_score.png`, 368×96: "SCORE".
> 2. `rave_bonus_x2.png`, 148×108: "X2" in cyan (#38E8FF).
> 3. `rave_bonus_x3.png`, 148×108: "X3" in cyan.
> 4. `rave_bonus_x4.png`, 148×108: "X4" in cyan.
> 5. `ui_rave_T.png`, 656×120: "RAVE BONUS" in cyan.
> 6. `ui_mission.png`, 320×80: "MISSION".
> 7. `Fever_T_Energy.png`, 912×168: a small lightning-bolt-in-a-circle icon on the left, then "ENERGY".
> 8. `Fever_T_Fever_1.png`, 912×168: the same icon, then "RAVE".
> 9. `Fever_T_Fever_2.png`, 912×168: the same icon, then "SUPER RAVE".
> 10. `Fever_T_Fever_3.png`, 912×168: the same icon, then "HYPER RAVE".
> 11. `Fever_T_Fever_4.png`, 912×168: the same icon, then "ULTRA RAVE".
>
> Items 7 to 11 must line up exactly: same icon size and position, same text height and baseline,
> left-aligned.

---

## Group 4: results

> Make these results-screen sprites, each a separate transparent PNG:
>
> 1. `stage_cleared.png`, 960×268: "CLEARED", bold italic, white with a violet-pink outer glow.
> 2. `note_title.png`, 536×352: two stacked words, left-aligned: "HIT" (white text on a solid violet
>    rectangle) above "SCORE" (white text, no box).
> 3. `text_superpf.png`, 812×156: "SUPER PERFECT", white, clean uppercase (not italic).
> 4. `text_pf.png`, 416×84: "PERFECT", same style.
> 5. `text_gd.png`, 288×84: "GOOD", same style.
> 6. `text_ms.png`, 228×84: "MISS", same style, light grey.
> 7. `btn_bg06.png`, 408×408: **(9-slice)** the results screen's main button plate, identical in style to
>    `start_plate.png` (violet-to-pink gradient with gloss). No text.

---

## After generating

1. Put all 37 PNGs in one folder, named exactly as above.
2. On the PC, run:
   `python tools/make_unified_ui_pack.py "<that folder>"`
   It checks every name, scales each image to its game size and writes `SYNK unified UI pack.zip`.
3. In SYNK: **Settings → Visual effects → Highway → Unified UI**, tap **Load pack** and pick the zip (it turns
   **Unified UI** on). Every SSRG game then uses this one look instead of its own; switch it off for each game's own art.
