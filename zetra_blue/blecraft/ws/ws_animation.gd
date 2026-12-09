extends VBoxContainer
## Animation tab: a Dope Sheet for the keyframes of every object. Pick a frame, move the object, press Insert
## Keyframe; the timeline plays it back. "Export to Godot" writes an Animation resource.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const CHANNELS := [["loc", "Location"], ["rot", "Rotation"], ["scl", "Scale"]]
const LABEL_W := 150.0
const ROW_H := 22.0

var host
var _ch_checks := {}
var _interp: OptionButton
var _canvas: Control
var _scrub := false


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := UI.flow(self)
	for ch in CHANNELS:
		_ch_checks[String(ch[0])] = UI.check(row, String(ch[1]), true)
	UI.btn(row, "Insert Keyframe", _insert)
	UI.btn(row, "Delete Keyframe", _delete)
	UI.btn(row, "Clear Object Keys", _clear)
	UI.lbl(row, "Interpolation")
	_interp = UI.opt(row, ["Linear", "Smooth", "Constant"], _on_interp)
	UI.btn(row, "Export to Godot (.tres)", _export)
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(300, 120)
	_canvas.clip_contents = true
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	add_child(_canvas)


func enter() -> void:
	_canvas.queue_redraw()
	host.ws_say("Animation: set a frame, move or rotate the object, press Insert Keyframe. Click the dope sheet to scrub.")


func on_select() -> void:
	_canvas.queue_redraw()


func on_frame() -> void:
	_canvas.queue_redraw()


func _on_interp(i: int) -> void:
	host.set("anim_interp", ["linear", "smooth", "constant"][i])
	host.ws_set_frame(host.ws_frame())


func _keys_of(i: int) -> Dictionary:
	return host.ws_obj(i)["keys"]


func _insert() -> void:
	var i: int = host.ws_selected()
	if i < 0:
		host.ws_say("Select an object first.")
		return
	var node: Node3D = host.ws_node(i)
	var keys := _keys_of(i)
	var f: int = host.ws_frame()
	if (_ch_checks["loc"] as CheckBox).button_pressed:
		(keys["loc"] as Dictionary)[f] = node.position
	if (_ch_checks["rot"] as CheckBox).button_pressed:
		(keys["rot"] as Dictionary)[f] = node.rotation_degrees
	if (_ch_checks["scl"] as CheckBox).button_pressed:
		(keys["scl"] as Dictionary)[f] = node.scale
	_canvas.queue_redraw()
	host.ws_say("Keyframe inserted at frame %d." % f)


func _delete() -> void:
	var i: int = host.ws_selected()
	if i < 0:
		return
	var keys := _keys_of(i)
	var f: int = host.ws_frame()
	for ch in CHANNELS:
		(keys[String(ch[0])] as Dictionary).erase(f)
	_canvas.queue_redraw()


func _clear() -> void:
	var i: int = host.ws_selected()
	if i < 0:
		return
	var keys := _keys_of(i)
	for ch in CHANNELS:
		(keys[String(ch[0])] as Dictionary).clear()
	_canvas.queue_redraw()


func _frame_to_x(f: float, lo: int, hi: int) -> float:
	var w := maxf(_canvas.size.x - LABEL_W - 12.0, 10.0)
	return LABEL_W + (f - lo) / maxf(float(hi - lo), 1.0) * w


func _x_to_frame(x: float, lo: int, hi: int) -> int:
	var w := maxf(_canvas.size.x - LABEL_W - 12.0, 10.0)
	return clampi(lo + roundi((x - LABEL_W) / w * float(hi - lo)), lo, hi)


func _on_input(event: InputEvent) -> void:
	var rng: Vector2i = host.ws_frame_range()
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		_scrub = mb.pressed
		if mb.pressed and mb.position.x > LABEL_W:
			host.ws_set_frame(_x_to_frame(mb.position.x, rng.x, rng.y))
	elif event is InputEventMouseMotion and _scrub:
		var mm := event as InputEventMouseMotion
		if mm.position.x > LABEL_W:
			host.ws_set_frame(_x_to_frame(mm.position.x, rng.x, rng.y))


