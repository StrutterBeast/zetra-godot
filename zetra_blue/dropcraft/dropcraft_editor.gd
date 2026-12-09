@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## DropCraft (Zetra Red > vrTuber): a node graph that drops things on your VTuber.
##
## Build the graph from nodes. A Trigger (chat command, bits, channel point redeem, hotkey, raid or manual)
## goes through optional Logic (Cooldown, Chance, Scale by bits) into a Drop effect (an anvil, a ball, a crate
## or your own image falls on the avatar). Items are listed on the Items tab. A finished setup can be exported
## as one shareable pack file (images included) and imported by someone else.
## The one Build button writes res://dropcraft/graph.json, the stage and the runtime, and installs the
## autoload "DropCraft". If VTuberCraft's VTuberTracker is in the project, every hit bonks the head.

const Stage := preload("res://addons/zetra_blue/dropcraft/drop_stage.gd")
const OUT := "res://dropcraft"
const GRAPH_PATH := "res://dropcraft/graph.json"
const PACKS := "res://dropcraft/packs"
const ITEM_DIR := "res://dropcraft/items"
const SRC_RUNTIME := "res://addons/zetra_blue/dropcraft/runtime/dropcraft.gd.tpl"
const SRC_STAGE := "res://addons/zetra_blue/dropcraft/drop_stage.gd"
const SHAPES := ["anvil", "ball", "crate"]
const IN_COLOR := Color("5aa9ff")

# [key, label, kind, default, options]
const SPEC := {
	"trigger": {"title": "Trigger", "in": false, "out": true, "fields": [
		["kind", "Kind", "opt", "command", ["command", "bits", "redeem", "hotkey", "raid", "manual"]],
		["value", "Value", "text", "!anvil"]]},
	"cooldown": {"title": "Cooldown", "in": true, "out": true, "fields": [["seconds", "Seconds", "num", 5]]},
	"chance": {"title": "Chance", "in": true, "out": true, "fields": [["percent", "Percent", "num", 50]]},
	"scale": {"title": "Scale by bits", "in": true, "out": true, "fields": [["bits_per_item", "Bits per item", "num", 100], ["max_items", "Max items", "num", 10]]},
	"drop": {"title": "Drop item", "in": true, "out": false, "fields": [
		["item", "Item", "item", "anvil"], ["count", "Count", "num", 1], ["spread", "Spread px", "num", 40],
		["speed", "Fall speed", "num", 500], ["height", "Start height", "num", 100], ["sound", "Sound", "text", ""]]},
}
const NEW_TYPES := ["trigger", "cooldown", "chance", "scale", "drop"]

const DEFAULT_ITEMS := "anvil | anvil | 120\nball | ball | 90\ncrate | crate | 100"

var _nodes: Dictionary = {}
var _settings := {"port": 8750, "twitch_channel": "", "auto_start": true}
var _items_text := DEFAULT_ITEMS
var _dirty := false
var _loading := false
var _graph: GraphEdit
var _items_edit: TextEdit
var _status: Label
var _type_pick: OptionButton
var _item_pick: OptionButton
var _item_buttons: Array = []   # [OptionButton, node id]
var _preview: Control
var _stage
var _f_port: SpinBox
var _f_channel: LineEdit
var _f_auto: CheckBox
var _pack_name: LineEdit
var _pack_path: LineEdit


func _get_id() -> String:
	return "dropcraft"


func _get_title() -> String:
	return "DropCraft"


func _get_icon_name() -> String:
	return "GraphEdit"


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _save_changes() -> void:
	if _dirty and _graph != null:
		_write_graph()


# --- data -------------------------------------------------------------------------------------------

func _default_nodes() -> Dictionary:
	return {
		"n1": {"type": "trigger", "x": 20, "y": 20, "params": {"kind": "command", "value": "!anvil"}},
		"n2": {"type": "cooldown", "x": 280, "y": 20, "params": {"seconds": 5}},
		"n3": {"type": "drop", "x": 540, "y": 20, "params": {"item": "anvil", "count": 1, "spread": 40, "speed": 500, "height": 100, "sound": ""}},
		"n4": {"type": "trigger", "x": 20, "y": 220, "params": {"kind": "bits", "value": "100"}},
		"n5": {"type": "scale", "x": 280, "y": 220, "params": {"bits_per_item": 100, "max_items": 10}},
		"n6": {"type": "drop", "x": 540, "y": 220, "params": {"item": "ball", "count": 1, "spread": 80, "speed": 400, "height": 100, "sound": ""}},
	}


