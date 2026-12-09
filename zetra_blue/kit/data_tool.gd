@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Base for the table-style Zetra Green tools (ItemCraft, LootCraft, AchieveCraft and so on).
## A subclass only describes itself in _spec(); this class gives it the record list, the form,
## Check, Build and Save. Records are saved as JSON in the tool's folder and, on Build, the tool's
## runtime scripts are copied into your project (they need no addon, so they export with your game).
##
## _spec() keys:
##   id, title, icon          - registry id, tab title, editor icon name
##   dir, file                - output folder (res://items) and data file name (items.json)
##   noun, label_key          - "item" (new ids are item_1...), field shown in the list
##   fields                   - [[key, label, kind, default, tip], ...]
##                              kind: line, text, int, float, bool, color, path, "opt:a,b,c"
##   runtime                  - [[template name, output file], ...] copied from kit/runtime/<name>.gd.tpl
##   src                      - optional other template pattern, like res://addons/zetra_blue/army/runtime/%s.gd.tpl
##   autoload                 - [Name, output file] installed as an autoload on Build ([] for none)
##   buttons                  - [[label, method name], ...] extra buttons on the bottom bar
##   usage                    - help text shown after Build
## Hooks: _extra_check(), _after_build(), _new_record().

const KIT_SRC := "res://addons/zetra_blue/kit/runtime/%s.gd.tpl"

var _records: Dictionary = {}
var _order: Array = []
var _cur := ""
var _dirty := false
var _building := false
var _list: ItemList
var _filter: LineEdit
var _form: VBoxContainer
var _id_edit: LineEdit
var _inputs: Dictionary = {}
var _status: Label


func _spec() -> Dictionary:
	return {}


func _get_id() -> String:
	return String(_spec().get("id", ""))


func _get_title() -> String:
	return String(_spec().get("title", "Tool"))


func _get_icon_name() -> String:
	return String(_spec().get("icon", "Node"))


func _data_path() -> String:
	return "%s/%s" % [String(_spec()["dir"]), String(_spec()["file"])]


func _extra_check() -> PackedStringArray:
	return PackedStringArray()


func _after_build() -> void:
	pass


func _current() -> Dictionary:
	return _records.get(_cur, {})


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


# --- data -------------------------------------------------------------------------------------------

func _load() -> void:
	_records = {}
	_order = []
	if FileAccess.file_exists(_data_path()):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(_data_path()))
		if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
			_records = (parsed as Dictionary)["records"]
			_order = (parsed as Dictionary).get("order", _records.keys())
	for id in _records:
		if not _order.has(id):
			_order.append(id)


func _save_file() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(String(_spec()["dir"])))
	var f := FileAccess.open(_data_path(), FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % _data_path())
		return false
	f.store_string(JSON.stringify({"version": 1, "records": _records, "order": _order}, "\t"))
	f.close()
	_dirty = false
	return true


func _save_changes() -> void:
	if _dirty and _list != null:
		_save_file()


func _new_record() -> Dictionary:
	var r := {}
	for spec in (_spec()["fields"] as Array):
		r[String(spec[0])] = spec[3]
	return r


# --- UI ---------------------------------------------------------------------------------------------

func _register() -> void:
	_load()
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(230, 0)
	split.add_child(left)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Search"
	_filter.text_changed.connect(_on_filter)
	left.add_child(_filter)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_pick)
	left.add_child(_list)
	var lrow := HBoxContainer.new()
	left.add_child(lrow)
	lrow.add_child(_btn("New", _new_entry))
	lrow.add_child(_btn("Duplicate", _duplicate))
	lrow.add_child(_btn("Delete", _delete))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override("separation", 8)
	scroll.add_child(_form)
	_build_form()

	var bar := HFlowContainer.new()
	add_child(bar)
	bar.add_child(_btn("Check", _validate))
	bar.add_child(_btn("Build", _build))
	bar.add_child(_btn("Save", _save_pressed))
	for b in (_spec().get("buttons", []) as Array):
		var btn := Button.new()
		btn.text = String(b[0])
		btn.pressed.connect(Callable(self, String(b[1])))
		bar.add_child(btn)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_refresh_list()
	if _order.size() > 0:
		_list.select(0)
		_on_pick(0)
	else:
		_form.visible = false


