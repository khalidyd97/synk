# SYNK SSRG song list vs SKD song select: differences

This audit compares SYNK's SSRG song list (the "shelf": `scripts/ssrg_playables.gd`, `scripts/song_list_scroll.gd`, `assets/ssrg_ui`) with SuperStar KANGDANIEL's (SKD) song select screen (`SelectMusicScene` / `SelectMusicView`). SKD evidence comes from these sources:
- the IL2CPP dump and ARM64 disassembly (`D:\SKD\il2cpp\dumper\dump.cs`, `D:\SKD\il2cpp\full.asm`);
- the Unity export (`D:\SKD\unity-export\ExportedProject\Assets\Scene\SelectMusicScene.unity`, `Resources/prefabs/selectmusic/*`, `Resources/prefabs/system/AlbumItem.prefab`, `Resources/animation/...`);
- phone screenshots (`D:\SKD\test\screen1-3.png`, `D:\SKD\test\pages\p1-p8.png`).

SYNK evidence is the current code and fresh 1600x720 screenshots in `D:\synk\.tools\ssrg-shelf\select-audit-*.png`. The side-by-side image is `select-audit-compare.png`.

Unless stated otherwise, SKD sizes are in its 1136x640 canvas (CanvasScaler ScaleWithScreenSize, Expand, SelectMusicScene.unity L69423). On a phone that is height-scaled, so 1 SKD px = screen height / 640. "L" numbers are lines in SelectMusicScene.unity; "&" numbers are its fileIDs.

**57 differences: 1 high, 22 medium, 34 low.**
- **Impact:** high means it changes what the player plays or how the screen behaves; medium means clearly visible or audible; low means subtle.
- **[needs data]:** the item depends on SKD data SYNK does not have (world records, cards, profiles, CDN preview clips, album colour tables).
- **[decided]:** the user has already settled the item. The difficulty buttons stay at the top with no lane counts, and the Groups view stays.

Already the same in both, so not listed:
- 246 px card stride and 214x312 card (SelectMusicSlotView.space 246, &1874 L72535).
- Selected card grows to 1.12x over 0.0833 s (`select_music_selected`).
- 0.1 s linear centring tween on tap (EnhancedScroller snapTweenType 1, snapTweenTime 0.1, offsets 0.5; JumpToDataIndex 0x10AB038).
- Clamp at the last two cards.
- Braking curve: speed 0.95/s, minRate 0.1, maxTime 1.2; Update 0x10B15B8, OnBeginDrag 0x10B185C.
- No snapping after a fling (EnhancedScroller.snapping 0).
- A second tap on the selected card does not start the song (SelectMusic 0x10AA8F0 returns at 10aaa00-10aaa34 when force=false and the code is unchanged).
- No sound while scrolling.

## High impact

- **input-1 · Chosen difficulty is global and remembered:** SKD keeps one difficulty for every song (saved to Prefs "cfg_dif"). SYNK switches to each song's last-played chart, or the hardest one, every time the selection moves.

## Layout (27)

### layout-1 · Background · medium
- **SKD:** A fixed purple stage/theme background (a looping video opened by `VideoControl.Open(SCENE_TYPE 7)` in SetDifficult). It is the same for every song, and it does not change when the selection moves.
- **SYNK:** The selected song's art is blurred (Gaussian 32) at 30% over `shelf_background` with a gradient shade, and it crossfades over 0.32 s on every selection.
- SKD evidence: SelectMusicScene.SetDifficult RVA 0x10A8D78 (VideoControl.Open). Screenshots p1, p4, p8 and screen2 show four different selected songs over the same purple bokeh background.
- SYNK evidence: ssrg_playables.gd:235-249 (base, backdrop at .3, shade), 892-912 (change_backdrop, 0.32 s fades), 994 (called per selection).
- **Fix:** Show one fixed backdrop on this screen: `shelf_background`, or a slow looping stage clip, with no per-song art. Remove the change_backdrop call from refresh_detail. Keep the dark shade.

### layout-2 · Card face colour per album · medium · partly [needs data]
- **SKD:** Every card has its own colours. The card body (Fill, 214x262) is tinted with the album's `bgColor`, and the title uses the album's `fontColor`. The phone shows black, blue, red and grey cards with white titles.
- **SYNK:** Every card has the same cream title plate (`song_card_frame`) with dark ink (0.12, 0.1, 0.14) and a dark strip.
- SKD evidence: AlbumItemView.Params bgColor 0x18 and fontColor 0x28 (dump.cs line 516588). AlbumItemView.Refresh RVA 0x1282E3C. AlbumItem.prefab: Fill is white 214x262 at y+25 (tinted at runtime); Box is black at alpha 0.5. Screenshots screen2.png and p4.png.
- SYNK evidence: ssrg_playables.gd:634-654 (card_shell frame sprite), 709 (title ink).
- **Fix:** SKD's per-album colour table is not available. Derive bgColor from the cover instead: average its border pixels, darkened about 15%. Choose white or black ink by luminance. Tint the plate and strip with that colour, and draw the frame sprite as a neutral overlay. Cache the colour per song id.

### layout-3 · Album art inset inside the card · medium
- **SKD:** The art is a 187x187 square (256x256 at scale 0.73) centred 52 px above the card centre. A border of the card colour shows around it, about 13 px at the sides.
- **SYNK:** The art window is the full card width, square, with rounded top corners. There is no border.
- SKD evidence: AlbumItem.prefab: album RawImage 256² at scale 0.73, y+52; Line 219x317 (`line_1`, alpha 0.627). Screenshots p1 and p4.
- SYNK evidence: ssrg_playables.gd:634-646 (window = width x width at 0,0).
- **Fix:** Inset the art window to 187/214 of the card width, centred horizontally, with its top at (312/2 - 52 - 187/2)/312 of the card height. Add the 1 px light outline (`line_1`, alpha 0.63) around the whole card.

