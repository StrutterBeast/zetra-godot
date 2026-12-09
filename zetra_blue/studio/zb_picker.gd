@tool
extends ConfirmationDialog
## A "New Document" style pop-up: category tabs on top, a grid of cards under them, and only Create
## and Close at the bottom (no details panel). Used by the Visual Novel Builder's "+ Add event" and by
## the Green "Templates" category. Original code.
##
## Usage:
##   var p := ZBPicker.new()           # preload("res://addons/zetra_blue/studio/zb_picker.gd")
##   p.setup("New event", [["Dialogue", [{"id": "say", "name": "Dialogue", "sub": "A line of text", "color": Color.WHITE}]]])
##   p.picked.connect(func(id: String): ...)
##   parent.add_child(p); p.popup_centered()
## Double-clicking a card, or selecting one and pressing Create, emits `picked` and closes the pop-up.

signal picked(id: String)

var _cats: Array = []
var _tabs: TabBar
var _grid: GridContainer
var _group := ButtonGroup.new()
var _selected := ""
var _last_tab := 0


func _init() -> void:
	ok_button_text = "Create"
	cancel_button_text = "Close"
	min_size = Vector2i(780, 480)
	exclusive = true


## categories: [[name, [ {id, name, sub, color (optional), icon (optional Texture2D)} ... ]] ...]
func setup(dialog_title: String, categories: Array) -> void:
	title = dialog_title
	_cats = categories
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	_tabs = TabBar.new()
	_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	_tabs.clip_tabs = false
	for c in _cats:
		_tabs.add_tab(String(c[0]))
	_tabs.tab_changed.connect(_show_category)
	root.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	confirmed.connect(_create)
	_show_category(0)


## Opens the pop-up on the tab you used last time.
func open() -> void:
	if _tabs != null and _last_tab < _tabs.tab_count:
		_tabs.current_tab = _last_tab
		_show_category(_last_tab)
	popup_centered()


func selected_id() -> String:
	return _selected


func _show_category(index: int) -> void:
	if index < 0 or index >= _cats.size():
		return
	_last_tab = index
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	_selected = ""
	var first: Button = null
	for item in (_cats[index][1] as Array):
		var card := _make_card(item as Dictionary)
		_grid.add_child(card)
		if first == null:
			first = card
	if first != null:
		first.set_pressed_no_signal(false)
		first.button_pressed = true   # fires the select callback
	get_ok_button().disabled = first == null


func _make_card(item: Dictionary) -> Button:
	var id := String(item.get("id", ""))
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _group
	b.custom_minimum_size = Vector2(220, 96)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.add_theme_constant_override("separation", 10)
	b.add_child(row)
	var thumb := PanelContainer.new()
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.custom_minimum_size = Vector2(44, 44)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = (item.get("color", Color("#5aa9ff")) as Color).darkened(0.55)
	sb.border_color = item.get("color", Color("#5aa9ff"))
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	thumb.add_theme_stylebox_override("panel", sb)
	row.add_child(thumb)
	var icon := item.get("icon", null) as Texture2D
	if icon != null:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(28, 28)
		thumb.add_child(tr)
	else:
		var letter := Label.new()
		letter.text = String(item.get("name", "?")).substr(0, 1)
		letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		thumb.add_child(letter)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(col)
	var name_label := Label.new()
	name_label.text = String(item.get("name", id))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(name_label)
	var sub := String(item.get("sub", ""))
	if sub != "":
		var sub_label := Label.new()
		sub_label.text = sub
		sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_label.add_theme_font_size_override("font_size", 11)
		sub_label.modulate = Color(1, 1, 1, 0.6)
		col.add_child(sub_label)
	b.toggled.connect(func(on: bool):
		if on:
			_selected = id
			get_ok_button().disabled = false)
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT:
			_selected = id
			_create())
	return b


func _create() -> void:
	if _selected == "":
		return
	var id := _selected
	hide()
	picked.emit(id)
