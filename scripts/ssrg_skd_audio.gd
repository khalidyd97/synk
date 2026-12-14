extends Node
# SKD's own sound effects and result music, for imported SSRG songs only (docs/ssrg-vs-skd-gameplay-differences.md
# audio-2..-7, -11, -12 and flow-12). SYNK's own charts on SSRG rules ("forced" runs) never call this; they keep
# SYNK's UiSound cues. Callers check game.ssrg_imported_run() first; play() checks it again.
#
# The clips are SKD's soundfx/<name>.a.bytes and bgm/bgm_result.a.bytes, unchanged Ogg Vorbis bytes
# (D:\SKD\apk\decompiled\resources\assets), copied to assets/ssrg/imported/sfx/<name>.ogg. Which AssetControl
# field holds which file was read from the AssetControl .cctor (RVA 0xE7C4BC) through relocs.txt and
# stringliteral.json:
#   SOUND_RAVE1/2/3 -> rave1     SOUND_RAVE4/5 -> rave4     SOUND_RAVEFAIL -> ravefail
#   SOUND_PAUSE -> cardselect    SOUND_RESUMEBEEP -> resumebeep
#   SOUND_CANCEL (and CLOSE) -> cancel   SOUND_SELECT -> easy   SOUND_GAMEOVER -> gameover
#   SOUND_START -> start         SOUND_LOADINGCHEER -> loadingcheer   SOUND_RESULTCHEER -> resultcheer
#   BGM_RESULT -> bgm_result     SOUND_HEART_ON (field 0x318) -> heart_on (the song select's favourite heart)
#   The result screen's (ResultScene, ssrg_skd_result.gd): SOUND_STAR -> cardreceive (one per star, OnStarSound
#   0xFD40CC), SOUND_STAR_PRISM -> rainbow_star (all SUPER PERFECT), SOUND_RESULTSCORE2S -> resultscore2s
#   (the note and total count-ups), SOUND_EXCELLENT -> excellent (the CLEARED stamp).
const DIR="res://assets/ssrg/imported/sfx/"
const CLIPS={
	"rave1":preload(DIR+"rave1.ogg"),
	"rave4":preload(DIR+"rave4.ogg"),
	"ravefail":preload(DIR+"ravefail.ogg"),
	"pause":preload(DIR+"cardselect.ogg"),
	"resumebeep":preload(DIR+"resumebeep.ogg"),
	"cancel":preload(DIR+"cancel.ogg"),
	"select":preload(DIR+"easy.ogg"),
	"gameover":preload(DIR+"gameover.ogg"),
	"start":preload(DIR+"start.ogg"),
	"loadingcheer":preload(DIR+"loadingcheer.ogg"),
	"resultcheer":preload(DIR+"resultcheer.ogg"),
	"heart_on":preload(DIR+"heart_on.ogg"),
	"cardreceive":preload(DIR+"cardreceive.ogg"),
	"rainbow_star":preload(DIR+"rainbow_star.ogg"),
	"resultscore2s":preload(DIR+"resultscore2s.ogg"),
	"excellent":preload(DIR+"excellent.ogg"),
}
const RESULT_BGM=preload(DIR+"bgm_result.ogg")
# IngameView.PlaySfx (0x143B2BC) and SoundFx.Play(string) (0xD9F228) both pass volume 0.7 (float at
# libil2cpp.so 0x251B138) and pan 0.5 to MiniAudioCS.Play; the song itself plays at 1.0. ResultScene.OnOpen
# (0xFCD17C) starts BGM_RESULT with BgmPlayer.PlaySingle(name, loop=true, volume=0.7).
const SFX_VOLUME=0.7
const BGM_VOLUME=0.7
const VOICES=4

var game:Control
var players:Array[AudioStreamPlayer]=[]
var next_voice:=0
var bgm:AudioStreamPlayer
## Every clip asked for, in order (kept in headless runs too, which have no audio output), for tests.
var played:Array[String]=[]

func _ready() -> void:
	name="SSRGSkdAudio";add_to_group("ssrg_skd_audio")
	process_mode=Node.PROCESS_MODE_ALWAYS
	for index in VOICES:
		var player=AudioStreamPlayer.new();add_child(player)
		player.volume_db=linear_to_db(SFX_VOLUME)
		players.append(player)
	bgm=AudioStreamPlayer.new();bgm.name="SkdResultBgm";add_child(bgm)
	var music:=RESULT_BGM.duplicate() as AudioStreamOggVorbis
	music.loop=true;bgm.stream=music;bgm.volume_db=linear_to_db(BGM_VOLUME)

static func find(context:Node) -> Node:
	if context==null or not context.is_inside_tree():return null
	return context.get_tree().get_first_node_in_group("ssrg_skd_audio")

## Plays one of SKD's clips once at SKD's SFX volume, for an imported run, its result screen or the
## imported games' song list (SelectMusicScene's SoundFx.Play calls).
static func play(context:Node,clip:String) -> void:
	var node=find(context)
	if node:node.emit_clip(clip)

func emit_clip(clip:String) -> void:
	if not CLIPS.has(clip):return
	played.append(clip)
	if played.size()>64:played.remove_at(0)
	if DisplayServer.get_name()=="headless":return
	var player:=players[next_voice];next_voice=(next_voice+1)%VOICES
	player.stream=CLIPS[clip];player.play()

## SoundFx.StopAll: the result screen's skip silences every playing effect (the BGM keeps going).
var stops:=0
func stop_sfx() -> void:
	stops+=1
	for player in players:player.stop()

## The result screen's BGM_RESULT loop. It follows SYNK's menu-music switch: muted when that is off.
func start_result_bgm() -> void:
	played.append("bgm_result")
	if bgm.playing:return
	var music_volume=float(game.menu_music.volume) if game and game.menu_music else 1.0
	if music_volume<=0.0 or DisplayServer.get_name()=="headless":return
	bgm.play()

func result_bgm_active() -> bool:
	return game!=null and game.mode=="results" and game.ssrg_screens!=null and bool(game.ssrg_screens.result_info.get("ssrg",false))

func _process(_delta:float) -> void:
	# Leaving the result screen (retry, lobby or song list) ends BGM_RESULT, as the next scene's StopAll does.
	if bgm.playing and not result_bgm_active():bgm.stop()
