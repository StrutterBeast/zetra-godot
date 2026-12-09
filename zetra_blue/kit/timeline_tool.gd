@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Base for timeline-style Zetra Green tools (CutsceneCraft). A subclass describes itself in _spec():
##   id, title, icon, dir, file, noun, usage, runtime [[tpl, out]], autoload [Name, file]
##   types  - event type names
##   fields - {type: [[key, label, kind], ...]}  kind: line, text, "opt:a,b"
## Data: {"timelines": {id: {"events": [{"type": ...}, ...]}}, "order": [...]}.

const KIT_SRC := "res://addons/zetra_blue/kit/runtime/%s.gd.tpl"

var _timelines: Dictionary = {}
var _order: Array = []
var _cur := ""
var _sel := -1
var _building := false
var _dirty := false
var _tl_list: ItemList
var _ev_list: ItemList
var _form: VBoxContainer
var _type_pick: OptionButton
var _status: Label
var _inputs: Dictionary = {}


func _spec() -> Dictionary:
	return {}


func _get_id() -> String:
	return String(_spec().get("id", ""))


func _get_title() -> String:
	return String(_spec().get("title", "Timeline"))


func _get_icon_name() -> String:
	return String(_spec().get("icon", "Animation"))


func _data_path() -> String:
	return "%s/%s" % [String(_spec()["dir"]), String(_spec()["file"])]


func _extra_check(_labels_unused = null) -> PackedStringArray:
	return PackedStringArray()


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _load() -> void:
	_timelines = {}
	_order = []
	if FileAccess.file_exists(_data_path()):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(_data_path()))
		if parsed is Dictionary:
			_timelines = (parsed as Dictionary).get("timelines", {})
			_order = (parsed as Dictionary).get("order", _timelines.keys())
	for id in _timelines:
		if not _order.has(id):
			_order.append(id)


func _save_file() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(String(_spec()["dir"])))
	var f := FileAccess.open(_data_path(), FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % _data_path())
		return false
	f.store_string(JSON.stringify({"version": 1, "timelines": _timelines, "order": _order}, "\t"))
	f.close()
	_dirty = false
	return true


func _save_changes() -> void:
	if _dirty and _tl_list != null:
		_save_file()


func _register() -> void:
	_load()
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(190, 0)
	split.add_child(left)
	_tl_list = ItemList.new()
	_tl_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tl_list.item_selected.connect(_on_timeline)
	left.add_child(_tl_list)
	var r1 := HBoxContainer.new()
	left.add_child(r1)
	r1.add_child(_btn("New", _new_timeline))
	r1.add_child(_btn("Delete", _delete_timeline))

	var inner := HSplitContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(inner)
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(300, 0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(mid)
	_ev_list = ItemList.new()
	_ev_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ev_list.item_selected.connect(_on_event)
	mid.add_child(_ev_list)
	var r2 := HFlowContainer.new()
	mid.add_child(r2)
	_type_pick = OptionButton.new()
	for t in (_spec()["types"] as Array):
		_type_pick.add_item(String(t))
	r2.add_child(_type_pick)
	r2.add_child(_btn("Add", _add_event))
	r2.add_child(_btn("Up", _move_event.bind(-1)))
	r2.add_child(_btn("Down", _move_event.bind(1)))
	r2.add_child(_btn("Delete", _delete_event))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 0)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inner.add_child(scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_form)

	var bar := HFlowContainer.new()
	add_child(bar)
	bar.add_child(_btn("Check", _validate))
	bar.add_child(_btn("Build", _build))
	bar.add_child(_btn("Save", _save_pressed))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_refresh_timelines()
	if _order.size() > 0:
		_tl_list.select(0)
		_on_timeline(0)
	_show_form()


func _open(_extra = null) -> void:
	pass


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _events() -> Array:
	if not _timelines.has(_cur):
		return []
	return (_timelines[_cur] as Dictionary)["events"]


func _refresh_timelines() -> void:
	_tl_list.clear()
	for id in _order:
		_tl_list.add_item(String(id))


func _on_timeline(i: int) -> void:
	_cur = String(_order[i])
	_sel = -1
	_refresh_events()
	_show_form()


func _new_timeline() -> void:
	var n := 1
	var noun := String(_spec().get("noun", "timeline"))
	while _timelines.has("%s_%d" % [noun, n]):
		n += 1
	var id := "%s_%d" % [noun, n]
	_timelines[id] = {"events": []}
	_order.append(id)
	_dirty = true
	_refresh_timelines()
	_tl_list.select(_order.size() - 1)
	_on_timeline(_order.size() - 1)


func _delete_timeline() -> void:
	if not _timelines.has(_cur):
		return
	_timelines.erase(_cur)
	_order.erase(_cur)
	_cur = ""
	_sel = -1
	_dirty = true
	_refresh_timelines()
	_refresh_events()
	_show_form()


func _summary(e: Dictionary) -> String:
	var t := String(e.get("type", ""))
	var bits := PackedStringArray()
	for spec in (_spec()["fields"].get(t, []) as Array):
		var v := String(e.get(String(spec[0]), "")).strip_edges()
		if v != "":
			bits.append(v.substr(0, 28))
		if bits.size() >= 3:
			break
	return "%s  %s" % [t, " ".join(bits)]


