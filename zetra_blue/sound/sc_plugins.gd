@tool
extends RefCounted
## SoundCraft's plugin registry: finds, loads, imports and plays the plugins in res://soundcraft/plugins/.
##
## What a plugin can be (all of them show up in Browser > Plugin database, the ADD menu and the channel's Type menu):
##   .sndplug  kind "synth"   a sound recipe: two oscillators, detune, ADSR envelope, low-pass, volume
##   .sndplug  kind "sample"  an instrument made of WAV files mapped over the keyboard (made from a .wav or an .sfz)
##   .sndplug  kind "effect"  an insert-effect recipe (low-pass / high-pass / echo) that shows up under Mixer presets
##   .sndplug  kind "native"  a placeholder for a VST3 / CLAP / DLL / SO file: Godot scripts cannot host native
##                            audio plugins, so these are listed but never played (see NATIVE_NOTE)
##   .gd       script         a GDScript that has plugin_info() and voice(pitch, hold_frames, params)
##
## A channel that uses a plugin has type "plug:<id>" and, once its knobs were moved, its own values in ch["plug"].
## Nothing here reads FL Studio (or any other program's) project or plugin files: use a .wav or an .sfz exported
## from them, or write a .sndplug / .gd yourself.

const RATE := 44100
const DIR := "res://soundcraft/plugins/"
const PREFIX := "plug:"
const NATIVE_EXT: Array[String] = ["vst3", "vst", "clap", "dll", "so", "dylib", "component"]
const IMPORT_EXT: Array[String] = ["sndplug", "wav", "sfz", "gd", "vst3", "vst", "clap", "dll", "so", "dylib", "component"]
const NATIVE_NOTE := "Native VST / CLAP / DLL plugins (including FL Studio's) cannot run inside a Godot script: hosting them needs compiled code (a GDExtension). This entry only remembers the file. Export the sound as a .wav or .sfz from the other program and add that instead."
const WAVES: Array = ["sine", "square", "saw", "triangle", "noise"]

const SYNTH_PARAMS: Array = [
	{"id": "wave", "label": "Wave", "type": "choice", "options": ["sine", "square", "saw", "triangle", "noise"], "value": "saw"},
	{"id": "wave2", "label": "Wave 2", "type": "choice", "options": ["sine", "square", "saw", "triangle", "noise"], "value": "square"},
	{"id": "mix", "label": "Wave 2 amount", "min": 0.0, "max": 1.0, "step": 0.01, "value": 0.0},
	{"id": "detune", "label": "Wave 2 detune (cents)", "min": 0.0, "max": 50.0, "step": 0.5, "value": 0.0},
	{"id": "attack", "label": "Attack (s)", "min": 0.001, "max": 2.0, "step": 0.001, "value": 0.01},
	{"id": "decay", "label": "Decay (s)", "min": 0.01, "max": 2.0, "step": 0.01, "value": 0.2},
	{"id": "sustain", "label": "Sustain", "min": 0.0, "max": 1.0, "step": 0.01, "value": 0.7},
	{"id": "release", "label": "Release (s)", "min": 0.01, "max": 3.0, "step": 0.01, "value": 0.25},
	{"id": "cutoff", "label": "Low-pass (Hz)", "min": 200.0, "max": 16000.0, "step": 10.0, "value": 8000.0},
	{"id": "gain", "label": "Volume", "min": 0.0, "max": 1.0, "step": 0.01, "value": 0.4},
]
const SAMPLE_PARAMS: Array = [
	{"id": "mode", "label": "Playback", "type": "choice", "options": ["gated", "one-shot"], "value": "gated"},
	{"id": "tune", "label": "Tune (semitones)", "min": -12.0, "max": 12.0, "step": 0.1, "value": 0.0},
	{"id": "release", "label": "Release (s)", "min": 0.01, "max": 3.0, "step": 0.01, "value": 0.15},
	{"id": "gain", "label": "Volume", "min": 0.0, "max": 1.5, "step": 0.01, "value": 0.8},
]

static var _reg: Dictionary = {}      # id -> plugin
static var _order: Array = []         # ids in file order
static var _errors: Array = []        # {"file", "msg"}
static var _wav_cache: Dictionary = {}
static var _sfz_re: RegEx = null


# --- registry --------------------------------------------------------------------------------------------

