extends VBoxContainer
## Achievement list screen (written by AchieveCraft). add_child(preload("res://achievecraft/achievement_list.gd").new())

const THEME_PATH := "res://uicraft/ui_theme.tres"


func _ready() -> void:
	if ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	var a := get_node_or_null("/root/Achievements")
	if a == null:
		return
	a.connect("unlocked", _refresh_any)
	_refresh()


func _refresh_any(_id = null) -> void:
	_refresh.call_deferred()


func _refresh() -> void:
	for c in get_children():
		c.queue_free()
	var a := get_node_or_null("/root/Achievements")
	if a == null:
		return
	var defs: Dictionary = a.get("defs")
	for id in a.get("order"):
		var d: Dictionary = defs[id]
		var got: bool = a.call("is_unlocked", id)
		var hidden := bool(d.get("hidden", false)) and not got
		var row := Label.new()
		if hidden:
			row.text = "???  (hidden)"
		else:
			var pct := int(float(a.call("progress", id)) * 100.0)
			row.text = "%s  %s  -  %s" % ["[x]" if got else "[%d%%]" % pct, String(d.get("title", id)), String(d.get("description", ""))]
		row.modulate = Color.WHITE if got else Color(1, 1, 1, 0.55)
		add_child(row)
