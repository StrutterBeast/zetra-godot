@tool
extends RefCounted
## FilmCraft's media layer: reading files, decoding frames, extracting audio and waveform peaks.
##
## Pictures and (most) audio are read by Godot itself. Video needs ffmpeg and ffprobe on the PATH:
##  - ffprobe reads length, size, frame rate and whether there is sound,
##  - a single frame at any time is decoded on demand (scrubbing, paused monitor),
##  - a small proxy (15 fps JPG frames, 640 px wide) is built in the background for smooth playback,
##  - audio is extracted to a 44.1 kHz stereo WAV in the background, and its peaks (100 per second) are
##    kept for the timeline waveform and the level meter.
## Everything lives under user://filmcraft_cache. Your media files are never changed.

const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")

const CACHE := "user://filmcraft_cache"
const PROXY_FPS := 15
const PROXY_W := 640
const PREVIEW_W := 960
const PEAK_RATE := 100
const MAX_FRAMES := 90

var ffmpeg := false
var ffprobe := false

var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _thread: Thread = null
var _quit := false
var _queue: Array = []              # {"type": "proxy"|"audio", "id": int, "path": String}
var _queued: Dictionary = {}        # "type:id" -> true
var _pending := 0
var _finished: Array = []           # media ids whose job just finished (drained by poll)
var _audio: Dictionary = {}         # media id -> AudioStreamWAV
var _peaks: Dictionary = {}         # media id -> {"l": PackedFloat32Array, "r": PackedFloat32Array}
var _proxy_dir: Dictionary = {}     # media id -> absolute folder
var _proxy_done: Dictionary = {}    # media id -> true
var _frames: Dictionary = {}        # "id_idx" -> Texture2D
var _frame_order: Array = []
var _thumbs: Dictionary = {}        # media id -> Texture2D
var _images: Dictionary = {}        # media id -> Texture2D


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(abs_path(CACHE))


func detect() -> void:
	var out: Array = []
	ffmpeg = OS.execute("ffmpeg", ["-version"], out) == 0
	out = []
	ffprobe = OS.execute("ffprobe", ["-version"], out) == 0


