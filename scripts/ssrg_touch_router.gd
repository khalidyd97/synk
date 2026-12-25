extends RefCounted
## Source TrackInfo/ContainsTrack routing for imported SSRG playables.
const Rules=preload("res://scripts/ssrg_input_rules.gd")
const State=preload("res://scripts/ssrg_sustain_rules.gd").TrackState
const GLOBAL_AREA=Rect2(-610.6000366,-319.0400085,1221.2000732,444.7200012)
var tracks: Dictionary={}
var consumed: Dictionary={}
var frame_token: Variant=null
## Imported SSRG songs and SYNK's own charts on SSRG rules (forced runs) both follow SKD
## IngameView.UpdateInput exactly. main.prepare_ssrg_input sets this every frame.
##  - A touch outside TouchTrackArea, or on no lane and no long-note rect, is not parsed: ContainsTrack
##    returns false and UpdateInputParse is skipped (UpdateInput 0x14426F0-0x1442700; ContainsTrack
##    0x14421B0-0x14421C8, 0x14424AC-0x14424E0), so the lane it left keeps its state (e.g. HELD).
##  - Moved/Stationary with no old channel only refreshes a lane that is still HELD (UpdateInputParse
##    0x1442948-0x1442974); there is no SYNK sustain re-entry.
##  - Canceled is handled like Ended: the track becomes ENDED (UpdateInputParse 0x144290C-0x1442944).
var skd_rules:=false
## SYNK's own charts only (imported songs keep SKD's lanes): a finger between the rail and the outer
## lane also plays the lane beside it, which SKD leaves with a dead strip a thumb wide. The outer
## lane's own note always comes first. main.prepare_ssrg_input sets this every frame.
var rail_reach:=false

# The lane a finger at the rail plays: raw is the outer lane it is over (0 or 12). What a press was
# taken for stays until the finger leaves the outer lane, or a hold or slide it carries moves on.
func rail_channel(id:int,touch:Dictionary,raw:int,phase:int,candidates:Array) -> int:
	if raw not in [0,12]:
		touch.erase("ssrg_rail");return raw
	var inner=1 if raw==0 else 11
	var pressing=phase==0 and not touch.has("ssrg_rail")
	var on_outer=false;var on_inner=false
	for candidate in candidates:
		if candidate.sustain!=true:
			if not pressing:continue
		elif candidate.owner!=id:continue
		if candidate.channel==raw:on_outer=true
		elif candidate.channel==inner:on_inner=true
	if on_outer:touch.ssrg_rail=false
	elif on_inner:touch.ssrg_rail=true
	elif pressing:touch.ssrg_rail=false
	return inner if touch.get("ssrg_rail",false) else raw

func reset() -> void:
	tracks.clear();consumed.clear();frame_token=null

func begin_frame(token: Variant) -> void:
	if frame_token==token:return
	frame_token=token;consumed.clear()
	for track in tracks.values():
		if track.state in [State.LOST,State.ENDED]:track.state=State.IDLE;track.pointer=-999

static func raw_channel(point:Vector2,keys:int) -> int:
	for slot in keys:
		var channel=slot*(12/(keys-1))
		if Rules.contains_lane(point,channel,keys):return channel
	return Rules.side_channel(point,keys)

static func node_geometry(channel:int,at:float,now:float,travel:float,sustain:bool=true) -> Dictionary:
	var q=pow(maxf(0,1.0+(now-at)/maxf(.001,travel)),6.0)
	var center=Vector2(Rules.channel_center(channel)*q,280.0-514.0*q)
	var size=Vector2(212*1.1,116*(2.5 if sustain else 2.0))*q
	return {"center":center,"rect":Rect2(center-size*.5,size),"q":q}

func track(channel:int) -> Dictionary:
	if not tracks.has(channel):tracks[channel]={"state":State.IDLE,"pointer":-999}
	return tracks[channel]

