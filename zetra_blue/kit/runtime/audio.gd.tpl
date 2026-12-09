extends Node
## Audio library (written by AudioCraft, autoload "Audio"). Sounds are named in AudioCraft.
##     Audio.play("hit")                    # sound effect (several can overlap)
##     Audio.play_music("town", 1.5)        # music with a crossfade; "" or Audio.stop_music() to stop
##     Audio.by_tag("footstep")             # ids with that tag
## Volume (dB), bus and loop come from the table.

const DATA_PATH := "res://audiocraft/audio.json"

var sounds: Dictionary = {}
var _pool: Array = []
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_id := ""


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			sounds = (parsed as Dictionary).get("records", {})
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	add_child(_music_a)
	add_child(_music_b)


func _stream(id: String) -> AudioStream:
	var d: Dictionary = sounds.get(id, {})
	var path := String(d.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Audio: no sound '%s'" % id)
		return null
	return load(path) as AudioStream


func _bus(d: Dictionary) -> String:
	var b := String(d.get("bus", ""))
	return b if b != "" and AudioServer.get_bus_index(b) >= 0 else "Master"


func play(id: String) -> AudioStreamPlayer:
	var s := _stream(id)
	if s == null:
		return null
	var d: Dictionary = sounds[id]
	for p in _pool:
		var pl := p as AudioStreamPlayer
		if not pl.playing:
			pl.stream = s
			pl.volume_db = float(d.get("volume_db", 0.0))
			pl.bus = _bus(d)
			pl.pitch_scale = 1.0
			pl.play()
			return pl
	return null


func play_music(id: String, fade: float = 1.0) -> void:
	if id == _music_id:
		return
	_music_id = id
	var old := _music_a
	_music_a = _music_b
	_music_b = old
	var tw := create_tween().set_parallel(true)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, maxf(0.01, fade))
		tw.tween_callback(old.stop).set_delay(maxf(0.01, fade))
	if id == "":
		return
	var s := _stream(id)
	if s == null:
		return
	var d: Dictionary = sounds[id]
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = bool(d.get("loop", true))
	_music_a.stream = s
	_music_a.bus = _bus(d)
	_music_a.volume_db = -60.0
	_music_a.play()
	tw.tween_property(_music_a, "volume_db", float(d.get("volume_db", 0.0)), maxf(0.01, fade))


func stop_music(fade: float = 1.0) -> void:
	play_music("", fade)


func by_tag(tag: String) -> Array:
	var out: Array = []
	for id in sounds:
		for t in String((sounds[id] as Dictionary).get("tags", "")).split(","):
			if t.strip_edges() == tag:
				out.append(id)
	return out