## Reads every plugin file again.
static func scan() -> void:
	_reg.clear()
	_order.clear()
	_errors.clear()
	_wav_cache.clear()
	DirAccess.make_dir_recursive_absolute(DIR)
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for f in files:
		var ext := String(f).get_extension().to_lower()
		if ext == "sndplug":
			_load_json(DIR + String(f))
		elif ext == "gd":
			_load_script(DIR + String(f))


static func all() -> Array:
	var out: Array = []
	for id in _order:
		out.append(_reg[id])
	return out


static func errors() -> Array:
	return _errors


## Plugins that can make notes (synth, sample, script), in file order.
static func instruments() -> Array:
	var out: Array = []
	for p in all():
		if String((p as Dictionary)["kind"]) in ["synth", "sample", "script"]:
			out.append(p)
	return out


static func effects() -> Array:
	var out: Array = []
	for p in all():
		if String((p as Dictionary)["kind"]) == "effect":
			out.append(p)
	return out


static func is_plugin(type: String) -> bool:
	return type.begins_with(PREFIX)


static func type_of(id: String) -> String:
	return PREFIX + id


static func find(type: String) -> Dictionary:
	var id := type.substr(PREFIX.length()) if type.begins_with(PREFIX) else type
	return _reg.get(id, {})


static func label(type: String) -> String:
	var p := find(type)
	return String(p["name"]) if not p.is_empty() else "Missing plugin (%s)" % type.substr(PREFIX.length())


## Plugin notes follow the key (like a synth) unless the plugin is a one-shot sample.
static func is_note(type: String) -> bool:
	var p := find(type)
	return not p.is_empty() and bool(p.get("note", true))


static func defaults(p: Dictionary) -> Dictionary:
	var out := {}
	for d in (p.get("params", []) as Array):
		out[String((d as Dictionary)["id"])] = (d as Dictionary)["value"]
	return out


## The plugin's own defaults with a channel's changed values on top.
static func values(p: Dictionary, over: Dictionary) -> Dictionary:
	var v := defaults(p)
	for k in over:
		if v.has(k):
			v[k] = over[k]
	return v


static func _merged(defs: Array, over: Variant) -> Array:
	var out: Array = []
	for d in defs:
		var c: Dictionary = (d as Dictionary).duplicate(true)
		if over is Dictionary and (over as Dictionary).has(c["id"]):
			c["value"] = (over as Dictionary)[c["id"]]
		out.append(c)
	return out