func _on_draw() -> void:
	var rng: Vector2i = host.ws_frame_range()
	var font := ThemeDB.fallback_font
	var w := _canvas.size.x
	_canvas.draw_rect(Rect2(0, 0, w, _canvas.size.y), Color(0.14, 0.14, 0.16), true)
	var step := maxi(1, int(ceil(float(rng.y - rng.x) / 20.0 / 5.0)) * 5)
	var f := rng.x
	while f <= rng.y:
		var x := _frame_to_x(f, rng.x, rng.y)
		_canvas.draw_line(Vector2(x, 0), Vector2(x, _canvas.size.y), Color(1, 1, 1, 0.07))
		_canvas.draw_string(font, Vector2(x + 2, 12), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.55))
		f += step
	var y := 20.0
	for i in host.ws_count():
		var keys := _keys_of(i)
		var any := false
		for ch in CHANNELS:
			if not (keys[String(ch[0])] as Dictionary).is_empty():
				any = true
		if not any:
			continue
		var sel: bool = i == host.ws_selected()
		_canvas.draw_string(font, Vector2(6, y + 15), String(host.ws_obj(i)["name"]), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 8, 13, Color(1, 0.75, 0.35) if sel else Color(1, 1, 1, 0.85))
		y += ROW_H
		for ch in CHANNELS:
			var ks: Dictionary = keys[String(ch[0])]
			_canvas.draw_string(font, Vector2(22, y + 15), String(ch[1]), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 24, 12, Color(1, 1, 1, 0.6))
			for kf in ks:
				var cx := _frame_to_x(float(kf), rng.x, rng.y)
				var cy := y + ROW_H * 0.5
				var pts := PackedVector2Array([Vector2(cx, cy - 6), Vector2(cx + 6, cy), Vector2(cx, cy + 6), Vector2(cx - 6, cy)])
				_canvas.draw_colored_polygon(pts, Color(1.0, 0.8, 0.2) if int(kf) == host.ws_frame() else Color(0.95, 0.85, 0.5))
			y += ROW_H
		y += 4.0
	var cx2 := _frame_to_x(float(host.ws_frame()), rng.x, rng.y)
	_canvas.draw_line(Vector2(cx2, 0), Vector2(cx2, _canvas.size.y), Color(0.3, 0.6, 1.0), 2.0)


func _export() -> void:
	var i: int = host.ws_selected()
	if i < 0:
		host.ws_say("Select an animated object first.")
		return
	var keys := _keys_of(i)
	var rng: Vector2i = host.ws_frame_range()
	var anim := Animation.new()
	anim.length = maxf(float(rng.y - rng.x) / 24.0, 0.04)
	var path := NodePath(String(host.ws_obj(i)["name"]))
	var made := 0
	var loc: Dictionary = keys["loc"]
	var rot: Dictionary = keys["rot"]
	var scl: Dictionary = keys["scl"]
	if not loc.is_empty():
		var t := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(t, path)
		for fr in loc:
			anim.position_track_insert_key(t, float(int(fr) - rng.x) / 24.0, loc[fr] as Vector3)
		made += 1
	if not rot.is_empty():
		var t2 := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t2, path)
		for fr in rot:
			var e: Vector3 = rot[fr]
			anim.rotation_track_insert_key(t2, float(int(fr) - rng.x) / 24.0, Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))))
		made += 1
	if not scl.is_empty():
		var t3 := anim.add_track(Animation.TYPE_SCALE_3D)
		anim.track_set_path(t3, path)
		for fr in scl:
			anim.scale_track_insert_key(t3, float(int(fr) - rng.x) / 24.0, scl[fr] as Vector3)
		made += 1
	if made == 0:
		host.ws_say("This object has no keyframes yet.")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://blecraft_animations"))
	var out := "res://blecraft_animations/%s.tres" % String(host.ws_obj(i)["name"]).to_snake_case()
	if ResourceSaver.save(anim, out) == OK:
		EditorInterface.get_resource_filesystem().scan()
		host.ws_say("Saved %s (24 fps, %d track(s))." % [out, made])
	else:
		host.ws_say("Could not save the animation.")
