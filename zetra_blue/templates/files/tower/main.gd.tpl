extends Node2D
## {{TITLE}}: a tower defense starter made with Zetra Templates.
## Click a grid square to build the chosen tower (keys 1-3 choose: Gun, Sniper, Cannon). Enemies walk
## the path (PATH is a list of grid cells); do not let them reach the end. Space starts the next wave.

const CELL := 48
const COLS := 20
const ROWS := 12
const START_LIVES := {{LIVES}}
const START_GOLD := {{GOLD}}
const PATH := [Vector2i(0, 3), Vector2i(6, 3), Vector2i(6, 8), Vector2i(13, 8), Vector2i(13, 2), Vector2i(19, 2)]
# name, cost, range (px), damage, reload (s), splash (px), colour
const TOWERS := [
	["Gun", 50, 130.0, 2.0, 0.35, 0.0, Color("4da3ff")],
	["Sniper", 90, 260.0, 9.0, 1.3, 0.0, Color("4cd964")],
	["Cannon", 120, 150.0, 5.0, 1.1, 55.0, Color("f08a30")],
]

var waypoints: Array = []
var blocked := {}
var towers: Array = []     # {cell, kind, cd}
var enemies: Array = []    # {d (distance along path), hp, max, speed}
var shots: Array = []      # {from, to, life}
var lives := START_LIVES
var gold := START_GOLD
var wave := 0
var kind := 0
var to_spawn := 0
var spawn_t := 0.0
var total_len := 0.0
var seg_len: Array = []
var hud: Label


func _ready() -> void:
	for c in PATH:
		waypoints.append(Vector2(c) * CELL + Vector2(CELL, CELL) / 2.0)
	for i in waypoints.size() - 1:
		var l: float = (waypoints[i] as Vector2).distance_to(waypoints[i + 1])
		seg_len.append(l)
		total_len += l
		var a: Vector2i = PATH[i]
		var b: Vector2i = PATH[i + 1]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var c := a
		while c != b + step:
			blocked[c] = true
			c += step
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(8, 4)
	layer.add_child(hud)


func _point_at(d: float) -> Vector2:
	for i in seg_len.size():
		if d <= seg_len[i]:
			return (waypoints[i] as Vector2).lerp(waypoints[i + 1], d / seg_len[i])
		d -= seg_len[i]
	return waypoints[waypoints.size() - 1]


func _process(delta: float) -> void:
	if lives <= 0:
		queue_redraw()
		return
	if to_spawn > 0:
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = 0.7
			to_spawn -= 1
			var hp := 6.0 + wave * 4.0
			enemies.append({"d": 0.0, "hp": hp, "max": hp, "speed": 55.0 + wave * 3.0})
	for e in enemies:
		e["d"] += float(e["speed"]) * delta
		if float(e["d"]) >= total_len:
			e["hp"] = 0.0
			lives -= 1
	for t in towers:
		t["cd"] -= delta
		if t["cd"] > 0.0:
			continue
		var info: Array = TOWERS[t["kind"]]
		var tp := Vector2(t["cell"]) * CELL + Vector2(CELL, CELL) / 2.0
		var best: Dictionary = {}
		var best_d := -1.0
		for e in enemies:
			if float(e["hp"]) > 0.0 and tp.distance_to(_point_at(e["d"])) <= float(info[2]) and float(e["d"]) > best_d:
				best = e
				best_d = float(e["d"])
		if best.is_empty():
			continue
		t["cd"] = info[4]
		var target := _point_at(best["d"])
		shots.append({"from": tp, "to": target, "life": 0.12})
		for e in enemies:
			if e == best or (float(info[5]) > 0.0 and _point_at(e["d"]).distance_to(target) <= float(info[5])):
				e["hp"] -= float(info[3])
	for e in enemies:
		if float(e["hp"]) <= 0.0 and float(e["d"]) < total_len:
			gold += 8
			e["d"] = total_len + 1.0
	enemies = enemies.filter(func(e): return float(e["hp"]) > 0.0)
	for s in shots:
		s["life"] -= delta
	shots = shots.filter(func(s): return s["life"] > 0.0)
	hud.text = "Lives %d   Gold %d   Wave %d   Tower: %s ($%d)   [1-3 choose, Space = next wave]" % [lives, gold, wave, TOWERS[kind][0], TOWERS[kind][1]]
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if lives <= 0 and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_3:
			kind = event.keycode - KEY_1
		elif event.keycode == KEY_SPACE and to_spawn == 0 and enemies.is_empty():
			wave += 1
			to_spawn = 6 + wave * 3
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c := Vector2i(get_global_mouse_position() / CELL)
		if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS or blocked.has(c):
			return
		for t in towers:
			if t["cell"] == c:
				return
		var cost: int = TOWERS[kind][1]
		if gold >= cost:
			gold -= cost
			towers.append({"cell": c, "kind": kind, "cd": 0.0})


func _draw() -> void:
	draw_rect(Rect2(0, 0, COLS * CELL, ROWS * CELL), Color("3c6b3a"))
	for c in blocked:
		draw_rect(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), Color("a68a5a"))
	for t in towers:
		var info: Array = TOWERS[t["kind"]]
		var tp := Vector2(t["cell"]) * CELL + Vector2(CELL, CELL) / 2.0
		draw_rect(Rect2(tp - Vector2(16, 16), Vector2(32, 32)), info[6])
	var mc := Vector2i(get_global_mouse_position() / CELL)
	var mp := Vector2(mc) * CELL + Vector2(CELL, CELL) / 2.0
	draw_arc(mp, float(TOWERS[kind][2]), 0, TAU, 48, Color(1, 1, 1, 0.35), 1.5)
	for e in enemies:
		var p := _point_at(e["d"])
		draw_circle(p, 12.0, Color("c44d4d"))
		draw_rect(Rect2(p + Vector2(-12, -20), Vector2(24.0 * float(e["hp"]) / float(e["max"]), 4)), Color("4cd964"))
	for s in shots:
		draw_line(s["from"], s["to"], Color("ffd23c"), 2.0)
	if lives <= 0:
		draw_string(ThemeDB.fallback_font, Vector2(COLS * CELL / 2.0 - 140, ROWS * CELL / 2.0), "DEFEATED at wave %d - Enter restarts" % wave, HORIZONTAL_ALIGNMENT_CENTER, 280, 22)