func _refresh_events() -> void:
	_ev_list.clear()
	for e in _events():
		_ev_list.add_item(_summary(e))
	if _sel >= 0 and _sel < _ev_list.item_count:
		_ev_list.select(_sel)


func _on_event(i: int) -> void:
	_sel = i
	_show_form()


func _add_event() -> void:
	if not _timelines.has(_cur):
		_say("Create a timeline first.")
		return
	var at := _sel + 1 if _sel >= 0 else _events().size()
	_events().insert(at, {"type": String(_spec()["types"][_type_pick.selected])})
	_sel = at
	_dirty = true
	_refresh_events()
	_show_form()


func _delete_event() -> void:
	if _sel < 0 or _sel >= _events().size():
		return
	_events().remove_at(_sel)
	_sel = mini(_sel, _events().size() - 1)
	_dirty = true
	_refresh_events()
	_show_form()


func _move_event(dir: int) -> void:
	var to := _sel + dir
	if _sel < 0 or to < 0 or to >= _events().size():
		return
	var evs := _events()
	var tmp = evs[_sel]
	evs[_sel] = evs[to]
	evs[to] = tmp
	_sel = to
	_dirty = true
	_refresh_events()


func _show_form() -> void:
	_building = true
	_inputs = {}
	for c in _form.get_children():
		c.queue_free()
	if _sel < 0 or _sel >= _events().size():
		var l := Label.new()
		l.text = "Pick an event, or add one."
		_form.add_child(l)
		_building = false
		return
	var e: Dictionary = _events()[_sel]
	var head := Label.new()
	head.text = String(e.get("type", "")).capitalize()
	head.add_theme_font_size_override("font_size", 18)
	_form.add_child(head)
	for spec in ((_spec()["fields"] as Dictionary).get(String(e.get("type", "")), []) as Array):
		var key := String(spec[0])
		var label := Label.new()
		label.text = String(spec[1])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_form.add_child(label)
		var kind := String(spec[2])
		if kind == "text":
			var te := TextEdit.new()
			te.custom_minimum_size = Vector2(0, 90)
			te.text = String(e.get(key, ""))
			te.text_changed.connect(_edited)
			_form.add_child(te)
			_inputs[key] = te
		elif kind.begins_with("opt:"):
			var ob := OptionButton.new()
			var choices := kind.substr(4).split(",")
			for c in choices:
				ob.add_item(c)
			ob.select(maxi(0, choices.find(String(e.get(key, choices[0])))))
			ob.item_selected.connect(_edited_index)
			_form.add_child(ob)
			_inputs[key] = ob
		else:
			var le := LineEdit.new()
			le.text = String(e.get(key, ""))
			le.text_changed.connect(_edited_text)
			_form.add_child(le)
			_inputs[key] = le
	_building = false


func _edited() -> void:
	_write_back()


func _edited_text(_t: String) -> void:
	_write_back()


func _edited_index(_i: int) -> void:
	_write_back()


func _write_back() -> void:
	if _building or _sel < 0 or _sel >= _events().size():
		return
	var e: Dictionary = _events()[_sel]
	for key in _inputs:
		var c: Control = _inputs[key]
		if c is TextEdit:
			e[key] = (c as TextEdit).text
		elif c is OptionButton:
			e[key] = (c as OptionButton).get_item_text((c as OptionButton).selected)
		else:
			e[key] = (c as LineEdit).text
	_dirty = true
	_ev_list.set_item_text(_sel, _summary(e))


func _save_pressed() -> void:
	_write_back()
	_say("Saved." if _save_file() else "Not saved.")


func _validate() -> void:
	_write_back()
	var problems := PackedStringArray()
	for id in _order:
		if _events_of(id).is_empty():
			problems.append("%s has no events." % id)
	problems.append_array(_extra_check())
	_say("All %d timelines look fine." % _order.size() if problems.is_empty() else "Found %d problem(s):\n%s" % [problems.size(), "\n".join(problems.slice(0, 10))])


func _events_of(id: String) -> Array:
	return (_timelines[id] as Dictionary)["events"]


func _build() -> void:
	_write_back()
	if not _save_file():
		return
	var dir := String(_spec()["dir"])
	for pair in (_spec().get("runtime", []) as Array):
		var src_path := String(_spec().get("src", KIT_SRC)) % String(pair[0])
		var src := FileAccess.open(src_path, FileAccess.READ)
		if src == null:
			_say("Missing %s. Reinstall the addon." % src_path)
			return
		var text := src.get_as_text()
		src.close()
		var dst := FileAccess.open("%s/%s" % [dir, String(pair[1])], FileAccess.WRITE)
		if dst == null:
			_say("Could not write into %s" % dir)
			return
		dst.store_string(text)
		dst.close()
	var auto: Array = _spec().get("autoload", [])
	if auto.size() == 2:
		ProjectSettings.set_setting("autoload/%s" % String(auto[0]), "*%s/%s" % [dir, String(auto[1])])
		ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Built into %s. %s If an autoload is missing in Project Settings, restart Godot once." % [dir, String(_spec().get("usage", ""))])