func _default_links() -> Array:
	return [{"from": "n1", "to": "n2"}, {"from": "n2", "to": "n3"}, {"from": "n4", "to": "n5"}, {"from": "n5", "to": "n6"}]


func _load_graph() -> Array:
	_nodes = _default_nodes()
	var links := _default_links()
	if not FileAccess.file_exists(GRAPH_PATH):
		return links
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(GRAPH_PATH))
	if not (parsed is Dictionary):
		return links
	var d: Dictionary = parsed
	if d.get("nodes") is Array and not (d["nodes"] as Array).is_empty():
		_nodes = {}
		for n in (d["nodes"] as Array):
			_nodes[String(n["id"])] = {"type": String(n["type"]), "x": float(n.get("x", 0)), "y": float(n.get("y", 0)), "params": n.get("params", {})}
		links = d.get("links", [])
	_items_text = String(d.get("items_text", DEFAULT_ITEMS))
	for k in ["port", "twitch_channel", "auto_start"]:
		if d.has(k):
			_settings[k] = d[k]
	return links


func _parse_items(text: String) -> Dictionary:
	var out := {}
	for line in text.split("\n"):
		var p := line.split("|")
		var id := p[0].strip_edges()
		if id == "":
			continue
		var what := p[1].strip_edges() if p.size() > 1 else "ball"
		var item := {"size": float(p[2].strip_edges()) if p.size() > 2 and p[2].strip_edges().is_valid_float() else 96.0}
		if SHAPES.has(what):
			item["shape"] = what
		else:
			item["image"] = what
			item["shape"] = "ball"
		out[id] = item
	return out


func _item_ids() -> Array:
	return _parse_items(_items_edit.text if _items_edit != null else _items_text).keys()


func _collect() -> Dictionary:
	for c in _graph.get_children():
		if c is GraphNode and _nodes.has(String(c.name)):
			_nodes[String(c.name)]["x"] = (c as GraphNode).position_offset.x
			_nodes[String(c.name)]["y"] = (c as GraphNode).position_offset.y
	var nodes: Array = []
	for id in _nodes:
		var n: Dictionary = _nodes[id]
		nodes.append({"id": id, "type": n["type"], "x": n["x"], "y": n["y"], "params": n["params"]})
	var links: Array = []
	for c in _graph.get_connection_list():
		links.append({"from": String(c["from_node"]), "to": String(c["to_node"])})
	_settings["port"] = int(_f_port.value)
	_settings["twitch_channel"] = _f_channel.text.strip_edges()
	_settings["auto_start"] = _f_auto.button_pressed
	return {"version": 1, "nodes": nodes, "links": links, "items_text": _items_edit.text, "items": _parse_items(_items_edit.text),
			"port": _settings["port"], "twitch_channel": _settings["twitch_channel"], "auto_start": _settings["auto_start"]}


func _write_graph() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(GRAPH_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % GRAPH_PATH)
		return false
	f.store_string(JSON.stringify(_collect(), "\t"))
	f.close()
	_dirty = false
	return true


# --- UI ---------------------------------------------------------------------------------------------

func _register() -> void:
	var links := _load_graph()
	var bar := HBoxContainer.new()
	add_child(bar)
	for spec in [["Save", _save_pressed, "Write res://dropcraft/graph.json now"],
			["Test drop", _test_drop, "Drop the chosen item in the preview below"],
			["Build", _make_all, "Save, then write the stage and the DropCraft runtime and install its autoload"]]:
		var b := Button.new()
		b.text = spec[0]
		b.pressed.connect(spec[1])
		b.tooltip_text = spec[2]
		bar.add_child(b)
		if spec[0] == "Test drop":
			_item_pick = OptionButton.new()
			bar.add_child(_item_pick)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(_status)

	var main := HSplitContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(main)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 260
	main.add_child(side)
	var add_row := HBoxContainer.new()
	side.add_child(add_row)
	_type_pick = OptionButton.new()
	for t in NEW_TYPES:
		_type_pick.add_item(String(SPEC[t]["title"]))
	add_row.add_child(_type_pick)
	var add_b := Button.new()
	add_b.text = "Add node"
	add_b.pressed.connect(_add_node_pressed)
	add_row.add_child(add_b)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(tabs)
	_build_items_tab(tabs)
	_build_settings_tab(tabs)
	_build_pack_tab(tabs)

	var right := VSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	_graph = GraphEdit.new()
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.custom_minimum_size.y = 260
	_graph.connection_request.connect(_on_connect)
	_graph.disconnection_request.connect(_on_disconnect)
	_graph.delete_nodes_request.connect(_on_delete_nodes)
	_graph.end_node_move.connect(func(): _dirty = true)
	right.add_child(_graph)
	_preview = Preview.new()
	_preview.custom_minimum_size.y = 200
	_stage = Stage.new()
	_preview.add_child(_stage)
	right.add_child(_preview)

	_loading = true
	for id in _nodes:
		_make_node(String(id), _nodes[id])
	for l in links:
		if _nodes.has(String(l["from"])) and _nodes.has(String(l["to"])):
			_graph.connect_node(StringName(String(l["from"])), 0, StringName(String(l["to"])), 0)
	_loading = false
	_refresh_items()