static func abs_path(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return p


func cache_dir_for(path: String) -> String:
	var ap := abs_path(path)
	return abs_path(CACHE).path_join("%s_%d" % [ap.md5_text().substr(0, 12), FileAccess.get_modified_time(ap)])


# --- probing ---------------------------------------------------------------------------------------------------------------------------------------------

## Reads a file and returns a media item (without id), or {} if the type is not supported.
func probe(path: String) -> Dictionary:
	var kind := Doc.kind_for_path(path)
	if kind == "":
		return {}
	var item := {"name": path.get_file(), "path": path, "kind": kind, "dur": Doc.STILL_LENGTH, "w": 0, "h": 0, "fps": 0.0, "audio": false}
	match kind:
		"image":
			var img := Image.load_from_file(abs_path(path))
			if img != null and not img.is_empty():
				item["w"] = img.get_width()
				item["h"] = img.get_height()
			else:
				item["offline"] = true
		"audio":
			item["audio"] = true
			var info := _ffprobe(path)
			if not info.is_empty():
				item["dur"] = float(info.get("dur", 0.0))
			else:
				var st := _load_audio_native(path)
				if st != null:
					item["dur"] = st.get_length()
				else:
					item["offline"] = true
					item["dur"] = 10.0
		"video":
			var info2 := _ffprobe(path)
			if info2.is_empty():
				item["offline"] = true
				item["dur"] = 10.0
				item["w"] = 1920
				item["h"] = 1080
				item["fps"] = 30.0
			else:
				item["dur"] = float(info2.get("dur", 0.0))
				item["w"] = int(info2.get("w", 0))
				item["h"] = int(info2.get("h", 0))
				item["fps"] = float(info2.get("fps", 30.0))
				item["audio"] = bool(info2.get("audio", false))
				if item["dur"] <= 0.0:
					item["dur"] = 5.0
	return item


func _ffprobe(path: String) -> Dictionary:
	if not ffprobe:
		return {}
	var out: Array = []
	var code := OS.execute("ffprobe", ["-v", "error", "-print_format", "json", "-show_format", "-show_streams", abs_path(path)], out)
	if code != 0 or out.is_empty():
		return {}
	var v: Variant = JSON.parse_string(String(out[0]))
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = v
	var res := {"dur": 0.0, "w": 0, "h": 0, "fps": 30.0, "audio": false}
	var fmt: Dictionary = d.get("format", {})
	res["dur"] = float(fmt.get("duration", 0.0))
	for s in d.get("streams", []):
		var sd: Dictionary = s
		var ct := String(sd.get("codec_type", ""))
		if ct == "video" and int(res["w"]) == 0:
			if int(sd.get("disposition", {}).get("attached_pic", 0)) == 1:
				continue
			res["w"] = int(sd.get("width", 0))
			res["h"] = int(sd.get("height", 0))
			res["fps"] = _parse_rate(String(sd.get("r_frame_rate", "30/1")))
			if res["dur"] <= 0.0:
				res["dur"] = float(sd.get("duration", 0.0))
		elif ct == "audio":
			res["audio"] = true
	return res


static func _parse_rate(r: String) -> float:
	var p := r.split("/")
	if p.size() == 2 and float(p[1]) != 0.0:
		return clampf(float(p[0]) / float(p[1]), 1.0, 240.0)
	return clampf(float(r), 1.0, 240.0) if float(r) > 0.0 else 30.0


# --- background jobs ---------------------------------------------------------------------------------------------------------------------------

func _enqueue(type: String, m: Dictionary) -> void:
	var key := "%s:%d" % [type, int(m["id"])]
	_mutex.lock()
	if _queued.has(key):
		_mutex.unlock()
		return
	_queued[key] = true
	_pending += 1
	_queue.append({"type": type, "id": int(m["id"]), "path": String(m["path"]), "dur": float(m.get("dur", 0.0))})
	_mutex.unlock()
	if _thread == null:
		_thread = Thread.new()
		_thread.start(_worker)
	_sem.post()


func request_proxy(m: Dictionary) -> void:
	if ffmpeg and String(m["kind"]) == "video" and not bool(m.get("offline", false)):
		_proxy_dir[int(m["id"])] = cache_dir_for(String(m["path"])).path_join("proxy")
		if FileAccess.file_exists(String(_proxy_dir[int(m["id"])]).path_join(".done")):
			_proxy_done[int(m["id"])] = true
			return
		_enqueue("proxy", m)


func request_audio(m: Dictionary) -> void:
	if not bool(m.get("audio", false)) or bool(m.get("offline", false)):
		return
	if _audio.has(int(m["id"])):
		return
	if ffmpeg:
		_enqueue("audio", m)
	else:
		var st := _load_audio_native(String(m["path"]))
		if st != null:
			_audio[int(m["id"])] = st
			var pk := compute_peaks(st)
			if not pk.is_empty():
				_peaks[int(m["id"])] = pk


func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		if _quit:
			_mutex.unlock()
			return
		var job: Dictionary = {}
		if not _queue.is_empty():
			job = _queue.pop_front()
		_mutex.unlock()
		if job.is_empty():
			continue
		match String(job["type"]):
			"proxy":
				_do_proxy(job)
			"audio":
				_do_audio(job)
		_mutex.lock()
		_finished.append(int(job["id"]))
		_pending -= 1
		_mutex.unlock()


func _do_proxy(job: Dictionary) -> void:
	var dir := String(_proxy_dir.get(int(job["id"]), ""))
	if dir == "":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var out: Array = []
	var args: Array = ["-v", "error", "-i", abs_path(String(job["path"])), "-an", "-vf", "fps=%d,scale=%d:-2" % [PROXY_FPS, PROXY_W], "-q:v", "6", "-y", dir.path_join("%06d.jpg")]
	if OS.execute("ffmpeg", args, out) == 0:
		var f := FileAccess.open(dir.path_join(".done"), FileAccess.WRITE)
		if f != null:
			f.store_string("ok")
			f.close()
		_mutex.lock()
		_proxy_done[int(job["id"])] = true
		_mutex.unlock()


func _do_audio(job: Dictionary) -> void:
	var wav := cache_dir_for(String(job["path"])) + "_audio.wav"
	if not FileAccess.file_exists(wav):
		var out: Array = []
		var args: Array = ["-v", "error", "-i", abs_path(String(job["path"])), "-vn", "-ac", "2", "-ar", "44100", "-c:a", "pcm_s16le", "-y", wav]
		if OS.execute("ffmpeg", args, out) != 0:
			DirAccess.remove_absolute(wav)
			return
	var st := AudioStreamWAV.load_from_file(wav)
	if st == null:
		return
	var pk := compute_peaks(st)
	_mutex.lock()
	_audio[int(job["id"])] = st
	if not pk.is_empty():
		_peaks[int(job["id"])] = pk
	_mutex.unlock()


## Drains the ids of media whose background work finished since the last call.
func poll() -> Array:
	_mutex.lock()
	var out := _finished.duplicate()
	_finished.clear()
	_mutex.unlock()
	return out


func busy() -> bool:
	_mutex.lock()
	var b := _pending > 0
	_mutex.unlock()
	return b


func proxy_ready(id: int) -> bool:
	_mutex.lock()
	var r: bool = _proxy_done.has(id)
	_mutex.unlock()
	return r


## 0..1 progress of the proxy build (counts the frames written so far).
func proxy_progress(m: Dictionary) -> float:
	var id := int(m["id"])
	if proxy_ready(id):
		return 1.0
	if not _proxy_dir.has(id):
		return 0.0
	var total := maxf(1.0, float(m.get("dur", 1.0)) * PROXY_FPS)
	var n := DirAccess.get_files_at(String(_proxy_dir[id])).size() if DirAccess.dir_exists_absolute(String(_proxy_dir[id])) else 0
	return clampf(float(n) / total, 0.0, 0.99)


func shutdown() -> void:
	if _thread != null:
		_mutex.lock()
		_quit = true
		_queue.clear()
		_mutex.unlock()
		_sem.post()
		_thread.wait_to_finish()
		_thread = null


# --- audio ---------------------------------------------------------------------------------------------------------------------------------------------------

static func _load_audio_native(path: String) -> AudioStream:
	var ap := abs_path(path)
	match path.get_extension().to_lower():
		"wav":
			return AudioStreamWAV.load_from_file(ap)
		"ogg", "oga":
			return AudioStreamOggVorbis.load_from_file(ap)
		"mp3":
			return AudioStreamMP3.load_from_file(ap)
	return null


func audio_stream(id: int) -> AudioStream:
	_mutex.lock()
	var s: AudioStream = _audio.get(id)
	_mutex.unlock()
	return s


func peaks(id: int) -> Dictionary:
	_mutex.lock()
	var p: Dictionary = _peaks.get(id, {})
	_mutex.unlock()
	return p


## Peak values (0..1) per channel, PEAK_RATE per second. 16-bit streams only.
static func compute_peaks(st: AudioStreamWAV) -> Dictionary:
	if st == null or st.format != AudioStreamWAV.FORMAT_16_BITS:
		return {}
	var data := st.data
	var stereo := st.stereo
	var fb := 4 if stereo else 2
	var frames := data.size() / fb
	var per := maxi(1, int(st.mix_rate / PEAK_RATE))
	var n := int(ceili(float(frames) / float(per)))
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	l.resize(n)
	r.resize(n)
	var stride := maxi(1, per / 12)
	for b in n:
		var f := b * per
		var f1 := mini(frames, f + per)
		var ml := 0
		var mr := 0
		while f < f1:
			var off := f * fb
			var a := absi(data.decode_s16(off))
			if a > ml:
				ml = a
			if stereo:
				var c := absi(data.decode_s16(off + 2))
				if c > mr:
					mr = c
			f += stride
		l[b] = float(ml) / 32768.0
		r[b] = float(mr) / 32768.0 if stereo else l[b]
	return {"l": l, "r": r}


# --- pictures --------------------------------------------------------------------------------------------------------------------------------------------

func image_texture(m: Dictionary) -> Texture2D:
	var id := int(m["id"])
	if _images.has(id):
		return _images[id]
	var img := Image.load_from_file(abs_path(String(m["path"])))
	if img == null or img.is_empty():
		return null
	var longest := maxi(img.get_width(), img.get_height())
	if longest > 2048:
		var k := 2048.0 / float(longest)
		img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_images[id] = tex
	return tex


func thumbnail(m: Dictionary) -> Texture2D:
	var id := int(m["id"])
	if _thumbs.has(id):
		return _thumbs[id]
	var tex: Texture2D = null
	match String(m["kind"]):
		"image":
			var img := Image.load_from_file(abs_path(String(m["path"])))
			if img != null and not img.is_empty():
				var k := 160.0 / float(maxi(img.get_width(), 1))
				img.resize(160, maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
				tex = ImageTexture.create_from_image(img)
		"video":
			tex = _decode_frame(m, minf(float(m["dur"]) * 0.1, 2.0), 160, "thumb")
	if tex != null:
		_thumbs[id] = tex
	return tex


# --- frames --------------------------------------------------------------------------------------------------------------------------------------------------

## The picture of media `m` at source time `t`. While `playing`, the proxy is used and nothing blocks;
## when paused the exact frame is decoded (and kept).
func frame(m: Dictionary, t: float, playing: bool) -> Texture2D:
	match String(m["kind"]):
		"image":
			return image_texture(m)
		"video":
			if bool(m.get("offline", false)):
				return null
			var id := int(m["id"])
			if playing:
				if proxy_ready(id) or _proxy_dir.has(id):
					var pt := _proxy_frame(m, t)
					if pt != null:
						return pt
				# no proxy yet: show the closest picture we already have
				return _nearest_cached(id, t)
			var exact := _decode_frame(m, t, PREVIEW_W, "")
			if exact != null:
				return exact
			return _nearest_cached(id, t)
	return null


## The picture at full size (frame export): not the 960 px preview.
func frame_full(m: Dictionary, t: float) -> Texture2D:
	if String(m["kind"]) == "image":
		return image_texture(m)
	if String(m["kind"]) != "video" or bool(m.get("offline", false)):
		return null
	return _decode_frame(m, t, clampi(int(m.get("w", 1920)), 160, 3840), "f")


func _frame_key(id: int, idx: int, tag: String) -> String:
	return "%d_%s%d" % [id, tag, idx]


func _decode_frame(m: Dictionary, t: float, width: int, tag: String) -> Texture2D:
	if not ffmpeg:
		return null
	var id := int(m["id"])
	var fps := maxf(1.0, float(m.get("fps", 30.0)))
	var idx := int(roundf(t * fps))
	var key := _frame_key(id, idx, tag if tag != "" else "x")
	if _frames.has(key):
		return _frames[key]
	var dir := abs_path(CACHE).path_join("frames")
	DirAccess.make_dir_recursive_absolute(dir)
	var out_file := dir.path_join("%s_%s.jpg" % [cache_dir_for(String(m["path"])).get_file(), "%s%d_%d" % [tag, width, idx]])
	if not FileAccess.file_exists(out_file):
		var out: Array = []
		var args: Array = ["-v", "error", "-ss", "%.4f" % maxf(0.0, t), "-i", abs_path(String(m["path"])), "-frames:v", "1", "-vf", "scale=%d:-2" % width, "-q:v", "3", "-y", out_file]
		if OS.execute("ffmpeg", args, out) != 0 or not FileAccess.file_exists(out_file):
			return null
	var img := Image.load_from_file(out_file)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_remember(key, tex)
	return tex


func _proxy_frame(m: Dictionary, t: float) -> Texture2D:
	var id := int(m["id"])
	var idx := maxi(1, int(t * PROXY_FPS) + 1)
	var key := _frame_key(id, idx, "p")
	if _frames.has(key):
		return _frames[key]
	var f := String(_proxy_dir.get(id, "")).path_join("%06d.jpg" % idx)
	if not FileAccess.file_exists(f):
		return null
	var img := Image.load_from_file(f)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_remember(key, tex)
	return tex


func _nearest_cached(id: int, t: float) -> Texture2D:
	# any decoded frame of this media, preferring the most recent one
	for i in range(_frame_order.size() - 1, -1, -1):
		var k := String(_frame_order[i])
		if k.begins_with("%d_" % id) and not k.begins_with("%d_thumb" % id):
			return _frames.get(k)
	return null


func _remember(key: String, tex: Texture2D) -> void:
	_frames[key] = tex
	_frame_order.append(key)
	while _frame_order.size() > MAX_FRAMES:
		_frames.erase(_frame_order.pop_front())


func clear_frames() -> void:
	_frames.clear()
	_frame_order.clear()


func forget(id: int) -> void:
	_thumbs.erase(id)
	_images.erase(id)
	_peaks.erase(id)
	_audio.erase(id)
	clear_frames()
