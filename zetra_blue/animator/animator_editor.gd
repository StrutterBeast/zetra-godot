@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Animator (Zetra Green tab): a Unity / Unreal style animation state machine editor.
## Parameters, states (nodes you can drag around), transitions (drag from one state's port to another)
## with conditions and blend time. Saves .animated files; "Apply to AnimationTree" turns the graph into a real
## AnimationNodeStateMachine, and the AnimatedController node plays a .animated file at runtime.
## Optional redirect: selecting an AnimationTree in the scene jumps to this tab (turn it off with the checkbox).

const Format := preload("res://addons/zetra_blue/animator/animated_format.gd")
const SETTING_REDIRECT := "zetra/animator/redirect_animation_tree"

var _doc: Dictionary = Format.new_doc()
var _path: String = ""
var _dirty: bool = false
var _sel_state: int = -1
var _sel_trans: int = -1
var _loading: bool = false
var _last_redirected: Node = null

var _title: Label
var _graph: GraphEdit
var _param_list: ItemList
var _p_name: LineEdit
var _p_type: OptionButton
var _p_default: LineEdit
var _s_box: VBoxContainer
var _s_name: LineEdit
var _s_clip: LineEdit
var _s_pick: OptionButton
var _s_speed: SpinBox
var _t_list: ItemList
var _t_box: VBoxContainer
var _t_dur: SpinBox
var _t_exit: CheckBox
var _c_list: ItemList
var _c_param: OptionButton
var _c_op: OptionButton
var _c_val: LineEdit
var _redirect: CheckBox
var _msg: Label
var _open_dlg: FileDialog
var _save_dlg: FileDialog


func _get_id() -> String:
	return "animator"


func _get_title() -> String:
	return "Animator"


func _get_icon_name() -> String:
	return "AnimationTree"


func _register() -> void:
	# --- toolbar ---
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_btn("New", _on_new))
	bar.add_child(_btn("Open .animated", func(): _open_dlg.popup_centered_ratio(0.6)))
	bar.add_child(_btn("Save", _on_save))
	bar.add_child(_btn("Save As", func(): _save_dlg.popup_centered_ratio(0.6)))
	bar.add_child(VSeparator.new())
	bar.add_child(_btn("Add state", _on_add_state))
	bar.add_child(_btn("Delete state", _on_delete_state))
	bar.add_child(_btn("Set as default", _on_set_default))
	bar.add_child(VSeparator.new())
	bar.add_child(_btn("Apply to selected AnimationTree", _on_apply))
	bar.add_child(_btn("Add AnimatedController", _on_add_controller))
	bar.add_child(_btn("Check", _on_check))
	_redirect = CheckBox.new()
	_redirect.text = "Open AnimationTree here"
	_redirect.tooltip_text = "Selecting an AnimationTree in the scene switches to this tab. Godot's own animation panel cannot be removed by a plugin; this just takes you here first."
	var es: EditorSettings = EditorInterface.get_editor_settings()
	_redirect.button_pressed = bool(es.get_setting(SETTING_REDIRECT)) if es.has_setting(SETTING_REDIRECT) else true
	_redirect.toggled.connect(func(on: bool): EditorInterface.get_editor_settings().set_setting(SETTING_REDIRECT, on))
	bar.add_child(_redirect)

	_title = Label.new()
	add_child(_title)

	# --- body ---
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	split.add_child(left)
	_build_left(left)

	_graph = GraphEdit.new()
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.right_disconnects = true
	_graph.connection_request.connect(_on_connect)
	_graph.disconnection_request.connect(_on_disconnect)
	_graph.node_selected.connect(_on_node_selected)
	_graph.delete_nodes_request.connect(_on_delete_nodes)
	split.add_child(_graph)

	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_msg)

	_open_dlg = _make_dialog(FileDialog.FILE_MODE_OPEN_FILE, _on_open_path)
	_save_dlg = _make_dialog(FileDialog.FILE_MODE_SAVE_FILE, _on_save_path)

	var sel: EditorSelection = EditorInterface.get_selection()
	sel.selection_changed.connect(_on_selection_changed)
	_refresh_all()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _make_dialog(mode: FileDialog.FileMode, cb: Callable) -> FileDialog:
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_RESOURCES
	d.file_mode = mode
	d.filters = PackedStringArray(["*.animated ; Zetra animator file"])
	d.file_selected.connect(cb)
	add_child(d)
	return d


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	return l


