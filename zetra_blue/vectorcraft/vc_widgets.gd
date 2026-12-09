@tool
extends RefCounted
## Small custom controls for VectorCraft: icon buttons, the gradient bar, the reference point picker
## and colour chips. Icons come from vc_icons.gd.

const I := preload("res://addons/zetra_blue/vectorcraft/vc_icons.gd")


## A flat button that draws a procedural icon (or text) and handles hover / press / toggle itself.
class IcoButton extends Control:
	signal pressed
	signal right_pressed
	var kind := ""
	var label := ""
	var toggle := false
	var on := false
	var flat_look := true
	var _hover := false
	var _down := false
	var icon_scale := 1.0

	func _init(k: String = "", tip: String = "", size: Vector2 = Vector2(30, 30)) -> void:
		kind = k
		tooltip_text = tip
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_on(v: bool) -> void:
		if on != v:
			on = v
			queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_hover = true
			queue_redraw()
		elif what == NOTIFICATION_MOUSE_EXIT:
			_hover = false
			_down = false
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_down = true
				else:
					if _down and Rect2(Vector2.ZERO, size).has_point(mb.position):
						if toggle:
							on = not on
						pressed.emit()
					_down = false
				queue_redraw()
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				right_pressed.emit()
				accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := Color(0, 0, 0, 0)
		if on:
			bg = Color(I.accent.r, I.accent.g, I.accent.b, 0.55)
		elif _down:
			bg = Color(1, 1, 1, 0.16)
		elif _hover:
			bg = Color(1, 1, 1, 0.09)
		elif not flat_look:
			bg = Color(1, 1, 1, 0.05)
		if bg.a > 0.0:
			var sb := StyleBoxFlat.new()
			sb.bg_color = bg
			sb.set_corner_radius_all(4)
			draw_style_box(sb, r)
		var col: Color = I.icon_color if is_visible_in_tree() else Color.GRAY
		if label != "":
			var font: Font = get_theme_default_font()
			var fs: int = get_theme_default_font_size()
			var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, Vector2((size.x - ts.x) * 0.5, (size.y + ts.y) * 0.5 - 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if kind != "":
			var pad: float = 4.0
			var rr := Rect2(Vector2(pad, pad), size - Vector2(pad, pad) * 2.0)
			if icon_scale != 1.0:
				rr = rr.grow(-size.x * (1.0 - icon_scale) * 0.5)
			I.draw_icon(self, kind, rr, col)


## Gradient editor bar: click to add a stop, drag to move, drag away / right click to remove.
class GradBar extends Control:
	signal changed
	signal picked(index: int)
	var stops: Array = []
	var sel := 0
	var _drag := -1

	func _init() -> void:
		custom_minimum_size = Vector2(120, 34)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _bar_rect() -> Rect2:
		return Rect2(8, 2, size.x - 16, 16)

	func _draw() -> void:
		var br: Rect2 = _bar_rect()
		var cell := 6.0
		var ny: int = int(ceil(br.size.y / cell))
		var nx: int = int(ceil(br.size.x / cell))
		for j in ny:
			for i in nx:
				var c: Color = Color(0.75, 0.75, 0.75) if (i + j) % 2 == 0 else Color(0.5, 0.5, 0.5)
				draw_rect(Rect2(br.position + Vector2(i, j) * cell, Vector2(cell, cell)).intersection(br), c)
		var seg := int(br.size.x)
		for i in seg:
			var t: float = float(i) / float(maxi(1, seg - 1))
			var col: Color = I.ramp(stops, t)
			draw_rect(Rect2(br.position.x + i, br.position.y, 1.2, br.size.y), col)
		draw_rect(br, Color(0, 0, 0, 0.6), false, 1.0)
		for i in stops.size():
			var x: float = br.position.x + float(stops[i][0]) * br.size.x
			var y: float = br.end.y + 2.0
			var tri := PackedVector2Array([Vector2(x, y), Vector2(x - 5, y + 8), Vector2(x + 5, y + 8)])
			draw_colored_polygon(tri, I.col_of(stops[i][1]))
			var edge: Color = Color.WHITE if i == sel else Color(0, 0, 0, 0.8)
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), edge, 1.5 if i == sel else 1.0)
			draw_rect(Rect2(x - 5, y + 8, 10, 6), I.col_of(stops[i][1]))
			draw_rect(Rect2(x - 5, y + 8, 10, 6), edge, false, 1.0)

	func _stop_at(x: float) -> int:
		var br: Rect2 = _bar_rect()
		for i in stops.size():
			if absf(br.position.x + float(stops[i][0]) * br.size.x - x) < 7.0:
				return i
		return -1

	func _gui_input(event: InputEvent) -> void:
		var br: Rect2 = _bar_rect()
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var i: int = _stop_at(mb.position.x)
				if i < 0 and mb.position.y > 2 and mb.position.y < size.y:
					var t: float = clampf((mb.position.x - br.position.x) / br.size.x, 0.0, 1.0)
					var c: Color = I.ramp(stops, t)
					stops.append([t, I.hex_of(c)])
					stops.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
					for k in stops.size():
						if absf(float(stops[k][0]) - t) < 0.0001:
							i = k
					changed.emit()
				if i >= 0:
					sel = i
					_drag = i
					picked.emit(i)
				queue_redraw()
			elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_drag = -1
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var j: int = _stop_at(mb.position.x)
				if j >= 0 and stops.size() > 2:
					stops.remove_at(j)
					sel = clampi(sel, 0, stops.size() - 1)
					changed.emit()
					picked.emit(sel)
					queue_redraw()
		elif event is InputEventMouseMotion and _drag >= 0:
			var mm := event as InputEventMouseMotion
			if mm.position.y > size.y + 30 or mm.position.y < -30:
				return
			var t2: float = clampf((mm.position.x - br.position.x) / br.size.x, 0.0, 1.0)
			stops[_drag][0] = t2
			changed.emit()
			queue_redraw()


