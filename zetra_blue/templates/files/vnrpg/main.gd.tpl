extends Node2D
## {{TITLE}}: an RPG that chains your other Zetra tools: a LogoCraft intro, Visual Novel Builder cutscenes
## when you talk to villagers, SoundCraft music and a PaintCraft hero picture. Anything you have not made
## yet is simply skipped, so it runs from the start and gets richer as you add assets.
## (Original base: the RPG template.)
## Everything is built in code: edit MAP to redraw the world, NPC_LINES for what villagers say,
## ENEMY_TYPES for monsters. Arrow keys move, Enter / Space talks and opens chests.

const TILE := 32
const WALK_SPEED := {{SPEED}}   # tiles per second
const HERO_NAME := "{{HERO}}"
const START_HP := {{HP}}
const START_ATTACK := {{ATTACK}}
const STORY := "{{STORY}}"           # Visual Novel Builder story (JSON) played when you talk to a villager
const INTRO := "{{INTRO}}"           # LogoCraft scene shown once at start (set it as startup in LogoCraft)
const MUSIC := "{{MUSIC}}"           # a .wav / .ogg, for example rendered in SoundCraft
const HERO_TEX := "{{HERO_TEX}}"     # a PNG, for example exported from PaintCraft
const VN_PLAYER := "res://addons/zetra_blue/vn/vn_player.gd"

# Legend: # wall   ~ water   T tree   . floor   P hero start   N villager   E monster   C chest
const MAP := [
	"########################",
	"#..........T...........#",
	"#..P.......T....~~~....#",
	"#...........T...~~~..E.#",
	"#..N........T....~.....#",
	"#...............T......#",
	"#......C...............#",
	"#..........E...........#",
	"#.......TTTT...........#",
	"#...........N......C...#",
	"#..~~..................#",
	"#..~~.......E..........#",
	"########################",
]

const NPC_LINES := [
	["Elder", ["Welcome, {hero}. Monsters wander the fields.", "Win battles to gain XP and level up.", "Chests hold gold and potions. Good luck!"], "{{SCENE_A}}"],
	["Traveler", ["I heard the slimes are weak to a brave hero.", "Keep a potion for tough fights."], "{{SCENE_B}}"],
]

# name, hp, attack, xp, gold
const ENEMY_TYPES := [
	["Slime", 12, 3, 6, 3],
	["Goblin", 18, 5, 9, 6],
	["Wolf", 24, 6, 14, 9],
]

enum Mode { EXPLORE, TALK, BATTLE, DEAD, STORY }

var mode := Mode.EXPLORE
var cell := Vector2i.ZERO
var facing := Vector2i.DOWN
var moving := false
var t := 1.0
var from_px := Vector2.ZERO
var to_px := Vector2.ZERO
var pos_px := Vector2.ZERO

var blocked := {}   # Vector2i -> true (walls, water, trees)
var tiles := {}     # Vector2i -> String (the map character)
var npcs := {}      # Vector2i -> {"name": String, "lines": Array}
var enemies := {}   # Vector2i -> {"name", "hp", "max", "atk", "xp", "gold"}
var chests := {}    # Vector2i -> {"gold": int, "potions": int}
var map_w := 0
var map_h := 0

var hp := START_HP
var max_hp := START_HP
var atk := START_ATTACK
var level := 1
var xp := 0
var gold := 0
var potions := 1

var talk_npc := {}
var talk_index := 0
var foe_cell := Vector2i.ZERO
var foe := {}

var cam: Camera2D
var hud: Label
var ui_layer: CanvasLayer
var vn: Control
var hero_tex: Texture2D
var box: PanelContainer
var box_text: Label
var buttons: HBoxContainer


func _ready() -> void:
	randomize()
	if INTRO != "" and ResourceLoader.exists(INTRO) and not Engine.has_meta("zetra_intro_done"):
		Engine.set_meta("zetra_intro_done", true)
		get_tree().change_scene_to_file.call_deferred(INTRO)
		return
	if HERO_TEX != "" and ResourceLoader.exists(HERO_TEX):
		hero_tex = load(HERO_TEX) as Texture2D
	if MUSIC != "" and ResourceLoader.exists(MUSIC):
		var mp := AudioStreamPlayer.new()
		mp.stream = load(MUSIC) as AudioStream
		mp.finished.connect(mp.play)
		add_child(mp)
		mp.play()
	_parse_map()
	_build_ui()
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	cam.position = pos_px + Vector2(TILE, TILE) / 2.0
	_refresh_hud()
	_say("%s - arrow keys to move. Talk to the villagers!" % "{{TITLE}}", false)