func _build_items_tab(tabs: TabContainer) -> void:
	var box := VBoxContainer.new()
	box.name = "Items"
	tabs.add_child(box)
	var l := Label.new()
	l.text = "One per line:  id | anvil, ball, crate or an image path | size"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	_items_edit = TextEdit.new()
	_items_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items_edit.text = _items_text
	_items_edit.text_changed.connect(_on_items_changed)
	box.add_child(_items_edit)


func _on_items_changed() -> void:
	_dirty = true
	_refresh_items()


func _build_settings_tab(tabs: TabContainer) -> void:
	var box := VBoxContainer.new()
	box.name = "Settings"
	tabs.add_child(box)
	_f_port = SpinBox.new()
	_f_port.min_value = 1024
	_f_port.max_value = 65535
	_f_port.value = float(_settings["port"])
	_f_port.value_changed.connect(func(_v): _dirty = true)
	_row(box, "Port", _f_port)
	_f_channel = LineEdit.new()
	_f_channel.placeholder_text = "your Twitch channel (optional)"
	_f_channel.text = String(_settings["twitch_channel"])
	_f_channel.text_changed.connect(func(_t): _dirty = true)
	_row(box, "Twitch", _f_channel)
	_f_auto = CheckBox.new()
	_f_auto.text = "Start when the game starts"
	_f_auto.button_pressed = bool(_settings["auto_start"])
	_f_auto.toggled.connect(func(_b): _dirty = true)
	box.add_child(_f_auto)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "Chat commands and bits are read from your Twitch chat (read only). Redeems and anything else: have Streamer.bot (or similar) open  http://127.0.0.1:PORT/fire?kind=redeem&value=Anvil&amount=1"
	box.add_child(help)


func _build_pack_tab(tabs: TabContainer) -> void:
	var box := VBoxContainer.new()
	box.name = "Packs"
	tabs.add_child(box)
	var l := Label.new()
	l.text = "A pack is one file with your items (images included) and nodes, to share or load."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	_pack_name = LineEdit.new()
	_pack_name.placeholder_text = "pack name"
	box.add_child(_pack_name)
	var e := Button.new()
	e.text = "Export pack"
	e.pressed.connect(_export_pack)
	box.add_child(e)
	_pack_path = LineEdit.new()
	_pack_path.placeholder_text = "path of a .dropkit.json to import"
	box.add_child(_pack_path)
	var i := Button.new()
	i.text = "Import pack (adds to this graph)"
	i.pressed.connect(_import_pack)
	box.add_child(i)


func _row(parent: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 80
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)


# --- nodes ------------------------------------------------------------------------------------------

func _make_node(id: String, d: Dictionary) -> void:
	var spec: Dictionary = SPEC[String(d["type"])]
	var gn := GraphNode.new()
	gn.name = id
	gn.title = String(spec["title"])
	gn.position_offset = Vector2(float(d["x"]), float(d["y"]))
	gn.custom_minimum_size = Vector2(230, 0)
	var params: Dictionary = d["params"]
	for f in (spec["fields"] as Array):
		var key := String(f[0])
		if not params.has(key):
			params[key] = f[3]
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = String(f[1])
		l.custom_minimum_size.x = 85
		row.add_child(l)
		var w: Control
		match String(f[2]):
			"num":
				var s := SpinBox.new()
				s.min_value = 0
				s.max_value = 100000
				s.step = 1
				s.value = float(params[key])
				s.value_changed.connect(_on_num.bind(id, key))
				w = s
			"opt":
				var o := OptionButton.new()
				for v in (f[4] as Array):
					o.add_item(String(v))
				o.select(maxi((f[4] as Array).find(String(params[key])), 0))
				o.item_selected.connect(_on_opt.bind(id, key, o))
				w = o
			"item":
				var o2 := OptionButton.new()
				_item_buttons.append([o2, id])
				o2.item_selected.connect(_on_opt.bind(id, key, o2))
				w = o2
			_:
				var t := LineEdit.new()
				t.text = String(params[key])
				t.text_changed.connect(_on_text.bind(id, key))
				w = t
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(w)
		gn.add_child(row)
	d["params"] = params
	var col := IN_COLOR
	gn.set_slot(0, bool(spec["in"]), 0, col, bool(spec["out"]), 0, col)
	_graph.add_child(gn)


