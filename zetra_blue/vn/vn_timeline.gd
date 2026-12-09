@tool
extends ScrollContainer
## The Visual Novel Builder's events as a timeline of coloured blocks (Dialogic style): an icon square, the
## event's own fields inline, and choice branches indented underneath. Click a block to select it (the
## inspector on the right shows every field); drag a block by its icon or its edge to move it up or down.
## Original code. The builder owns the data; this control only draws it and reports `selected` and `moved`.

signal selected(index: int)
signal moved(from_index: int, to_index: int)

## Builder callbacks. body(e, index) -> Control builds the inline fields; glyph(type) -> Texture2D or null.
var body_builder: Callable
var icon_for: Callable
var color_for: Callable
var label_for: Callable
var accent := Color("#5aa9ff")

var _list: VBoxContainer
var _blocks: Array[PanelContainer] = []
var _events: Array = []
var _selected := -1
var _line: ColorRect
var _drop_index := -1


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	add_child(_list)
	_line = ColorRect.new()
	_line.color = accent
	_line.custom_minimum_size = Vector2(0, 3)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.top_level = true
	_line.visible = false
	add_child(_line)
	set_process(true)


## Rebuilds every block from the events. `select` is the selected index (-1 for none).
func rebuild(events: Array, select: int) -> void:
	var keep := scroll_vertical
	_events = events
	_selected = select
	for b in _blocks:
		_list.remove_child(b)
		b.queue_free()
	_blocks.clear()
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	for i in events.size():
		var blk := _make_block(events[i] as Dictionary, i)
		_list.add_child(blk)
		_blocks.append(blk)
	# A tall empty strip at the end: dropping on it moves the event to the end of the timeline.
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 80)
	tail.set_drag_forwarding(Callable(), _can_drop_tail, _drop_tail)
	tail.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			select_index(-1, true))
	_list.add_child(tail)
	if events.is_empty():
		var hint := Label.new()
		hint.text = "No events yet. Use + Add event to start this scene."
		hint.modulate = Color(1, 1, 1, 0.55)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(hint)
		_list.move_child(hint, 0)
	_apply_selection()
	set_deferred("scroll_vertical", keep)


func block_count() -> int:
	return _blocks.size()


func selected_index() -> int:
	return _selected


## Selects a block (-1 clears). `emit` also fires `selected`.
func select_index(index: int, emit: bool = false) -> void:
	_selected = index
	_apply_selection()
	if emit:
		selected.emit(index)


func _apply_selection() -> void:
	for i in _blocks.size():
		_style_block(_blocks[i], i, i == _selected)


func _make_block(e: Dictionary, index: int) -> PanelContainer:
	var blk := PanelContainer.new()
	blk.mouse_filter = Control.MOUSE_FILTER_STOP
	blk.set_meta("index", index)
	blk.set_drag_forwarding(_get_drag.bind(index), _can_drop_on.bind(blk, index), _drop_on.bind(blk, index))
	blk.gui_input.connect(_on_block_input.bind(index))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	blk.add_child(row)
	var type := String(e.get("type", ""))
	var col: Color = color_for.call(type) if color_for.is_valid() else accent
	var grip := PanelContainer.new()
	grip.custom_minimum_size = Vector2(34, 34)
	grip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grip.mouse_default_cursor_shape = Control.CURSOR_DRAG
	grip.tooltip_text = "%s. Drag to move it up or down." % (String(label_for.call(type)) if label_for.is_valid() else type)
	var gs := StyleBoxFlat.new()
	gs.bg_color = col.darkened(0.35)
	gs.set_corner_radius_all(6)
	grip.add_theme_stylebox_override("panel", gs)
	grip.set_drag_forwarding(_get_drag.bind(index), _can_drop_on.bind(blk, index), _drop_on.bind(blk, index))
	grip.gui_input.connect(_on_block_input.bind(index))
	var tex: Texture2D = icon_for.call(type) if icon_for.is_valid() else null
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(20, 20)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grip.add_child(tr)
	else:
		var l := Label.new()
		l.text = (String(label_for.call(type)) if label_for.is_valid() else type).substr(0, 1)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grip.add_child(l)
	row.add_child(grip)
	var body: Control = body_builder.call(e, index) if body_builder.is_valid() else Label.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(body)
	return blk


