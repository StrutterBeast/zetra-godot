@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## OrbitCraft (Zetra Purple > Science): a 2D gravity sandbox (N bodies) with presets, trails and an energy readout.
## Units are scaled (G = 1). Integrator: velocity Verlet with small steps. Watch the energy: if it drifts, lower the speed.

var _canvas: Control
var _timer: Timer
var _preset: OptionButton
var _speed: SpinBox
var _bodies: Array = []       # {"p": Vector2, "v": Vector2, "m": float, "c": Color, "trail": PackedVector2Array}
var _running := true
var _e0 := 0.0
var _scale := 1.0
var _dt := 0.002


func _get_id() -> String:
	return "orbitcraft"


func _get_title() -> String:
	return "OrbitCraft"


func _get_icon_name() -> String:
	return "Node2D"


func _register() -> void:
	var r1 := _hflow()
	_preset = OptionButton.new()
	for n in ["Planet around a star", "Two stars (binary)", "Figure-eight three-body", "Slingshot", "Solar-like system"]:
		_preset.add_item(n)
	_preset.item_selected.connect(_on_preset)
	r1.add_child(_preset)
	_label(r1, "Speed")
	_speed = _spin(r1, 6, 1, 60)
	_btn(r1, "Pause / run", _toggle)
	_btn(r1, "Reset", _reset)
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(400, 320)
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	_timer = Timer.new()
	_timer.wait_time = 1.0 / 60.0
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_make_status()
	_reset()
	_timer.start()


func _on_preset(_i: int) -> void:
	_reset()


func _toggle() -> void:
	_running = not _running


func _body(p: Vector2, v: Vector2, m: float, c: Color) -> Dictionary:
	return {"p": p, "v": v, "m": m, "c": c, "trail": PackedVector2Array()}


func _reset() -> void:
	_bodies = []
	var idx := _preset.selected if _preset != null else 0
	match idx:
		0:
			_scale = 160.0
			_dt = 0.002
			_bodies = [_body(Vector2.ZERO, Vector2.ZERO, 1000.0, Color("ffd34d")), _body(Vector2(1.0, 0), Vector2(0, 31.0), 1.0, Color("5aa9ff"))]
		1:
			_scale = 140.0
			_dt = 0.002
			_bodies = [_body(Vector2(-1, 0), Vector2(0, -15), 500.0, Color("ffd34d")), _body(Vector2(1, 0), Vector2(0, 15), 500.0, Color("ff7a7a"))]
		2:
			_scale = 160.0
			_dt = 0.0008
			var v3 := Vector2(-0.93240737, -0.86473146)
			_bodies = [_body(Vector2(0.97000436, -0.24308753), -v3 / 2.0, 1.0, Color("5aa9ff")),
					_body(Vector2(-0.97000436, 0.24308753), -v3 / 2.0, 1.0, Color("ff7a7a")),
					_body(Vector2.ZERO, v3, 1.0, Color("6fe08a"))]
		3:
			_scale = 90.0
			_dt = 0.002
			_bodies = [_body(Vector2.ZERO, Vector2.ZERO, 2000.0, Color("ffd34d")), _body(Vector2(1.6, 0.0), Vector2(0, 30.0), 1.0, Color("5aa9ff")), _body(Vector2(-3.0, -1.4), Vector2(20.0, 8.0), 1.0, Color("c58bff"))]
		_:
			_scale = 55.0
			_dt = 0.002
			_bodies = [_body(Vector2.ZERO, Vector2.ZERO, 2000.0, Color("ffd34d")),
					_body(Vector2(0.8, 0), Vector2(0, sqrt(2000.0 / 0.8)), 1.0, Color("b0b0b0")),
					_body(Vector2(1.6, 0), Vector2(0, sqrt(2000.0 / 1.6)), 3.0, Color("5aa9ff")),
					_body(Vector2(2.6, 0), Vector2(0, sqrt(2000.0 / 2.6)), 2.0, Color("ff7a7a")),
					_body(Vector2(4.2, 0), Vector2(0, sqrt(2000.0 / 4.2)), 20.0, Color("e0b070"))]
	_zero_momentum()
	_e0 = _energy()
	if _canvas != null:
		_canvas.queue_redraw()


func _zero_momentum() -> void:
	var p := Vector2.ZERO
	var m := 0.0
	for b in _bodies:
		p += (b["v"] as Vector2) * float(b["m"])
		m += float(b["m"])
	for b in _bodies:
		b["v"] = (b["v"] as Vector2) - p / m


func _acc(i: int) -> Vector2:
	var a := Vector2.ZERO
	var pi: Vector2 = _bodies[i]["p"]
	for j in _bodies.size():
		if j == i:
			continue
		var d: Vector2 = (_bodies[j]["p"] as Vector2) - pi
		var r2 := d.length_squared() + 1e-4
		a += d / (r2 * sqrt(r2)) * float(_bodies[j]["m"])
	return a


func _energy() -> float:
	var e := 0.0
	for i in _bodies.size():
		e += 0.5 * float(_bodies[i]["m"]) * (_bodies[i]["v"] as Vector2).length_squared()
		for j in range(i + 1, _bodies.size()):
			e -= float(_bodies[i]["m"]) * float(_bodies[j]["m"]) / maxf(((_bodies[i]["p"] as Vector2) - (_bodies[j]["p"] as Vector2)).length(), 1e-3)
	return e


func _tick() -> void:
	if not is_visible_in_tree():
		return
	if _running:
		for s in int(_speed.value):
			for i in _bodies.size():
				var b: Dictionary = _bodies[i]
				b["a"] = _acc(i)
			for b in _bodies:
				b["v"] = (b["v"] as Vector2) + (b["a"] as Vector2) * _dt * 0.5
				b["p"] = (b["p"] as Vector2) + (b["v"] as Vector2) * _dt
			for i in _bodies.size():
				_bodies[i]["a"] = _acc(i)
			for b in _bodies:
				b["v"] = (b["v"] as Vector2) + (b["a"] as Vector2) * _dt * 0.5
		for b in _bodies:
			var tr: PackedVector2Array = b["trail"]
			tr.append(b["p"])
			if tr.size() > 600:
				tr = tr.slice(tr.size() - 600)
			b["trail"] = tr
		var e := _energy()
		_say("Energy %.3f (start %.3f, drift %.3f%%)" % [e, _e0, absf((e - _e0) / _e0) * 100.0 if absf(_e0) > 1e-9 else 0.0])
	_canvas.queue_redraw()


func _on_draw() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.03, 0.04, 0.07), true)
	var c := _canvas.size / 2.0
	for b in _bodies:
		var tr: PackedVector2Array = b["trail"]
		if tr.size() > 1:
			var px := PackedVector2Array()
			for p in tr:
				px.append(c + Vector2(p.x, -p.y) * _scale)
			_canvas.draw_polyline(px, (b["c"] as Color) * Color(1, 1, 1, 0.5), 1.5)
		var p2: Vector2 = b["p"]
		_canvas.draw_circle(c + Vector2(p2.x, -p2.y) * _scale, 4.0 + minf(sqrt(float(b["m"])) * 0.4, 9.0), b["c"])