func _on_num(v: float, id: String, key: String) -> void:
	if _loading or not _nodes.has(id):
		return
	(_nodes[id]["params"] as Dictionary)[key] = v
	_dirty = true


func _on_text(v: String, id: String, key: String) -> void:
	if _loading or not _nodes.has(id):
		return
	(_nodes[id]["params"] as Dictionary)[key] = v
	_dirty = true


func _on_opt(index: int, id: String, key: String, button: OptionButton) -> void:
	if _loading or not _nodes.has(id):
		return
	(_nodes[id]["params"] as Dictionary)[key] = button.get_item_text(index)
	_dirty = true


func _refresh_items() -> void:
	var ids := _item_ids()
	var alive: Array = []
	for pair in _item_buttons:
		var b: OptionButton = pair[0]
		if not is_instance_valid(b):
			continue
		alive.append(pair)
		var cur := String((_nodes.get(String(pair[1]), {}).get("params", {}) as Dictionary).get("item", ""))
		b.clear()
		for i in ids:
			b.add_item(String(i))
		b.select(maxi(ids.find(cur), 0))
		if ids.size() > 0 and _nodes.has(String(pair[1])):
			(_nodes[String(pair[1])]["params"] as Dictionary)["item"] = b.get_item_text(b.selected)
	_item_buttons = alive
	if _item_pick != null:
		var keep := _item_pick.get_item_text(_item_pick.selected) if _item_pick.item_count > 0 else ""
		_item_pick.clear()
		for i in ids:
			_item_pick.add_item(String(i))
		_item_pick.select(maxi(ids.find(keep), 0))
	if _stage != null:
		_stage.items = _parse_items(_items_edit.text)


func _new_id() -> String:
	var n := 1
	while _nodes.has("n%d" % n):
		n += 1
	return "n%d" % n


func _add_node_pressed() -> void:
	var type: String = NEW_TYPES[_type_pick.selected]
	var params := {}
	var id := _new_id()
	var d := {"type": type, "x": 40.0 + _graph.scroll_offset.x, "y": 40.0 + _graph.scroll_offset.y, "params": params}
	_nodes[id] = d
	_make_node(id, d)
	_refresh_items()
	_dirty = true


func _on_connect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	if from == to:
		return
	_graph.connect_node(from, from_port, to, to_port)
	_dirty = true


func _on_disconnect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	_graph.disconnect_node(from, from_port, to, to_port)
	_dirty = true


func _on_delete_nodes(names: Array) -> void:
	for nm in names:
		for c in _graph.get_connection_list():
			if String(c["from_node"]) == String(nm) or String(c["to_node"]) == String(nm):
				_graph.disconnect_node(c["from_node"], int(c["from_port"]), c["to_node"], int(c["to_port"]))
		var node := _graph.get_node_or_null(NodePath(String(nm)))
		if node != null:
			node.queue_free()
		_nodes.erase(String(nm))
	_dirty = true


# --- test, save, build ------------------------------------------------------------------------------

func _test_drop() -> void:
	if _item_pick.item_count == 0:
		_say("Add an item on the Items tab first.")
		return
	_stage.items = _parse_items(_items_edit.text)
	_stage.drop(_item_pick.get_item_text(_item_pick.selected), 1, 30.0, 500.0, 60.0)


func _save_pressed() -> void:
	if _write_graph():
		_say("Saved %s" % GRAPH_PATH)


func _problems() -> PackedStringArray:
	var out: PackedStringArray = []
	var ids := _item_ids()
	var targets := {}
	for c in _graph.get_connection_list():
		targets[String(c["to_node"])] = true
	for id in _nodes:
		var n: Dictionary = _nodes[id]
		var t := String(n["type"])
		if t == "drop":
			if not ids.has(String((n["params"] as Dictionary).get("item", ""))):
				out.append("Drop node %s uses an item that is not on the Items tab." % id)
			if not targets.has(String(id)):
				out.append("Drop node %s has nothing leading into it, so it never runs." % id)
		elif t != "trigger" and not targets.has(String(id)):
			out.append("%s node %s has nothing leading into it." % [SPEC[t]["title"], id])
	return out


