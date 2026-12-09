@tool
extends RefCounted
## FilmCraft's document: the media in the project and the sequences (tracks and clips).
## Plain dictionaries and arrays so a project is easy to save as JSON (`.fcproj`) and to undo by snapshot.
## Nothing here touches the screen or the disk except to_json / from_json.
##
## Time is in seconds, always snapped to whole frames of the sequence.
##
## media item : {id, name, path, kind: video|audio|image, dur, w, h, fps, audio: bool}
## sequence   : {id, name, w, h, fps, vtracks, atracks, clips: [], markers: [], tracks: {"V1": {...}}, mark_in, mark_out}
## clip       : {id, media (0 for generated), kind: video|audio|image|title|matte, track: "V1"/"A1", start, in, dur,
##               speed, name, x, y, scale, rot, opacity, volume, fade_in, fade_out, bright, contrast, sat,
##               text, size, color, link (clip id or 0), enabled}

const FORMAT := 1
const MEDIA_EXT := {
	"video": ["mp4", "mov", "mkv", "webm", "avi", "m4v", "ogv", "mpg", "mpeg", "flv", "wmv"],
	"audio": ["wav", "mp3", "ogg", "oga", "flac", "m4a", "aac", "opus"],
	"image": ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg", "exr", "hdr"],
}
const STILL_LENGTH := 5.0

var media: Array = []
var seqs: Array = []
var next_id := 1
var current_seq := 0
var name := "Untitled"


static func kind_for_path(path: String) -> String:
	var ext := path.get_extension().to_lower()
	for k in MEDIA_EXT:
		if (MEDIA_EXT[k] as Array).has(ext):
			return String(k)
	return ""


func new_id() -> int:
	next_id += 1
	return next_id - 1


# --- media -----------------------------------------------------------------------------------------------------------------------------------------

func add_media(item: Dictionary) -> int:
	var m := item.duplicate(true)
	m["id"] = new_id()
	media.append(m)
	return int(m["id"])


func find_media(id: int) -> Dictionary:
	for m in media:
		if int((m as Dictionary)["id"]) == id:
			return m
	return {}


func media_for_path(path: String) -> Dictionary:
	for m in media:
		if String((m as Dictionary)["path"]) == path:
			return m
	return {}


func remove_media(id: int) -> void:
	for m in media:
		if int((m as Dictionary)["id"]) == id:
			media.erase(m)
			break
	# clips that used it go too
	for s in seqs:
		var keep: Array = []
		for c in (s as Dictionary)["clips"]:
			if int((c as Dictionary).get("media", 0)) != id:
				keep.append(c)
		(s as Dictionary)["clips"] = keep


# --- sequences ---------------------------------------------------------------------------------------------------------------------------------

func new_sequence(seq_name: String, w: int = 1920, h: int = 1080, fps: float = 30.0, vtracks: int = 0, atracks: int = 0) -> Dictionary:
	var s := {
		"id": new_id(), "name": seq_name, "w": w, "h": h, "fps": fps,
		"vtracks": vtracks, "atracks": atracks, "clips": [], "markers": [], "tracks": {},
		"mark_in": -1.0, "mark_out": -1.0,
	}
	seqs.append(s)
	current_seq = int(s["id"])
	return s


func seq(id: int = -1) -> Dictionary:
	var want := current_seq if id < 0 else id
	for s in seqs:
		if int((s as Dictionary)["id"]) == want:
			return s
	return {}


func remove_sequence(id: int) -> void:
	for s in seqs:
		if int((s as Dictionary)["id"]) == id:
			seqs.erase(s)
			break
	if current_seq == id:
		current_seq = int((seqs[0] as Dictionary)["id"]) if not seqs.is_empty() else 0


static func track_names(s: Dictionary) -> Array:
	var out: Array = []
	for i in range(int(s["vtracks"]), 0, -1):
		out.append("V%d" % i)
	for i in range(1, int(s["atracks"]) + 1):
		out.append("A%d" % i)
	return out


static func is_video_track(t: String) -> bool:
	return t.begins_with("V")


static func track_state(s: Dictionary, t: String) -> Dictionary:
	var ts: Dictionary = s["tracks"]
	if not ts.has(t):
		ts[t] = {"hidden": false, "mute": false, "solo": false, "lock": false, "gain": 1.0}
	return ts[t]