### layout-4 · Heart with play count · low
- **SKD:** The strip has a 36 px heart at (-84, -131) and the song's play count in white (17 px, shadow) right after it, e.g. "♡0".
- **SYNK:** The heart has no number.
- SKD evidence: SelectMusicItemView.playedCountText; Params.playCount 0x54 (dump.cs line 526264); AlbumItem.prefab heart 36². Screenshots p1, p4 and screen2 ("0" beside each heart).
- SYNK evidence: ssrg_playables.gd:711-719.
- **Fix:** Count completed plays per song (a new `ssrg_plays` pref, raised in record_result, including auto plays only if desired). Draw the count right of the heart in white with a 50% shadow.

### layout-5 · Stars follow the chosen difficulty · medium
- **SKD:** The three stars on each card show that song's stars on the currently chosen difficulty. Changing difficulty rebuilds the list, so every card's stars change.
- **SYNK:** The stars show the best rank on any difficulty (SS = 3, S = 2, any other clear = 1). They do not change with the difficulty.
- SKD evidence: AlbumItemView.UpdateStar(starCount, difficult) RVA 0x1283024. OnDifficult 0x10AD354 → SetDifficult, then UpdateSlots and UpdateMusicList(-1, false). Stars are 38² at x -39/0/39, group at (40, -131).
- SYNK evidence: ssrg_playables.gd:720-727 and 771-777 (star_count over every chart). Difficulty picks call refresh_detail only (1063).
- **Fix:** Make star_count(id, variant) read best(id, variant) for the selected difficulty. Have a difficulty change redraw every card's stars (`queue_redraw` on each row's stars, no rebuild).

### layout-6 · Selected-card frame: cyan, fading in · medium
- **SKD:** The selected card gets a cyan/teal frame (214x315). It fades from alpha 0 to 1 within the same 0.0833 s clip that scales the card.
- **SYNK:** The selected card gets a gold glow sprite (`song_card_selected_glow`) that appears instantly.
- SKD evidence: clip `select_music_selected` (0.0833 s: scale 1 → 1.12, Frame alpha 0 → 1, Frame and BtnDetail active at 0.0167). Started by SelectMusicItemView.Refresh RVA 0x10A4580 (ForcePlay at 10a4678). Screenshots screen2.png and p8.png.
- SYNK evidence: ssrg_playables.gd:650-653 (glow), 914-927 (style_row shows the glow at once and tweens only scale).
- **Fix:** Recolour the glow to SKD's cyan (sampled from screen2.png: about #7fe3f0). Tween its alpha 0 → 1 over 5/60 s alongside the scale.

### layout-7 · Info (magnifier) button on the selected card · low
- **SKD:** A round magnifier button appears at the lower right of the selected card's art and opens the song info popup.
- **SYNK:** Song details is inside the ··· menu in the bottom bar.
- SKD evidence: SelectMusicItemView.detailBtnNormal and OnInfo RVA 0x10A4BF4; it plays SELECT. The BtnDetail object is activated by `select_music_selected` at 0.0167 s. Screenshots screen2.png and p8.png.
- SYNK evidence: ssrg_playables.gd:1074 (song_tools "Song details").
- **Fix:** Add a small round magnifier button on the selected card (right edge of the art, near its bottom) that calls game.open_song_details. Keep the ··· entry.

### layout-8 · Card reflection · low
- **SKD:** A faint mirrored reflection (219x36, alpha 0.47) sits under each card.
- **SYNK:** None.
- SKD evidence: AlbumItem / SelectMusicItem "Reflection" 219x36 at y-200, alpha 0.47 (SelectMusicItemView.reflectionTransform). Screenshots p1 and screen2 (faint band under the cards).
- SYNK evidence: ssrg_playables.gd:683-730.
- **Fix:** Add a 36/312-high strip under each slot: the card strip, flipped vertically, with a top-to-bottom alpha 0.47 → 0 gradient. Exclude it from the 1.12x scale.

### layout-9 · Version tag on every card · low
- **SKD:** Every card has a white pill tag at the top right of the art, such as "Verse 1", "Verse 2" or lower-case "full".
- **SYNK:** A tag appears only when the title ends in a bracketed version, and it is capitalised ("Full").
- SKD evidence: screenshots p1, p4, p8 and screen2. Whether the tag is a separate sprite or baked into the album art was not traced.
- SYNK evidence: ssrg_playables.gd:700-708 and 766-768.
- **Fix:** Write "full" in lower case to match. Optionally show "full" when a song has no bracketed version.

### layout-10 · Shelf edges: soft shadows, no hard clip · medium
- **SKD:** The scroller is 2120 px wide, wider than the 1136 canvas, so cards run under the screen edges. Two 140 px `shadow.asset` strips darken the left and right edges, and 500 px black side bars at alpha 0.35 fill any area outside 16:9.
- **SYNK:** The carousel is clipped hard at 6% and 94% of the width, so cards are cut by a straight vertical edge (x ≈ 96 and 1504 in select-audit-songs.png).
- SKD evidence: SelectMusicScene.unity Scroller RectTransform &1145 L54723 (sizeDelta 984 over a stretched parent); Shadows and paddingBG objects.
- SYNK evidence: ssrg_playables.gd:283 (carousel .06-.94).
- **Fix:** Stretch the carousel to the full width, with the shelf spacer recomputed. Add left and right gradient shadows 140/1136 of the width wide, from black at about 0.6 down to 0, above the cards and below the arrows.

### layout-11 · Left "jump to first" arrow instead of two step arrows · medium
- **SKD:** There is one « button at the left (80x100 at (-526, -23); arrow 38x72 at alpha 0.52). It jumps to the first song. There is no right arrow; the difficulty buttons sit at the right.
- **SYNK:** There are « and » arrows on both sides, each stepping one song.
- SKD evidence: BtnGoFirst &1412. SelectMusicView.OnFirst RVA 0x10B5C84 (EVENT.First 14) → SelectMusicScene.OnFirst 0x10AEBA8. Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:297-307 (two arrows), 938-950 (step_song).
- **Fix:** Keep one left « at 52% alpha that selects the first shown song with the tap tween. Remove the right arrow, or keep it as a SYNK extra for desktop; keyboard left/right can still step.