func _make_all() -> void:
	var problems := _problems()
	if not _write_graph():
		return
	for pair in [[SRC_RUNTIME, "%s/dropcraft.gd" % OUT], [SRC_STAGE, "%s/drop_stage.gd" % OUT]]:
		var src := FileAccess.get_file_as_string(String(pair[0]))
		if src == "":
			_say("Missing template %s" % pair[0])
			return
		var f := FileAccess.open(String(pair[1]), FileAccess.WRITE)
		if f == null:
			_say("Could not write %s" % pair[1])
			return
		f.store_string(src)
		f.close()
	ProjectSettings.set_setting("autoload/DropCraft", "*%s/dropcraft.gd" % OUT)
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	var msg := "Done: DropCraft is installed in %s. If it is not listed in Project Settings > Globals, restart Godot once." % OUT
	if not problems.is_empty():
		msg += " Notes: " + " ".join(problems)
	_say(msg)


# --- packs ------------------------------------------------------------------------------------------

func _export_pack() -> void:
	var pname := _pack_name.text.strip_edges().to_snake_case()
	if pname == "":
		_say("Type a pack name first.")
		return
	var d := _collect()
	var images := {}
	var lines: PackedStringArray = []
	for raw in _items_edit.text.split("\n"):
		var line := raw
		var p := raw.split("|")
		if p.size() > 1 and not SHAPES.has(p[1].strip_edges()) and FileAccess.file_exists(p[1].strip_edges()):
			var path := p[1].strip_edges()
			var file := path.get_file()
			images[file] = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path))
			p[1] = " pack:%s " % file
			line = "|".join(p)
		lines.append(line)
	d["items_text"] = "\n".join(lines)
	d.erase("items")
	d.erase("port")
	d.erase("twitch_channel")
	d.erase("auto_start")
	var pack := {"format": "dropkit", "version": 1, "name": pname, "graph": d, "images": images}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PACKS))
	var path_out := "%s/%s.dropkit.json" % [PACKS, pname]
	var f := FileAccess.open(path_out, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % path_out)
		return
	f.store_string(JSON.stringify(pack))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Exported %s. Share that file; others use Import pack." % path_out)


func _import_pack() -> void:
	var path := _pack_path.text.strip_edges()
	if path == "" or not FileAccess.file_exists(path):
		_say("File not found: %s" % path)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or String((parsed as Dictionary).get("format", "")) != "dropkit":
		_say("That is not a DropCraft pack.")
		return
	var pack: Dictionary = parsed
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ITEM_DIR))
	var images: Dictionary = pack.get("images", {})
	for file in images:
		var safe := String(file).get_file()
		var fh := FileAccess.open("%s/%s" % [ITEM_DIR, safe], FileAccess.WRITE)
		if fh != null:
			fh.store_buffer(Marshalls.base64_to_raw(String(images[file])))
			fh.close()
	var g: Dictionary = pack.get("graph", {})
	var have := _item_ids()
	var add_lines: PackedStringArray = []
	for raw in String(g.get("items_text", "")).split("\n"):
		var line := raw
		var p := raw.split("|")
		if p.size() > 1 and p[1].strip_edges().begins_with("pack:"):
			p[1] = " %s/%s " % [ITEM_DIR, p[1].strip_edges().trim_prefix("pack:")]
			line = "|".join(p)
		if p[0].strip_edges() != "" and not have.has(p[0].strip_edges()):
			add_lines.append(line)
	if not add_lines.is_empty():
		_items_edit.text = _items_edit.text.strip_edges() + "\n" + "\n".join(add_lines)
	var remap := {}
	var links: Array = []
	_loading = true
	for n in (g.get("nodes", []) as Array):
		if not SPEC.has(String(n["type"])):
			continue
		var id := _new_id()
		remap[String(n["id"])] = id
		var d := {"type": String(n["type"]), "x": float(n.get("x", 0)) + 40.0, "y": float(n.get("y", 0)) + 420.0, "params": (n.get("params", {}) as Dictionary).duplicate(true)}
		_nodes[id] = d
		_make_node(id, d)
	for l in (g.get("links", []) as Array):
		if remap.has(String(l["from"])) and remap.has(String(l["to"])):
			_graph.connect_node(StringName(String(remap[String(l["from"])])), 0, StringName(String(remap[String(l["to"])])), 0)
	_loading = false
	_refresh_items()
	_dirty = true
	_say("Imported %d node(s) from %s. They are below your existing nodes." % [remap.size(), path])


# --- preview ----------------------------------------------------------------------------------------

class Preview extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.1))
		var c := Vector2(size.x * 0.5, size.y * 0.6)
		draw_circle(c + Vector2(0, 60), 40.0, Color(0.2, 0.25, 0.35))
		draw_circle(c, 34.0, Color(0.35, 0.42, 0.55))
		draw_string(ThemeDB.fallback_font, Vector2(8, 18), "Preview: items fall on this head", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.5))
