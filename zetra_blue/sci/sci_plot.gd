@tool
extends Control
## A small 2D plot for the Zetra Purple tools: axes, grid, lines, points and bars.
## series: Array of {"pts": PackedVector2Array, "color": Color, "label": String, "style": "line"|"points"|"bars", "width": float}
## Mouse wheel zooms, dragging pans (when interactive). Emits view_changed.

signal view_changed

var series: Array = []
var x_min := -10.0
var x_max := 10.0
var y_min := -6.0
var y_max := 6.0
var interactive := true
var title := ""
var x_label := ""
var y_label := ""
var bar_width := 1.0
var _drag := false
const PAD_L := 52.0
const PAD_B := 32.0
const PAD_T := 22.0
const PAD_R := 14.0


func _init() -> void:
	custom_minimum_size = Vector2(300, 240)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true


## Fits the view to all series with a little margin.
func fit() -> void:
	var first := true
	for s in series:
		for p in (s["pts"] as PackedVector2Array):
			if not is_finite(p.x) or not is_finite(p.y):
				continue
			if first:
				x_min = p.x
				x_max = p.x
				y_min = p.y
				y_max = p.y
				first = false
			x_min = minf(x_min, p.x)
			x_max = maxf(x_max, p.x)
			y_min = minf(y_min, p.y)
			y_max = maxf(y_max, p.y)
	for s in series:
		if String(s.get("style", "line")) == "bars":
			y_min = minf(y_min, 0.0)
			x_min -= bar_width * 0.5
			x_max += bar_width * 0.5
			break
	if first:
		return
	if x_max - x_min < 1e-9:
		x_min -= 1.0
		x_max += 1.0
	if y_max - y_min < 1e-9:
		y_min -= 1.0
		y_max += 1.0
	var my := (y_max - y_min) * 0.06
	y_min -= my
	y_max += my
	queue_redraw()


func _area() -> Rect2:
	return Rect2(PAD_L, PAD_T, maxf(10.0, size.x - PAD_L - PAD_R), maxf(10.0, size.y - PAD_T - PAD_B))


func to_px(p: Vector2) -> Vector2:
	var a := _area()
	return Vector2(a.position.x + (p.x - x_min) / (x_max - x_min) * a.size.x, a.position.y + a.size.y - (p.y - y_min) / (y_max - y_min) * a.size.y)


func to_data(px: Vector2) -> Vector2:
	var a := _area()
	return Vector2(x_min + (px.x - a.position.x) / a.size.x * (x_max - x_min), y_min + (a.position.y + a.size.y - px.y) / a.size.y * (y_max - y_min))


func _nice_step(span: float) -> float:
	var raw := span / 6.0
	var mag := pow(10.0, floorf(log(raw) / log(10.0)))
	var norm := raw / mag
	var step := 1.0
	if norm > 5.0:
		step = 10.0
	elif norm > 2.0:
		step = 5.0
	elif norm > 1.0:
		step = 2.0
	return step * mag