### layout-12 · Favourite filter control · low
- **SKD:** A 46 px heart toggle sits at the left edge above the shelf (42 px from the edge). Its favourites panel slides out (320x230, magenta) with filter buttons.
- **SYNK:** A FAVOURITES tab in the toolbar.
- SKD evidence: ToggleHeart &1322 L58279; BtnFavorite &1182 L55475; animFavorite `favoriteMusic_open` and `favoriteMusic_close`. Screenshots p1 and screen2 (heart at the top left of the shelf).
- SYNK evidence: ssrg_playables.gd:611-617.
- **Fix:** Optional. Add a heart toggle at the left of the shelf that switches game_filter to and from STAR, and keep the tab.

### layout-13 · Sort control: top-left button with the sort name, opening a list · medium
- **SKD:** A 170x48 button at the top left of the shelf shows the current sort name with a ›, e.g. "Last Song Update". Tapping it opens a sort popup. Music has 9 sorts (keys 1, 2, 0, 4, 5, 103, 151, 150, 102); groups have 3 (201, 202, 200). Text is Noto 16, white, on `btnBg05` at alpha 0.7.
- **SYNK:** "SORT: GAME" at the top right cycles through 5 sorts (GAME, TITLE, ARTIST, NEWEST, BEST) on each tap.
- SKD evidence: Sort &1493 L61705 and text &2063 L78709. SelectMusicScene.OnOpen sort keys at 10a61ac-10a6394. OnApplySort RVA 0x10A96B8; SetSortText 0x10A6AF8. The sort-name locale strings were not resolved. Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:54-56, 278, 419-430.
- **Fix:** Move the sort button to the left under the header. Show only the sort name plus ›, and open a small list (open_menu) of the sorts instead of cycling. Add "Last played" and "Play count" when layout-4's counter exists.

### layout-14 · Close (X) button at top right · medium
- **SKD:** A white X (50 px icon, 100 px touch area) sits 59 px from the right edge and 109 px from the top.
- **SYNK:** A "‹ GAMES" pill at the top left.
- SKD evidence: BtnBack &1098 L53785 (anchor (1,1), pos (509, 211), `btn_x`). Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:255.
- **Fix:** Put an X at the top right, positioned from the safe area with the same proportions, wired to back(), which still returns to the Games page. The ‹ GAMES pill can go, or stay as the title's back affordance.

### layout-15 · Global top bar (profile, nickname, menu) · low · [needs data]
- **SKD:** The common top bar shows the profile picture, nickname ("SuperStar") and the ≡ menu.
- **SYNK:** A header with the game name, song and favourite counts, Log out, Add songs and the settings gear.
- SKD evidence: screenshots p1, screen1 and screen2 (top strip).
- SYNK evidence: ssrg_playables.gd:255-262.
- **Fix:** None needed. SYNK has no profile. Keep SYNK's header, and optionally restyle it as a dark full-width strip.

### layout-16 · Difficulty button styling · low · [decided: position stays at the top, no lane counts]
- **SKD:**
  - Three 80 px circles stacked on the right at y +104 / 0 / -104.
  - Unselected: a pink ring (`circle_line`, colour (1, 0.145, 0.647)) with pink text.
  - Selected: a filled pink circle with white text.
  - Text is NotoSans-Bold 16 with a drop shadow, shown on the phone as "Easy", "Normal", "Hard". No rank is shown.
- **SYNK:** Pills in the header, coloured per difficulty (cyan, gold, orange), with the best rank appended ("HARD SS").
- SKD evidence: difficulty group &1254 L56933; SelectMusicView.LevelType; SelectMusicDifficultView (dump.cs line 526070). Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:1046-1063.
- **Fix:** Keep them at the top. Restyle them as SKD's pink ring vs filled pink, in title case, and drop the rank text (the rank appears in the record block, layout-18).

### layout-17 · Bottom area: three separate blocks, not one bar · medium
- **SKD:** The bottom has three separate blocks:
  - **Record**, bottom left: 330x120, colour (0.098, 0.086, 0.161).
  - **Info**, bottom centre: 476x120, colour (0.114, 0, 0.481), holding member cards.
  - **Start**, bottom right: 330x72, flush with the right edge, centre 36 px above the bottom. A score strip sits above it (S and lightning rows).

  The cards' strip ends 440/540 down the screen, and the blocks sit below it.
- **SYNK:** One rounded panel spans 96% of the width and 17.5% of the height. It holds the thumbnail, title, facts, stats, SPEED, NOTE SIZE, ···, AUTO and START.
- SKD evidence: Record &1534 L62518 (anchor (0,0), 330x120); Info &1362 L59081 (sizeDelta (-660, 120), y 60); BtnStart &1580 L63443 (anchor (1,0), pos (-165, 36), 330x72). Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:76 (BAR), 84-106 (bar_layout), 311-313, 973-1070.
- **Fix:**
  - Split the bar into three blocks along the bottom edge: a record block at the left (layout-18), a centre block for SYNK's play settings (SPEED, NOTE SIZE, AUTO, ···), and START at the right, flush with the edge.
  - Base the sizes on height: 120/640 for the left and centre blocks, 72/640 for START.
  - Keep bar_layout's any-ratio logic for widths.

### layout-18 · Record display: my record (and world record) · medium · world record [needs data]
- **SKD:** The record block shows MY record and the WORLD record (profile, nickname, score, or "NO RECORD" in grey, with a spinner while loading). The S and lightning rows above START show further score values.
- **SYNK:** "HARD SS 981234 · combo 988", or "not played yet · N notes", inline in the bar.
- SKD evidence: SelectMusicView.worldRecordView and myRecordView; SelectMusicRecordView.Params (dump.cs line 526423); SelectMusicScene.GetMyRecordViewData RVA 0x10A75B0 and GetWorldRecordViewData 0x10ABB40. Record texts are IF_Std_Lt 18/20. Screenshots p1 and screen2 (the record rows are empty on that account).
- SYNK evidence: ssrg_playables.gd:1027-1038.
- **Fix:** Show a "MY RECORD" block with score, rank and combo for the chosen difficulty, or "NO RECORD". There is no world record (needs a server); leave that row out.

