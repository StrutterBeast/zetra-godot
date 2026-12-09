@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## FieldCraft (Zetra Purple > Science): the electric field of point charges, drawn as arrows.
## Left click adds a positive charge, right click adds a negative one, drag moves a charge,
## Shift+click removes it. Units are arbitrary (k = 1); the picture shows direction and relative strength.

var _canvas: Control
var _charges: Array = []      # [Vector2 position, float q]
var _grab := -1
var _mouse := Vector2.ZERO
var _show_potential: CheckBox
var _q: SpinBox


func _get_id() -> String:
	return "fieldcraft"


func _get_title() -> String:
	return "FieldCraft"


func _get_icon_name() -> String:
	return "Node2D"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "New charge size")
	_q = _spin(r1, 1.0, 0.1, 20.0, 0.1)
	_show_potential = CheckBox.new()
	_show_potential.text = "Show potential colours"
	_show_potential.toggled.connect(_on_toggle)
	r1.add_child(_show_potential)
	_btn(r1, "Dipole", _dipole)
	_btn(r1, "Clear", _clear)
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(400, 300)
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	add_child(_canvas)
	_make_status()
	_say("Left click: add +   Right click: add -   Drag: move   Shift+click: remove")
	_dipole()


func _on_toggle(_on: bool) -> void:
	_canvas.queue_redraw()


func _dipole() -> void:
	var c := _canvas.size / 2.0 if _canvas.size.x > 10 else Vector2(300, 200)
	_charges = [[c + Vector2(-80, 0), 1.0], [c + Vector2(80, 0), -1.0]]
	_canvas.queue_redraw()


func _clear() -> void:
	_charges = []
	_canvas.queue_redraw()


func _field(p: Vector2) -> Vector2:
	var e := Vector2.ZERO
	for ch in _charges:
		var d := p - (ch[0] as Vector2)
		var r2 := maxf(d.length_squared(), 100.0)
		e += d.normalized() * float(ch[1]) * 10000.0 / r2
	return e


func _potential(p: Vector2) -> float:
	var v := 0.0
	for ch in _charges:
		v += float(ch[1]) * 100.0 / maxf(p.distance_to(ch[0] as Vector2), 10.0)
	return v


func _hit(p: Vector2) -> int:
	for i in _charges.size():
		if p.distance_to(_charges[i][0] as Vector2) < 14.0:
			return i
	return -1


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var hit := _hit(mb.position)
			if mb.shift_pressed and hit >= 0:
				_charges.remove_at(hit)
			elif hit >= 0 and mb.button_index == MOUSE_BUTTON_LEFT:
				_grab = hit
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				_charges.append([mb.position, _q.value])
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_charges.append([mb.position, -_q.value])
		else:
			_grab = -1
		_canvas.queue_redraw()
	elif event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		if _grab >= 0 and _grab < _charges.size():
			_charges[_grab][0] = _mouse
		var e := _field(_mouse)
		_say("At the pointer: field strength %.2f (arbitrary units), potential %.2f" % [e.length(), _potential(_mouse)])
		_canvas.queue_redraw()


func _on_draw() -> void:
	var area := _canvas.size
	_canvas.draw_rect(Rect2(Vector2.ZERO, area), Color(0.08, 0.09, 0.12), true)
	if _show_potential.button_pressed:
		var cell := 12
		for y in range(0, int(area.y), cell):
			for x in range(0, int(area.x), cell):
				var v := clampf(_potential(Vector2(x + cell / 2.0, y + cell / 2.0)) / 6.0, -1.0, 1.0)
				var col := Color(1.0, 0.35, 0.3, absf(v) * 0.5) if v > 0.0 else Color(0.3, 0.5, 1.0, absf(v) * 0.5)
				_canvas.draw_rect(Rect2(x, y, cell, cell), col, true)
	var step := 30
	for y in range(step / 2, int(area.y), step):
		for x in range(step / 2, int(area.x), step):
			var p := Vector2(x, y)
			var e := _field(p)
			var m := e.length()
			if m < 1e-4:
				continue
			var arrow := clampf(log(1.0 + m) * 9.0, 3.0, 24.0)
			var dir := e / m
			var col2 := Color(0.85, 0.9, 1.0, clampf(0.25 + m * 0.4, 0.3, 1.0))
			var tip := p + dir * arrow * 0.5
			var tail := p - dir * arrow * 0.5
			_canvas.draw_line(tail, tip, col2, 1.5)
			_canvas.draw_line(tip, tip - dir.rotated(0.5) * 5.0, col2, 1.5)
			_canvas.draw_line(tip, tip - dir.rotated(-0.5) * 5.0, col2, 1.5)
	for ch in _charges:
		var pos := ch[0] as Vector2
		var q := float(ch[1])
		var radius := 8.0 + minf(absf(q) * 2.0, 10.0)
		_canvas.draw_circle(pos, radius, Color(1.0, 0.3, 0.3) if q > 0.0 else Color(0.3, 0.5, 1.0))
		_canvas.draw_string(ThemeDB.fallback_font, pos + Vector2(-4, 5), "+" if q > 0.0 else "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
