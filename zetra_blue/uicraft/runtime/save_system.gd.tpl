extends Node
## SaveSystem (written by UICraft). Save slots stored as JSON in user://saves/.
##
## Easiest use: put a node in the group "persist" and give it two methods:
##     func save_data() -> Dictionary: return {"hp": hp, "pos": SaveSystem.encode(position)}
##     func load_data(d: Dictionary) -> void: hp = d["hp"]; position = SaveSystem.decode(d["pos"])
## Then SaveSystem.save_slot(1) and SaveSystem.load_slot(1). Plain values you want to keep without a node
## go in SaveSystem.data (a Dictionary). Godot types (Vector2, Color ...) are not JSON: use encode() / decode().
## Slot 0 is the autosave.

signal saved(slot: int)
signal loaded(slot: int)

const DIR := "user://saves"
const VERSION := 1
const CONFIG_PATH := "res://uicraft/ui_config.json"

var slots := 3
var current_slot := 1
var playtime := 0.0
var playing := false          # true while a game is running (set by the main menu), pauses autosave otherwise
var data: Dictionary = {}
var _timer: Timer


func _ready() -> void:
	var autosave := true
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			slots = clampi(int((parsed as Dictionary).get("save_slots", 3)), 1, 30)
			autosave = bool((parsed as Dictionary).get("autosave", true))
	DirAccess.make_dir_recursive_absolute(DIR)
	_timer = Timer.new()
	_timer.wait_time = 120.0
	_timer.timeout.connect(_autosave)
	add_child(_timer)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("get_value") and bool(gs.call("feature", "autosave")):
		autosave = bool(gs.call("get_value", "autosave"))
	set_autosave(autosave)


## Turns the 2 minute autosave on or off.
func set_autosave(on: bool) -> void:
	if _timer == null:
		return
	if on and _timer.is_stopped():
		_timer.start()
	elif not on:
		_timer.stop()


func _autosave() -> void:
	if playing:
		save_slot(0)


func _process(delta: float) -> void:
	if playing:
		playtime += delta


func encode(value: Variant) -> String:
	return var_to_str(value)


func decode(text: String) -> Variant:
	return str_to_var(text)


func reset() -> void:
	data = {}
	playtime = 0.0


func path_of(slot: int) -> String:
	return "%s/slot_%d.json" % [DIR, slot]


func save_slot(slot: int, meta: Dictionary = {}) -> bool:
	var persist := {}
	for n in get_tree().get_nodes_in_group("persist"):
		if n.has_method("save_data"):
			persist[str(n.get_path())] = n.call("save_data")
	var scene := ""
	if get_tree().current_scene != null:
		scene = get_tree().current_scene.scene_file_path
	var blob := {"version": VERSION, "time": Time.get_unix_time_from_system(), "playtime": playtime,
			"scene": scene, "data": data, "persist": persist, "meta": meta}
	var tmp := path_of(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SaveSystem: could not write %s" % tmp)
		return false
	f.store_string(JSON.stringify(blob))
	f.close()
	DirAccess.rename_absolute(tmp, path_of(slot))     # write then rename: a crash never leaves a half file
	current_slot = slot if slot > 0 else current_slot
	saved.emit(slot)
	return true


func read_slot(slot: int) -> Dictionary:
	if not FileAccess.file_exists(path_of(slot)):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path_of(slot)))
	return parsed if parsed is Dictionary else {}


func has_slot(slot: int) -> bool:
	return not read_slot(slot).is_empty()


func delete_slot(slot: int) -> void:
	if FileAccess.file_exists(path_of(slot)):
		DirAccess.remove_absolute(path_of(slot))


## The slot saved most recently (0 = autosave), or -1 if there are no saves.
func latest_slot() -> int:
	var best := -1
	var best_time := -1.0
	for s in range(0, slots + 1):
		var b := read_slot(s)
		if not b.is_empty() and float(b.get("time", 0.0)) > best_time:
			best_time = float(b.get("time", 0.0))
			best = s
	return best


func format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


## {exists, when, playtime, scene} for a slot, for drawing a save list.
func slot_info(slot: int) -> Dictionary:
	var b := read_slot(slot)
	if b.is_empty():
		return {"exists": false}
	return {"exists": true, "when": Time.get_datetime_string_from_unix_time(int(b.get("time", 0)), true),
			"playtime": format_time(float(b.get("playtime", 0.0))), "scene": String(b.get("scene", ""))}


func load_slot(slot: int) -> bool:
	var blob := read_slot(slot)
	if blob.is_empty():
		return false
	data = blob.get("data", {})
	playtime = float(blob.get("playtime", 0.0))
	current_slot = slot if slot > 0 else current_slot
	_finish_load.call_deferred(blob, slot)
	return true


func _finish_load(blob: Dictionary, slot: int) -> void:
	get_tree().paused = false
	var scene := String(blob.get("scene", ""))
	if scene != "" and ResourceLoader.exists(scene):
		get_tree().change_scene_to_file(scene)
		await get_tree().process_frame
		await get_tree().process_frame
	var persist: Dictionary = blob.get("persist", {})
	for p in persist:
		var n := get_node_or_null(NodePath(String(p)))
		if n != null and n.has_method("load_data"):
			n.call("load_data", persist[p])
	playing = true
	var pm := get_node_or_null("/root/PauseMenu")
	if pm != null:
		pm.set("enabled", true)
	loaded.emit(slot)