### layout-19 · Member cards, grade and theme bars · low · [needs data]
- **SKD:** The centre block shows the equipped member cards (up to 6 at scale 0.7, 75 px apart) plus grade and theme bonus bars.
- **SYNK:** No cards.
- SKD evidence: SelectMusicInfoView (dump.cs line 526215); Info &1362. Screenshots p1 and screen2 (three cards).
- SYNK evidence: none.
- **Fix:** Do not port. Use the centre block for SYNK's play settings (layout-17).

### layout-20 · Selected-song text panel · low
- **SKD:** No title/artist/BPM panel. The song is named only on its card, and details are behind the magnifier.
- **SYNK:** The bar shows a cover thumbnail, the title (serif, 26), "artist · album · length · BPM", and the stats line.
- SKD evidence: SelectMusicView fields (dump.cs line 515745) have no title text outside the cards. Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:1003-1038.
- **Fix:** A SYNK addition worth keeping because titles are long. Fit it into the left or centre block of layout-17. Drop the thumbnail, since the selected card already shows the art.

### layout-21 · START button look · medium
- **SKD:** A pink gradient plate (`btnBg06`, 330x72) with a looping white sweep and "Start" in ChakraPetch-Bold 43, plum (0.443, 0.075, 0.413), with light and pink shadows.
- **SYNK:** A cream rounded `start_button` with "START", size 30, in dark ink, in the default font.
- SKD evidence: BtnStart &1580; START text &2268 L85454; clip `btn_sweep`. Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:1067-1068.
- **Fix:** Make a pink plate sprite and use the bundled `assets/fonts/ChakraPetch-Bold.ttf` for "Start" in plum. Add the sweep from motion-6.

### layout-22 · SYNK-only controls on this screen · low
- **SKD:** None of these exist on its song select: search, SONGS / FAVOURITES / GROUPS tabs, SHUFFLE, AUTO, SPEED, NOTE SIZE, the ··· menu, Add songs, Log out. Speed is fixed per difficulty; see the gameplay audit, timing-2.
- **SYNK:** All of them.
- SKD evidence: SelectMusicView fields and EVENT enum (dump.cs line 515745).
- SYNK evidence: ssrg_playables.gd:255-281, 314-328, 1040-1066.
- **Fix:** Keep them; they are SYNK features. Group them so the shelf matches SKD: search, tabs and shuffle on one toolbar row; play settings in the centre block.

### layout-23 · Group view structure · low · [decided: the Groups view stays]
- **SKD:**
  - Groups are folding headers inside the same scroller: a closed header card 216x312 (`album_sort_close`), or an open header with a 670x700 background (`album_sort_open`).
  - Opening a header inserts its songs after it (group → songs; there is no album level).
  - The header shows the emblem, group name, the star total for the chosen difficulty, the play-list count, the play count, a favourite heart, and an all-super-perfect count.
- **SYNK:**
  - A separate shelf: group → album → songs, with a crumb button.
  - Group cards show the blurred art, a white emblem and "N albums · M songs".
- SKD evidence: SelectMusicFoldingView (dump.cs line 526148; Refresh RVA 0x10A3D0C; data from GetFoldingOpenViewData 0x10AF188). SelectFolder 0x10AB4DC. Prefabs SelectMusicFoldingOpen and SelectMusicFoldingClose.
- SYNK evidence: ssrg_playables.gd:789-878.
- **Fix:** Keep the drill-down. Add the star total for the chosen difficulty and a favourite-song count to group cards.

### layout-24 · Difficulty buttons vanish in the Groups view · low
- **SKD:** Difficulty buttons stay visible in group sort; the headers' star totals depend on them.
- **SYNK:** refresh_detail returns before drawing them while browsing groups or albums, so the header loses them (select-audit-groups.png).
- SKD evidence: SelectMusicView.levelButtons is not in disableWhenGroup (that list holds only Btn1/Btn2 Disabled objects).
- SYNK evidence: ssrg_playables.gd:980-988.
- **Fix:** Draw the three difficulty pills before the browsing_groups() early return, using the last chosen difficulty (input-1).

### layout-25 · Album crumb overlaps the sort button (SYNK bug) · medium
- **SKD:** Not applicable.
- **SYNK:** Inside an album, the crumb "‹ AKMU · AKMU COLLABORATION ALBUM [NEXT EPISODE]" spills over "SORT: GAME" (select-audit-album-songs.png).
- SKD evidence: none.
- SYNK evidence: ssrg_playables.gd:281 (crumb at .54-.71), 278 (sort at .72), 584-585 (text is not clipped).
- **Fix:** Set clip_text and ellipsis on the crumb, or show only the last level ("‹ album"). Moving sort to the left (layout-13) frees the room.

### layout-26 · Empty and no-match states · low
- **SKD:** When a filter or sort leaves the list empty, it falls back to the default sort and shows a toast (INVALID_SELECT 0, NOT_AVAILABLE_DATA 1, INVALIED_FAVORITE_DATA 2). The shelf is never shown empty.
- **SYNK:** An empty shelf with "No favourites yet. Tap the star on a song." (the control is a heart, not a star) or "No songs match your search." The empty library shows an illustration with ADD SONGS and SCAN FOR SONGS.
- SKD evidence: SelectMusicScene.OnSort RVA 0x10AC9B0 → SortEmptyListToDefault 0x10ACC64, ShowToastMessage 0x10A9848.
- SYNK evidence: ssrg_playables.gd:578-582, 333-342.
- **Fix:** Change the wording to "Tap the heart on a song." Keep the empty-library state (SYNK-only). For the favourites tab with none, a toast and fallback to SONGS would match SKD; the label is acceptable.

### layout-27 · Card size relative to the screen · low
- **SKD:** The card is 312/640 = 48.8% of the screen height (Expand scaling on a wide phone).
- **SYNK:** The card is about (carousel height - 8)/1.13, which at 1600x720 is 337 px = 46.8% of the height.
- SKD evidence: CanvasScaler &1780 L69423; AlbumItem 214x312.
- SYNK evidence: ssrg_playables.gd:283, 734-735.
- **Fix:** Base card_height on the screen height × 312/640, capped by the carousel height / 1.13.

