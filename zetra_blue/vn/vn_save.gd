@tool
class_name VNSave
extends RefCounted
## Safe save games for the Zetra Blue visual novel player (v2.13.0).
##
## Slots are files in user://vn_saves/ ("slot_1.vnsave" ... "auto", "quick"). Every write is safe:
##   1. the new save is written to a temporary file and read back (it must parse and its checksum must match),
##   2. the previous save is kept as "<slot>.vnsave.bak",
##   3. only then does the temporary file replace the real one.
## A crash, a full disk or a power cut at any point leaves the old save intact. A damaged save is
## never loaded: read() falls back to the .bak copy, and if that is damaged too it returns a clear
## error instead of crashing. Nothing here throws.
##
## File layout: first line = md5 of the rest, then JSON { format, story, title, saved_at, label, thumb, state }.

const SAVE_DIR := "user://vn_saves"
const FORMAT := 1
const MANUAL_SLOTS := 12
const AUTO := "auto"
const QUICK := "quick"
const THUMB_SIZE := Vector2i(256, 144)


static func slot_ids() -> Array[String]:
	var out: Array[String] = [AUTO, QUICK]
	for i in range(1, MANUAL_SLOTS + 1):
		out.append(str(i))
	return out


static func slot_label(slot: String) -> String:
	match slot:
		AUTO:
			return "Autosave"
		QUICK:
			return "Quick save"
	return "Slot %s" % slot


static func path_for(slot: String, dir: String = SAVE_DIR) -> String:
	return "%s/slot_%s.vnsave" % [dir, _clean(slot)]


static func _clean(slot: String) -> String:
	var out := ""
	for ch in slot:
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
	return out if out != "" else "x"


## Saves `state` into `slot`. Returns { ok, error }.
static func write(slot: String, state: Dictionary, story_key: String, title: String = "", label: String = "", thumb: Image = null, dir: String = SAVE_DIR) -> Dictionary:
	var payload := {
		"format": FORMAT,
		"story": story_key,
		"title": title,
		"saved_at": int(Time.get_unix_time_from_system()),
		"label": label,
		"thumb": _encode_thumb(thumb),
		"state": state,
	}
	var body := JSON.stringify(payload, "", true)
	var text := body.md5_text() + "\n" + body
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		return {"ok": false, "error": "Could not create the save folder %s." % dir}
	var final_path := path_for(slot, dir)
	var tmp_path := final_path + ".tmp"
	var bak_path := final_path + ".bak"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "Could not write %s (error %d)." % [tmp_path, FileAccess.get_open_error()]}
	f.store_string(text)
	f.flush()
	f.close()
	# Read it back before it is allowed to replace anything.
	var check := _read_file(tmp_path)
	if not bool(check["ok"]):
		DirAccess.remove_absolute(tmp_path)
		return {"ok": false, "error": "The save could not be verified after writing (%s). The old save was kept." % check["error"]}
	var had_old := FileAccess.file_exists(final_path)
	if had_old:
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_path)
		if DirAccess.rename_absolute(final_path, bak_path) != OK:
			DirAccess.remove_absolute(tmp_path)
			return {"ok": false, "error": "Could not keep a backup of the old save. Nothing was changed."}
	if DirAccess.rename_absolute(tmp_path, final_path) != OK:
		if had_old:
			DirAccess.rename_absolute(bak_path, final_path)  # put the old save back
		DirAccess.remove_absolute(tmp_path)
		return {"ok": false, "error": "Could not move the new save into place. The old save was kept."}
	return {"ok": true, "error": ""}