func _style_block(blk: PanelContainer, index: int, on: bool) -> void:
	var type := String((_events[index] as Dictionary).get("type", "")) if index < _events.size() else ""
	var col: Color = color_for.call(type) if color_for.is_valid() else accent
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2b3140") if on else Color("#232834")
	sb.border_color = accent if on else col.darkened(0.2)
	sb.border_width_left = 4
	sb.border_width_top = 1 if on else 0
	sb.border_width_right = 1 if on else 0
	sb.border_width_bottom = 1 if on else 0
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	blk.add_theme_stylebox_override("panel", sb)


func _on_block_input(ev: InputEvent, index: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		select_index(index, true)


# --- Drag and drop -----------------------------------------------------------------------------

func _get_drag(_at: Vector2, index: int) -> Variant:
	if index < 0 or index >= _events.size():
		return null
	select_index(index, true)
	var preview := Label.new()
	preview.text = "  %s  " % (String(label_for.call(String((_events[index] as Dictionary).get("type", "")))) if label_for.is_valid() else "event")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.2, 0.3, 0.92)
	sb.set_corner_radius_all(6)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	preview.add_theme_stylebox_override("normal", sb)
	set_drag_preview(preview)
	return {"zb_event": index}


func _is_ours(data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has("zb_event")


## Insert position (0..count) for a drop over a block: the top half drops before it, the bottom half after.
func _insert_at(blk: PanelContainer, index: int, at: Vector2) -> int:
	return index if at.y < blk.size.y * 0.5 else index + 1


func _can_drop_on(at: Vector2, data: Variant, blk: PanelContainer, index: int) -> bool:
	if not _is_ours(data):
		return false
	_show_line(_insert_at(blk, index, at))
	return true


func _drop_on(at: Vector2, data: Variant, blk: PanelContainer, index: int) -> void:
	if _is_ours(data):
		_finish_drop(int((data as Dictionary)["zb_event"]), _insert_at(blk, index, at))


func _can_drop_tail(_at: Vector2, data: Variant) -> bool:
	if not _is_ours(data):
		return false
	_show_line(_blocks.size())
	return true


func _drop_tail(_at: Vector2, data: Variant) -> void:
	if _is_ours(data):
		_finish_drop(int((data as Dictionary)["zb_event"]), _blocks.size())


func _finish_drop(from_index: int, insert_at: int) -> void:
	_line.visible = false
	_drop_index = -1
	var to := insert_at - 1 if from_index < insert_at else insert_at
	if to != from_index and to >= 0 and to < _events.size():
		moved.emit(from_index, to)


## Draws the blue drop line where the event would land.
func _show_line(insert_at: int) -> void:
	_drop_index = insert_at
	var y := 0.0
	if _blocks.is_empty():
		return
	if insert_at >= _blocks.size():
		var last := _blocks[_blocks.size() - 1]
		y = last.global_position.y + last.size.y + 3
		_line.global_position = Vector2(last.global_position.x, y)
		_line.size = Vector2(last.size.x, 3)
	else:
		var b := _blocks[insert_at]
		y = b.global_position.y - 4
		_line.global_position = Vector2(b.global_position.x, y)
		_line.size = Vector2(b.size.x, 3)
	_line.color = accent
	_line.visible = true


func _process(_delta: float) -> void:
	if not is_inside_tree():
		return
	var dragging := get_viewport().gui_is_dragging()
	if not dragging:
		if _line.visible:
			_line.visible = false
		return
	# Scroll while dragging near the top or bottom edge.
	var m := get_local_mouse_position()
	if m.x < 0 or m.x > size.x:
		return
	if m.y >= 0 and m.y < 36:
		scroll_vertical -= 14
	elif m.y <= size.y and m.y > size.y - 36:
		scroll_vertical += 14
