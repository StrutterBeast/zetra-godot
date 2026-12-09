@tool
extends HBoxContainer
## PhotoCraft's New Document panel: category tabs (Recent, Photo, Print, Art & Illustration, Web, Mobile,
## Film & Video) with template thumbnails on the left, the template's details on the right (name, width,
## height, units, orientation, resolution, background). Only used by PhotoCraft; its templates are plain data
## below. Original code. The editor reads the result through get_doc_name / get_pixels / get_ppi / get_bg.

signal create_requested

const CATEGORIES: Array = ["Recent", "Photo", "Print", "Art & Illustration", "Web", "Mobile", "Film & Video"]
const UNITS: Array = ["Pixels", "Inches", "Centimeters", "Millimeters"]
const BACKGROUNDS: Array = ["White", "Transparent", "Background colour", "Foreground colour"]
const RECENT_PATH := "user://photocraft_new_recent.json"
const MAX_RECENT := 8
const MAX_PIXELS := 8192

## Template: [name, width, height, unit (0 px, 1 in), ppi]
const PRESETS: Dictionary = {
	"Photo": [
		["Landscape, 6 x 4", 6, 4, 1, 300], ["Landscape, 7 x 5", 7, 5, 1, 300], ["Landscape, 10 x 8", 10, 8, 1, 300],
		["Portrait, 4 x 6", 4, 6, 1, 300], ["Portrait, 5 x 7", 5, 7, 1, 300], ["Square, 5 x 5", 5, 5, 1, 300],
	],
	"Print": [
		["Letter", 8.5, 11, 1, 300], ["Legal", 8.5, 14, 1, 300], ["Tabloid", 11, 17, 1, 300],
		["A4", 8.3, 11.7, 1, 300], ["A3", 11.7, 16.5, 1, 300], ["A5", 5.8, 8.3, 1, 300],
	],
	"Art & Illustration": [
		["Poster", 18, 24, 1, 300], ["Postcard", 6, 4, 1, 300], ["Comic Book", 6.6, 10.3, 1, 300], ["Square, 12 x 12", 12, 12, 1, 300],
	],
	"Web": [
		["Web Most Common", 1366, 768, 0, 72], ["Web Minimum", 1024, 768, 0, 72], ["Web Large", 1920, 1080, 0, 72],
		["Laptop 16-inch", 3456, 2234, 0, 72], ["Desktop 24-inch", 4480, 2520, 0, 72],
	],
	"Mobile": [
		["Phone", 1179, 2556, 0, 72], ["Phone Large", 1320, 2868, 0, 72], ["Tablet 13-inch", 2064, 2752, 0, 72],
		["Android 1080p", 1080, 1920, 0, 72], ["Watch 45mm", 396, 484, 0, 72],
	],
	"Film & Video": [
		["HDTV 1080p", 1920, 1080, 0, 72], ["HDTV 720p", 1280, 720, 0, 72], ["UHD 4K", 3840, 2160, 0, 72],
		["DCI 4K", 4096, 2160, 0, 72], ["UHD 8K", 7680, 4320, 0, 72],
	],
}
const DEFAULT_RECENT: Array = [["Default Size", 7, 5, 1, 300], ["HDTV 1080p", 1920, 1080, 0, 72]]