## Motion (8)

### motion-1 · Entering the screen · medium
- **SKD:**
  1. The view's Animation plays `scene_intro_select_music` (0.4167 s, flat tangents, i.e. ease in/out). The Left container (sort, favourite, « arrow, record) slides in x -530 → 568. The Right container (X, difficulty, start) slides in x -132 → -568. TouchLock is on.
  2. OnApplySort(-1, true) → OnSort → DoSortAnimation slides the cards in one by one (motion-2).
- **SYNK:** UiMotion.transition crossfades a screenshot (0.30 s). Then soft_reveal fades each piece from alpha 0.18 to 1 in 0.24 s and scales it 0.99 → 1 in 0.28 s, with up to 0.10 s stagger.
- SKD evidence: SelectMusicScene.SetStateWaitDone 0x10A8244 (sceneView.Show, then ForcePlay(view.anim, rewind) at 10a833c). Clip `Resources/animation/system/scene_intro_select_music`. Lobby BGM is stopped at 10a8044 (sound-8).
- SYNK evidence: main.gd:1304-1312; ssrg_playables.gd:374-384 and 880-890.
- **Fix:** On open_game:
  - slide the left-anchored header and toolbar pieces in from 1098/1136 of the width to the left;
  - slide the right pieces (difficulty pills, X, START) in from 436/1136 to the right;
  - run both over 0.4167 s with ease-in-out and block input while they run;
  - then run the staggered card slide (motion-2).

### motion-2 · Sort slide-in, card by card · medium
- **SKD:**
  - The whole list jumps +2000 px. Then each visible card, from the second child to the second-last, plays `select_music_sorting` (x 1500 → 0 over 0.4167 s; end slopes +485 and +349, a slight overshoot), started 0.04 s after the previous card.
  - Touch is locked until every card has finished (cooldown cap 3.0 s).
  - It is skipped on low quality. It runs on entry and on every sort change, but not on a difficulty change.
- **SYNK:** The whole carousel slides in from 1500/1136 of its width over 25/60 s with quad ease-out. There is no stagger and no input lock. It runs only on SORT.
- SKD evidence:
  - DoSortAnimation 0x10ACD78.
  - DoSortAnimationStart d__119 MoveNext 0xBE4B50.
  - SetSortAnimation d__120 MoveNext 0xBE5294 (i × 0.04 s).
  - PlayAfterSec d__122 0xBE4D04.
  - SelectMusicView.cctor 0x10B61C8 (sortAnimationCoolTime 3.0 = 0x40400000).
  - Clip `select_music_sorting`.
- SYNK evidence: ssrg_playables.gd:422-430.
- **Fix:** After refresh_songs, give each visible card slot an x offset of 1500/1136 × width and tween it to 0 over 0.4167 s (TRANS_CUBIC, EASE_OUT, or a small back-ease for the overshoot). Delay each slot by i × 0.04 s. Ignore taps until the last tween ends. Use the same routine for entry (motion-1).

### motion-3 · Deselected card snaps back · low
- **SKD:** The card that loses selection stops its clip with rewind, so it is back at 1.0 and the frame is hidden at once.
- **SYNK:** It tweens back to 1.0 over 5/60 s.
- SKD evidence: SelectMusicItemView.Refresh RVA 0x10A4580 (ForceStop(anim, rewind) at 10a46d8).
- SYNK evidence: ssrg_playables.gd:918-927.
- **Fix:** In style_row, when selected is false, set the scale and the glow at once without a tween.

### motion-4 · Fling details · low
- **SKD:** Unity ScrollRect (inertia on, Clamped, decelerationRate driven by SelectMusicSlotView). Drag velocity is smoothed by lerp(v, new, dt × 10), and the list stops when |v| < 1 px/s. The EventSystem drag threshold was not read.
- **SYNK:** Smoothing lerp 1 - exp(-24·dt), velocity clamped to 6000, stop below 8 px/s, a 12 px drag threshold, and velocity zeroed when the finger has rested for 90 ms.
- SKD evidence: ScrollRect &1754 L68681 (movementType 2, inertia 1, decelerationRate 1, elasticity 0.1); SelectMusicSlotView.Update 0x10B15B8. Unity's ScrollRect.LateUpdate smoothing factor is engine source, not in the dump.
- SYNK evidence: song_list_scroll.gd:59, 68, 76, 93.
- **Fix:** Use lerp factor minf(1, dt × 10) and a 1 px/s stop threshold when skd_braking is on. Keep the 90 ms rest rule, which approximates Unity's per-frame velocity decay while the finger is held still.

### motion-5 · Favourite heart animation · low
- **SKD:** Turning the heart on plays `BtnEffectHeart_On`: the pulse scales 2 → 2.1 (0.117 s) → 1 (0.25 s) and fades out by 0.4167 s. Turning it off plays `BtnEffectHeart_Off`: scale 1 → 2.2 (0.15 s) → 2.6 (0.433 s), alpha 0 → 0.5 → 0.
- **SYNK:** The heart is redrawn instantly.
- SKD evidence: SelectMusicItemView.animHeart; clips `BtnEffectHeart_On` and `BtnEffectHeart_Off`; OnFavorite 0x10A4A78.
- SYNK evidence: ssrg_playables.gd:714-719 and 447-453.
- **Fix:** Draw a pulse copy of the heart and tween it with those keyframes.

### motion-6 · START sweep shine · low
- **SKD:** A light band sweeps across START, looping every 4 s: x -400 → 100 (0.667 s) → 400 (1 s), then rests until 4 s.
- **SYNK:** A static button.
- SKD evidence: clip `btn_sweep` on the BtnStart Sweep object.
- SYNK evidence: ssrg_playables.gd:1068.
- **Fix:** Add a clipped diagonal white gradient band inside START and loop it with those keys.

