# SYNK Games
Canvas 1136 × 640, Inter Tight. All coordinates in px.
Reuse existing Song List: background.svg, icon_button.svg, icon_button_pressed.svg, icon_settings.svg, icon_search.svg, icon_close.svg, icon_chevron_left.svg, icon_play.svg. No duplicate copies in this ZIP. Embedded instances in newly specified sprites use identical chevron/search geometry.
## Global layout
Background (0,0). Header transparent, (0,0,1136,96).
BACK (24,26); GAMES title text (160,18,150,48); accent (160,70); subtitle (320,26,380,44). EMPTY GAME (714,26); ADD GAME (876,26); settings button (1068,26), settings icon (1078,36).
Search (24,96). Scroll viewport (24,160,1088,428). 5 columns, tile positions (24+222*column,160+290*row), gap 22 each axis; clip to viewport. Cover local (12,12,176,176). Placeholder art same slot. PACK/ICON chip local (120,20); installed chip (104,20); if both, ICON local (120,52). Footer rule (24,594); hint (24,602,1088,28).
Empty state art (448,213); title (248,381,640,34); hint (248,421,640,28).
Dialog: full-screen dim ColorRect #0E0C10 at 72% opacity, popup (308,196), field (348,300), cancel (348,372), confirm (588,372). Set focus state for text field. Header mark local (236,24).
## Text areas local unless specified otherwise
Format x,y,w,h; alignment; size; weight; colour. Cream #FFF1DC; muted same at 55%; dark #0E0C10.
- GAMES (global 160,18,150,48), left 36 800 cream; subtitle (320,26,380,44), left 15 500 muted.
- Back (36,0,66,44), center 14 700 cream.
- Empty Game (10,0,130,44), center 14 700 cream.
- Add Game (40,0,130,44), center 15 800 dark.
- Search (40,0,1032,40), left 15 500 cream; placeholder muted.
- Tile name (12,198,176,30), left 18 700 cream; count (12,230,176,24), left 13 500 muted.
- Chip (5,0,50,26), center 11 700 cream; done chip (5,0,43,26), center 11 700 amber.
- Placeholder initials (12,108,140,56), left 40 800 cream.
- Empty title (global 248,381,640,34), center 24 800 cream; hint (248,421,640,28), center 15 500 muted.
- Dialog title (40,40,440,30), center 22 800 cream; subtitle (40,70,440,24), center 14 500 muted.
- Field (16,0,408,48), left 16 500 cream; placeholder muted.
- Cancel / confirm (12,0,176,52), center 16; cancel 700 cream, confirm 800 dark.
- Footer hint (global 24,602,1088,28), left 13 500 muted.
## Animation
Tiles fade up from +8px over 180ms; 35ms stagger, cap total delay at 140ms. Pressed tile swaps to coral outline and scales to 0.98 over 70ms; releases to 1 over 100ms.