## Adds a track and returns its name. Video tracks stack upwards (V1 at the bottom of the video group, the new top one is
## the highest number), audio tracks downwards (A1 just under the video group). `top` puts the new track at the top of
## its group; when that means "number 1" the existing tracks of the group are renumbered (clips and track settings too).
func insert_track(s: Dictionary, video: bool, top: bool) -> String:
	var key := "vtracks" if video else "atracks"
	var pre := "V" if video else "A"
	var n := int(s[key])
	var at_one := (not top) if video else top
	s[key] = n + 1
	if at_one and n > 0:
		for c in s["clips"]:
			var cd: Dictionary = c
			var tn := String(cd["track"])
			if tn.begins_with(pre):
				cd["track"] = "%s%d" % [pre, int(tn.substr(1)) + 1]
		var old: Dictionary = s["tracks"]
		var moved: Dictionary = {}
		for k in old.keys():
			var kn := String(k)
			if kn.begins_with(pre):
				moved["%s%d" % [pre, int(kn.substr(1)) + 1]] = old[k]
			else:
				moved[kn] = old[k]
		s["tracks"] = moved
		return pre + "1"
	return "%s%d" % [pre, n + 1]


func add_track(s: Dictionary, video: bool) -> String:
	if video:
		s["vtracks"] = int(s["vtracks"]) + 1
		return "V%d" % int(s["vtracks"])
	s["atracks"] = int(s["atracks"]) + 1
	return "A%d" % int(s["atracks"])


# --- clips ------------------------------------------------------------------------------------------------------------------------------------------------

func make_clip(s: Dictionary, kind: String, track: String, start: float, dur: float, media_id: int = 0) -> Dictionary:
	var c := {
		"id": new_id(), "media": media_id, "kind": kind, "track": track, "start": start, "in": 0.0, "dur": dur,
		"speed": 1.0, "name": "Clip", "x": 0.0, "y": 0.0, "scale": 1.0, "rot": 0.0, "opacity": 1.0, "volume": 1.0,
		"fade_in": 0.0, "fade_out": 0.0, "bright": 0.0, "contrast": 1.0, "sat": 1.0, "fx": [],
		"text": "", "size": 96, "color": "#ffffff", "link": 0, "enabled": true,
	}
	if media_id != 0:
		c["name"] = String(find_media(media_id).get("name", "Clip"))
	return c


static func clip_end(c: Dictionary) -> float:
	return float(c["start"]) + float(c["dur"])


func find_clip(s: Dictionary, id: int) -> Dictionary:
	for c in s["clips"]:
		if int((c as Dictionary)["id"]) == id:
			return c
	return {}


func clips_on(s: Dictionary, track: String) -> Array:
	var out: Array = []
	for c in s["clips"]:
		if String((c as Dictionary)["track"]) == track:
			out.append(c)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start"]) < float(b["start"]))
	return out


func clip_at(s: Dictionary, track: String, t: float) -> Dictionary:
	for c in s["clips"]:
		var d: Dictionary = c
		if String(d["track"]) == track and t >= float(d["start"]) - 0.000001 and t < clip_end(d) - 0.000001:
			return d
	return {}


func seq_duration(s: Dictionary) -> float:
	var e := 0.0
	for c in s["clips"]:
		e = maxf(e, clip_end(c))
	return e


static func snap_time(t: float, fps: float) -> float:
	return roundf(t * fps) / fps


## Where in the source file the clip shows at sequence time `t`.
static func source_time(c: Dictionary, t: float) -> float:
	return float(c["in"]) + (t - float(c["start"])) * float(c["speed"])


## Removes whatever `c` covers on its own track (trimming or splitting the clips it overlaps).
## `c` itself is not in the list yet / is ignored by id.
func overwrite(s: Dictionary, c: Dictionary) -> void:
	var a := float(c["start"])
	var b := clip_end(c)
	var add: Array = []
	var kill: Array = []
	for o in s["clips"]:
		var d: Dictionary = o
		if int(d["id"]) == int(c["id"]) or String(d["track"]) != String(c["track"]):
			continue
		var os := float(d["start"])
		var oe := clip_end(d)
		if oe <= a + 0.000001 or os >= b - 0.000001:
			continue
		if os >= a - 0.000001 and oe <= b + 0.000001:
			kill.append(d)
		elif os < a and oe > b:
			# c sits in the middle: keep the left part, add a right part
			var right := d.duplicate(true)
			right["id"] = new_id()
			right["link"] = 0
			var cut := b - os
			right["start"] = b
			right["in"] = float(d["in"]) + cut * float(d["speed"])
			right["dur"] = oe - b
			d["dur"] = a - os
			add.append(right)
		elif os < a:
			d["dur"] = a - os
		else:
			var cut2 := b - os
			d["in"] = float(d["in"]) + cut2 * float(d["speed"])
			d["start"] = b
			d["dur"] = oe - b
	for k in kill:
		s["clips"].erase(k)
	for r in add:
		s["clips"].append(r)


