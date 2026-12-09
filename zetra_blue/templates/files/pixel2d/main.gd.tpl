extends Node2D
## {{TITLE}}: a pixel-art platformer starter made with Zetra Templates.
## All art is drawn from small text pictures below (ART_*) and the level from LEVEL, so you can repaint
## and redesign it by editing letters. Swap in PNG files by replacing the _art() calls with load().
## Controls: A / D or arrows run, W / Up / Space jump. Enter restarts after a win or game over.

const T := 16                       # tile size in pixels
const RUN_SPEED := {{RUN}}
const JUMP_SPEED := {{JUMP}}
const GRAVITY := 900.0
const START_LIVES := {{LIVES}}
const VIEW := Vector2i({{VIEW_W}}, {{VIEW_H}})   # the pixel screen; the window scales it up in whole steps

# Legend: # ground   B brick   o coin   e slime   P player start   F goal flag   . empty
const LEVEL := [
	"......................................................................",
	"......................................................................",
	"......................................................................",
	"......................................................................",
	"................................................o.....................",
	".......................ooo.....................BBB....................",
	"...........oo.........BBBBB........oo.....oo..............ooo.........",
	"..........BBBB.....o..........o.........BBBBB............BBBBB........",
	".............................BBB.......................o........#.....",
	"..P.....o......e...........e...........e....eo....e.......e....##...F.",
	"##################...#############....##############...###############",
	"##################...#############....##############...###############",
]

const PAL := {
	"R": Color("e03c3c"), "S": Color("f2c79a"), "K": Color("1b1b2b"), "B": Color("3c6fe0"),
	"D": Color("5a3a1e"), "G": Color("4caf3a"), "g": Color("2f7d28"), "W": Color("ffffff"),
	"Y": Color("ffd23c"), "y": Color("c9951c"),
}
const ART_PLAYER := [
	"...RRRRRR...",
	"..RRRRRRRR..",
	"..SSSSSSSS..",
	"..SKSSSSKS..",
	"..SSSSSSSS..",
	"...SSSSSS...",
	"..BBBBBBBB..",
	".BBBBBBBBBB.",
	".SBBBBBBBBS.",
	"..BBBBBBBB..",
	"..BB....BB..",
	"..BB....BB..",
	".DDD....DDD.",
	".DDD....DDD.",
]
const ART_SLIME := [
	"....GGGG....",
	"..GGGGGGGG..",
	".GGGGGGGGGG.",
	".GGWKGGWKGG.",
	".GGGGGGGGGG.",
	"GGGGGGGGGGGG",
	"GgGGGGGGGGgG",
	".gggggggggg.",
]
const ART_COIN := [
	"..YYYY..",
	".YYYYYY.",
	"YYYWYYyY",
	"YYYWYYyY",
	"YYYWYYyY",
	"YYYYYYyY",
	".YYYYyy.",
	"..yyyy..",
]

enum State { PLAY, WIN, OVER }

var state := State.PLAY
var player: CharacterBody2D
var sprite: Sprite2D
var start_pos := Vector2.ZERO
var solid := {}                 # Vector2i -> true
var slimes: Array = []
var lives := START_LIVES
var score := 0
var coins_total := 0
var coyote := 0.0
var jump_buffer := 0.0
var hud: Label
var banner: Label
var map_w := 0
var map_h := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var win := get_window()
	win.content_scale_size = VIEW
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	RenderingServer.set_default_clear_color(Color("6cb4ff"))
	_ensure_actions()
	_build_level()
	_build_ui()


func _ensure_actions() -> void:
	var keys := {"px_left": [KEY_A, KEY_LEFT], "px_right": [KEY_D, KEY_RIGHT], "px_jump": [KEY_W, KEY_UP, KEY_SPACE]}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


# --- pictures ---------------------------------------------------------------------------------------

func _art(rows: Array, pal: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, String(r).length())
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)


func _tile_ground(grass_top: bool) -> ImageTexture:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in T:
		for x in T:
			var c := Color("8a5a2b")
			var roll := rng.randf()
			if roll < 0.12:
				c = Color("6e4520")
			elif roll < 0.18:
				c = Color("a8723a")
			if grass_top and y < 4:
				c = Color("7ddc5a") if y == 0 else Color("4caf3a")
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _tile_brick() -> ImageTexture:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	for y in T:
		for x in T:
			var c := Color("c8643c")
			if y % 8 == 0:
				c = Color("6b3320")
			else:
				var off := 0 if (y / 8) % 2 == 0 else 8
				if (x + off) % 16 == 0:
					c = Color("6b3320")
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _tile_flag() -> ImageTexture:
	var img := Image.create(T, T * 2, false, Image.FORMAT_RGBA8)
	for y in T * 2:
		img.set_pixel(3, y, Color("d8d8e0"))
	for y in range(1, 8):
		for x in range(4, 4 + 9 - y):
			img.set_pixel(x, y, Color("e03c3c"))
	return ImageTexture.create_from_image(img)


# --- level ------------------------------------------------------------------------------------------