static func _safe_id(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.strip_edges().trim_prefix("_").trim_suffix("_")
	return out if out != "" else "plugin"


static func _bad(file: String, msg: String) -> void:
	_errors.append({"file": file, "msg": msg})


static func _register(p: Dictionary) -> void:
	var id := String(p["id"])
	if _reg.has(id):
		_bad(String(p["path"]), "another plugin already uses the id \"%s\"" % id)
		return
	_reg[id] = p
	_order.append(id)


static func _load_json(path: String) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		_bad(path, "not a valid .sndplug file (it must be JSON)")
		return
	var d: Dictionary = data
	var kind := String(d.get("kind", "synth"))
	var id := _safe_id(String(d.get("id", path.get_file().get_basename())))
	var p := {"id": id, "name": String(d.get("name", id)), "kind": kind, "path": path, "params": [], "note": true,
		"group": "Added plugins", "author": String(d.get("author", "")), "text": String(d.get("text", ""))}
	match kind:
		"synth":
			p["params"] = _merged(SYNTH_PARAMS, d.get("params", {}))
			p["group"] = "Added synths"
		"sample":
			var regs: Array = []
			for r in (d.get("regions", []) as Array):
				if r is Dictionary and String((r as Dictionary).get("file", "")) != "":
					regs.append({"file": String(r["file"]), "lo": int(r.get("lo", 0)), "hi": int(r.get("hi", 127)), "root": int(r.get("root", 60))})
			if regs.is_empty():
				_bad(path, "a sample plugin needs at least one region with a WAV file")
				return
			p["regions"] = regs
			p["params"] = _merged(SAMPLE_PARAMS, d.get("params", {}))
			p["group"] = "Added samples"
			p["note"] = String(values(p, {}).get("mode", "gated")) != "one-shot" or regs.size() > 1
		"effect":
			p["fx"] = (d.get("fx", {}) as Dictionary).duplicate(true) if d.get("fx", {}) is Dictionary else {}
			p["group"] = "Added effects"
		"native":
			p["source"] = String(d.get("source", ""))
			p["group"] = "Native (not loadable)"
		_:
			_bad(path, "unknown plugin kind \"%s\"" % kind)
			return
	_register(p)


static func _load_script(path: String) -> void:
	var sc := GDScript.new()
	sc.source_code = FileAccess.get_file_as_string(path)
	if sc.reload() != OK:
		_bad(path, "the script has errors (open it in the script editor to see them)")
		return
	var obj: Variant = sc.new()
	if not (obj is Object) or not (obj as Object).has_method("plugin_info") or not (obj as Object).has_method("voice"):
		_bad(path, "a script plugin needs plugin_info() and voice(pitch, hold_frames, params)")
		return
	var info: Variant = (obj as Object).call("plugin_info")
	if not (info is Dictionary):
		_bad(path, "plugin_info() must return a Dictionary")
		return
	var id := _safe_id(String((info as Dictionary).get("id", path.get_file().get_basename())))
	var params: Array = []
	for d in ((info as Dictionary).get("params", []) as Array):
		if d is Dictionary and (d as Dictionary).has("id"):
			var c: Dictionary = (d as Dictionary).duplicate(true)
			if not c.has("value"):
				c["value"] = c.get("min", 0.0)
			if not c.has("label"):
				c["label"] = String(c["id"])
			params.append(c)
	_register({"id": id, "name": String((info as Dictionary).get("name", id)), "kind": "script", "path": path, "params": params,
		"note": bool((info as Dictionary).get("sustained", true)), "group": "Script plugins",
		"author": String((info as Dictionary).get("author", "")), "text": String((info as Dictionary).get("text", "")), "script": obj})


# --- playing ----------------------------------------------------------------------------------------------

## One note of a plugin as mono floats. `over` = the channel's changed values, `decode` = the engine's WAV reader.
static func voice(type: String, pitch: int, hold: int, over: Dictionary, decode: Callable) -> PackedFloat32Array:
	var p := find(type)
	if p.is_empty():
		return PackedFloat32Array()
	var v := values(p, over)
	match String(p["kind"]):
		"synth":
			return _synth_voice(pitch, maxi(64, hold), v)
		"sample":
			return _sample_voice(p, pitch, maxi(64, hold), v, decode)
		"script":
			var r: Variant = (p["script"] as Object).call("voice", pitch, maxi(64, hold), v)
			return r as PackedFloat32Array if r is PackedFloat32Array else PackedFloat32Array()
	return PackedFloat32Array()


static func _osc(w: String, ph: float, rng: RandomNumberGenerator) -> float:
	var fr := ph - floorf(ph)
	match w:
		"sine":
			return sin(TAU * ph)
		"square":
			return 0.6 if fr < 0.5 else -0.6
		"saw":
			return 2.0 * fr - 1.0
		"triangle":
			return 4.0 * absf(fr - 0.5) - 1.0
		"noise":
			return rng.randf_range(-1.0, 1.0)
	return 0.0


static func _adsr(t: float, a: float, d: float, s: float) -> float:
	if t < a:
		return t / a
	if t < a + d:
		return lerpf(1.0, s, (t - a) / d)
	return s


static func _synth_voice(pitch: int, hold: int, v: Dictionary) -> PackedFloat32Array:
	var f := 440.0 * pow(2.0, (float(pitch) - 69.0) / 12.0)
	var a := maxf(0.001, float(v["attack"])) * RATE
	var d := maxf(0.001, float(v["decay"])) * RATE
	var s := clampf(float(v["sustain"]), 0.0, 1.0)
	var rel := maxf(0.005, float(v["release"])) * RATE
	var n := hold + int(rel)
	var out := PackedFloat32Array()
	out.resize(n)
	var det := pow(2.0, float(v["detune"]) / 1200.0)
	var mix := clampf(float(v["mix"]), 0.0, 1.0)
	var gain := float(v["gain"])
	var w1 := String(v["wave"])
	var w2 := String(v["wave2"])
	var lp_k := clampf(1.0 - exp(-TAU * float(v["cutoff"]) / RATE), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var env_hold := _adsr(float(hold), a, d, s)
	var ph1 := 0.0
	var ph2 := 0.0
	var lp := 0.0
	for i in n:
		ph1 += f / RATE
		ph2 += f * det / RATE
		var x := _osc(w1, ph1, rng) * (1.0 - mix)
		if mix > 0.0:
			x += _osc(w2, ph2, rng) * mix
		var env := 0.0
		if i <= hold:
			env = _adsr(float(i), a, d, s)
		else:
			env = env_hold * maxf(0.0, 1.0 - float(i - hold) / rel)
		lp += (x - lp) * lp_k
		out[i] = lp * env * gain
	return out


static func _load_wav(path: String, decode: Callable) -> PackedFloat32Array:
	if _wav_cache.has(path):
		return _wav_cache[path]
	var full := path if path.contains("://") or path.is_absolute_path() else DIR + path
	var parsed: Dictionary = decode.call(FileAccess.get_file_as_bytes(full))
	var s := PackedFloat32Array()
	if not parsed.is_empty():
		s = parsed["samples"]
	_wav_cache[path] = s
	return s


static func _sample_voice(p: Dictionary, pitch: int, hold: int, v: Dictionary, decode: Callable) -> PackedFloat32Array:
	var best: Dictionary = {}
	var best_d := 9999
	for r in (p["regions"] as Array):
		var rd: Dictionary = r
		if pitch >= int(rd["lo"]) and pitch <= int(rd["hi"]):
			var dd := absi(pitch - int(rd["root"]))
			if dd < best_d:
				best_d = dd
				best = rd
	if best.is_empty():
		return PackedFloat32Array()
	var data := _load_wav(String(best["file"]), decode)
	if data.is_empty():
		return PackedFloat32Array()
	var ratio := pow(2.0, (float(pitch - int(best["root"])) + float(v["tune"])) / 12.0)
	var n := maxi(1, int(float(data.size()) / ratio))
	var gain := float(v["gain"])
	var gated := String(v["mode"]) == "gated"
	var rel := int(maxf(0.005, float(v["release"])) * RATE)
	if gated:
		n = mini(n, hold + rel)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var pos := float(i) * ratio
		var i0 := int(pos)
		if i0 >= data.size():
			break
		var i1 := mini(i0 + 1, data.size() - 1)
		var fr := pos - float(i0)
		var x := data[i0] * (1.0 - fr) + data[i1] * fr
		if gated and i > hold:
			x *= maxf(0.0, 1.0 - float(i - hold) / float(rel))
		out[i] = x * gain
	return out


# --- importing ------------------------------------------------------------------------------------------------

## Adds a file the user picked (.sndplug, .wav, .sfz, .gd, or a native plugin) to the plugins folder.
## Returns {"ok": bool, "msg": String}. Call scan() afterwards.
static func import_file(src: String) -> Dictionary:
	var ext := src.get_extension().to_lower()
	var base := src.get_file().get_basename()
	DirAccess.make_dir_recursive_absolute(DIR)
	if ext == "sndplug":
		var txt := FileAccess.get_file_as_string(src)
		var data: Variant = JSON.parse_string(txt)
		if not (data is Dictionary):
			return {"ok": false, "msg": "%s is not a valid .sndplug file." % src.get_file()}
		if String((data as Dictionary).get("kind", "synth")) == "sample":
			for r in ((data as Dictionary).get("regions", []) as Array):
				var rel := String((r as Dictionary).get("file", ""))
				var from := src.get_base_dir().path_join(rel)
				if rel != "" and FileAccess.file_exists(from):
					var to := DIR + rel
					DirAccess.make_dir_recursive_absolute(to.get_base_dir())
					_write(to, FileAccess.get_file_as_bytes(from))
		var out_path := _free_path(base, "sndplug")
		return {"ok": _write(out_path, txt.to_utf8_buffer()), "msg": "Added plugin %s." % out_path.get_file()}
	if ext == "gd":
		var test := GDScript.new()
		test.source_code = FileAccess.get_file_as_string(src)
		if test.reload() != OK:
			return {"ok": false, "msg": "%s has script errors, so it was not added." % src.get_file()}
		var o: Variant = test.new()
		if not (o is Object) or not (o as Object).has_method("plugin_info") or not (o as Object).has_method("voice"):
			return {"ok": false, "msg": "%s needs plugin_info() and voice(pitch, hold_frames, params)." % src.get_file()}
		var gp := _free_path(base, "gd")
		return {"ok": _write(gp, FileAccess.get_file_as_bytes(src)), "msg": "Added script plugin %s." % gp.get_file()}
	if ext == "wav":
		var id := _free_id(base)
		var bytes := FileAccess.get_file_as_bytes(src)
		if bytes.is_empty():
			return {"ok": false, "msg": "Could not read %s." % src.get_file()}
		var rel_path := id + "/" + src.get_file()
		DirAccess.make_dir_recursive_absolute(DIR + id)
		_write(DIR + rel_path, bytes)
		var js := {"format": "sndplug", "version": 1, "id": id, "name": base, "kind": "sample", "author": "",
			"regions": [{"file": rel_path, "lo": 0, "hi": 127, "root": 60}], "params": {"mode": "one-shot"}}
		return {"ok": _write(DIR + id + ".sndplug", JSON.stringify(js, "\t").to_utf8_buffer()), "msg": "Added sample instrument %s (plays C4 at its own pitch)." % base}
	if ext == "sfz":
		return _import_sfz(src, base)
	if NATIVE_EXT.has(ext):
		var nid := _free_id(base)
		var nj := {"format": "sndplug", "version": 1, "id": nid, "name": src.get_file(), "kind": "native", "source": src, "text": NATIVE_NOTE}
		_write(DIR + nid + ".sndplug", JSON.stringify(nj, "\t").to_utf8_buffer())
		return {"ok": true, "msg": "Listed %s, but it cannot be played: %s" % [src.get_file(), NATIVE_NOTE]}
	return {"ok": false, "msg": "Unsupported file type: .%s" % ext}


static func _import_sfz(src: String, base: String) -> Dictionary:
	var parsed := parse_sfz(src)
	var regs: Array = parsed["regions"]
	if regs.is_empty():
		return {"ok": false, "msg": "No usable regions found in %s." % src.get_file()}
	var id := _free_id(base)
	DirAccess.make_dir_recursive_absolute(DIR + id)
	var out_regs: Array = []
	var copied: Dictionary = {}
	var missing := 0
	for r in regs:
		var rd: Dictionary = r
		var from := String(rd["file"])
		var full := from if from.is_absolute_path() else src.get_base_dir().path_join(from)
		if not FileAccess.file_exists(full):
			missing += 1
			continue
		if not copied.has(full):
			var name := full.get_file()
			var k := 2
			while copied.values().has(name):
				name = "%s_%d.%s" % [full.get_file().get_basename(), k, full.get_extension()]
				k += 1
			_write(DIR + id + "/" + name, FileAccess.get_file_as_bytes(full))
			copied[full] = name
		out_regs.append({"file": id + "/" + String(copied[full]), "lo": int(rd["lo"]), "hi": int(rd["hi"]), "root": int(rd["root"])})
	if out_regs.is_empty():
		return {"ok": false, "msg": "None of the WAV files named in %s were found next to it." % src.get_file()}
	var js := {"format": "sndplug", "version": 1, "id": id, "name": base, "kind": "sample", "regions": out_regs, "params": {"mode": "gated"}}
	var msg := "Added %s with %d region%s." % [base, out_regs.size(), "" if out_regs.size() == 1 else "s"]
	if missing > 0:
		msg += " %d region%s skipped (WAV file not found, or not a WAV)." % [missing, "" if missing == 1 else "s"]
	return {"ok": _write(DIR + id + ".sndplug", JSON.stringify(js, "\t").to_utf8_buffer()), "msg": msg}


## Reads the parts of an SFZ file that matter here: sample, key / lokey / hikey, pitch_keycenter, default_path.
## Returns {"regions": [{"file", "lo", "hi", "root"}]}. Only WAV files are kept.
static func parse_sfz(path: String) -> Dictionary:
	if _sfz_re == null:
		_sfz_re = RegEx.new()
		_sfz_re.compile("(\\w+)=(.*?)(?=\\s+\\w+=|\\s*<|\\s*$)")
	var text := ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l := String(line)
		var c := l.find("//")
		text += (l.substr(0, c) if c >= 0 else l).strip_edges() + " "
	var headers := RegEx.new()
	headers.compile("<(\\w+)>")
	var regions: Array = []
	var level := {"control": {}, "global": {}, "master": {}, "group": {}}
	var cur := ""
	var hm := headers.search_all(text)
	for i in hm.size():
		var m: RegExMatch = hm[i]
		var end := hm[i + 1].get_start() if i + 1 < hm.size() else text.length()
		var body := text.substr(m.get_end(), end - m.get_end())
		var ops := {}
		for o in _sfz_re.search_all(body + " "):
			ops[(o as RegExMatch).get_string(1)] = (o as RegExMatch).get_string(2).strip_edges()
		cur = m.get_string(1)
		if cur == "region":
			var merged := {}
			for lv in ["global", "master", "group"]:
				merged.merge(level[lv], true)
			merged.merge(ops, true)
			var r := _sfz_region(merged, String((level["control"] as Dictionary).get("default_path", "")))
			if not r.is_empty():
				regions.append(r)
		elif cur == "group":
			level["group"] = ops
		elif level.has(cur):
			level[cur] = ops
			if cur == "master":
				level["group"] = {}
			elif cur == "global":
				level["master"] = {}
				level["group"] = {}
	return {"regions": regions}


static func _sfz_region(o: Dictionary, default_path: String) -> Dictionary:
	var file := String(o.get("sample", "")).replace("\\", "/")
	if file == "" or file.get_extension().to_lower() != "wav":
		return {}
	var d := default_path.replace("\\", "/")
	if d != "" and not d.ends_with("/"):
		d += "/"
	var lo := 0
	var hi := 127
	var root := 60
	if o.has("key"):
		lo = _sfz_note(String(o["key"]))
		hi = lo
		root = lo
	if o.has("lokey"):
		lo = _sfz_note(String(o["lokey"]))
	if o.has("hikey"):
		hi = _sfz_note(String(o["hikey"]))
	if o.has("pitch_keycenter"):
		root = _sfz_note(String(o["pitch_keycenter"]))
	elif not o.has("key"):
		root = clampi((lo + hi) / 2, 0, 127) if o.has("lokey") else 60
	return {"file": d + file, "lo": clampi(lo, 0, 127), "hi": clampi(hi, 0, 127), "root": clampi(root, 0, 127)}


## "60" or a note name such as c4, C#4, db3 (c4 = 60).
static func _sfz_note(s: String) -> int:
	var t := s.strip_edges().to_lower()
	if t.is_valid_int():
		return int(t)
	var base := {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
	if t.length() < 2 or not base.has(t[0]):
		return 60
	var n := int(base[t[0]])
	var i := 1
	if t[i] == "#":
		n += 1
		i += 1
	elif t[i] == "b":
		n -= 1
		i += 1
	return (int(t.substr(i)) + 1) * 12 + n


# --- files ---------------------------------------------------------------------------------------------------------

static func _write(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func _free_id(base: String) -> String:
	var id := _safe_id(base)
	var n := 2
	var try := id
	while FileAccess.file_exists(DIR + try + ".sndplug") or DirAccess.dir_exists_absolute(DIR + try) or _reg.has(try):
		try = "%s_%d" % [id, n]
		n += 1
	return try


static func _free_path(base: String, ext: String) -> String:
	var id := _safe_id(base)
	var n := 2
	var path := DIR + id + "." + ext
	while FileAccess.file_exists(path):
		path = "%s%s_%d.%s" % [DIR, id, n, ext]
		n += 1
	return path


## Writes a new synth plugin file (all knobs at their defaults) and returns its path.
static func create_synth_template() -> String:
	var id := _free_id("new_synth")
	var js := {"format": "sndplug", "version": 1, "id": id, "name": id.capitalize(), "kind": "synth", "author": "", "params": defaults({"params": SYNTH_PARAMS})}
	var path := DIR + id + ".sndplug"
	_write(path, JSON.stringify(js, "\t").to_utf8_buffer())
	return path


## Saves the knob values into the plugin's own file (synth and sample plugins), so new channels start with them.
static func save_values(id: String, vals: Dictionary) -> bool:
	var p: Dictionary = _reg.get(id, {})
	if p.is_empty() or not String(p["kind"]) in ["synth", "sample"]:
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(p["path"])))
	if not (data is Dictionary):
		return false
	(data as Dictionary)["params"] = vals
	var ok := _write(String(p["path"]), JSON.stringify(data, "\t").to_utf8_buffer())
	if ok:
		scan()
	return ok


## Removes a plugin's files (the .sndplug / .gd file and the folder of WAV files that import made for it).
static func remove(id: String) -> bool:
	var p: Dictionary = _reg.get(id, {})
	if p.is_empty():
		return false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(String(p["path"])))
	var folder := DIR + id
	if String(p["kind"]) == "sample" and DirAccess.dir_exists_absolute(folder):
		for f in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder + "/" + String(f)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	scan()
	return true