func _build_left(left: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	# Parameters
	box.add_child(_label("Parameters"))
	_param_list = ItemList.new()
	_param_list.custom_minimum_size = Vector2(0, 90)
	box.add_child(_param_list)
	var prow := HBoxContainer.new()
	box.add_child(prow)
	_p_name = LineEdit.new()
	_p_name.placeholder_text = "name"
	_p_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(_p_name)
	_p_type = OptionButton.new()
	for t in Format.TYPES:
		_p_type.add_item(String(t))
	prow.add_child(_p_type)
	_p_default = LineEdit.new()
	_p_default.placeholder_text = "default"
	_p_default.custom_minimum_size = Vector2(60, 0)
	prow.add_child(_p_default)
	var pbtn := HBoxContainer.new()
	box.add_child(pbtn)
	pbtn.add_child(_btn("Add parameter", _on_add_param))
	pbtn.add_child(_btn("Remove selected", _on_remove_param))
	box.add_child(HSeparator.new())

	# Selected state
	box.add_child(_label("State"))
	_s_box = VBoxContainer.new()
	box.add_child(_s_box)
	_s_name = LineEdit.new()
	_s_name.placeholder_text = "state name"
	_s_name.text_submitted.connect(_on_state_name)
	_s_name.focus_exited.connect(func(): _on_state_name(_s_name.text))
	_s_box.add_child(_s_name)
	_s_clip = LineEdit.new()
	_s_clip.placeholder_text = "animation clip name"
	_s_clip.text_submitted.connect(_on_state_clip)
	_s_clip.focus_exited.connect(func(): _on_state_clip(_s_clip.text))
	_s_box.add_child(_s_clip)
	_s_pick = OptionButton.new()
	_s_pick.tooltip_text = "Clips found on the selected AnimationPlayer / AnimationTree"
	_s_pick.item_selected.connect(_on_pick_clip)
	_s_box.add_child(_s_pick)
	var srow := HBoxContainer.new()
	_s_box.add_child(srow)
	srow.add_child(Label.new())
	(srow.get_child(0) as Label).text = "Speed"
	_s_speed = SpinBox.new()
	_s_speed.min_value = 0.0
	_s_speed.max_value = 8.0
	_s_speed.step = 0.05
	_s_speed.value = 1.0
	_s_speed.value_changed.connect(_on_state_speed)
	srow.add_child(_s_speed)
	box.add_child(HSeparator.new())

	# Transitions
	box.add_child(_label("Transitions"))
	_t_list = ItemList.new()
	_t_list.custom_minimum_size = Vector2(0, 90)
	_t_list.item_selected.connect(_on_trans_selected)
	box.add_child(_t_list)
	_t_box = VBoxContainer.new()
	box.add_child(_t_box)
	var trow := HBoxContainer.new()
	_t_box.add_child(trow)
	var dl := Label.new()
	dl.text = "Blend (s)"
	trow.add_child(dl)
	_t_dur = SpinBox.new()
	_t_dur.min_value = 0.0
	_t_dur.max_value = 10.0
	_t_dur.step = 0.01
	_t_dur.value_changed.connect(_on_trans_duration)
	trow.add_child(_t_dur)
	_t_exit = CheckBox.new()
	_t_exit.text = "Wait for clip to end"
	_t_exit.toggled.connect(_on_trans_exit)
	_t_box.add_child(_t_exit)
	_t_box.add_child(Label.new())
	(_t_box.get_child(_t_box.get_child_count() - 1) as Label).text = "Conditions (all must be true)"
	_c_list = ItemList.new()
	_c_list.custom_minimum_size = Vector2(0, 60)
	_t_box.add_child(_c_list)
	var crow := HBoxContainer.new()
	_t_box.add_child(crow)
	_c_param = OptionButton.new()
	crow.add_child(_c_param)
	_c_op = OptionButton.new()
	for o in Format.OPS:
		_c_op.add_item(String(o))
	crow.add_child(_c_op)
	_c_val = LineEdit.new()
	_c_val.placeholder_text = "value"
	_c_val.custom_minimum_size = Vector2(50, 0)
	crow.add_child(_c_val)
	var cbtn := HBoxContainer.new()
	_t_box.add_child(cbtn)
	cbtn.add_child(_btn("Add condition", _on_add_cond))
	cbtn.add_child(_btn("Remove condition", _on_remove_cond))
	_t_box.add_child(_btn("Delete transition", _on_delete_trans))


# --- life cycle ------------------------------------------------------------------------------

func _open(extra = null) -> void:
	if typeof(extra) == TYPE_STRING and String(extra) != "":
		_load_path(String(extra))
	_refresh_clip_picker()


func _save_changes() -> void:
	if _dirty and _path != "":
		Format.save_file(_path, _doc)
		_dirty = false
		_update_title()


# --- file actions ----------------------------------------------------------------------------

func _on_new() -> void:
	_save_changes()
	_doc = Format.new_doc("Controller")
	_path = ""
	_dirty = false
	_sel_state = -1
	_sel_trans = -1
	_refresh_all()


func _on_open_path(p: String) -> void:
	_load_path(p)


func _load_path(p: String) -> void:
	var d: Dictionary = Format.load_file(p)
	if d.is_empty():
		_say("Could not read %s." % p)
		return
	_doc = d
	_path = p
	_dirty = false
	_sel_state = -1
	_sel_trans = -1
	_refresh_all()
	_say("Opened %s." % p)


func _on_save() -> void:
	if _path == "":
		_save_dlg.popup_centered_ratio(0.6)
		return
	_save_to(_path)


func _on_save_path(p: String) -> void:
	if not p.ends_with(".animated"):
		p += ".animated"
	_save_to(p)


func _save_to(p: String) -> void:
	var err: Error = Format.save_file(p, _doc)
	if err != OK:
		_say("Could not save (error %d)." % err)
		return
	_path = p
	_dirty = false
	_update_title()
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved %s." % p)


# --- refresh -----------------------------------------------------------------------------------

func _refresh_all() -> void:
	_loading = true
	_refresh_params()
	_rebuild_graph()
	_refresh_state_panel()
	_refresh_transitions()
	_refresh_clip_picker()
	_update_title()
	_loading = false


func _update_title() -> void:
	if _title != null:
		_title.text = "%s%s   (default state: %s)" % [_path if _path != "" else "unsaved controller", " *" if _dirty else "", String(_doc.get("default_state", "-"))]


func _mark() -> void:
	_dirty = true
	_update_title()


func _say(t: String) -> void:
	if _msg != null:
		_msg.text = t


func _states() -> Array:
	return _doc.get("states", [])


func _trans() -> Array:
	return _doc.get("transitions", [])


func _params() -> Array:
	return _doc.get("parameters", [])


# --- parameters ----------------------------------------------------------------------------------

func _refresh_params() -> void:
	_param_list.clear()
	_c_param.clear()
	for p in _params():
		var pd: Dictionary = p
		_param_list.add_item("%s : %s = %s" % [pd.get("name", ""), pd.get("type", "float"), str(pd.get("default", 0))])
		_c_param.add_item(String(pd.get("name", "")))


func _on_add_param() -> void:
	var n: String = _p_name.text.strip_edges().replace(" ", "_")
	if n == "":
		_say("Type a parameter name first.")
		return
	for p in _params():
		if String((p as Dictionary).get("name", "")) == n:
			_say("There is already a parameter called %s." % n)
			return
	var ptype: String = String(Format.TYPES[_p_type.selected])
	var dv = 0
	var txt: String = _p_default.text.strip_edges()
	match ptype:
		"bool", "trigger":
			dv = txt.to_lower() == "true" or txt == "1"
		"int":
			dv = int(txt) if txt != "" else 0
		_:
			dv = float(txt) if txt != "" else 0.0
	_params().append({"name": n, "type": ptype, "default": dv})
	_p_name.text = ""
	_p_default.text = ""
	_mark()
	_refresh_params()


func _on_remove_param() -> void:
	var sel: PackedInt32Array = _param_list.get_selected_items()
	if sel.is_empty():
		return
	var removed: String = String((_params()[sel[0]] as Dictionary).get("name", ""))
	_params().remove_at(sel[0])
	# Drop conditions that used it.
	for t in _trans():
		var conds: Array = (t as Dictionary).get("conditions", [])
		for i in range(conds.size() - 1, -1, -1):
			if String((conds[i] as Dictionary).get("param", "")) == removed:
				conds.remove_at(i)
	_mark()
	_refresh_params()
	_refresh_transitions()


# --- graph ---------------------------------------------------------------------------------------

func _rebuild_graph() -> void:
	_graph.clear_connections()
	for c in _graph.get_children():
		if c is GraphNode:
			_graph.remove_child(c)
			c.queue_free()
	var default_state: String = String(_doc.get("default_state", ""))
	for s in _states():
		var sd: Dictionary = s
		var gn := GraphNode.new()
		var sname: String = String(sd.get("name", ""))
		gn.name = sname
		gn.title = sname + ("  (default)" if sname == default_state else "")
		var pos: Array = sd.get("pos", [40, 40])
		gn.position_offset = Vector2(float(pos[0]), float(pos[1]))
		gn.resizable = false
		var lab := Label.new()
		lab.text = "clip: %s" % String(sd.get("clip", "-"))
		gn.add_child(lab)
		gn.set_slot(0, true, 0, Color("43c463"), true, 0, Color("5aa9ff"))
		gn.position_offset_changed.connect(_on_node_moved.bind(gn))
		_graph.add_child(gn)
	for t in _trans():
		var td: Dictionary = t
		var a: StringName = StringName(String(td.get("from", "")))
		var b: StringName = StringName(String(td.get("to", "")))
		if _graph.has_node(NodePath(String(a))) and _graph.has_node(NodePath(String(b))):
			_graph.connect_node(a, 0, b, 0)


func _on_node_moved(gn: GraphNode) -> void:
	if _loading:
		return
	var i: int = Format.state_index(_doc, String(gn.name))
	if i >= 0:
		(_states()[i] as Dictionary)["pos"] = [gn.position_offset.x, gn.position_offset.y]
		_mark()


func _on_node_selected(node: Node) -> void:
	_sel_state = Format.state_index(_doc, String(node.name))
	_refresh_state_panel()


func _on_add_state() -> void:
	var base: String = "State"
	var n: int = _states().size() + 1
	var nm: String = "%s%d" % [base, n]
	while Format.state_index(_doc, nm) >= 0:
		n += 1
		nm = "%s%d" % [base, n]
	var pos: Vector2 = (_graph.scroll_offset + Vector2(80, 80)) / maxf(_graph.zoom, 0.01)
	_states().append({"name": nm, "clip": "", "speed": 1.0, "pos": [pos.x, pos.y]})
	if String(_doc.get("default_state", "")) == "":
		_doc["default_state"] = nm
	_sel_state = _states().size() - 1
	_mark()
	_refresh_all()


func _on_delete_state() -> void:
	if _sel_state < 0 or _sel_state >= _states().size():
		return
	_remove_state(String((_states()[_sel_state] as Dictionary).get("name", "")))


func _on_delete_nodes(names: Array) -> void:
	for n in names:
		_remove_state(String(n))


func _remove_state(sname: String) -> void:
	var i: int = Format.state_index(_doc, sname)
	if i < 0:
		return
	_states().remove_at(i)
	var ts: Array = _trans()
	for k in range(ts.size() - 1, -1, -1):
		var td: Dictionary = ts[k]
		if String(td.get("from", "")) == sname or String(td.get("to", "")) == sname:
			ts.remove_at(k)
	if String(_doc.get("default_state", "")) == sname:
		_doc["default_state"] = String((_states()[0] as Dictionary).get("name", "")) if not _states().is_empty() else ""
	_sel_state = -1
	_sel_trans = -1
	_mark()
	_refresh_all()


func _on_set_default() -> void:
	if _sel_state < 0 or _sel_state >= _states().size():
		_say("Select a state first.")
		return
	_doc["default_state"] = String((_states()[_sel_state] as Dictionary).get("name", ""))
	_mark()
	_refresh_all()


func _on_connect(from_node: StringName, _from_port: int, to_node: StringName, _to_port: int) -> void:
	if from_node == to_node:
		return
	for t in _trans():
		if String((t as Dictionary).get("from", "")) == String(from_node) and String((t as Dictionary).get("to", "")) == String(to_node):
			return
	_trans().append({"from": String(from_node), "to": String(to_node), "duration": 0.2, "exit_time": false, "conditions": []})
	_graph.connect_node(from_node, 0, to_node, 0)
	_sel_trans = _trans().size() - 1
	_mark()
	_refresh_transitions()


func _on_disconnect(from_node: StringName, _from_port: int, to_node: StringName, _to_port: int) -> void:
	var ts: Array = _trans()
	for k in ts.size():
		var td: Dictionary = ts[k]
		if String(td.get("from", "")) == String(from_node) and String(td.get("to", "")) == String(to_node):
			ts.remove_at(k)
			break
	_graph.disconnect_node(from_node, 0, to_node, 0)
	_sel_trans = -1
	_mark()
	_refresh_transitions()


# --- selected state --------------------------------------------------------------------------------

func _refresh_state_panel() -> void:
	var ok: bool = _sel_state >= 0 and _sel_state < _states().size()
	_s_box.visible = ok
	if not ok:
		return
	var sd: Dictionary = _states()[_sel_state]
	_loading = true
	_s_name.text = String(sd.get("name", ""))
	_s_clip.text = String(sd.get("clip", ""))
	_s_speed.value = float(sd.get("speed", 1.0))
	_loading = false


func _on_state_name(text: String) -> void:
	if _loading or _sel_state < 0 or _sel_state >= _states().size():
		return
	var sd: Dictionary = _states()[_sel_state]
	var old: String = String(sd.get("name", ""))
	var nn: String = text.strip_edges().validate_node_name()
	if nn == "" or nn == old:
		return
	if Format.state_index(_doc, nn) >= 0:
		_say("A state called %s already exists." % nn)
		_s_name.text = old
		return
	sd["name"] = nn
	for t in _trans():
		var td: Dictionary = t
		if String(td.get("from", "")) == old:
			td["from"] = nn
		if String(td.get("to", "")) == old:
			td["to"] = nn
	if String(_doc.get("default_state", "")) == old:
		_doc["default_state"] = nn
	_mark()
	_refresh_all()


func _on_state_clip(text: String) -> void:
	if _loading or _sel_state < 0 or _sel_state >= _states().size():
		return
	var sd: Dictionary = _states()[_sel_state]
	if String(sd.get("clip", "")) == text.strip_edges():
		return
	sd["clip"] = text.strip_edges()
	_mark()
	_rebuild_graph()


func _on_state_speed(v: float) -> void:
	if _loading or _sel_state < 0 or _sel_state >= _states().size():
		return
	(_states()[_sel_state] as Dictionary)["speed"] = v
	_mark()


func _on_pick_clip(idx: int) -> void:
	if idx <= 0:
		return
	_s_clip.text = _s_pick.get_item_text(idx)
	_on_state_clip(_s_clip.text)


func _find_player() -> AnimationPlayer:
	var sel: Array = EditorInterface.get_selection().get_selected_nodes()
	for n in sel:
		if n is AnimationPlayer:
			return n
		if n is AnimationTree:
			var p: Node = (n as AnimationTree).get_node_or_null((n as AnimationTree).anim_player)
			if p is AnimationPlayer:
				return p
	var root: Node = EditorInterface.get_edited_scene_root()
	if root != null:
		return _first_player(root)
	return null


func _first_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r: AnimationPlayer = _first_player(c)
		if r != null:
			return r
	return null


func _refresh_clip_picker() -> void:
	if _s_pick == null:
		return
	_s_pick.clear()
	_s_pick.add_item("pick clip...")
	var pl: AnimationPlayer = _find_player()
	if pl != null:
		for a in pl.get_animation_list():
			_s_pick.add_item(String(a))


# --- transitions -----------------------------------------------------------------------------------

func _refresh_transitions() -> void:
	_t_list.clear()
	for t in _trans():
		var td: Dictionary = t
		_t_list.add_item("%s  ->  %s" % [td.get("from", ""), td.get("to", "")])
	var ok: bool = _sel_trans >= 0 and _sel_trans < _trans().size()
	_t_box.visible = ok
	if not ok:
		return
	_t_list.select(_sel_trans)
	var td2: Dictionary = _trans()[_sel_trans]
	_loading = true
	_t_dur.value = float(td2.get("duration", 0.0))
	_t_exit.button_pressed = bool(td2.get("exit_time", false))
	_loading = false
	_c_list.clear()
	for c in td2.get("conditions", []):
		var cd: Dictionary = c
		_c_list.add_item("%s %s %s" % [cd.get("param", ""), cd.get("op", ""), str(cd.get("value", ""))])


func _on_trans_selected(i: int) -> void:
	_sel_trans = i
	_refresh_transitions()


func _on_trans_duration(v: float) -> void:
	if _loading or _sel_trans < 0 or _sel_trans >= _trans().size():
		return
	(_trans()[_sel_trans] as Dictionary)["duration"] = v
	_mark()


func _on_trans_exit(on: bool) -> void:
	if _loading or _sel_trans < 0 or _sel_trans >= _trans().size():
		return
	(_trans()[_sel_trans] as Dictionary)["exit_time"] = on
	_mark()


func _on_add_cond() -> void:
	if _sel_trans < 0 or _sel_trans >= _trans().size() or _c_param.item_count == 0:
		_say("Select a transition and add a parameter first.")
		return
	var pname: String = _c_param.get_item_text(_c_param.selected)
	var ptype: String = "float"
	for p in _params():
		if String((p as Dictionary).get("name", "")) == pname:
			ptype = String((p as Dictionary).get("type", "float"))
	var txt: String = _c_val.text.strip_edges()
	var value = 0.0
	if ptype == "bool" or ptype == "trigger":
		value = not (txt.to_lower() == "false" or txt == "0")
	else:
		value = float(txt) if txt != "" else 0.0
	var conds: Array = (_trans()[_sel_trans] as Dictionary).get("conditions", [])
	conds.append({"param": pname, "op": String(Format.OPS[_c_op.selected]), "value": value})
	(_trans()[_sel_trans] as Dictionary)["conditions"] = conds
	_mark()
	_refresh_transitions()


func _on_remove_cond() -> void:
	var sel: PackedInt32Array = _c_list.get_selected_items()
	if sel.is_empty() or _sel_trans < 0 or _sel_trans >= _trans().size():
		return
	((_trans()[_sel_trans] as Dictionary).get("conditions", []) as Array).remove_at(sel[0])
	_mark()
	_refresh_transitions()


func _on_delete_trans() -> void:
	if _sel_trans < 0 or _sel_trans >= _trans().size():
		return
	var td: Dictionary = _trans()[_sel_trans]
	_trans().remove_at(_sel_trans)
	_sel_trans = -1
	_mark()
	_refresh_all()
	_say("Deleted transition %s -> %s." % [td.get("from", ""), td.get("to", "")])


# --- apply / controller / check ----------------------------------------------------------------------

func _on_check() -> void:
	var problems: PackedStringArray = Format.validate(_doc)
	_say("Looks good." if problems.is_empty() else "\n".join(problems))


func _selected_tree() -> AnimationTree:
	for n in EditorInterface.get_selection().get_selected_nodes():
		if n is AnimationTree:
			return n
	return null


func _on_apply() -> void:
	var tree: AnimationTree = _selected_tree()
	if tree == null:
		_say("Select an AnimationTree node in the scene first (or use Add AnimatedController).")
		return
	var problems: PackedStringArray = Format.validate(_doc)
	if not problems.is_empty():
		_say("Fix first:\n" + "\n".join(problems))
		return
	tree.tree_root = Format.build_state_machine(_doc)
	if tree.anim_player.is_empty():
		var pl: AnimationPlayer = _find_player()
		if pl != null:
			tree.anim_player = tree.get_path_to(pl)
	EditorInterface.mark_scene_as_unsaved()
	_say("Applied to %s. Bool parameters become conditions named parameters/conditions/<name>; number conditions use advance expressions (add an AnimatedController to feed them)." % tree.name)


func _on_add_controller() -> void:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null:
		_say("Open a scene first.")
		return
	if _path == "":
		_say("Save the .animated file first so the controller can point at it.")
		return
	var script: GDScript = load("res://addons/zetra_blue/animator/animated_controller.gd") as GDScript
	if script == null or not script.can_instantiate():
		_say("Could not load the AnimatedController script.")
		return
	var node: Node = script.new() as Node
	node.name = "AnimatedController"
	node.set("animated_file", _path)
	var pl: AnimationPlayer = _find_player()
	root.add_child(node, true)
	node.owner = root
	if pl != null:
		node.set("animation_player", node.get_path_to(pl))
	EditorInterface.mark_scene_as_unsaved()
	_say("Added AnimatedController. Call set_param() / trigger() on it from your scripts.")


# --- redirect ----------------------------------------------------------------------------------------

func _on_selection_changed() -> void:
	_refresh_clip_picker()
	var nodes: Array = EditorInterface.get_selection().get_selected_nodes()
	if nodes.size() != 1 or not (nodes[0] is AnimationTree):
		_last_redirected = null
		return
	if not _redirect.button_pressed or nodes[0] == _last_redirected or studio == null:
		return
	_last_redirected = nodes[0]
	EditorInterface.set_main_screen_editor(studio.get_tab_name())
	studio.open_editor("animator")