func _parse_map() -> void:
	map_h = MAP.size()
	var npc_i := 0
	for y in map_h:
		var row: String = MAP[y]
		map_w = maxi(map_w, row.length())
		for x in row.length():
			var c := Vector2i(x, y)
			var ch := row[x]
			tiles[c] = ch
			match ch:
				"#", "~", "T":
					blocked[c] = true
				"P":
					cell = c
					pos_px = Vector2(c * TILE)
				"N":
					var info: Array = NPC_LINES[npc_i % NPC_LINES.size()]
					npc_i += 1
					npcs[c] = {"name": info[0], "lines": info[1], "scene": info[2]}
					blocked[c] = true
				"E":
					var e: Array = ENEMY_TYPES[randi() % ENEMY_TYPES.size()]
					enemies[c] = {"name": e[0], "hp": e[1], "max": e[1], "atk": e[2], "xp": e[3], "gold": e[4]}
				"C":
					chests[c] = {"gold": randi_range(5, 15), "potions": randi_range(0, 1)}
					blocked[c] = true


# --- drawing ----------------------------------------------------------------------------------------

func _draw() -> void:
	for c in tiles:
		var r := Rect2(Vector2(c * TILE), Vector2(TILE, TILE))
		var ch: String = tiles[c]
		draw_rect(r, Color("5c8f4a") if (c.x + c.y) % 2 == 0 else Color("578a46"))
		match ch:
			"#":
				draw_rect(r, Color("3b3b46"))
				draw_rect(r.grow(-2), Color("52525f"))
			"~":
				draw_rect(r, Color("2f6fb5"))
				draw_line(r.position + Vector2(6, 12), r.position + Vector2(14, 8), Color("8cc0f0"), 2.0)
				draw_line(r.position + Vector2(18, 22), r.position + Vector2(26, 18), Color("8cc0f0"), 2.0)
			"T":
				draw_rect(Rect2(r.position + Vector2(13, 18), Vector2(6, 12)), Color("6b4423"))
				draw_circle(r.position + Vector2(16, 14), 13.0, Color("2f6b2f"))
	for c in chests:
		var r2 := Rect2(Vector2(c * TILE) + Vector2(5, 9), Vector2(22, 16))
		draw_rect(r2, Color("a86a22"))
		draw_rect(Rect2(r2.position, Vector2(22, 5)), Color("d49a3c"))
		draw_rect(Rect2(r2.position + Vector2(9, 6), Vector2(4, 5)), Color("f2d36b"))
	for c in npcs:
		_draw_person(Vector2(c * TILE), Color("e0b84a"))
	for c in enemies:
		var e: Dictionary = enemies[c]
		var p := Vector2(c * TILE) + Vector2(16, 18)
		draw_circle(p, 12.0, Color("c44d4d"))
		draw_circle(p + Vector2(-4, -3), 2.5, Color.WHITE)
		draw_circle(p + Vector2(4, -3), 2.5, Color.WHITE)
		draw_string(ThemeDB.fallback_font, p + Vector2(-16, -16), e["name"], HORIZONTAL_ALIGNMENT_CENTER, 32, 10, Color.WHITE)
	if hero_tex != null:
		draw_texture_rect(hero_tex, Rect2(pos_px, Vector2(TILE, TILE)), false)
	else:
		_draw_person(pos_px, Color("4da3ff"))
	var f := Vector2(facing) * 8.0
	draw_circle(pos_px + Vector2(16, 16) + f, 3.0, Color.WHITE)


func _draw_person(top_left: Vector2, body: Color) -> void:
	draw_rect(Rect2(top_left + Vector2(9, 14), Vector2(14, 14)), body)
	draw_circle(top_left + Vector2(16, 10), 7.0, Color("f0c9a0"))


# --- game loop --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if mode == Mode.EXPLORE:
		_move(delta)
	queue_redraw()


func _move(delta: float) -> void:
	if moving:
		t += delta * WALK_SPEED
		if t >= 1.0:
			t = 1.0
			moving = false
			pos_px = Vector2(cell * TILE)
		else:
			pos_px = from_px.lerp(to_px, t)
		cam.position = pos_px + Vector2(TILE, TILE) / 2.0
		return
	var dir := Vector2i.ZERO
	if Input.is_action_pressed("ui_left"):
		dir = Vector2i.LEFT
	elif Input.is_action_pressed("ui_right"):
		dir = Vector2i.RIGHT
	elif Input.is_action_pressed("ui_up"):
		dir = Vector2i.UP
	elif Input.is_action_pressed("ui_down"):
		dir = Vector2i.DOWN
	if dir == Vector2i.ZERO:
		return
	facing = dir
	var target := cell + dir
	if enemies.has(target):
		_start_battle(target)
		return
	if blocked.has(target) or target.x < 0 or target.y < 0 or target.x >= map_w or target.y >= map_h:
		return
	from_px = Vector2(cell * TILE)
	to_px = Vector2(target * TILE)
	cell = target
	moving = true
	t = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_accept"):
		return
	match mode:
		Mode.EXPLORE:
			if moving:
				return
			var target := cell + facing
			if npcs.has(target):
				talk_npc = npcs[target]
				if _start_story(String(talk_npc["scene"])):
					return
				talk_index = 0
				mode = Mode.TALK
				_show_line()
			elif chests.has(target):
				_open_chest(target)
		Mode.TALK:
			talk_index += 1
			_show_line()
		Mode.DEAD:
			get_tree().reload_current_scene()