func _build_level() -> void:
	map_h = LEVEL.size()
	var tex_ground := _tile_ground(false)
	var tex_grass := _tile_ground(true)
	var tex_brick := _tile_brick()
	var tex_coin := _art(ART_COIN, PAL)
	var body := StaticBody2D.new()
	add_child(body)

	for y in map_h:
		var row: String = LEVEL[y]
		map_w = maxi(map_w, row.length())
		for x in row.length():
			var ch := row[x]
			var c := Vector2i(x, y)
			var center := Vector2(x * T + T / 2.0, y * T + T / 2.0)
			match ch:
				"#", "B":
					solid[c] = true
					var s := Sprite2D.new()
					var above_open := y == 0 or String(LEVEL[y - 1])[x] not in ["#", "B"]
					s.texture = tex_brick if ch == "B" else (tex_grass if above_open else tex_ground)
					s.position = center
					add_child(s)
					var cs := CollisionShape2D.new()
					var rect := RectangleShape2D.new()
					rect.size = Vector2(T, T)
					cs.shape = rect
					cs.position = center
					body.add_child(cs)
				"o":
					coins_total += 1
					_add_coin(center, tex_coin)
				"e":
					_add_slime(Vector2(center.x, (y + 1) * T - 4.0))
				"P":
					start_pos = Vector2(center.x, center.y + 1.0)
				"F":
					_add_flag(Vector2(center.x, (y + 1) * T - T))

	player = CharacterBody2D.new()
	var pcs := CollisionShape2D.new()
	var prect := RectangleShape2D.new()
	prect.size = Vector2(10, 14)
	pcs.shape = prect
	player.add_child(pcs)
	sprite = Sprite2D.new()
	sprite.texture = _art(ART_PLAYER, PAL)
	player.add_child(sprite)
	var cam := Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = map_w * T
	cam.limit_bottom = map_h * T
	player.add_child(cam)
	player.position = start_pos
	add_child(player)
	cam.make_current()


func _add_coin(pos: Vector2, tex: Texture2D) -> void:
	var a := Area2D.new()
	a.position = pos
	var s := Sprite2D.new()
	s.texture = tex
	a.add_child(s)
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 5.0
	cs.shape = circle
	a.add_child(cs)
	a.body_entered.connect(_on_coin.bind(a))
	add_child(a)


func _add_slime(pos: Vector2) -> void:
	var a := Area2D.new()
	a.position = pos
	a.set_meta("dir", -1.0)
	var s := Sprite2D.new()
	s.texture = _art(ART_SLIME, PAL)
	a.add_child(s)
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(10, 8)
	cs.shape = rect
	a.add_child(cs)
	a.body_entered.connect(_on_slime.bind(a))
	add_child(a)
	slimes.append(a)


func _add_flag(pos: Vector2) -> void:
	var a := Area2D.new()
	a.position = pos
	var s := Sprite2D.new()
	s.texture = _tile_flag()
	s.position = Vector2(0, T / 2.0)
	a.add_child(s)
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(10, 32)
	cs.shape = rect
	cs.position = Vector2(-3, T / 2.0)
	a.add_child(cs)
	a.body_entered.connect(_on_flag)
	add_child(a)


# --- play -------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_move_slimes(delta)
	if state != State.PLAY:
		player.velocity.x = 0.0
		return
	var dir := Input.get_axis("px_left", "px_right")
	player.velocity.x = dir * RUN_SPEED
	if dir != 0.0:
		sprite.flip_h = dir < 0.0
	player.velocity.y += GRAVITY * delta
	if player.is_on_floor():
		coyote = 0.1
	else:
		coyote -= delta
	jump_buffer -= delta
	if Input.is_action_just_pressed("px_jump"):
		jump_buffer = 0.1
	if jump_buffer > 0.0 and coyote > 0.0:
		player.velocity.y = -JUMP_SPEED
		jump_buffer = 0.0
		coyote = 0.0
	if Input.is_action_just_released("px_jump") and player.velocity.y < -80.0:
		player.velocity.y *= 0.5   # let go early = shorter hop
	player.move_and_slide()
	if player.position.y > map_h * T + 40:
		_hurt()


func _move_slimes(delta: float) -> void:
	for a in slimes:
		if not is_instance_valid(a):
			continue
		var dir: float = a.get_meta("dir")
		a.position.x += dir * 22.0 * delta
		var front := a.position.x + dir * 7.0
		var cx := floori(front / T)
		var cy := floori(a.position.y / T)
		if solid.has(Vector2i(cx, cy)) or not solid.has(Vector2i(cx, cy + 1)):
			a.set_meta("dir", -dir)


func _on_coin(body: Node, coin: Area2D) -> void:
	if body != player or not is_instance_valid(coin):
		return
	coin.queue_free()
	score += 10
	_hud()


func _on_slime(body: Node, slime: Area2D) -> void:
	if body != player or state != State.PLAY or not is_instance_valid(slime):
		return
	if player.velocity.y > 0.0 and player.position.y < slime.position.y - 5.0:
		slime.queue_free()
		player.velocity.y = -JUMP_SPEED * 0.6
		score += 50
		_hud()
	else:
		_hurt()


func _hurt() -> void:
	lives -= 1
	if lives <= 0:
		state = State.OVER
		_banner("GAME OVER\nPress Enter")
	else:
		player.position = start_pos
		player.velocity = Vector2.ZERO
	_hud()


func _on_flag(body: Node) -> void:
	if body == player and state == State.PLAY:
		state = State.WIN
		_banner("YOU WIN!  Score %d\nPress Enter" % score)


func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAY and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()


# --- interface --------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(4, 2)
	hud.add_theme_font_size_override("font_size", 10)
	layer.add_child(hud)
	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 16)
	banner.hide()
	layer.add_child(banner)
	_hud()


func _hud() -> void:
	hud.text = "Lives %d   Score %d" % [lives, score]


func _banner(text: String) -> void:
	banner.text = text
	banner.show()