func _open(_extra = null) -> void:
	pass


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _row(text: String, tall := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	_form.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(150, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tall:
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	row.add_child(l)
	return row


func _build_form() -> void:
	var irow := _row("Id")
	_id_edit = LineEdit.new()
	_id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_id_edit.tooltip_text = "Short name used in code. Letters, digits and underscores."
	_id_edit.text_submitted.connect(_on_id_submitted)
	_id_edit.focus_exited.connect(_rename)
	irow.add_child(_id_edit)
	for spec in (_spec()["fields"] as Array):
		var kind := String(spec[2])
		var row := _row(String(spec[1]), kind == "text")
		var c := _make_control(kind)
		c.tooltip_text = String(spec[4]) if spec.size() > 4 else ""
		row.add_child(c)
		_inputs[String(spec[0])] = c


func _make_control(kind: String) -> Control:
	if kind == "text":
		var te := TextEdit.new()
		te.custom_minimum_size = Vector2(0, 90)
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.text_changed.connect(_ed_none)
		return te
	if kind == "int" or kind == "float":
		var sb := SpinBox.new()
		sb.min_value = -1000000
		sb.max_value = 1000000
		sb.step = 1.0 if kind == "int" else 0.01
		sb.allow_greater = true
		sb.allow_lesser = true
		sb.value_changed.connect(_ed_float)
		return sb
	if kind == "bool":
		var cb := CheckBox.new()
		cb.toggled.connect(_ed_bool)
		return cb
	if kind == "color":
		var cp := ColorPickerButton.new()
		cp.custom_minimum_size = Vector2(80, 0)
		cp.color_changed.connect(_ed_color)
		return cp
	if kind.begins_with("opt:"):
		var ob := OptionButton.new()
		for o in kind.substr(4).split(","):
			ob.add_item(o)
		ob.item_selected.connect(_ed_index)
		return ob
	var le := LineEdit.new()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_changed.connect(_ed_text)
	return le


func _ed_none() -> void:
	_write_back()


func _ed_text(_t: String) -> void:
	_write_back()


func _ed_float(_v: float) -> void:
	_write_back()


func _ed_bool(_v: bool) -> void:
	_write_back()


func _ed_color(_c: Color) -> void:
	_write_back()


func _ed_index(_i: int) -> void:
	_write_back()


func _on_filter(_t: String) -> void:
	_refresh_list()


func _on_id_submitted(_t: String) -> void:
	_rename()


func _refresh_list() -> void:
	_list.clear()
	var f := _filter.text.to_lower()
	var key := String(_spec().get("label_key", ""))
	for id in _order:
		var r: Dictionary = _records[id]
		var text := "%s  (%s)" % [r.get(key, id), id] if key != "" else String(id)
		if f == "" or text.to_lower().contains(f):
			var i := _list.add_item(text)
			_list.set_item_metadata(i, id)


func _on_pick(i: int) -> void:
	_cur = String(_list.get_item_metadata(i))
	_fill()


func _fill() -> void:
	if not _records.has(_cur):
		_form.visible = false
		return
	_form.visible = true
	_building = true
	_id_edit.text = _cur
	var r: Dictionary = _records[_cur]
	for spec in (_spec()["fields"] as Array):
		var key := String(spec[0])
		var kind := String(spec[2])
		var c: Control = _inputs[key]
		var v = r.get(key, spec[3])
		if c is TextEdit:
			(c as TextEdit).text = String(v)
		elif c is SpinBox:
			(c as SpinBox).value = float(v)
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(v)
		elif c is ColorPickerButton:
			(c as ColorPickerButton).color = Color.from_string(String(v), Color.WHITE)
		elif c is OptionButton:
			var opts := kind.substr(4).split(",")
			(c as OptionButton).select(maxi(0, opts.find(String(v))))
		else:
			(c as LineEdit).text = String(v)
	_building = false


func _write_back() -> void:
	if _building or not _records.has(_cur):
		return
	var r: Dictionary = _records[_cur]
	for spec in (_spec()["fields"] as Array):
		var key := String(spec[0])
		var kind := String(spec[2])
		var c: Control = _inputs[key]
		if c is TextEdit:
			r[key] = (c as TextEdit).text
		elif c is SpinBox:
			r[key] = int((c as SpinBox).value) if kind == "int" else (c as SpinBox).value
		elif c is CheckBox:
			r[key] = (c as CheckBox).button_pressed
		elif c is ColorPickerButton:
			r[key] = "#" + (c as ColorPickerButton).color.to_html(false)
		elif c is OptionButton:
			r[key] = (c as OptionButton).get_item_text((c as OptionButton).selected)
		else:
			r[key] = (c as LineEdit).text
	_dirty = true
	var key2 := String(_spec().get("label_key", ""))
	var idx := _order.find(_cur)
	if key2 != "" and _filter.text == "" and idx >= 0 and idx < _list.item_count:
		_list.set_item_text(idx, "%s  (%s)" % [r.get(key2, _cur), _cur])


# --- list actions -----------------------------------------------------------------------------------

func _clean_id(t: String) -> String:
	var out := ""
	for c in t.strip_edges().to_lower().replace(" ", "_"):
		if c == "_" or (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out


func _rename() -> void:
	if _building or not _records.has(_cur):
		return
	var new_id := _clean_id(_id_edit.text)
	if new_id == "" or new_id == _cur:
		_id_edit.text = _cur
		return
	if _records.has(new_id):
		_say("'%s' already exists." % new_id)
		_id_edit.text = _cur
		return
	_records[new_id] = _records[_cur]
	_records.erase(_cur)
	_order[_order.find(_cur)] = new_id
	_cur = new_id
	_dirty = true
	_refresh_list()
	_say("Renamed. Check your code for the old id.")


func _add_record(id: String, r: Dictionary) -> void:
	_records[id] = r
	_order.append(id)
	_dirty = true
	_filter.text = ""
	_refresh_list()
	_list.select(_order.size() - 1)
	_on_pick(_order.size() - 1)


func _new_entry() -> void:
	var noun := String(_spec().get("noun", "entry"))
	var n := 1
	while _records.has("%s_%d" % [noun, n]):
		n += 1
	_add_record("%s_%d" % [noun, n], _new_record())


func _duplicate() -> void:
	if not _records.has(_cur):
		return
	var n := 2
	while _records.has("%s_%d" % [_cur, n]):
		n += 1
	var id := "%s_%d" % [_cur, n]
	_records[id] = (_records[_cur] as Dictionary).duplicate(true)
	_order.insert(_order.find(_cur) + 1, id)
	_dirty = true
	_refresh_list()


func _delete() -> void:
	if not _records.has(_cur):
		return
	_records.erase(_cur)
	_order.erase(_cur)
	_cur = ""
	_dirty = true
	_refresh_list()
	_form.visible = false


# --- check and build --------------------------------------------------------------------------------

func _save_pressed() -> void:
	_write_back()
	_say("Saved." if _save_file() else "Not saved.")


func _validate() -> void:
	_write_back()
	var problems := PackedStringArray()
	var key := String(_spec().get("label_key", ""))
	if key != "":
		for id in _order:
			if String((_records[id] as Dictionary).get(key, "")).strip_edges() == "":
				problems.append("%s has an empty %s." % [id, key])
	problems.append_array(_extra_check())
	if problems.is_empty():
		_say("All %d entries look fine." % _order.size())
	else:
		_say("Found %d problem(s):\n%s" % [problems.size(), "\n".join(problems.slice(0, 10))])


func _build() -> void:
	_write_back()
	if not _save_file():
		return
	var dir := String(_spec()["dir"])
	for pair in (_spec().get("runtime", []) as Array):
		if not _copy_file(String(_spec().get("src", KIT_SRC)) % String(pair[0]), "%s/%s" % [dir, String(pair[1])]):
			return
	var auto: Array = _spec().get("autoload", [])
	if auto.size() == 2:
		ProjectSettings.set_setting("autoload/%s" % String(auto[0]), "*%s/%s" % [dir, String(auto[1])])
		ProjectSettings.save()
	_after_build()
	EditorInterface.get_resource_filesystem().scan()
	_say("Built into %s. %s If an autoload is missing in Project Settings, restart Godot once." % [dir, String(_spec().get("usage", ""))])


func _copy_file(src_path: String, dst_path: String) -> bool:
	var src := FileAccess.open(src_path, FileAccess.READ)
	if src == null:
		_say("Missing %s. Reinstall the addon." % src_path)
		return false
	var text := src.get_as_text()
	src.close()
	var dst := FileAccess.open(dst_path, FileAccess.WRITE)
	if dst == null:
		_say("Could not write %s" % dst_path)
		return false
	dst.store_string(text)
	dst.close()
	return true


# --- helpers for subclasses -------------------------------------------------------------------------

func _pairs(text: String, sep: String) -> Dictionary:
	var out := {}
	for p in text.replace("\n", ",").split(","):
		var bits := p.strip_edges().split(sep)
		if bits[0].strip_edges() != "":
			out[bits[0].strip_edges()] = bits[1].strip_edges() if bits.size() > 1 else "1"
	return out


## Ids of another tool's data file (like res://itemcraft/items.json), or [] if it does not exist.
func _ids_from(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
		return ((parsed as Dictionary)["records"] as Dictionary).keys()
	return []