## Plays a Visual Novel Builder scene (empty id = the story's start). Returns false if there is no story
## or no VN player available, and the villager then just speaks their plain lines.
func _start_story(scene_id: String) -> bool:
	if STORY == "" or not FileAccess.file_exists(STORY) or not ResourceLoader.exists(VN_PLAYER):
		return false
	vn = (load(VN_PLAYER) as GDScript).new() as Control
	vn.set("story_path", STORY)
	vn.set("autostart", false)
	vn.set("menus_enabled", false)
	vn.set("title_screen", false)
	vn.set("autosave", false)
	ui_layer.add_child(vn)
	vn.connect("story_finished", _on_story_done)
	mode = Mode.STORY
	vn.call("start", scene_id)
	return true


func _on_story_done() -> void:
	if is_instance_valid(vn):
		vn.queue_free()
	mode = Mode.EXPLORE


func _show_line() -> void:
	var lines: Array = talk_npc["lines"]
	if talk_index >= lines.size():
		mode = Mode.EXPLORE
		box.hide()
		return
	_say("%s: %s" % [talk_npc["name"], String(lines[talk_index]).replace("{hero}", HERO_NAME)], false)


func _open_chest(c: Vector2i) -> void:
	var ch: Dictionary = chests[c]
	gold += int(ch["gold"])
	potions += int(ch["potions"])
	chests.erase(c)
	blocked.erase(c)
	_say("You open the chest: +%d gold%s." % [ch["gold"], (", +%d potion" % ch["potions"]) if int(ch["potions"]) > 0 else ""], false)
	_refresh_hud()


# --- battle -----------------------------------------------------------------------------------------

func _start_battle(c: Vector2i) -> void:
	foe_cell = c
	foe = enemies[c]
	mode = Mode.BATTLE
	_say("A %s appears! (HP %d)" % [foe["name"], foe["hp"]], true)


func _on_attack() -> void:
	if mode != Mode.BATTLE:
		return
	var dmg := randi_range(maxi(1, atk - 2), atk + 2)
	foe["hp"] = int(foe["hp"]) - dmg
	var msg := "You hit the %s for %d." % [foe["name"], dmg]
	if int(foe["hp"]) <= 0:
		_win(msg)
		return
	msg += " " + _enemy_turn()
	_after_round(msg)


func _on_heal() -> void:
	if mode != Mode.BATTLE:
		return
	if potions <= 0:
		_say("You have no potions!", true)
		return
	potions -= 1
	var healed := mini(15, max_hp - hp)
	hp += healed
	_after_round("You drink a potion (+%d HP). %s" % [healed, _enemy_turn()])


func _on_run() -> void:
	if mode != Mode.BATTLE:
		return
	if randf() < 0.5:
		mode = Mode.EXPLORE
		box.hide()
		_refresh_hud()
	else:
		_after_round("You could not get away! " + _enemy_turn())


func _enemy_turn() -> String:
	var dmg := randi_range(1, int(foe["atk"]))
	hp = maxi(0, hp - dmg)
	return "The %s hits you for %d." % [foe["name"], dmg]


func _after_round(msg: String) -> void:
	_refresh_hud()
	if hp <= 0:
		mode = Mode.DEAD
		_say(msg + "\nYou fell. Press Enter to try again.", false)
		return
	_say("%s\n%s HP %d" % [msg, foe["name"], foe["hp"]], true)


func _win(msg: String) -> void:
	xp += int(foe["xp"])
	gold += int(foe["gold"])
	enemies.erase(foe_cell)
	mode = Mode.EXPLORE
	msg += "\nYou win! +%d XP, +%d gold." % [foe["xp"], foe["gold"]]
	while xp >= level * 10:
		xp -= level * 10
		level += 1
		max_hp += 6
		hp = max_hp
		atk += 1
		msg += "\nLevel up! You are level %d." % level
	_say(msg, false)
	_refresh_hud()


# --- interface --------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui_layer = layer
	hud = Label.new()
	hud.position = Vector2(12, 8)
	layer.add_child(hud)

	box = PanelContainer.new()
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 16
	box.offset_right = -16
	box.offset_top = -150
	box.offset_bottom = -12
	box.hide()
	layer.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	box_text = Label.new()
	box_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(box_text)
	buttons = HBoxContainer.new()
	v.add_child(buttons)
	for pair in [["Attack", _on_attack], ["Potion", _on_heal], ["Run", _on_run]]:
		var b := Button.new()
		b.text = pair[0]
		b.pressed.connect(pair[1])
		b.focus_mode = Control.FOCUS_NONE
		buttons.add_child(b)


func _say(text: String, show_buttons: bool) -> void:
	box_text.text = text
	buttons.visible = show_buttons
	box.show()


func _refresh_hud() -> void:
	hud.text = "%s  Lv %d   HP %d/%d   XP %d/%d   Gold %d   Potions %d" % [HERO_NAME, level, hp, max_hp, xp, level * 10, gold, potions]
