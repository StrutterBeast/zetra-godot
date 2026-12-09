@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## AudioCraft (Zetra Green > Assets): a sound library with tags, volume, buses and a loudness check.


func _spec() -> Dictionary:
	return {
		"id": "audiocraft", "title": "AudioCraft", "icon": "AudioStreamPlayer",
		"dir": "res://audiocraft", "file": "audio.json", "noun": "sound", "label_key": "",
		"fields": [
			["path", "Audio file", "path", "", "A .wav, .ogg or .mp3 in your project."],
			["kind", "Kind", "opt:sfx,music,voice", "sfx"],
			["volume_db", "Volume (dB)", "float", 0.0],
			["bus", "Bus", "line", "", "Leave empty for Master."],
			["tags", "Tags", "line", "", "Comma separated, like footstep, grass."],
			["loop", "Loop (music)", "bool", false],
		],
		"runtime": [["audio", "audio.gd"]],
		"autoload": ["Audio", "audio.gd"],
		"buttons": [["Add files from project", "_scan"], ["Normalize volume (WAV)", "_normalize"]],
		"usage": "Use Audio.play(\"hit\"), Audio.play_music(\"town\", 1.5).",
	}


func _scan() -> void:
	var found: Array = []
	_walk("res://", found)
	var added := 0
	for path in found:
		var id := _clean_id(String(path).get_file().get_basename())
		if id == "":
			continue
		var exists := false
		for k in _records:
			if String((_records[k] as Dictionary).get("path", "")) == path:
				exists = true
		if exists:
			continue
		var base := id
		var n := 2
		while _records.has(id):
			id = "%s_%d" % [base, n]
			n += 1
		var r := _new_record()
		r["path"] = path
		r["kind"] = "music" if String(path).get_extension() != "wav" and "music" in String(path).to_lower() else "sfx"
		_records[id] = r
		_order.append(id)
		added += 1
	_dirty = true
	_refresh_list()
	_say("Added %d sound(s)." % added)


func _walk(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or (dir == "res://" and d == "addons"):
			continue
		_walk(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in ["wav", "ogg", "mp3"]:
			out.append(dir.path_join(f))


## Sets the volume so the loudest sample sits at -3 dBFS. 16-bit WAV only.
func _normalize() -> void:
	_write_back()
	var r := _current()
	var path := String(r.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		_say("Pick a sound with an audio file first.")
		return
	var s := load(path) as AudioStreamWAV
	if s == null or s.format != AudioStreamWAV.FORMAT_16_BITS:
		_say("Only 16-bit WAV files can be measured here. Set the volume by ear for this one.")
		return
	var data := s.data
	var peak := 1
	var i := 0
	while i + 1 < data.size():
		var v := absi(data.decode_s16(i))
		if v > peak:
			peak = v
		i += 2
	var dbfs := 20.0 * log(float(peak) / 32768.0) / log(10.0)
	r["volume_db"] = snappedf(-3.0 - dbfs, 0.1)
	_dirty = true
	_fill()
	_say("Peak is %.1f dBFS, volume set to %.1f dB." % [dbfs, float(r["volume_db"])])


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var p := String((_records[id] as Dictionary).get("path", ""))
		if p == "" or not ResourceLoader.exists(p):
			out.append("%s: the audio file is missing." % id)
	return out
