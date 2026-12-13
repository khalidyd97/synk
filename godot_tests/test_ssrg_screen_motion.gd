extends SceneTree
# SSRG song list motion (docs/ssrg-song-select-vs-skd.md motion-3, layout-6, layout-1, motion-8):
# the chosen card grows to 1.12x while its cyan frame fades in over 5 frames, the card losing the
# selection snaps back at once, rapid selection keeps only the latest controls, and the stage
# backdrop never changes with the selection.
var failures=0
func check(ok:bool,label:String):
 if not ok:failures+=1;push_error(label)
func _initialize():run.call_deferred()
func run():
 root.size=Vector2i(1564,720)
 var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
 await process_frame;await process_frame
 game.set_process(false);game.app_login.hide()
 game.prefs.set_value("ssrg","preview",false)
 for child in game.get_children():
  if child is CanvasLayer and child.layer>=90:child.hide()
 for i in 4:
  game.library.songs.append({"id":"motion_fixture_%d" % i,"title":["Eclipse","Moonlight","Starfall","Afterglow"][i],"artist":"Motion review","album":"SSRG","ssrg":[4,7,13],"ssrg_game":"MOTIONTEST","length":160.0,"ssrg_charts":[{"keys":4,"variant":"lv4","notes":120,"density":2.0},{"keys":7,"variant":"lv7","notes":240,"density":4.0},{"keys":13,"variant":"lv13","notes":420,"density":7.0}]})
 game.open_ssrg_playables()
 var browser=game.ssrg_playables
 browser.open_game(browser.category(game.library.songs[-1]))
 await create_timer(.8).timeout
 var stage=browser.backdrop.texture
 var row=browser.rows[browser.selected_id].row
 check(is_equal_approx(row.scale.x,1.12),"The selected card stands at 1.12x")
 var other=browser.rows.keys().filter(func(id):return id!=browser.selected_id)[0]
 browser.select_song(other)
 check(row.scale==Vector2.ONE and not browser.rows[row.get_meta("song_id")].frame.visible,"The card losing selection snaps back at once")
 var chosen=browser.rows[other]
 check(chosen.frame.visible and chosen.frame.modulate.a<1.0,"The cyan frame starts fading in")
 await create_timer(.15).timeout
 check(is_equal_approx(chosen.row.scale.x,1.12) and is_equal_approx(chosen.frame.modulate.a,1.0),"Scale and frame settle within 5 frames")
 browser.select_song("motion_fixture_1")
 browser.select_song("motion_fixture_2")
 await create_timer(.1).timeout
 check(browser.backdrop.texture==stage,"The stage backdrop never changes with the selection")
 check(browser.selected_id=="motion_fixture_2" and browser.detail.get_child_count()<60,"Rapid selection keeps the latest controls only")
 check(browser.detail.get_children().all(func(c):return not c is CanvasItem or is_equal_approx(c.modulate.a,1.0) or c is ColorRect or c is NinePatchRect or c is TextureRect),"The bottom blocks update in place without a fade")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://.tools/ssrg-motion-review/song-select.png")
 browser.close()
 game.ssrg_playable_run=true;game.mode="results"
 game.ssrg_screens.show_results({"ssrg":true,"title":"Eclipse","score":1234567,"accuracy":98.4,"rank":"S","max_combo":321,"cover":game.cover_texture_for_id("eclipse")})
 await create_timer(.5).timeout
 check(is_equal_approx(game.ssrg_screens.result_score.modulate.a,1.0),"Results entrance settles without a residual fade")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://.tools/ssrg-motion-review/results.png")
 game.queue_free();await process_frame
 print("SSRG motion, selection frame, rapid selection and results failures: ",failures)
 quit(failures)
