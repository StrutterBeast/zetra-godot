extends Node2D
## {{TITLE}}: a top-down arena shooter starter made with Zetra Templates.
## WASD move, mouse aims, hold left click to shoot. Survive waves; every kill scores. Enter restarts.
## Tweak the constants below, or add enemy kinds in _spawn_enemy().

const SPEED := {{SPEED}}
const FIRE_DELAY := {{FIRE_DELAY}}
const BULLET_SPEED := 520.0
const START_HP := {{HP}}
const WAVE_BASE := {{WAVE_SIZE}}

var size_v := Vector2(1152, 648)
var pos := Vector2.ZERO
var hp := START_HP
var score := 0
var wave := 0
var cooldown := 0.0
var hurt_t := 0.0
var bullets: Array = []      # {pos, vel, life}
var enemies: Array = []      # {pos, hp, speed, r}
var particles: Array = []    # {pos, vel, life}
var over := false
var hud: Label


func _ready() -> void:
	randomize()
	size_v = get_viewport_rect().size
	pos = size_v / 2.0
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	layer.add_child(hud)
	_next_wave()


func _next_wave() -> void:
	wave += 1
	for i in WAVE_BASE + wave * 2:
		_spawn_enemy()


func _spawn_enemy() -> void:
	var side := randi() % 4
	var p := Vector2.ZERO
	match side:
		0: p = Vector2(randf() * size_v.x, -20)
		1: p = Vector2(randf() * size_v.x, size_v.y + 20)
		2: p = Vector2(-20, randf() * size_v.y)
		_: p = Vector2(size_v.x + 20, randf() * size_v.y)
	var big := randf() < 0.15 + wave * 0.02
	enemies.append({"pos": p, "hp": 4 if big else 1, "speed": (70.0 if big else 110.0) + wave * 4.0, "r": 18.0 if big else 11.0})


func _process(delta: float) -> void:
	if over:
		queue_redraw()
		return
	var dir := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	pos = (pos + dir.normalized() * SPEED * delta).clamp(Vector2(12, 12), size_v - Vector2(12, 12))
	cooldown -= delta
	hurt_t -= delta
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and cooldown <= 0.0:
		cooldown = FIRE_DELAY
		var aim := pos.direction_to(get_global_mouse_position())
		bullets.append({"pos": pos + aim * 16.0, "vel": aim * BULLET_SPEED, "life": 1.2})
	for b in bullets:
		b["pos"] += b["vel"] * delta
		b["life"] -= delta
	for e in enemies:
		e["pos"] += (e["pos"] as Vector2).direction_to(pos) * float(e["speed"]) * delta
		if (e["pos"] as Vector2).distance_to(pos) < float(e["r"]) + 10.0 and hurt_t <= 0.0:
			hp -= 1
			hurt_t = 0.8
			if hp <= 0:
				over = true
	for b in bullets:
		for e in enemies:
			if (b["pos"] as Vector2).distance_to(e["pos"]) < float(e["r"]) + 3.0:
				b["life"] = 0.0
				e["hp"] -= 1
				if e["hp"] <= 0:
					score += 10
					_burst(e["pos"])
				break
	bullets = bullets.filter(func(b): return b["life"] > 0.0 and (b["pos"] as Vector2).x > -20 and (b["pos"] as Vector2).x < size_v.x + 20 and (b["pos"] as Vector2).y > -20 and (b["pos"] as Vector2).y < size_v.y + 20)
	enemies = enemies.filter(func(e): return e["hp"] > 0)
	for p in particles:
		p["pos"] += p["vel"] * delta
		p["life"] -= delta
	particles = particles.filter(func(p): return p["life"] > 0.0)
	if enemies.is_empty():
		_next_wave()
	hud.text = "HP %d   Wave %d   Score %d" % [hp, wave, score]
	queue_redraw()


func _burst(at: Vector2) -> void:
	for i in 8:
		particles.append({"pos": at, "vel": Vector2.from_angle(randf() * TAU) * randf_range(40, 160), "life": 0.4})


func _unhandled_input(event: InputEvent) -> void:
	if over and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size_v), Color("14181f"))
	for e in enemies:
		draw_circle(e["pos"], e["r"], Color("c44d4d") if e["r"] < 15.0 else Color("8a2a8a"))
	for b in bullets:
		draw_circle(b["pos"], 3.0, Color("ffd23c"))
	for p in particles:
		draw_circle(p["pos"], 2.0, Color(1, 0.6, 0.2, clampf(p["life"] * 2.5, 0.0, 1.0)))
	var aim := pos.direction_to(get_global_mouse_position())
	draw_circle(pos, 12.0, Color.WHITE if hurt_t > 0.0 and int(hurt_t * 20) % 2 == 0 else Color("4da3ff"))
	draw_line(pos, pos + aim * 22.0, Color.WHITE, 3.0)
	if over:
		draw_string(ThemeDB.fallback_font, size_v / 2.0 + Vector2(-150, 0), "GAME OVER - Score %d - Press Enter" % score, HORIZONTAL_ALIGNMENT_CENTER, 300, 22)
