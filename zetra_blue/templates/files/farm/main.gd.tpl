extends Node2D
## {{TITLE}}: a farming sim starter made with Zetra Templates.
## Pick a tool with 1-6, click a plot. 1 Hoe (till soil)  2 Water  3 Plant wheat  4 Plant carrot
## 5 Plant pumpkin  6 Harvest. Crops grow one stage each morning if they were watered the day before.
## Space or N ends the day (energy refills). Sell by harvesting: gold is added at once.
## Add crops in CROPS (name, seed cost, days to grow, sell price, colour).

const COLS := 12
const ROWS := 7
const CELL := 64
const START_GOLD := {{GOLD}}
const ENERGY_MAX := {{ENERGY}}
const GOAL := {{GOAL}}
const CROPS := [
	["Wheat", 5, 2, 12, Color("e3c75a")],
	["Carrot", 10, 3, 28, Color("f08a30")],
	["Pumpkin", 25, 5, 80, Color("e07a1a")],
]
const TOOLS := ["Hoe", "Water", "Plant wheat", "Plant carrot", "Plant pumpkin", "Harvest"]

var plots: Array = []     # {tilled, wet, crop (-1 none), age}
var tool := 0
var gold := START_GOLD
var energy := ENERGY_MAX
var day := 1
var message := "Pick a tool (1-6) and click a plot."
var hud: Label


func _ready() -> void:
	for i in COLS * ROWS:
		plots.append({"tilled": false, "wet": false, "crop": -1, "age": 0})
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	layer.add_child(hud)
	position = Vector2(60, 90)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			tool = event.keycode - KEY_1
		elif event.keycode == KEY_SPACE or event.keycode == KEY_N:
			_next_day()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := get_local_mouse_position() / CELL
		if p.x < 0 or p.y < 0 or int(p.x) >= COLS or int(p.y) >= ROWS:
			return
		_use(int(p.y) * COLS + int(p.x))
	_refresh()


func _use(i: int) -> void:
	var p: Dictionary = plots[i]
	if energy <= 0:
		message = "Too tired. Press Space to sleep."
		return
	match tool:
		0:
			if p["tilled"]:
				message = "Already tilled."
				return
			p["tilled"] = true
		1:
			if not p["tilled"]:
				message = "Till the soil first."
				return
			p["wet"] = true
		2, 3, 4:
			var kind := tool - 2
			if not p["tilled"] or p["crop"] != -1:
				message = "Needs empty tilled soil."
				return
			var cost: int = CROPS[kind][1]
			if gold < cost:
				message = "Not enough gold for seeds."
				return
			gold -= cost
			p["crop"] = kind
			p["age"] = 0
		5:
			if p["crop"] == -1 or int(p["age"]) < int(CROPS[p["crop"]][2]):
				message = "Nothing ready to harvest."
				return
			gold += int(CROPS[p["crop"]][3])
			message = "Sold %s for %d." % [CROPS[p["crop"]][0], CROPS[p["crop"]][3]]
			p["crop"] = -1
			p["age"] = 0
	energy -= 1
	if gold >= GOAL:
		message = "You reached %d gold. The farm is a success!" % GOAL


func _next_day() -> void:
	day += 1
	energy = ENERGY_MAX
	for p in plots:
		if p["crop"] != -1 and p["wet"]:
			p["age"] = int(p["age"]) + 1
		p["wet"] = false
	message = "Day %d begins." % day
	_refresh()


func _refresh() -> void:
	hud.text = "Day %d   Gold %d / %d   Energy %d/%d   Tool: %d %s\n%s" % [day, gold, GOAL, energy, ENERGY_MAX, tool + 1, TOOLS[tool], message]
	queue_redraw()


func _draw() -> void:
	for i in plots.size():
		var p: Dictionary = plots[i]
		var r := Rect2(Vector2(i % COLS, i / COLS) * CELL, Vector2(CELL - 2, CELL - 2))
		var base := Color("4f8a3a")
		if p["tilled"]:
			base = Color("4a2f1a") if p["wet"] else Color("7a5230")
		draw_rect(r, base)
		if p["crop"] != -1:
			var c: Array = CROPS[p["crop"]]
			var frac := clampf(float(p["age"]) / float(c[2]), 0.0, 1.0)
			draw_circle(r.get_center(), 6.0 + frac * 20.0, Color("4caf3a") if frac < 1.0 else c[4])
	if _hover() >= 0:
		draw_rect(Rect2(Vector2(_hover() % COLS, _hover() / COLS) * CELL, Vector2(CELL - 2, CELL - 2)), Color(1, 1, 1, 0.5), false, 2.0)


func _hover() -> int:
	var p := get_local_mouse_position() / CELL
	if p.x < 0 or p.y < 0 or int(p.x) >= COLS or int(p.y) >= ROWS:
		return -1
	return int(p.y) * COLS + int(p.x)


func _process(_d: float) -> void:
	queue_redraw()