## The little rectangle on a template card, drawn in the card's aspect ratio.
class Thumb extends Control:
	var ratio := 1.0

	func _init(r: float = 1.0) -> void:
		ratio = r
		custom_minimum_size = Vector2(48, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var box := Vector2(34, 30)
		var s := Vector2(box.x, box.x / ratio) if ratio >= box.x / box.y else Vector2(box.y * ratio, box.y)
		var rect := Rect2((size - s) / 2.0, s)
		draw_rect(rect, Color(1, 1, 1, 0.9), false, 1.5)


var _tabs: TabBar
var _grid: GridContainer
var _group := ButtonGroup.new()
var _name: LineEdit
var _w: SpinBox
var _h: SpinBox
var _unit: OptionButton
var _ppi: SpinBox
var _bg: OptionButton
var _portrait: Button
var _landscape: Button
var _info: Label
var _unit_prev := 0
var _busy := false
var _recent: Array = []


func _init() -> void:
	add_theme_constant_override("separation", 18)
	_load_recent()

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	_tabs = TabBar.new()
	for c in CATEGORIES:
		_tabs.add_tab(String(c))
	_tabs.tab_changed.connect(func(i: int) -> void: _show_category(String(CATEGORIES[i])))
	left.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 270
	right.add_theme_constant_override("separation", 4)
	add_child(right)
	right.add_child(_caption("PRESET DETAILS"))
	_name = LineEdit.new()
	_name.text = "Untitled"
	right.add_child(_name)

	right.add_child(_caption("Width"))
	var wrow := HBoxContainer.new()
	right.add_child(wrow)
	_w = _spin()
	wrow.add_child(_w)
	_unit = OptionButton.new()
	for u in UNITS:
		_unit.add_item(String(u))
	_unit.item_selected.connect(_on_unit)
	wrow.add_child(_unit)

	right.add_child(_caption("Height"))
	var hrow := HBoxContainer.new()
	right.add_child(hrow)
	_h = _spin()
	hrow.add_child(_h)
	hrow.add_child(_caption("Orientation"))
	_portrait = _orient_button("Portrait", false)
	_landscape = _orient_button("Landscape", true)
	hrow.add_child(_portrait)
	hrow.add_child(_landscape)

	right.add_child(_caption("Resolution"))
	var rrow := HBoxContainer.new()
	right.add_child(rrow)
	_ppi = SpinBox.new()
	_ppi.min_value = 1
	_ppi.max_value = 1200
	_ppi.step = 1
	_ppi.value = 300
	_ppi.value_changed.connect(func(_v: float) -> void: _update_info())
	rrow.add_child(_ppi)
	rrow.add_child(_caption("Pixels/Inch"))

	right.add_child(_caption("Background Contents"))
	_bg = OptionButton.new()
	for b in BACKGROUNDS:
		_bg.add_item(String(b))
	right.add_child(_bg)

	_info = Label.new()
	_info.modulate = Color(1, 1, 1, 0.65)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_info)

	_w.value_changed.connect(func(_v: float) -> void: _on_size_edited())
	_h.value_changed.connect(func(_v: float) -> void: _on_size_edited())
	_show_category("Recent")


# --- Public --------------------------------------------------------------------------------------

## Back to the Recent tab with the newest template selected.
func reset() -> void:
	_tabs.current_tab = 0
	_show_category("Recent")
	_name.text = "Untitled"
	_bg.selected = 0


func get_doc_name() -> String:
	var n := _name.text.strip_edges()
	return n if n != "" else "Untitled"


func get_ppi() -> int:
	return int(_ppi.value)


func get_bg() -> int:
	return _bg.selected


func get_pixels() -> Vector2i:
	return Vector2i(clampi(_to_px(_w.value), 1, MAX_PIXELS), clampi(_to_px(_h.value), 1, MAX_PIXELS))


## Puts the current size at the front of the Recent tab.
func remember() -> void:
	var entry: Array = ["%s x %s" % [_fmt(_w.value), _fmt(_h.value)], _w.value, _h.value, _unit.selected, int(_ppi.value)]
	for i in range(_recent.size() - 1, -1, -1):
		var r: Array = _recent[i]
		if is_equal_approx(float(r[1]), float(entry[1])) and is_equal_approx(float(r[2]), float(entry[2])) and int(r[3]) == int(entry[3]) and int(r[4]) == int(entry[4]):
			_recent.remove_at(i)
	_recent.push_front(entry)
	while _recent.size() > MAX_RECENT:
		_recent.pop_back()
	var f := FileAccess.open(RECENT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_recent))


# --- Cards ---------------------------------------------------------------------------------------

func _show_category(cat: String) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var list: Array = (_recent if not _recent.is_empty() else DEFAULT_RECENT) if cat == "Recent" else (PRESETS.get(cat, []) as Array)
	var first: Button = null
	for p in list:
		var card := _make_card(p as Array)
		_grid.add_child(card)
		if first == null:
			first = card
	if first != null:
		first.button_pressed = true
		_apply(list[0] as Array)