## Loads a slot. Returns { ok, state, info, error, recovered } ; `recovered` is true when the .bak copy was used.
static func read(slot: String, dir: String = SAVE_DIR) -> Dictionary:
	var path := path_for(slot, dir)
	var res := _read_file(path)
	if bool(res["ok"]):
		return {"ok": true, "state": res["data"]["state"], "info": _info_from(slot, res["data"]), "error": "", "recovered": false}
	var first_error := String(res["error"])
	var bak := _read_file(path + ".bak")
	if bool(bak["ok"]):
		return {"ok": true, "state": bak["data"]["state"], "info": _info_from(slot, bak["data"]), "error": "", "recovered": true}
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
		return {"ok": false, "state": {}, "info": {}, "error": "This slot is empty.", "recovered": false}
	return {"ok": false, "state": {}, "info": {}, "error": "This save is damaged (%s) and has no usable backup." % first_error, "recovered": false}


static func exists(slot: String, dir: String = SAVE_DIR) -> bool:
	return FileAccess.file_exists(path_for(slot, dir)) or FileAccess.file_exists(path_for(slot, dir) + ".bak")


static func delete(slot: String, dir: String = SAVE_DIR) -> void:
	var path := path_for(slot, dir)
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Info for every slot: { slot, name, exists, damaged, saved_at, title, label, thumb (Texture2D or null) }.
static func list_slots(dir: String = SAVE_DIR) -> Array:
	var out: Array = []
	for slot in slot_ids():
		var entry := {"slot": slot, "name": slot_label(slot), "exists": false, "damaged": false, "saved_at": 0, "title": "", "label": "", "thumb": null}
		if exists(slot, dir):
			var r := read(slot, dir)
			if bool(r["ok"]):
				var i: Dictionary = r["info"]
				entry["exists"] = true
				entry["saved_at"] = i["saved_at"]
				entry["title"] = i["title"]
				entry["label"] = i["label"]
				entry["thumb"] = i["thumb"]
			else:
				entry["exists"] = true
				entry["damaged"] = true
		out.append(entry)
	return out


static func format_time(unix: int) -> String:
	if unix <= 0:
		return ""
	var d := Time.get_datetime_dict_from_unix_time(unix)
	return "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]


# --- Internals -------------------------------------------------------------------------------

static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "file missing", "data": {}}
	var text := FileAccess.get_file_as_string(path)
	var nl := text.find("\n")
	if nl < 0:
		return {"ok": false, "error": "no checksum line", "data": {}}
	var body := text.substr(nl + 1)
	if text.substr(0, nl) != body.md5_text():
		return {"ok": false, "error": "checksum does not match", "data": {}}
	var data = JSON.parse_string(body)
	if not (data is Dictionary) or not ((data as Dictionary).get("state") is Dictionary):
		return {"ok": false, "error": "not a save file", "data": {}}
	if int(data.get("format", 0)) > FORMAT:
		return {"ok": false, "error": "made by a newer version", "data": {}}
	data["state"] = _normalize(data["state"])
	return {"ok": true, "error": "", "data": data}


## JSON turns every number into a float. Whole floats become ints again, so "{gold}" shows 5, not 5.0.
static func _normalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if is_equal_approx(v, round(v)) and absf(v) < 1.0e15 else v
		TYPE_DICTIONARY:
			var d: Dictionary = v
			for k in d.keys():
				d[k] = _normalize(d[k])
			return d
		TYPE_ARRAY:
			var a: Array = v
			for i in a.size():
				a[i] = _normalize(a[i])
			return a
	return v


static func _info_from(slot: String, data: Dictionary) -> Dictionary:
	return {
		"slot": slot,
		"story": String(data.get("story", "")),
		"title": String(data.get("title", "")),
		"label": String(data.get("label", "")),
		"saved_at": int(data.get("saved_at", 0)),
		"thumb": _decode_thumb(String(data.get("thumb", ""))),
	}


static func _encode_thumb(img: Image) -> String:
	if img == null or img.is_empty():
		return ""
	var copy: Image = img.duplicate()
	copy.convert(Image.FORMAT_RGB8)
	copy.resize(THUMB_SIZE.x, THUMB_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return Marshalls.raw_to_base64(copy.save_jpg_to_buffer(0.8))


static func _decode_thumb(b64: String) -> Texture2D:
	if b64 == "":
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(b64)) != OK:
		return null
	return ImageTexture.create_from_image(img)
