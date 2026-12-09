extends Node
## Achievements (written by AchieveCraft, autoload "Achievements").
##     Achievements.add_stat("enemies_killed")        # counts up; unlocks every achievement whose goal is reached
##     Achievements.unlock("first_blood")             # unlock directly
##     Achievements.is_unlocked("first_blood")
## Signals: unlocked(id), stat_changed(stat, value). Saved with the SaveSystem (group "persist").
## Show the list: add_child(preload("res://achievecraft/achievement_list.gd").new())

signal unlocked(id: String)
signal stat_changed(stat: String, value: int)

const DATA_PATH := "res://achievecraft/achievements.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"

var defs: Dictionary = {}
var order: Array = []
var stats: Dictionary = {}
var done: Dictionary = {}

var _layer: CanvasLayer
var _queue: Array = []
var _showing := false


func _ready() -> void:
	add_to_group("persist")
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			defs = (parsed as Dictionary).get("records", {})
			order = (parsed as Dictionary).get("order", defs.keys())
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)


func add_stat(stat: String, amount: int = 1) -> void:
	set_stat(stat, int(stats.get(stat, 0)) + amount)


func set_stat(stat: String, value: int) -> void:
	stats[stat] = value
	stat_changed.emit(stat, value)
	for id in order:
		var d: Dictionary = defs[id]
		if String(d.get("stat", "")) == stat and int(d.get("goal", 0)) > 0 and value >= int(d["goal"]):
			unlock(id)


func unlock(id: String) -> void:
	if not defs.has(id) or done.has(id):
		return
	done[id] = true
	unlocked.emit(id)
	_queue.append(id)
	_pump()


func is_unlocked(id: String) -> bool:
	return done.has(id)


## 0.0 to 1.0
func progress(id: String) -> float:
	if done.has(id):
		return 1.0
	var d: Dictionary = defs.get(id, {})
	var goal := int(d.get("goal", 0))
	if goal <= 0:
		return 0.0
	return clampf(float(int(stats.get(String(d.get("stat", "")), 0))) / float(goal), 0.0, 1.0)


func _pump() -> void:
	if _showing:
		return
	_showing = true
	while not _queue.is_empty():
		var id: String = _queue.pop_front()
		var d: Dictionary = defs[id]
		var panel := PanelContainer.new()
		if ResourceLoader.exists(THEME_PATH):
			panel.theme = load(THEME_PATH) as Theme
		var box := VBoxContainer.new()
		panel.add_child(box)
		var head := Label.new()
		head.text = "Achievement unlocked"
		head.modulate = Color(1, 0.85, 0.3)
		box.add_child(head)
		var title := Label.new()
		title.text = String(d.get("title", id))
		title.add_theme_font_size_override("font_size", 20)
		box.add_child(title)
		var desc := Label.new()
		desc.text = String(d.get("description", ""))
		box.add_child(desc)
		panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		panel.offset_top = 20
		panel.offset_right = -20
		panel.modulate.a = 0.0
		_layer.add_child(panel)
		var tw := create_tween()
		tw.tween_property(panel, "modulate:a", 1.0, 0.25)
		await get_tree().create_timer(3.0).timeout
		var tw2 := create_tween()
		tw2.tween_property(panel, "modulate:a", 0.0, 0.4)
		await tw2.finished
		panel.queue_free()
	_showing = false


func save_data() -> Dictionary:
	return {"stats": stats, "done": done}


func load_data(d: Dictionary) -> void:
	stats = d.get("stats", {})
	done = d.get("done", {})
