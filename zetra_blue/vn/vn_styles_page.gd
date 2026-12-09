@tool
extends RefCounted
## The VN Builder's "Customize Styles" tab (v2.53.5). It sits in front of Menus and restyles the dialogue
## screens: the text box, the name tag, the choice buttons, the History screen and the next arrow.
##
## Layout: style sets and the parts of a set on the left; a live preview above the settings on the right.
## The preview is drawn with the same functions the player uses (vn_styles.gd), so what you see is what the
## game shows. `ed` is the builder editor; this file only uses its small helpers.

const Styles := preload("vn_styles.gd")
const DEFAULT_NAME := "Default"
const PREVIEW_HEIGHT := 390.0
const SAMPLE_LINE := "This is how your dialogue looks. [b]Bold[/b] and [i]italic[/i] text follow the style too."

var ed
var _list: ItemList
var _parts_list: ItemList
var _name_edit: LineEdit
var _preview_host: Control
var _settings: VBoxContainer
var _cur_set := ""
var _cur_part := "textbox"
var _preview_queued := false
var _loading := false


func _init(editor) -> void:
	ed = editor


# --- Building the page ---------------------------------------------------------------------------

func build() -> Control:
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left := VBoxContainer.new()
	var left_frame := PanelContainer.new()
	left_frame.custom_minimum_size.x = 260
	left_frame.add_child(left)
	split.add_child(left_frame)
	left.add_child(ed._make_header("Style sets"))
	left.add_child(ed._make_tip("Each set restyles the dialogue screens. The starred set is the one your game uses."))
	_list = ItemList.new()
	_list.custom_minimum_size.y = 150
	_list.item_selected.connect(_on_set_selected)
	left.add_child(_list)
	var row := HBoxContainer.new()
	row.add_child(ed._make_button("+ New", _new_set, "Add an empty style set (it looks like the default until you change things)"))
	row.add_child(ed._make_button("Copy", _copy_set, "Duplicate the selected set"))
	row.add_child(ed._make_button("★ Use", _use_set, "Make the selected set the one the game uses"))
	row.add_child(ed._make_button("Del", _delete_set, "Delete the selected set"))
	left.add_child(row)
	left.add_child(ed._make_label("Name"))
	_name_edit = LineEdit.new()
	_name_edit.text_submitted.connect(_rename_set)
	_name_edit.focus_exited.connect(_rename_from_edit)
	left.add_child(_name_edit)
	left.add_child(ed._make_header("Parts"))
	_parts_list = ItemList.new()
	_parts_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for p in Styles.parts():
		var i := _parts_list.add_item(String(p["label"]))
		_parts_list.set_item_metadata(i, String(p["id"]))
	_parts_list.item_selected.connect(_on_part_selected)
	left.add_child(_parts_list)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(ed._frame(right))
	right.add_child(ed._make_header("Live preview"))
	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size.y = PREVIEW_HEIGHT
	right.add_child(preview_frame)
	_preview_host = Control.new()
	_preview_host.clip_contents = true
	preview_frame.add_child(_preview_host)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_settings = VBoxContainer.new()
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.add_theme_constant_override("separation", 6)
	scroll.add_child(_settings)
	return split


## Called whenever the tab is shown, and after Undo / Redo or a reload (the story object can change).
func refresh() -> void:
	if ed._story == null or _list == null:
		return
	_ensure()
	_loading = true
	var sets := _sets()
	if not sets.has(_cur_set):
		_cur_set = _active_id()
	_list.clear()
	var active := _active_id()
	for id in sets.keys():
		var i := _list.add_item(("★ " if String(id) == active else "") + String(id))
		_list.set_item_metadata(i, String(id))
		if String(id) == _cur_set:
			_list.select(i)
	_name_edit.text = _cur_set
	for i in _parts_list.item_count:
		if String(_parts_list.get_item_metadata(i)) == _cur_part:
			_parts_list.select(i)
	_loading = false
	_rebuild_settings()
	_update_preview()


# --- The story's style data ----------------------------------------------------------------------