func parse(id:int,touch:Dictionary,channel:int,phase:int) -> void:
	var old=int(touch.get("ssrg_channel",-1))
	var current=track(channel) if channel>=0 else {}
	var previous=track(old) if old>=0 else {}
	if phase==0:
		if channel>=0:current.state=State.BEGAN;current.pointer=id;current.event_time=touch.get("ssrg_press_time",touch.get("ssrg_event_time",0.0))
	elif phase in [1,2]:
		var tracked=current.get("state",State.IDLE)==State.HELD or (old>=0 and previous.state in [State.BEGAN,State.MOVED,State.HELD])
		if channel>=0 and tracked:
			current.state=State.HELD if channel==old else State.MOVED;current.pointer=id
		elif channel>=0 and not skd_rules and touch.get("ssrg_sustain_active",false):
			# An already-started chain may recover its still-down finger after
			# a brief lane/band gap. This is not a fresh tap or long-note head.
			current.state=State.HELD;current.pointer=id
	elif phase in [3,4]:
		var ended_state=State.IDLE if phase==4 and not skd_rules else State.ENDED
		if channel>=0 and current.pointer in [id,-999]:current.state=ended_state;current.pointer=-999;current.event_time=touch.get("ssrg_event_time",0.0)
		if old>=0 and old!=channel and previous.pointer in [id,-999]:previous.state=ended_state;previous.pointer=-999
		touch.ssrg_channel=channel
		return
	# Keep a crossing finger from clearing a channel another touch has just
	# acquired in this batch. This identity guard is a SYNK safety adaptation.
	if old>=0 and old!=channel and previous.pointer==id:
		if previous.state!=State.ENDED:previous.state=State.LOST
		previous.pointer=-999
	touch.ssrg_channel=channel

func route(pointers:Dictionary,candidates:Array,keys:int,token:Variant) -> void:
	begin_frame(token)
	# Dictionary insertion order matches the source active touch pool's order.
	for id in pointers:
		var touch:Dictionary=pointers[id]
		var point:Vector2=touch.ssrg_ui
		var phase=int(touch.get("ssrg_phase",2))
		var raw=raw_channel(point,keys)
		if rail_reach and keys==13:raw=rail_channel(int(id),touch,raw,phase,candidates)
		if not GLOBAL_AREA.has_point(point):
			touch.ssrg_aim={};touch.ssrg_origin=-1
			if skd_rules:touch.ssrg_channel=-1
			else:parse(int(id),touch,-1,phase)
			continue
		var aim:Dictionary=touch.get("ssrg_aim",{})
		if not aim.is_empty():
			var still_pending=false
			for candidate in candidates:
				if candidate.token==aim.token:
					aim=candidate;still_pending=true;break
			aim.pending=still_pending
		var best=point.distance_to(aim.center) if not aim.is_empty() else INF
		var found=false
		if phase in [0,1,2]:
			for source_candidate in candidates:
				var candidate:Dictionary=source_candidate
				if phase==0 and candidate.has("at") and touch.has("ssrg_press_time"):
					candidate=source_candidate.duplicate()
					candidate.merge(node_geometry(int(candidate.channel),float(candidate.at),float(touch.ssrg_press_time),float(candidate.travel),bool(candidate.sustain)),true)
				if not candidate.rect.has_point(point):continue
				if phase!=0 and (not candidate.sustain or candidate.owner!=id or not candidate.eligible):continue
				if phase==0 and candidate.sustain:continue
				if not aim.is_empty() and candidate.token==aim.token:
					found=true;continue
				var distance=point.distance_to(candidate.center)
				if distance<best or (not aim.is_empty() and not aim.get("pending",true)) or (phase==0 and not aim.is_empty() and candidate.q>aim.q):
					best=distance;aim=candidate
					found=true
		if raw!=int(touch.get("ssrg_origin",-1)) and not found:
			aim={}
		touch.ssrg_origin=raw;touch.ssrg_aim=aim
		var channel=int(aim.channel) if not aim.is_empty() else raw
		if skd_rules and not found and raw<0:
			# ContainsTrack is false: no parse, every track keeps its state.
			touch.ssrg_channel=channel;continue
		parse(int(id),touch,channel,phase)

func consume(channel:Variant) -> bool:
	if consumed.has(channel):return false
	consumed[channel]=true;return true
