@tool
extends RefCounted
## Turns a sequence into one ffmpeg command line.
##
## Every video clip becomes a filter chain (trim, speed, fit, scale, colour, rotate, fades, opacity, timing)
## that is overlaid on a black canvas in track order. Every audio clip becomes a chain (trim, tempo, volume,
## fades, delay) and all of them are mixed. Title clips are drawn by Godot into transparent PNGs first
## (see FilmCraft's render_title_pngs) because ffmpeg's own text drawing depends on system fonts.
##
## Nothing here runs ffmpeg: build() returns the arguments, the editor starts and watches the process.

const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const Media := preload("res://addons/zetra_blue/filmcraft/fc_media.gd")
const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")

const FORMATS := [
	{"id": "mp4", "label": "H.264 (MP4)", "ext": "mp4", "video": true, "audio": true},
	{"id": "webm", "label": "VP9 + Opus (WebM)", "ext": "webm", "video": true, "audio": true},
	{"id": "gif", "label": "Animated GIF", "ext": "gif", "video": true, "audio": false},
	{"id": "png", "label": "PNG Sequence", "ext": "", "video": true, "audio": false},
	{"id": "wav", "label": "Audio only (WAV)", "ext": "wav", "video": false, "audio": true},
]

const SIZES := [
	{"label": "Same as sequence", "w": 0, "h": 0},
	{"label": "3840 x 2160 (4K)", "w": 3840, "h": 2160},
	{"label": "1920 x 1080 (Full HD)", "w": 1920, "h": 1080},
	{"label": "1280 x 720 (HD)", "w": 1280, "h": 720},
	{"label": "854 x 480 (SD)", "w": 854, "h": 480},
]


static func format_info(id: String) -> Dictionary:
	for f in FORMATS:
		if String((f as Dictionary)["id"]) == id:
			return f
	return FORMATS[0]


static func _num(v: float) -> String:
	return ("%.5f" % v).rstrip("0").rstrip(".") if "." in ("%.5f" % v) else "%.5f" % v


static func _tempo_chain(speed: float) -> Array:
	var out: Array = []
	var s := speed
	while s > 2.0:
		out.append("atempo=2.0")
		s /= 2.0
	while s < 0.5:
		out.append("atempo=0.5")
		s /= 0.5
	if absf(s - 1.0) > 0.0001:
		out.append("atempo=%s" % _num(s))
	return out


static func _hex(col: String) -> String:
	var c := Color.from_string(col, Color.BLACK)
	return "0x%02X%02X%02X" % [int(c.r * 255.0), int(c.g * 255.0), int(c.b * 255.0)]