### motion-7 · Card title ticker speed · low
- **SKD:** FlowTitle moves at 40 canvas px/s (about 45 px/s at 720 px high). Its pause behaviour was not traced.
- **SYNK:** The title moves at max(30, font × 2.4) px/s (about 40 px/s) after a 1 s pause.
- SKD evidence: AlbumItem MusicName FlowTitle movespeed 40, 184x38 at y-74.
- SYNK evidence: ssrg_playables.gd:744-764.
- **Fix:** Use 40 × screen height/640 px/s. Keep the pause until FlowTitle is traced.

### motion-8 · Bottom bar refades on every selection · low
- **SKD:** Record and info update in place.
- **SYNK:** refresh_detail rebuilds the bar and soft_reveals every child (alpha 0.18 → 1), so the bar flickers while the player scrolls with the arrows.
- SKD evidence: SelectMusicScene.SelectMusic 0x10AA8F0 → OnUpdateCardInfo and SetButton (no animation).
- SYNK evidence: ssrg_playables.gd:1069-1070.
- **Fix:** Soft-reveal only on open, not per selection. Better, update the labels in place instead of rebuilding.

## Input and selection (4)

### input-1 · Chosen difficulty is global and remembered · high
- **SKD:** One difficulty applies to every song. OnDifficult → SetDifficult sets GameControl.SelectedDifficult and saves it to Prefs "cfg_dif", so it survives song changes and restarts. Changing it rebuilds the list with that difficulty's stars and reselects the same song without a tween.
- **SYNK:**
  - Each song uses its own last-played chart (prefs `charts/<id>`), or the hardest chart when it has none.
  - Moving to another song can therefore silently switch EASY to HARD (select_song sets selected_variant from that song's pref).
  - A difficulty tap is not saved until the song is played.
- SKD evidence: OnDifficult RVA 0x10AD354; SetDifficult 0x10A8D78 (Prefs key "cfg_dif" via E5FE84); then UpdateSlots, UpdateMusicList(-1, false) and SelectMusic(sel, true, true, false).
- SYNK evidence: ssrg_playables.gd:931 (select_song), 397 (open_game), 999 (fallback to charts[-1]), 1063 (difficulty tap), 1257 (saved only on play).
- **Fix:**
  - Store one `ssrg/difficulty` (4, 7 or 13 keys) and save it on every difficulty tap.
  - On select, use that key count when the song has it. Otherwise use the nearest available chart, without changing the stored choice.
  - Redraw all card stars (layout-5).

### input-2 · Which song is selected on entry · low
- **SKD:** The last *selected* song (GameControl.SelectedMusicCode is set by every selection), with the global difficulty. Without one, the first song. Deep links and unlock missions take priority.
- **SYNK:** The last *played* song per game (saved in play()), with that song's last chart.
- SKD evidence: AutoSelectMusic RVA 0x10A9A64; SelectMusic 0x10AA8F0 sets SelectedMusicCode.
- SYNK evidence: ssrg_playables.gd:396-397 and 1258.
- **Fix:** Also save `ssrg_last_song/<game>` in select_song. A pref write per selection is cheap; it could be saved on leave instead.

### input-3 · Back button target and sound · low
- **SKD:** Back (the X or Android back) plays CANCEL and opens the previous scene (the lobby) with a loading indicator. It is ignored while the touch lock is active (intro or sort animation).
- **SYNK:** back() closes the import wizard, then returns to the Games page, then to the lobby. It is never blocked.
- SKD evidence: SelectMusicScene.OnBack RVA 0x10A7208 (CANCEL at 10a72ac; SceneControl.OpenScene(PrevSceneId)); SelectMusicView.get_IsTouchLockActive 0x10A737C.
- SYNK evidence: ssrg_playables.gd:402-406; main.gd:3002.
- **Fix:** Keep the Games level (a SYNK structure). Play cancel (sound-3), and ignore back during motion-1 and motion-2's lock.

### input-4 · Headphone recommendation on entry · low
- **SKD:** On entry the scene can show a "use headphones" notice before loading.
- **SYNK:** None.
- SKD evidence: SelectMusicScene.SetStateTakeHeadphone RVA 0x10A6BA4, called from OnOpen 0x10A52E0. How often it shows was not traced.
- SYNK evidence: none.
- **Fix:** Skip it (optional SYNK tip).

## Sounds (8)

SKD plays every sound through SoundFx.Play at volume 0.7, pan 0.5. ssrg_skd_audio.gd already holds SELECT (easy), CANCEL (cancel), START and PAUSE (cardselect), and SFX_VOLUME 0.7.

### sound-1 · Tapping a card plays SELECT · medium
- **SKD:** Tapping a song card plays SOUND_SELECT = `easy.a.bytes`, even when it is already selected.
- **SYNK:** Cards are plain Buttons with no sound.
- SKD evidence: SelectMusicScene.OnSelect RVA 0x10ABF38 (SoundFx.Play at 10ac08c/10ac0b0). AssetControl .cctor 0xE7C4BC (SELECT field 0x190 → "easy.a.bytes").
- SYNK evidence: ssrg_playables.gd:695-697.
- **Fix:** Call `SkdAudio.play` with "select" on every card tap (an imported-song screen, so it is SKD context). Extend ssrg_skd_audio.play so it also works outside a run, for the song list.

### sound-2 · Difficulty change plays SELECT · low
- **SKD:** EASY, NORMAL and HARD each play their own field, but all three map to `easy.a.bytes`.
- **SYNK:** Silent.
- SKD evidence: OnDifficult 0x10AD354 (10ad454 / 10ad4c8 / 10ad3ec); AssetControl fields 0x200/0x208/0x210 → easy.
- SYNK evidence: ssrg_playables.gd:1053-1063.
- **Fix:** Play "select" on each difficulty tap.

### sound-3 · Back plays CANCEL · low
- **SKD:** CANCEL = `cancel.a.bytes`.
- **SYNK:** The Action button's own sound, if any; never cancel.ogg.
- SKD evidence: OnBack 0x10A7208 (10a72ac).
- SYNK evidence: ssrg_playables.gd:255 and 402-406.
- **Fix:** Play "cancel" in back() when the song page is visible.

### sound-4 · START plays SELECT, not START · medium
- **SKD:** Pressing Start plays SOUND_SELECT (`easy.a.bytes`), and only if a song is selected and the button is interactable. `start.a.bytes` is not used here.
- **SYNK:** START is a sprite_button, so it plays SYNK's UiSound click.
- SKD evidence: SelectMusicScene.OnStart 0x10AC6F4 (SoundFx.Play SELECT at 10ac7b8).
- SYNK evidence: ssrg_playables.gd:197-204 (bind_button → UiSound; ui_motion.gd:15) and 1068.
- **Fix:** Set `ui_sound` meta to none on START and AUTO, and play "select" in play().

### sound-5 · Favourite on/off sounds · low
- **SKD:** Heart on plays HEART_ON = `heart_on.a.bytes`; off plays CANCEL. This applies to song cards, group headers and the favourite filter toggle.
- **SYNK:** Silent. heart_on is not among SYNK's imported clips.
- SKD evidence: OnEventItemView 0x10AE4D8 (10ae930 / 10ae810); OnEventMusicFoldingView 0x10AE9E4; OnFavoriteToggle 0x10A9338. AssetControl field 0x318 → "heart_on.a.bytes" (file at D:\SKD\apk\decompiled\resources\assets\soundfx\heart_on.a.bytes).
- SYNK evidence: ssrg_playables.gd:447-453 and 717-719.
- **Fix:** Copy heart_on to assets/ssrg/imported/sfx/heart_on.ogg (same pipeline as the other clips) and play it, or cancel when turning off.

### sound-6 · Group open/close sounds · low
- **SKD:** Opening a group header plays SELECT; closing it plays CANCEL.
- **SYNK:** Silent.
- SKD evidence: OnSelect 0x10ABF38 (10ac1c4 SELECT on open, 10ac174 CANCEL on close).
- SYNK evidence: ssrg_playables.gd:817-825 and 846-847.
- **Fix:** Play "select" in open_group and "cancel" in group_back.

### sound-7 · SYNK click sounds where SKD is silent · low
- **SKD:** The sort change plays no sound (OnSortChange only raises an event), and there are no scroll sounds.
- **SYNK:** SORT, SHUFFLE, the tabs, ···, the speed and size pills, the arrows and the crumb play SYNK's UiSound click.
- SKD evidence: SelectMusicView.OnSortChange 0x10B5E00; OnApplySort 0x10A96B8 (no SoundFx call).
- SYNK evidence: ssrg_playables.gd:197-204 (sprite_button → bind_button).
- **Fix:** On this screen, use SKD's SELECT for taps that SKD would sound, and none for sort. Set `ui_sound` meta accordingly.

### sound-8 · Lobby music on this screen · medium
- **SKD:** Entering the song select stops all BGM (BgmPlayer.StopAll), and nothing resumes it here. The only music is the preview.
- **SYNK:** The menu music keeps playing. It ducks to 5% while a preview plays and rises again between previews, and during the 0.45 s delay.
- SKD evidence: SelectMusicScene.SetStateLoadingData 0x10A7F34 (StopAll at 10a8044).
- SYNK evidence: menu_music.gd:19-44 (ssrg_preview_active ducking).
- **Fix:** Treat an open SSRG song page as "music off" in menu_music.gd: fade it out on open and back in when returning to the Games page or the lobby.

## Preview (4)

### preview-1 · Preview audio source and start point · medium · [needs data]
- **SKD:** Each song has a separate preview clip (MusicData SoundPreviewFile/Url/Ver, downloaded from the CDN, path from AssetControl.MakeSoundPreviewFilePath). It is played from 0 s.
- **SYNK:** The full song is decoded on a worker and played from 30% of its length (or length - 12 s if earlier).
- SKD evidence: MusicPreviewAssist.PlayPreview 0xB166C4 (BgmPlayer.Play(path, loop=true, volume, isStreaming=true, isPreview=true) at b16854-b16870; MiniAudioCS.Play secOffset 0, F384E8); MusicControl.Data.SoundPreviewDownloadPath (EF0610); dump.cs line 566708 (MakeSoundPreviewFilePath). No preview clips were found under D:\SKD (no preview folder in apk assets, gamedata or offline packets), so their length and cut point are unknown.
- SYNK evidence: ssrg_playables.gd:485-507.
- **Fix:** If the user's ssrg/<GAME> folders contain preview clips, import them with the song and play them from 0. Otherwise keep the 30% start as the stand-in.

### preview-2 · Start delay · low
- **SKD:** No delay. SelectMusic calls PlayPreview at once; only streaming load time applies.
- **SYNK:** 0.45 s after the selection settles, plus decode time.
- SKD evidence: SelectMusicScene.SelectMusic 0x10AA8F0 → PlayPreview 0x10A6CC0 → MusicPreviewAssist.PlayPreview 0xB166C4 (no Wait).
- SYNK evidence: ssrg_playables.gd:481-483 and 1268-1270.
- **Fix:** Keep a short debounce. Decoding a full song is costly while the player scrolls with the arrows, so lower the delay only if a cut preview (preview-1) is cached. Document it as a deliberate SYNK choice.

### preview-3 · Preview volume · medium
- **SKD:** Full BGM volume (1.0). It drops to BgmPlayer.bgmSound_begin_volume only while a voice line plays, and rises again with VolumeUpFadeIn(0.7 s).
- **SYNK:** -10 dB (about 0.32).
- SKD evidence: MusicPreviewAssist.PlayPreview 0xB166C4 (volume 1.0; voice case at b16828); UpdateStopPreviewVolume 0xB16CC8; the 0.7 constant is at 0x251B138.
- SYNK evidence: ssrg_playables.gd:359.
- **Fix:** Play at 0 dB, scaled by the user's music volume setting. With sound-8 the menu music is gone, so the preview no longer needs to sit under it.

### preview-4 · Looping · medium
- **SKD:** The preview loops (loop=true) for as long as the song stays selected.
- **SYNK:** It plays once from 30% to the end of the song, then stays silent.
- SKD evidence: BgmPlayer.Play(..., loop=true, ...) at b16854-b16870.
- SYNK evidence: ssrg_playables.gd:505-507 (play from an offset, no loop).
- **Fix:** On preview_player.finished, restart from the same 30% point. With a fixed window (for example 30 s), seek back when the position passes start + 30 s, with a 0.7 s fade at the loop.

## Entering and leaving (2)

### enter-leave-1 · Start: preview fade, black fade, then play · medium
- **SKD:** Start plays SELECT. Then SetStateGoToIngame fades the preview out linearly over 0.7 s (StopPreviewWithFadeOut(0.7)) and fades the screen to black over 0.5 s. When the fade finishes, it closes the video and opens the next scene, the loading view.
- **SYNK:** play() shows "Loading…". launch() stops the preview at once, hides the screen and starts the game.
- SKD evidence: SelectMusicScene.SetStateGoToIngame 0x10A8C50 (preview fade-out 0.7; Fade.Out(black, 0.5); completion lambda 0x10B0084); OnStart 0x10AC6F4; StandardMusicPlay 0x10AC800.
- SYNK evidence: ssrg_playables.gd:1252-1263 and 1292-1311.
- **Fix:** In launch(), tween preview_player.volume_db to silence over 0.7 s, and fade a black overlay in over 0.5 s. Call start_game when the 0.5 s fade ends; the preview keeps fading underneath. The gameplay loading view is covered by the gameplay audit (flow items).

### enter-leave-2 · Leaving with back · low
- **SKD:** CANCEL, then the scene closes. OnClose stops the preview at once and saves favourites. The lobby scene opens with its loading indicator.
- **SYNK:** show_games stops the preview at once and swaps pages; UiMotion.back plays a 0.38 s transition to the lobby.
- SKD evidence: OnBack 0x10A7208; OnClose 0x10A6CE4 (StopPreview at 10a6e24).
- SYNK evidence: ssrg_playables.gd:386-390 and 408-411; main.gd:1314-1318.
- **Fix:** Add sound-3 only. The immediate preview stop already matches.

## Text and fonts (4)

### text-1 · Card title font · low
- **SKD:** NotoSansCJKsc-DemiLight, size 20 (22.5 px at 720 high), centred, coloured by the album's fontColor.
- **SYNK:** The theme's InterTight, size max(15, card height × 0.05) (about 17 px), dark ink.
- SKD evidence: AlbumItem MusicName (FlowTitle First/SecondText), font `Resources/fonts/NotoSansCJKsc-DemiLight.otf` 20.
- SYNK evidence: ssrg_playables.gd:709 and 747.
- **Fix:** Use a light-weight sans at 20/640 of the screen height, with the ink from layout-2. SKD's Noto file is SKD's asset; bundling the open-source Noto Sans CJK from Google instead keeps Korean titles consistent.

### text-2 · START label · low
- **SKD:** "Start", title case, ChakraPetch-Bold 43 (best fit), plum (0.443, 0.075, 0.413), line spacing 0.7.
- **SYNK:** "START", size 30, dark ink, default font.
- SKD evidence: &2268 L85454. Screenshots p1 and screen2.
- SYNK evidence: ssrg_playables.gd:1068.
- **Fix:** Covered by layout-21.

### text-3 · Difficulty labels · low · [decided: position]
- **SKD:** "Easy", "Normal", "Hard" in title case, NotoSans-Bold 16 (the phone shows locale text set by SetDifiicultButtonText 0x10A68F4).
- **SYNK:** "EASY", "NORMAL", "HARD", size 17, plus the rank.
- SKD evidence: screenshots p1 and screen2; SelectMusicView.SetDifiicultButtonText.
- SYNK evidence: ssrg_playables.gd:1061.
- **Fix:** Use title case and drop the rank (layout-16).

### text-4 · Serif headings · low
- **SKD:** Sans throughout this screen (Noto, IF_Std_Lt, ChakraPetch for START).
- **SYNK:** The game title and the bar's song title use InstrumentSerif.
- SKD evidence: font references in SelectMusicScene.unity (Text components listed above).
- SYNK evidence: ssrg_playables.gd:257 and 1018.
- **Fix:** Optional. Switch both to the sans font for SKD's look; the header is SYNK's own chrome.

## Proposed fix batches

1. **Behaviour and sound** (small code, no new art):
   - input-1, input-2, input-3
   - sound-1 to sound-8
   - preview-3, preview-4
   - enter-leave-1, motion-8
   - layout-24, layout-25, layout-26
2. **Cards** (the shelf itself):
   - layout-2, layout-3, layout-4, layout-5, layout-6, layout-7, layout-8, layout-9, layout-10, layout-27
   - motion-3, motion-5, motion-7
   - text-1
3. **Screen chrome and bottom area:**
   - layout-1, layout-11, layout-12, layout-13, layout-14, layout-16, layout-17, layout-18, layout-20, layout-21, layout-22
   - motion-6
   - text-2, text-3, text-4
4. **Entry and sort motion:**
   - motion-1, motion-2, motion-4
   - enter-leave-2, input-4
5. **Not planned or blocked on data:**
   - layout-15 (profile), layout-19 (member cards), the world-record row of layout-18
   - preview-1 (needs preview clips)
   - preview-2 (deliberate debounce)
   - layout-23 (Groups view kept by decision; only the small header additions)

## Not verified

- SKD's EventSystem drag threshold, Unity ScrollRect internals and FlowTitle's pause behaviour (engine or plugin code, not traced).
- The sort-name locale strings (only the option keys were read).
- Whether the "Verse 1"/"full" tag is baked into the album art.
- The meaning of the S and lightning rows above START.
- How often the headphone notice shows.
- SKD preview clip length and cut point: no preview files exist locally.
- Exact cyan of the selected frame: sampled from a screenshot, not read from the sprite.
- No SKD screenshot shows the group (folding) view, the sort popup, the favourites panel, or the entry and start transitions in motion. Those items rest on code and prefab data only.
