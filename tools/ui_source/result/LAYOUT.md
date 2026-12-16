# SYNK — Result screen
Canvas 1136x640, landscape. All text is rendered by the game using Inter Tight. All coordinates are design pixels.
## Global placement (x,y)
Background (0,0); song card (50,74); difficulty tag (72,96); stars (113,372), (153,372), (193,372); judgement panel (312,74); judgement track (342,150); markers (342,198), (342,273), (342,348), (342,423); score panel (756,74); new best (966,94); rank (791,281); stamp (811,402); bottom bar (0,568); retry (24,576); lobby (296,576); song list (806,568).
Song cover is local (14,14,210,210), radius 14. Three stars local (63,298), (103,298), (143,298).
## Text rectangles (local x,y,w,h; alignment; size; weight; colour)
- result_song_card: title (14,232,210,36), center, 20, 700, #FFF1DC; artist (14,268,210,24), center, 13, 500, #FFF1DC at 55%.
- difficulty_tag: (6,0,72,24), center, 12, 800, #0E0C10.
- judgement_panel: header (30,20,360,28), left, 13, 700, #FFF1DC at 55%; row labels (48,100+75*i,192,75), left, 16, 600, #FFF1DC (MISS 55%); row counts (252,100+75*i,138,75), right, 34, 800, #FFF1DC. i=0..3. Center vertically. Marker tint: amber, coral, #8FB8C9, #FFF1DC at 35%, respectively. Track segments are dynamic and clipped to radius 4.
- score_panel: header (24,18,180,28), left, 13, 700, #FFF1DC at 55%; total score (24,62,282,84), center, 52, 800, #FFF1DC; stat labels (24+94*i,174,94,24), center, 11, 700, #FFF1DC at 55%; rank badge local (35,207); accuracy (118,207,94,72), center, 24, 800, #FFF1DC; max combo (212,207,94,72), center, 26, 800, #FFF1DC. Stamp local (55,328). New best local (210,20). Use tabular digits and shrink long numbers to fit.
- rank_badge: (4,0,64,72), center, 42, 800, #FF6B3D.
- new_best_tag: (6,0,84,24), center, 11, 800, #0E0C10.
- cleared/full_combo/all_perfect: (10,0,200,56), center, 23/20/20, 800, #FFC36B/#FF6B3D/#0E0C10; tracking 2px.
- retry/lobby: (64,0,160,56), center, 18, 700, #FFF1DC.
- song list: (72,0,216,72), center, 28, 800, #0E0C10.
## Animation
0–180ms slide/fade panels; 180–680ms ease-out counts; 400–680ms bar fills; 680–980ms stars appear sequentially from scale .85 to 1; 980–1130ms stamp fades and settles from scale 1.05 to 1.