## opts: format, out (file, or folder for PNG), w, h (0 = sequence), range ("all"|"inout"), crf (int), audio (bool),
##       progress (file path), titles (clip id -> PNG path)
## Returns {"ok": bool, "args": Array, "duration": float, "error": String}
static func build(doc: Doc, s: Dictionary, media: Media, opts: Dictionary) -> Dictionary:
	var fmt := format_info(String(opts.get("format", "mp4")))
	var fps := float(s["fps"])
	var W := int(opts.get("w", 0))
	var H := int(opts.get("h", 0))
	if W <= 0 or H <= 0:
		W = int(s["w"])
		H = int(s["h"])
	W = W - (W % 2)
	H = H - (H % 2)
	var kx := float(W) / float(s["w"])
	var total := doc.seq_duration(s)
	var rs := 0.0
	var re := total
	if String(opts.get("range", "all")) == "inout":
		if float(s["mark_in"]) >= 0.0:
			rs = float(s["mark_in"])
		if float(s["mark_out"]) >= 0.0:
			re = float(s["mark_out"])
	var out_dur := re - rs
	if total <= 0.0 or out_dur <= 0.0:
		return {"ok": false, "error": "The sequence is empty (or the In / Out range is)."}
	var titles: Dictionary = opts.get("titles", {})

	var args: Array = ["-y", "-hide_banner", "-loglevel", "error", "-nostats"]
	if String(opts.get("progress", "")) != "":
		args.append_array(["-progress", String(opts["progress"])])
	var filters: Array = []
	var notes: Array = []
	var n_in := 0
	var vlabel := "base"
	filters.append("color=c=black:s=%dx%d:r=%s:d=%s[base]" % [W, H, _num(fps), _num(total)])

	# --- video ----------------------------------------------------------------------------------------------------
	var vclips: Array = []
	for c in s["clips"]:
		var d: Dictionary = c
		if String(d["kind"]) == "audio" or not bool(d["enabled"]):
			continue
		if bool(Doc.track_state(s, String(d["track"]))["hidden"]):
			continue
		vclips.append(d)
	vclips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(String(a["track"]).substr(1))
		var tb := int(String(b["track"]).substr(1))
		return ta < tb if ta != tb else float(a["start"]) < float(b["start"]))
	var k := 0
	for d in vclips:
		var c: Dictionary = d
		var dur := float(c["dur"])
		var start := float(c["start"])
		var speed := float(c["speed"])
		var kind := String(c["kind"])
		var chain: Array = []
		var src := ""
		match kind:
			"video":
				var m: Dictionary = doc.find_media(int(c["media"]))
				if m.is_empty() or bool(m.get("offline", false)):
					continue
				args.append_array(["-ss", _num(float(c["in"])), "-t", _num(dur * speed + 0.2), "-i", Media.abs_path(String(m["path"]))])
				src = "[%d:v]" % n_in
				n_in += 1
				chain.append("setpts=(PTS-STARTPTS)/%s" % _num(speed))
				chain.append("fps=%s" % _num(fps))
			"image":
				var m2: Dictionary = doc.find_media(int(c["media"]))
				if m2.is_empty() or bool(m2.get("offline", false)):
					continue
				args.append_array(["-loop", "1", "-framerate", _num(fps), "-t", _num(dur), "-i", Media.abs_path(String(m2["path"]))])
				src = "[%d:v]" % n_in
				n_in += 1
				chain.append("setpts=PTS-STARTPTS")
			"title":
				if not titles.has(int(c["id"])):
					continue
				var tv: Variant = titles[int(c["id"])]
				if tv is Dictionary:
					# animated intro: numbered frames, then the last frame is held for the rest of the clip
					args.append_array(["-framerate", _num(fps), "-start_number", "0", "-i", String((tv as Dictionary)["pattern"])])
					src = "[%d:v]" % n_in
					n_in += 1
					chain.append("tpad=stop_mode=clone:stop_duration=%s" % _num(dur))
					chain.append("trim=duration=%s" % _num(dur))
					chain.append("setpts=PTS-STARTPTS")
				else:
					args.append_array(["-loop", "1", "-framerate", _num(fps), "-t", _num(dur), "-i", String(tv)])
					src = "[%d:v]" % n_in
					n_in += 1
					chain.append("setpts=PTS-STARTPTS")
			"matte":
				src = "color=c=%s:s=%dx%d:r=%s:d=%s," % [_hex(String(c["color"])), W, H, _num(fps), _num(dur)]
				chain.append("setpts=PTS-STARTPTS")
		if kind != "matte" and kind != "title":
			chain.append("scale=%d:%d:force_original_aspect_ratio=decrease" % [W, H])
		var sc := float(c["scale"])
		if absf(sc - 1.0) > 0.0001 and kind != "title" or (kind == "title" and absf(sc - 1.0) > 0.0001):
			chain.append("scale=trunc(iw*%s/2)*2:trunc(ih*%s/2)*2" % [_num(sc), _num(sc)])
		var b := float(c["bright"])
		var ct := float(c["contrast"])
		var sa := float(c["sat"])
		if b != 0.0 or ct != 1.0 or sa != 1.0:
			chain.append("eq=brightness=%s:contrast=%s:saturation=%s" % [_num(b), _num(ct), _num(sa)])
		if Fx.kind_supported(kind):
			var fxr := Fx.ffmpeg(c.get("fx", []) as Array, W, H)
			chain.append_array(fxr["filters"] as Array)
			for nt in (fxr["notes"] as Array):
				if not notes.has(nt):
					notes.append(nt)
		chain.append("format=rgba")
		var rot := float(c["rot"])
		if absf(rot) > 0.001:
			var rad := _num(deg_to_rad(rot))
			chain.append("rotate=a=%s:ow=rotw(%s):oh=roth(%s):c=none" % [rad, rad, rad])
		var fi := minf(float(c["fade_in"]), dur)
		var fo := minf(float(c["fade_out"]), dur)
		if fi > 0.0:
			chain.append("fade=t=in:st=0:d=%s:alpha=1" % _num(fi))
		if fo > 0.0:
			chain.append("fade=t=out:st=%s:d=%s:alpha=1" % [_num(dur - fo), _num(fo)])
		var op := float(c["opacity"])
		if op < 0.999:
			chain.append("colorchannelmixer=aa=%s" % _num(op))
		chain.append("setpts=PTS+%s/TB" % _num(start))
		var label := "v%d" % k
		var head := src if src.ends_with(",") or src.ends_with("]") else src
		filters.append("%s%s[%s]" % [head, ",".join(chain), label])
		var nxt := "o%d" % k
		filters.append("[%s][%s]overlay=x=(W-w)/2+%s:y=(H-h)/2+%s:eof_action=pass:enable='between(t,%s,%s)'[%s]" % [vlabel, label, _num(float(c["x"]) * kx), _num(float(c["y"]) * kx), _num(start), _num(start + dur), nxt])
		vlabel = nxt
		k += 1

	# --- audio ------------------------------------------------------------------------------------------------------
	var any_solo := false
	for tn in Doc.track_names(s):
		if not Doc.is_video_track(String(tn)) and bool(Doc.track_state(s, String(tn))["solo"]):
			any_solo = true
	var alabels: Array = []
	if bool(fmt["audio"]) and bool(opts.get("audio", true)):
		var ai := 0
		for c2 in s["clips"]:
			var d2: Dictionary = c2
			if String(d2["kind"]) != "audio" or not bool(d2["enabled"]):
				continue
			var st := Doc.track_state(s, String(d2["track"]))
			if bool(st["mute"]) or (any_solo and not bool(st["solo"])):
				continue
			var m3: Dictionary = doc.find_media(int(d2["media"]))
			if m3.is_empty() or bool(m3.get("offline", false)) or not bool(m3.get("audio", false)):
				continue
			var dur2 := float(d2["dur"])
			var sp2 := float(d2["speed"])
			args.append_array(["-ss", _num(float(d2["in"])), "-t", _num(dur2 * sp2 + 0.2), "-i", Media.abs_path(String(m3["path"]))])
			var ch: Array = ["aresample=44100", "aformat=sample_fmts=fltp:channel_layouts=stereo", "asetpts=PTS-STARTPTS"]
			ch.append_array(_tempo_chain(sp2))
			ch.append("atrim=duration=%s" % _num(dur2))
			var vol := float(d2["volume"]) * float(st["gain"])
			if absf(vol - 1.0) > 0.0001:
				ch.append("volume=%s" % _num(vol))
			var afi := minf(float(d2["fade_in"]), dur2)
			var afo := minf(float(d2["fade_out"]), dur2)
			if afi > 0.0:
				ch.append("afade=t=in:st=0:d=%s" % _num(afi))
			if afo > 0.0:
				ch.append("afade=t=out:st=%s:d=%s" % [_num(dur2 - afo), _num(afo)])
			var ms := int(roundf(float(d2["start"]) * 1000.0))
			ch.append("adelay=%d|%d" % [ms, ms])
			filters.append("[%d:a]%s[a%d]" % [n_in, ",".join(ch), ai])
			alabels.append("[a%d]" % ai)
			n_in += 1
			ai += 1
	var have_audio := not alabels.is_empty()
	var aout := ""
	if have_audio:
		if alabels.size() == 1:
			filters.append("%s%s[aout]" % [alabels[0], "anull"])
		else:
			filters.append("%samix=inputs=%d:duration=longest:dropout_transition=0,volume=%d[aout]" % ["".join(alabels), alabels.size(), alabels.size()])
		aout = "[aout]"

	# --- output ------------------------------------------------------------------------------------------------------
	var want_video := bool(fmt["video"])
	if want_video:
		var tail := "[%s]format=yuv420p[vout]" % vlabel
		if String(fmt["id"]) == "gif":
			var gw := mini(W, 800)
			tail = "[%s]fps=%d,scale=%d:-2:flags=lanczos,split[g0][g1];[g0]palettegen[gp];[g1][gp]paletteuse[vout]" % [vlabel, mini(20, int(roundf(fps))), gw]
		elif String(fmt["id"]) == "png":
			tail = "[%s]format=rgba[vout]" % vlabel
		filters.append(tail)
	elif not have_audio:
		return {"ok": false, "error": "There is no audio to export."}
	args.append_array(["-filter_complex", ";".join(filters)])
	if want_video:
		args.append_array(["-map", "[vout]"])
	if have_audio:
		args.append_array(["-map", aout])
	var crf := int(opts.get("crf", 20))
	match String(fmt["id"]):
		"mp4":
			args.append_array(["-c:v", "libx264", "-preset", "medium", "-crf", str(crf), "-pix_fmt", "yuv420p"])
			if have_audio:
				args.append_array(["-c:a", "aac", "-b:a", "192k"])
			args.append_array(["-movflags", "+faststart"])
		"webm":
			args.append_array(["-c:v", "libvpx-vp9", "-crf", str(crf + 8), "-b:v", "0", "-row-mt", "1"])
			if have_audio:
				args.append_array(["-c:a", "libopus", "-b:a", "160k"])
		"wav":
			args.append_array(["-c:a", "pcm_s16le"])
	args.append_array(["-r", _num(fps)] if want_video and String(fmt["id"]) != "gif" else [])
	if rs > 0.0:
		args.append_array(["-ss", _num(rs)])
	args.append_array(["-t", _num(out_dur)])
	var out_path := String(opts["out"])
	if String(fmt["id"]) == "png":
		out_path = out_path.path_join("frame_%05d.png")
	args.append(out_path)
	return {"ok": true, "args": args, "duration": out_dur, "notes": notes}