func _make_card(p: Array) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = _group
	b.custom_minimum_size = Vector2(150, 108)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ratio := maxf(float(p[1]), 0.01) / maxf(float(p[2]), 0.01)
	v.add_child(Thumb.new(ratio))
	var n := Label.new()
	n.text = String(p[0])
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var sub := Label.new()
	sub.text = "%s x %s %s @ %d ppi" % [_fmt(float(p[1])), _fmt(float(p[2])), "px" if int(p[3]) == 0 else "in", int(p[4])]
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(1, 1, 1, 0.6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sub)
	b.pressed.connect(func() -> void: _apply(p))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			_apply(p)
			create_requested.emit())
	return b


func _apply(p: Array) -> void:
	_busy = true
	_unit.selected = int(p[3])
	_unit_prev = int(p[3])
	_set_unit_ranges(int(p[3]))
	_ppi.value = int(p[4])
	_w.value = float(p[1])
	_h.value = float(p[2])
	_busy = false
	_update_orientation()
	_update_info()


# --- Details -------------------------------------------------------------------------------------

func _on_unit(index: int) -> void:
	# Keep the same pixel size: re-express it in the new unit.
	var old_w := _w.value
	var old_h := _h.value
	var px_w := _unit_to_px(old_w, _unit_prev)
	var px_h := _unit_to_px(old_h, _unit_prev)
	_busy = true
	_set_unit_ranges(index)
	_w.value = _px_to_unit(px_w, index)
	_h.value = _px_to_unit(px_h, index)
	_busy = false
	_unit_prev = index
	_update_info()


func _on_size_edited() -> void:
	if _busy:
		return
	_update_orientation()
	_update_info()


func _set_unit_ranges(unit: int) -> void:
	var px := unit == 0
	for s in [_w, _h]:
		var sb: SpinBox = s
		sb.min_value = 1 if px else 0.01
		sb.max_value = 100000 if px else 1000
		sb.step = 1 if px else 0.01


func _orient(landscape: bool) -> void:
	if _busy:
		return
	var is_land := _w.value > _h.value
	if is_land != landscape and not is_equal_approx(_w.value, _h.value):
		var t := _w.value
		_busy = true
		_w.value = _h.value
		_h.value = t
		_busy = false
	_update_orientation()
	_update_info()


func _update_orientation() -> void:
	_portrait.set_pressed_no_signal(_h.value > _w.value)
	_landscape.set_pressed_no_signal(_w.value > _h.value)


func _update_info() -> void:
	var px := get_pixels()
	var raw_w := _to_px(_w.value)
	var raw_h := _to_px(_h.value)
	var t := "%d x %d pixels" % [px.x, px.y]
	if raw_w > MAX_PIXELS or raw_h > MAX_PIXELS:
		t += "  (largest side is limited to %d)" % MAX_PIXELS
	_info.text = t


func _orient_button(text: String, landscape: bool) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = "▭" if landscape else "▯"
	b.tooltip_text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: _orient(landscape))
	return b


# --- Units ---------------------------------------------------------------------------------------

func _to_px(v: float) -> int:
	return int(round(_unit_to_px(v, _unit.selected)))


func _unit_to_px(v: float, unit: int) -> float:
	var ppi := float(_ppi.value)
	match unit:
		1:
			return v * ppi
		2:
			return v / 2.54 * ppi
		3:
			return v / 25.4 * ppi
	return v


func _px_to_unit(px: float, unit: int) -> float:
	var ppi := maxf(float(_ppi.value), 1.0)
	match unit:
		1:
			return snappedf(px / ppi, 0.01)
		2:
			return snappedf(px / ppi * 2.54, 0.01)
		3:
			return snappedf(px / ppi * 25.4, 0.01)
	return round(px)


# --- Helpers -------------------------------------------------------------------------------------

func _caption(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.modulate = Color(1, 1, 1, 0.65)
	return l


func _spin() -> SpinBox:
	var s := SpinBox.new()
	s.min_value = 1
	s.max_value = 100000
	s.step = 1
	s.value = 1
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


static func _fmt(v: float) -> String:
	var s := "%.2f" % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s


func _load_recent() -> void:
	_recent = []
	if not FileAccess.file_exists(RECENT_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECENT_PATH))
	if typeof(parsed) != TYPE_ARRAY:
		return
	for e in (parsed as Array):
		if typeof(e) == TYPE_ARRAY and (e as Array).size() == 5:
			_recent.append(e)
