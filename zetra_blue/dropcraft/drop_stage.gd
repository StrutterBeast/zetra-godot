@tool
extends Control
## DropCraft stage: draws and animates the items that fall onto the avatar. Used by the DropCraft editor
## (preview) and copied into your project by Build (the game and stream overlay use that copy).
## Items come from `items` (id -> {"shape": "anvil" | "ball" | "crate", "image": "res://...", "size": 96}).
## `target` is the screen point items hit (the avatar's head). While it is (-1, -1) the stage aims a bit below
## its centre.

signal hit(item_id: String, strength: float)

const GRAVITY := 2400.0
const SHAPES := ["anvil", "ball", "crate"]

var items: Dictionary = {}
var target := Vector2(-1, -1)
var _drops: Array = []
var _puffs: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _target() -> Vector2:
	return target if target.x >= 0.0 else Vector2(size.x * 0.5, size.y * 0.6)


func drop(item_id: String, count: int, spread: float, speed: float, height: float) -> void:
	var item: Dictionary = items.get(item_id, {"shape": "ball", "size": 96})
	var tex: Texture2D = null
	var img := String(item.get("image", ""))
	if img != "" and ResourceLoader.exists(img):
		tex = load(img) as Texture2D
	var s := float(item.get("size", 96))
	var t := _target()
	for i in maxi(count, 1):
		_drops.append({
			"id": item_id, "shape": String(item.get("shape", "ball")), "tex": tex, "size": s,
			"pos": Vector2(t.x + randf_range(-spread, spread), -s - height - i * 70.0),
			"vel": Vector2(randf_range(-30.0, 30.0), speed), "rot": randf_range(-0.3, 0.3), "spin": randf_range(-1.5, 1.5),
			"landed": false, "age": 0.0, "aim_y": t.y + randf_range(-10.0, 10.0),
		})
	set_process(true)


func _process(delta: float) -> void:
	if _drops.is_empty() and _puffs.is_empty():
		set_process(false)
		queue_redraw()
		return
	var keep: Array = []
	for d in _drops:
		d["age"] = float(d["age"]) + delta
		var v: Vector2 = d["vel"]
		v.y += GRAVITY * delta
		var p: Vector2 = d["pos"]
		p += v * delta
		d["rot"] = float(d["rot"]) + float(d["spin"]) * delta
		if not bool(d["landed"]) and p.y >= float(d["aim_y"]):
			d["landed"] = true
			var strength := clampf(v.y / 1800.0, 0.2, 1.5)
			_puffs.append({"pos": p, "age": 0.0})
			v = Vector2(randf_range(-120.0, 120.0), -v.y * 0.25)
			d["spin"] = randf_range(-4.0, 4.0)
			hit.emit(String(d["id"]), strength)
		d["vel"] = v
		d["pos"] = p
		if p.y < size.y + float(d["size"]) * 2.0 and float(d["age"]) < 8.0:
			keep.append(d)
	_drops = keep
	var puffs: Array = []
	for e in _puffs:
		e["age"] = float(e["age"]) + delta
		if float(e["age"]) < 0.35:
			puffs.append(e)
	_puffs = puffs
	queue_redraw()


func _draw() -> void:
	for d in _drops:
		draw_set_transform(d["pos"], float(d["rot"]), Vector2.ONE)
		var s := float(d["size"])
		if d["tex"] != null:
			draw_texture_rect(d["tex"], Rect2(-s * 0.5, -s * 0.5, s, s), false)
		else:
			_shape(String(d["shape"]), s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for e in _puffs:
		var k := float(e["age"]) / 0.35
		draw_arc(e["pos"], 20.0 + 90.0 * k, 0.0, TAU, 28, Color(1, 1, 1, 1.0 - k), 4.0)


func _shape(shape: String, s: float) -> void:
	var dark := Color(0.24, 0.26, 0.3)
	var edge := Color(0.7, 0.74, 0.8)
	match shape:
		"anvil":
			for r in [Rect2(-0.5 * s, -0.45 * s, s, 0.3 * s), Rect2(-0.18 * s, -0.15 * s, 0.36 * s, 0.3 * s), Rect2(-0.38 * s, 0.15 * s, 0.76 * s, 0.3 * s)]:
				draw_rect(r, dark)
				draw_rect(r, edge, false, 2.0)
		"crate":
			var r2 := Rect2(-0.5 * s, -0.5 * s, s, s)
			draw_rect(r2, Color(0.62, 0.42, 0.22))
			draw_rect(r2, Color(0.35, 0.22, 0.1), false, 4.0)
			draw_line(r2.position, r2.end, Color(0.35, 0.22, 0.1), 3.0)
			draw_line(Vector2(r2.end.x, r2.position.y), Vector2(r2.position.x, r2.end.y), Color(0.35, 0.22, 0.1), 3.0)
		_:
			draw_circle(Vector2.ZERO, s * 0.5, Color(0.9, 0.3, 0.3))
			draw_arc(Vector2.ZERO, s * 0.5, 0.0, TAU, 24, Color(1, 1, 1, 0.8), 2.0)