## Adds a clip with overwrite semantics.
func place(s: Dictionary, c: Dictionary) -> void:
	overwrite(s, c)
	s["clips"].append(c)


## Splits clip `id` at sequence time `t`. Returns the id of the new right half or 0.
func split(s: Dictionary, id: int, t: float) -> int:
	var c := find_clip(s, id)
	if c.is_empty():
		return 0
	var fps := float(s["fps"])
	t = snap_time(t, fps)
	if t <= float(c["start"]) + 0.5 / fps or t >= clip_end(c) - 0.5 / fps:
		return 0
	var right := c.duplicate(true)
	right["id"] = new_id()
	right["link"] = 0
	var cut := t - float(c["start"])
	right["start"] = t
	right["in"] = float(c["in"]) + cut * float(c["speed"])
	right["dur"] = clip_end(c) - t
	right["fade_in"] = 0.0
	c["dur"] = cut
	c["fade_out"] = 0.0
	s["clips"].append(right)
	return int(right["id"])


## Closes the gap left by removing `dur` seconds at `at` on these tracks.
func shift_after(s: Dictionary, tracks: Array, at: float, delta: float, except_ids: Array = []) -> void:
	for o in s["clips"]:
		var d: Dictionary = o
		if tracks.has(String(d["track"])) and float(d["start"]) >= at - 0.000001 and not except_ids.has(int(d["id"])):
			d["start"] = maxf(0.0, float(d["start"]) + delta)


func edit_points(s: Dictionary) -> Array:
	var pts: Array = [0.0]
	for c in s["clips"]:
		pts.append(float((c as Dictionary)["start"]))
		pts.append(clip_end(c))
	pts.sort()
	var out: Array = []
	for p in pts:
		if out.is_empty() or absf(float(p) - float(out[out.size() - 1])) > 0.000001:
			out.append(p)
	return out


# --- timecode ----------------------------------------------------------------------------------------------------------------------------------------

static func timecode(t: float, fps: float) -> String:
	var f := maxi(1, int(roundf(fps)))
	var total := int(roundf(maxf(0.0, t) * fps))
	var ff := total % f
	var secs := total / f
	return "%02d:%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60, ff]


static func short_time(t: float) -> String:
	var secs := maxf(0.0, t)
	if secs >= 60.0:
		return "%d:%04.1f" % [int(secs) / 60, fmod(secs, 60.0)]
	return "%.1fs" % secs


# --- save / load ----------------------------------------------------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"format": FORMAT, "name": name, "next_id": next_id, "current_seq": current_seq, "media": media, "seqs": seqs}


func to_json() -> String:
	return JSON.stringify(to_dict())


func from_dict(d: Dictionary) -> bool:
	if int(d.get("format", 0)) != FORMAT:
		return false
	name = String(d.get("name", "Untitled"))
	next_id = int(d.get("next_id", 1))
	current_seq = int(d.get("current_seq", 0))
	media = (d.get("media", []) as Array).duplicate(true)
	seqs = (d.get("seqs", []) as Array).duplicate(true)
	_normalise()
	return true


func from_json(text: String) -> bool:
	var v: Variant = JSON.parse_string(text)
	if typeof(v) != TYPE_DICTIONARY:
		return false
	return from_dict(v as Dictionary)


## JSON turns every number into a float; put the ints back where the code relies on them.
func _normalise() -> void:
	for m in media:
		var d: Dictionary = m
		d["id"] = int(d["id"])
		d["w"] = int(d.get("w", 0))
		d["h"] = int(d.get("h", 0))
	for s in seqs:
		var sq: Dictionary = s
		for k in ["id", "w", "h", "vtracks", "atracks"]:
			sq[k] = int(sq[k])
		for c in sq["clips"]:
			var cd: Dictionary = c
			for k in ["id", "media", "link", "size"]:
				cd[k] = int(cd.get(k, 0))
	if find_seq_index(current_seq) < 0 and not seqs.is_empty():
		current_seq = int((seqs[0] as Dictionary)["id"])


func find_seq_index(id: int) -> int:
	for i in seqs.size():
		if int((seqs[i] as Dictionary)["id"]) == id:
			return i
	return -1