## 3 x 3 reference point picker for the Transform section.
class RefGrid extends Control:
	signal changed
	var ref := Vector2i(1, 1)

	func _init() -> void:
		custom_minimum_size = Vector2(34, 34)
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = "Reference point"

	func _draw() -> void:
		var r := Rect2(5, 5, size.x - 10, size.y - 10)
		draw_rect(r, Color(I.icon_color.r, I.icon_color.g, I.icon_color.b, 0.7), false, 1.0)
		for j in 3:
			for i in 3:
				var p := Vector2(r.position.x + r.size.x * i * 0.5, r.position.y + r.size.y * j * 0.5)
				if ref == Vector2i(i, j):
					draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), I.icon_color)
				else:
					draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(I.icon_color.r, I.icon_color.g, I.icon_color.b, 0.55), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var p: Vector2 = (event as InputEventMouseButton).position
			var r := Rect2(5, 5, size.x - 10, size.y - 10)
			ref = Vector2i(clampi(int(round((p.x - r.position.x) / r.size.x * 2.0)), 0, 2), clampi(int(round((p.y - r.position.y) / r.size.y * 2.0)), 0, 2))
			queue_redraw()
			changed.emit()


## A colour chip that opens the editor's colour picker popup; shows "?" for mixed values and a slash for none.
class Chip extends Control:
	signal clicked
	var color := Color.WHITE
	var is_none := false
	var mixed := false
	var gradient: Array = []
	var ring := false

	func _init(sz: Vector2 = Vector2(26, 26)) -> void:
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if ring:
			var inner := r.grow(-6)
			draw_rect(r, color, false, 5.0)
			draw_rect(inner, Color(0.5, 0.5, 0.5, 0.5), false, 1.0)
			if is_none:
				draw_line(r.position + Vector2(2, size.y - 2), r.position + Vector2(size.x - 2, 2), Color(0.9, 0.2, 0.2), 2.0)
			return
		var cell := 5.0
		for j in int(ceil(size.y / cell)):
			for i in int(ceil(size.x / cell)):
				draw_rect(Rect2(Vector2(i, j) * cell, Vector2(cell, cell)).intersection(r), Color(0.8, 0.8, 0.8) if (i + j) % 2 == 0 else Color(0.55, 0.55, 0.55))
		if mixed:
			draw_rect(r, Color(0.25, 0.25, 0.28))
			draw_string(get_theme_default_font(), Vector2(size.x * 0.32, size.y * 0.72), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		elif not gradient.is_empty():
			for i in int(size.x):
				draw_rect(Rect2(i, 0, 1.2, size.y), I.ramp(gradient, float(i) / maxf(1.0, size.x - 1.0)))
		elif is_none:
			draw_rect(r, Color.WHITE)
			draw_line(Vector2(2, size.y - 2), Vector2(size.x - 2, 2), Color(0.9, 0.15, 0.15), 2.0)
		else:
			draw_rect(r, color)
		draw_rect(r, Color(0, 0, 0, 0.55), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			clicked.emit()
			accept_event()