## Makes sure the story has at least one style set (an empty one that looks like the default).
func _ensure() -> void:
	var styles: Dictionary = ed._story.styles
	var sets: Variant = styles.get("sets")
	if not (sets is Dictionary) or (sets as Dictionary).is_empty():
		styles["sets"] = {DEFAULT_NAME: {}}
		styles["active"] = DEFAULT_NAME
	elif not (sets as Dictionary).has(String(styles.get("active", ""))):
		styles["active"] = String((sets as Dictionary).keys()[0])


func _sets() -> Dictionary:
	return ed._story.styles["sets"]


func _active_id() -> String:
	return String(ed._story.styles.get("active", ""))


func _cur_dict() -> Dictionary:
	var sets := _sets()
	if not sets.has(_cur_set):
		_cur_set = _active_id()
	if not (sets[_cur_set] is Dictionary):
		sets[_cur_set] = {}
	return sets[_cur_set]


func _unique_name(base: String) -> String:
	var sets := _sets()
	if not sets.has(base):
		return base
	var n := 2
	while sets.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


# --- Style sets: new, copy, use, delete, rename --------------------------------------------------

func _on_set_selected(index: int) -> void:
	if _loading:
		return
	_cur_set = String(_list.get_item_metadata(index))
	refresh()


func _new_set() -> void:
	var name := _unique_name("Style")
	_sets()[name] = {}
	_cur_set = name
	ed._mark_dirty()
	refresh()


func _copy_set() -> void:
	var name := _unique_name("%s copy" % _cur_set)
	_sets()[name] = _cur_dict().duplicate(true)
	_cur_set = name
	ed._mark_dirty()
	refresh()


func _use_set() -> void:
	ed._story.styles["active"] = _cur_set
	ed._mark_dirty()
	refresh()


func _delete_set() -> void:
	if _sets().size() <= 1:
		ed._set_status("Keep at least one style set.", true)
		return
	ed._ask("Delete the style set \"%s\"?" % _cur_set, _do_delete)


func _do_delete() -> void:
	var sets := _sets()
	sets.erase(_cur_set)
	if _active_id() == _cur_set or not sets.has(_active_id()):
		ed._story.styles["active"] = String(sets.keys()[0])
	_cur_set = _active_id()
	ed._mark_dirty()
	refresh()


func _rename_from_edit() -> void:
	if not _loading and _name_edit != null:
		_rename_set(_name_edit.text)


func _rename_set(text: String) -> void:
	var wanted := text.strip_edges()
	if wanted == "" or wanted == _cur_set:
		_name_edit.text = _cur_set
		return
	var sets := _sets()
	if sets.has(wanted):
		ed._set_status("There is already a style set called \"%s\"." % wanted, true)
		_name_edit.text = _cur_set
		return
	var out := {}
	for k in sets.keys():
		out[wanted if String(k) == _cur_set else k] = sets[k]   # same order, new key
	ed._story.styles["sets"] = out
	if _active_id() == _cur_set:
		ed._story.styles["active"] = wanted
	_cur_set = wanted
	ed._mark_dirty()
	refresh()


# --- The settings of one part --------------------------------------------------------------------

func _on_part_selected(index: int) -> void:
	if _loading:
		return
	_cur_part = String(_parts_list.get_item_metadata(index))
	_rebuild_settings()
	_update_preview()


func _part_def() -> Dictionary:
	for p in Styles.parts():
		if String(p["id"]) == _cur_part:
			return p
	return Styles.parts()[0]


