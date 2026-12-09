extends Node
## Preview scene written by DialogCraft: plays the timeline named in res://dialogcraft/preview.json.


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var dc := get_node_or_null("/root/DialogCraft")
	if dc == null:
		dc = (load("res://dialogcraft/dialog_runtime.gd") as GDScript).new()
		dc.name = "DialogCraft"
		get_tree().root.add_child(dc)
		await get_tree().process_frame
	add_child((load("res://dialogcraft/dialog_box.gd") as GDScript).new())
	var req = JSON.parse_string(FileAccess.get_file_as_string("res://dialogcraft/preview.json"))
	var id := ""
	if req is Dictionary:
		id = String((req as Dictionary).get("timeline", ""))
	dc.call("start", id)
	await dc.finished
	var l := Label.new()
	l.text = "Timeline finished. Close this window."
	l.position = Vector2(20, 20)
	add_child(l)
