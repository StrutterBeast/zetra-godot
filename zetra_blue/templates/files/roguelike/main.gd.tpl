extends Node2D
## {{TITLE}}: a turn-based roguelike dungeon starter made with Zetra Templates.
## Arrow keys / WASD move; walk into a monster to attack it. Take stairs (>) down. Potions (!) heal.
## The dungeon is new every run. Monsters move only when you do. Press Enter to restart after dying.

const W := {{WIDTH}}
const H := {{HEIGHT}}
const T := 20
const SIGHT := {{SIGHT}}
const START_HP := {{HP}}

var grid: Array = []        # [y][x] -> "#" wall or "." floor
var seen: Array = []
var px := 0
var py := 0
var sx := 0
var sy := 0
var hp := START_HP
var max_hp := START_HP
var atk := 3
var depth := 1
var kills := 0
var monsters: Array = []    # {x, y, hp, ch, atk}
var potions: Array = []     # Vector2i
var log_text := "Find the stairs >"
var dead := false
var hud: Label


func _ready() -> void:
	randomize()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(8, H * T + 4)
	hud.add_theme_font_size_override("font_size", 16)
	layer.add_child(hud)
	_new_level()


func _new_level() -> void:
	grid.clear()
	seen.clear()
	for y in H:
		grid.append(Array(("#".repeat(W)).split("")))
		seen.append(Array(("0".repeat(W)).split("")))
	var rooms: Array = []
	for i in 40:
		var w := randi_range(4, 9)
		var h := randi_range(3, 6)
		var r := Rect2i(randi_range(1, W - w - 1), randi_range(1, H - h - 1), w, h)
		var ok := true
		for o in rooms:
			if r.grow(1).intersects(o):
				ok = false
				break
		if not ok:
			continue
		rooms.append(r)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				grid[y][x] = "."
		if rooms.size() > 1:
			var a: Vector2i = (rooms[rooms.size() - 2] as Rect2i).get_center()
			var b: Vector2i = r.get_center()
			for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
				grid[a.y][x] = "."
			for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
				grid[y][b.x] = "."
	var first: Vector2i = (rooms[0] as Rect2i).get_center()
	var last: Vector2i = (rooms[rooms.size() - 1] as Rect2i).get_center()
	px = first.x
	py = first.y
	sx = last.x
	sy = last.y
	monsters.clear()
	potions.clear()
	for i in rooms.size():
		if i == 0:
			continue
		var c: Vector2i = (rooms[i] as Rect2i).get_center()
		if randf() < 0.8:
			var tough := randf() < 0.2 + depth * 0.05
			monsters.append({"x": c.x + 1, "y": c.y, "hp": (8 if tough else 4) + depth * 2, "ch": "O" if tough else "g", "atk": (4 if tough else 2) + depth / 2})
		if randf() < 0.35:
			potions.append(Vector2i(c.x - 1, c.y))
	_see()
	_refresh()


func _free(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H and grid[y][x] == "."


func _monster_at(x: int, y: int) -> int:
	for i in monsters.size():
		if monsters[i]["x"] == x and monsters[i]["y"] == y:
			return i
	return -1


func _see() -> void:
	for y in range(py - SIGHT, py + SIGHT + 1):
		for x in range(px - SIGHT, px + SIGHT + 1):
			if x >= 0 and y >= 0 and x < W and y < H and Vector2(x - px, y - py).length() <= SIGHT:
				seen[y][x] = "1"


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if dead:
		if event.keycode == KEY_ENTER:
			get_tree().reload_current_scene()
		return
	var d := Vector2i.ZERO
	match event.keycode:
		KEY_LEFT, KEY_A: d = Vector2i.LEFT
		KEY_RIGHT, KEY_D: d = Vector2i.RIGHT
		KEY_UP, KEY_W: d = Vector2i.UP
		KEY_DOWN, KEY_S: d = Vector2i.DOWN
		KEY_SPACE: d = Vector2i.ZERO
		_: return
	_turn(d)


func _turn(d: Vector2i) -> void:
	var nx := px + d.x
	var ny := py + d.y
	var m := _monster_at(nx, ny)
	if d != Vector2i.ZERO and m >= 0:
		var dmg := randi_range(atk - 1, atk + 1)
		monsters[m]["hp"] -= dmg
		log_text = "You hit the %s for %d." % [monsters[m]["ch"], dmg]
		if monsters[m]["hp"] <= 0:
			monsters.remove_at(m)
			kills += 1
			log_text += " It dies."
			if kills % 4 == 0:
				atk += 1
				max_hp += 3
				log_text += " You feel stronger!"
	elif d != Vector2i.ZERO and _free(nx, ny):
		px = nx
		py = ny
		var pidx := potions.find(Vector2i(px, py))
		if pidx >= 0:
			potions.remove_at(pidx)
			hp = mini(max_hp, hp + 8)
			log_text = "You drink a potion (+8 HP)."
		if px == sx and py == sy:
			depth += 1
			hp = mini(max_hp, hp + 4)
			_new_level()
			log_text = "Depth %d." % depth
			return
	for mo in monsters:
		var dist := Vector2(mo["x"] - px, mo["y"] - py)
		if dist.length() > SIGHT + 2:
			continue
		if absf(dist.x) + absf(dist.y) <= 1.0:
			hp -= int(mo["atk"])
			log_text = "The %s hits you for %d." % [mo["ch"], mo["atk"]]
			continue
		var step := Vector2i(signi(-int(dist.x)), 0) if absf(dist.x) > absf(dist.y) else Vector2i(0, signi(-int(dist.y)))
		var tx: int = mo["x"] + step.x
		var ty: int = mo["y"] + step.y
		if _free(tx, ty) and _monster_at(tx, ty) < 0 and not (tx == px and ty == py):
			mo["x"] = tx
			mo["y"] = ty
	if hp <= 0:
		dead = true
		log_text = "You died on depth %d with %d kills. Press Enter." % [depth, kills]
	_see()
	_refresh()


func _refresh() -> void:
	hud.text = "HP %d/%d   Attack %d   Depth %d   Kills %d\n%s" % [hp, max_hp, atk, depth, kills, log_text]
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for y in H:
		for x in W:
			if seen[y][x] != "1":
				continue
			var lit := Vector2(x - px, y - py).length() <= SIGHT
			var r := Rect2(x * T, y * T, T - 1, T - 1)
			if grid[y][x] == "#":
				draw_rect(r, Color("3b3b46") if lit else Color("25252c"))
			else:
				draw_rect(r, Color("2b3a2b") if lit else Color("1d261d"))
	if seen[sy][sx] == "1":
		draw_string(font, Vector2(sx * T + 4, sy * T + 16), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("8cc0f0"))
	for p in potions:
		if seen[p.y][p.x] == "1":
			draw_string(font, Vector2(p.x * T + 6, p.y * T + 16), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ff7ac0"))
	for m in monsters:
		if Vector2(m["x"] - px, m["y"] - py).length() <= SIGHT:
			draw_string(font, Vector2(m["x"] * T + 4, m["y"] * T + 16), m["ch"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("e05050"))
	draw_string(font, Vector2(px * T + 4, py * T + 16), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffd23c"))