func _rebuild_settings() -> void:
	for c in _settings.get_children():
		_settings.remove_child(c)
		c.queue_free()
	var part := _part_def()
	_settings.add_child(ed._make_header(String(part["label"])))
	_settings.add_child(ed._make_tip(String(part["tip"])))
	for section in part["sections"]:
		var head := HBoxContainer.new()
		var title := Label.new()
		title.text = String(section["title"])
		title.add_theme_color_override("font_color", Color("#7fb8ff"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(ed._make_button("Reset", _reset_section.bind(section), "Put this group back to the defaults"))
		_settings.add_child(head)
		for pr in section["props"]:
			_settings.add_child(_make_row(_cur_part, pr))
		_settings.add_child(HSeparator.new())


func _make_row(part: String, pr: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = String(pr["label"])
	label.custom_minimum_size.x = 190
	label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	row.add_child(label)
	var control := _make_control(part, pr)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _make_control(part: String, pr: Dictionary) -> Control:
	var key := String(pr["key"])
	var value: Variant = Styles.get_value(_cur_dict(), part, key)
	match String(pr["type"]):
		"color":
			var cb := ColorPickerButton.new()
			cb.color = Color.from_string(String(value), Color.WHITE)
			cb.edit_alpha = true
			cb.custom_minimum_size = Vector2(120, 28)
			cb.color_changed.connect(_on_color.bind(part, key))
			return cb
		"int", "float":
			var as_int := String(pr["type"]) == "int"
			var sb := SpinBox.new()
			sb.min_value = float(pr.get("min", 0))
			sb.max_value = float(pr.get("max", 100))
			sb.step = 1.0 if as_int else float(pr.get("step", 0.1))
			sb.value = float(value)
			sb.value_changed.connect(_on_number.bind(part, key, as_int))
			return sb
		"bool":
			var chk := CheckButton.new()
			chk.button_pressed = bool(value)
			chk.toggled.connect(_on_bool.bind(part, key))
			return chk
		"choice":
			var options: Array = pr["options"]
			var ob := OptionButton.new()
			var selected := 0
			for i in options.size():
				ob.add_item(String(options[i][1]))
				if String(options[i][0]) == String(value):
					selected = i
			ob.select(selected)
			ob.item_selected.connect(_on_choice.bind(part, key, options))
			return ob
		"font":
			var box := HBoxContainer.new()
			var edit := LineEdit.new()
			edit.text = String(value)
			edit.placeholder_text = "Default font"
			edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			edit.text_changed.connect(_on_text.bind(part, key))
			box.add_child(edit)
			box.add_child(ed._make_button("…", ed._browse.bind(edit, Styles.FONT_FILTERS, _on_text.bind(part, key)), "Pick a font file"))
			return box
	var le := LineEdit.new()
	le.text = String(value)
	le.text_changed.connect(_on_text.bind(part, key))
	return le


func _on_color(c: Color, part: String, key: String) -> void:
	_set_value(part, key, "#" + c.to_html(true))


func _on_number(v: float, part: String, key: String, as_int: bool) -> void:
	_set_value(part, key, int(v) if as_int else v)


func _on_bool(on: bool, part: String, key: String) -> void:
	_set_value(part, key, on)


func _on_choice(index: int, part: String, key: String, options: Array) -> void:
	if index >= 0 and index < options.size():
		_set_value(part, key, String(options[index][0]))


func _on_text(text: String, part: String, key: String) -> void:
	_set_value(part, key, text)


func _set_value(part: String, key: String, value: Variant) -> void:
	var st := _cur_dict()
	var block: Variant = st.get(part)
	if not (block is Dictionary):
		block = {}
		st[part] = block
	if (block as Dictionary).has(key) and (block as Dictionary)[key] == value:
		return
	(block as Dictionary)[key] = value
	ed._mark_dirty()
	_queue_preview()


func _reset_section(section: Dictionary) -> void:
	var st := _cur_dict()
	var block: Variant = st.get(_cur_part)
	if block is Dictionary:
		for pr in section["props"]:
			(block as Dictionary).erase(String(pr["key"]))
		if (block as Dictionary).is_empty():
			st.erase(_cur_part)
	ed._mark_dirty()
	_rebuild_settings()
	_update_preview()


# --- Live preview --------------------------------------------------------------------------------

func _queue_preview() -> void:
	if _preview_queued:
		return
	_preview_queued = true
	_run_queued_preview.call_deferred()


func _run_queued_preview() -> void:
	_preview_queued = false
	_update_preview()


func _update_preview() -> void:
	if _preview_host == null:
		return
	for c in _preview_host.get_children():
		_preview_host.remove_child(c)
		c.queue_free()
	var st := _cur_dict()
	var view: Control
	if _cur_part == "history":
		view = _history_mock(st)
	elif _cur_part == "background":
		view = _background_mock(st)
	elif _cur_part == "portraits":
		view = _portraits_mock(st)
	else:
		view = _stage_mock(st)
	_preview_host.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _stage_mock(st: Dictionary) -> Control:
	var stage := Control.new()
	var bg := ColorRect.new()
	bg.color = Color("#1a2133")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var floor_band := ColorRect.new()
	floor_band.color = Color("#232d45")
	floor_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(floor_band)
	floor_band.anchor_left = 0.0
	floor_band.anchor_right = 1.0
	floor_band.anchor_top = 0.55
	floor_band.anchor_bottom = 1.0
	floor_band.offset_left = 0.0
	floor_band.offset_right = 0.0
	floor_band.offset_top = 0.0
	floor_band.offset_bottom = 0.0

	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(box)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	var name_label := Label.new()
	name_label.text = "Aoi"
	v.add_child(name_label)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.scroll_active = false
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(text)
	var hint := Label.new()
	hint.text = "▼"
	v.add_child(hint)
	Styles.apply_textbox(st, box, name_label, text, hint, 180.0)
	text.text = Styles.wrap_align(st, SAMPLE_LINE)
	name_label.add_theme_color_override("font_color", Styles.name_color(st, Color("#ff8fb3")))
	name_label.visible = Styles.name_shown(st, "Aoi")

	if _cur_part == "choices":
		var centre := CenterContainer.new()
		centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(centre)
		centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		centre.offset_bottom = -(Styles.textbox_height(st, 180.0) + float(Styles.get_value(st, "textbox", "bottom_gap")) + 8.0)
		var column := VBoxContainer.new()
		centre.add_child(column)
		Styles.apply_choices(st, column)
		for t in ["Walk her home", "Say goodbye here", "Ask about tomorrow"]:
			var b := Button.new()
			b.text = String(t)
			Styles.style_choice(st, b)
			column.add_child(b)
	return stage


func _history_mock(st: Dictionary) -> Control:
	var entries := [
		{"name": "Aoi", "color": "#ff8fb3", "text": "You came all this way?"},
		{"name": "", "color": "#ffffff", "text": "The rain had stopped an hour ago."},
		{"name": "Aoi", "color": "#ff8fb3", "text": "Then let's go [b]together[/b]."},
	]
	var built: Dictionary = Styles.build_history(st, entries, Callable())
	return built["root"]


## A small made-up picture (gradient, coarse squares, a border and a cross) so that fit, filter and repeat show.
func _sample_texture() -> Texture2D:
	var w := 48
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var a := Color("#3b6bd6")
	var b := Color("#d66bb0")
	for y in h:
		for x in w:
			var c := a.lerp(b, float(x) / float(w - 1))
			if ((x / 6) + (y / 6)) % 2 == 0:
				c = c.darkened(0.18)
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				c = Color.WHITE
			if x == w / 2 or y == h / 2:
				c = Color(1, 1, 1, 0.85)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _background_mock(st: Dictionary) -> Control:
	var stage := Control.new()
	var base := ColorRect.new()
	base.color = Styles.base_color(st)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture = _sample_texture()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(pic)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Styles.apply_background(st, [pic])
	return stage


func _portraits_mock(st: Dictionary) -> Control:
	var stage := Control.new()
	stage.clip_contents = true
	var base := ColorRect.new()
	base.color = Color("#1a2133")
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var colours := {"left": Color("#6f8fe0"), "center": Color("#e08fb3"), "right": Color("#8fd3a0")}
	for pos in ["left", "center", "right"]:
		var fig := Panel.new()
		fig.name = String(pos)
		fig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(colours[pos], 0.85)
		sb.set_corner_radius_all(24)
		fig.add_theme_stylebox_override("panel", sb)
		var label := Label.new()
		label.text = String(pos).capitalize()
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		label.offset_top = 14.0
		fig.add_child(label)
		stage.add_child(fig)
	stage.resized.connect(_layout_figures.bind(stage, st))
	_layout_figures.call_deferred(stage, st)
	return stage


## Places the three stand-in figures with the same function the player uses (a 300 x 700 picture is assumed).
func _layout_figures(stage: Control, st: Dictionary) -> void:
	if not is_instance_valid(stage):
		return
	for pos in ["left", "center", "right"]:
		var fig := stage.get_node_or_null(String(pos)) as Control
		if fig == null:
			continue
		var box := Styles.sprite_rect(st, stage.size, Vector2(300, 700), String(pos), 0.85)
		fig.position = box.position
		fig.size = box.size
