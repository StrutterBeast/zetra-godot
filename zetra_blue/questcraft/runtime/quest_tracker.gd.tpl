extends VBoxContainer
## Quest tracker (written by QuestCraft): a small list of your active quests and their objectives.
## Add it to your HUD:  $HUD.add_child(preload("res://questcraft/quest_tracker.gd").new())
## It refreshes itself when a quest starts, changes or finishes.

const THEME_PATH := "res://uicraft/ui_theme.tres"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	var ql := get_node_or_null("/root/QuestLog")
	if ql == null:
		return
	for sig in ["quest_started", "quest_updated", "quest_ready", "quest_completed"]:
		ql.connect(sig, _refresh_any)
	_refresh()


func _refresh_any(_a = null, _b = null) -> void:
	_refresh.call_deferred()


func _refresh() -> void:
	for c in get_children():
		c.queue_free()
	var ql := get_node_or_null("/root/QuestLog")
	if ql == null:
		return
	for id in ql.call("active"):
		var head := Label.new()
		head.text = String(ql.call("title_of", id)) + ("  (hand in)" if String(ql.call("status", id)) == "ready" else "")
		head.add_theme_font_size_override("font_size", 18)
		add_child(head)
		var objectives: Array = (ql.get("quests")[id] as Dictionary).get("objectives", [])
		for i in objectives.size():
			var l := Label.new()
			l.text = "  - " + String(ql.call("objective_text", id, i))
			l.modulate = Color(1, 1, 1, 0.55) if bool(ql.call("is_objective_done", id, i)) else Color.WHITE
			add_child(l)