func _draw() -> void:
	var a := _area()
	var font := ThemeDB.fallback_font
	var fg := Color(0.85, 0.87, 0.9)
	draw_rect(a, Color(0.1, 0.11, 0.14), true)
	if x_max <= x_min or y_max <= y_min:
		return
	var sx := _nice_step(x_max - x_min)
	var sy := _nice_step(y_max - y_min)
	var gx := ceilf(x_min / sx) * sx
	while gx <= x_max:
		var px := to_px(Vector2(gx, 0)).x
		draw_line(Vector2(px, a.position.y), Vector2(px, a.end.y), Color(1, 1, 1, 0.07))
		draw_string(font, Vector2(px - 14, a.end.y + 15), _fmt(gx), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, fg)
		gx += sx
	var gy := ceilf(y_min / sy) * sy
	while gy <= y_max:
		var py := to_px(Vector2(0, gy)).y
		draw_line(Vector2(a.position.x, py), Vector2(a.end.x, py), Color(1, 1, 1, 0.07))
		draw_string(font, Vector2(2, py + 4), _fmt(gy), HORIZONTAL_ALIGNMENT_LEFT, PAD_L - 6, 11, fg)
		gy += sy
	if x_min < 0.0 and x_max > 0.0:
		var ax := to_px(Vector2(0, 0)).x
		draw_line(Vector2(ax, a.position.y), Vector2(ax, a.end.y), Color(1, 1, 1, 0.35), 1.5)
	if y_min < 0.0 and y_max > 0.0:
		var ay := to_px(Vector2(0, 0)).y
		draw_line(Vector2(a.position.x, ay), Vector2(a.end.x, ay), Color(1, 1, 1, 0.35), 1.5)
	var legend_y := a.position.y + 14.0
	for s in series:
		var pts: PackedVector2Array = s["pts"]
		var col: Color = s.get("color", Color.WHITE)
		var style := String(s.get("style", "line"))
		var width := float(s.get("width", 2.0))
		if style == "line":
			var seg := PackedVector2Array()
			for p in pts:
				if is_finite(p.x) and is_finite(p.y) and absf(p.y) < 1e8:
					seg.append(to_px(p))
				else:
					_flush(seg, col, width)
					seg = PackedVector2Array()
			_flush(seg, col, width)
		elif style == "points":
			for p in pts:
				if is_finite(p.x) and is_finite(p.y):
					draw_circle(to_px(p), 3.0, col)
		elif style == "bars":
			for p in pts:
				var top := to_px(p)
				var base := to_px(Vector2(p.x, maxf(0.0, y_min)))
				var half := (to_px(Vector2(bar_width * 0.45, 0)).x - to_px(Vector2(0, 0)).x)
				draw_rect(Rect2(Vector2(top.x - half, minf(top.y, base.y)), Vector2(half * 2.0, absf(base.y - top.y))), col, true)
		var lab := String(s.get("label", ""))
		if lab != "":
			draw_rect(Rect2(a.end.x - 150, legend_y - 8, 10, 10), col, true)
			draw_string(font, Vector2(a.end.x - 135, legend_y + 1), lab, HORIZONTAL_ALIGNMENT_LEFT, 130, 11, fg)
			legend_y += 15.0
	draw_rect(a, Color(1, 1, 1, 0.3), false)
	if title != "":
		draw_string(font, Vector2(a.position.x + 6, 14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, fg)
	if x_label != "":
		draw_string(font, Vector2(a.end.x - 90, size.y - 3), x_label, HORIZONTAL_ALIGNMENT_RIGHT, 90, 11, fg)
	if y_label != "":
		draw_string(font, Vector2(a.position.x + 6, a.position.y + 26), y_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, fg)


func _flush(seg: PackedVector2Array, col: Color, width: float) -> void:
	if seg.size() >= 2:
		draw_polyline(seg, col, width, true)


func _fmt(v: float) -> String:
	if absf(v) >= 10000.0 or (absf(v) < 0.001 and v != 0.0):
		var e := int(floor(log(absf(v)) / log(10.0)))
		return "%se%s%02d" % [String.num(v / pow(10.0, e), 1), "-" if e < 0 else "+", absi(e)]
	return String.num(v, 3)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := 0.85 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.85
			var c := to_data(mb.position)
			x_min = c.x + (x_min - c.x) * f
			x_max = c.x + (x_max - c.x) * f
			y_min = c.y + (y_min - c.y) * f
			y_max = c.y + (y_max - c.y) * f
			queue_redraw()
			view_changed.emit()
	elif event is InputEventMouseMotion and _drag:
		var a := _area()
		var rel := (event as InputEventMouseMotion).relative
		var dx := -rel.x / a.size.x * (x_max - x_min)
		var dy := rel.y / a.size.y * (y_max - y_min)
		x_min += dx
		x_max += dx
		y_min += dy
		y_max += dy
		queue_redraw()
		view_changed.emit()
