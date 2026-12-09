extends Node2D
## {{TITLE}}: a point-and-click adventure starter made with Zetra Templates.
## Click things to look at or take them. Click an item in the bar at the bottom to select it, then click
## something to use it there. Edit ROOMS to build your own game: each room has hotspots with a rectangle,
## a description, and optionally take (an item), needs (an item that unlocks it) and go (a room to enter).

const SHOW_HOTSPOTS := {{HINTS}}
const START_ROOM := "cellar"
# Each hotspot: name, rect, look (text), and optional: take, needs, go, win.
const ROOMS := {
	"cellar": {"title": "The cellar", "bg": Color("2a2622"), "spots": [
		{"name": "Rusty key", "rect": Rect2(120, 380, 50, 30), "look": "A small rusty key.", "take": "key"},
		{"name": "Barrel", "rect": Rect2(260, 250, 110, 170), "look": "An empty barrel. It smells of old ale."},
		{"name": "Oak door", "rect": Rect2(650, 120, 160, 300), "look": "The door is locked.", "needs": "key", "unlock": "The key turns with a click.", "go": "hall"},
	]},
	"hall": {"title": "The hall", "bg": Color("2e2a3a"), "spots": [
		{"name": "Lantern", "rect": Rect2(120, 150, 50, 90), "look": "A brass lantern, still full of oil.", "take": "lantern"},
		{"name": "Painting", "rect": Rect2(330, 100, 200, 140), "look": "A stern portrait. Its eyes seem to follow you."},
		{"name": "Dark stairs", "rect": Rect2(680, 160, 170, 260), "look": "It is too dark to go down.", "needs": "lantern", "unlock": "The lantern lights the way down.", "go": "vault"},
		{"name": "Back to the cellar", "rect": Rect2(20, 330, 80, 100), "look": "Back down.", "go": "cellar"},
	]},
	"vault": {"title": "The vault", "bg": Color("1f2b2b"), "spots": [
		{"name": "Treasure chest", "rect": Rect2(380, 260, 200, 140), "look": "It is open and full of gold!", "win": true},
		{"name": "Stairs up", "rect": Rect2(20, 330, 80, 100), "look": "Back up.", "go": "hall"},
	]},
}

var room := START_ROOM
var inventory: Array = []
var taken := {}          # "room/index" -> true
var unlocked := {}
var selected := ""
var message := "Click things to look at them."
var won := false


func _process(_d: float) -> void:
	queue_redraw()


func _hot(pos: Vector2) -> int:
	var spots: Array = ROOMS[room]["spots"]
	for i in spots.size():
		if taken.has(room + "/" + str(i)):
			continue
		if (spots[i]["rect"] as Rect2).has_point(pos):
			return i
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if won and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or won:
		return
	var pos := get_global_mouse_position()
	if pos.y > 440.0:
		var idx := int((pos.x - 20.0) / 110.0)
		if idx >= 0 and idx < inventory.size():
			selected = "" if selected == inventory[idx] else String(inventory[idx])
			message = "Selected: %s" % selected if selected != "" else "Nothing selected."
		return
	var i := _hot(pos)
	if i < 0:
		message = "Nothing there."
		return
	var spot: Dictionary = ROOMS[room]["spots"][i]
	var key := room + "/" + str(i)
	if spot.has("take"):
		inventory.append(spot["take"])
		taken[key] = true
		message = "You take the %s." % spot["name"].to_lower()
	elif spot.has("needs") and not unlocked.has(key):
		if selected == spot["needs"]:
			unlocked[key] = true
			message = String(spot.get("unlock", "It opens."))
			selected = ""
			if spot.has("go"):
				_go(String(spot["go"]))
		else:
			message = String(spot["look"])
	elif spot.has("go"):
		_go(String(spot["go"]))
	elif spot.get("win", false):
		won = true
		message = "You found the treasure! You win. Press Enter to play again."
	else:
		message = String(spot["look"])


func _go(r: String) -> void:
	room = r
	message = String(ROOMS[r]["title"])


func _draw() -> void:
	var data: Dictionary = ROOMS[room]
	draw_rect(Rect2(0, 0, 960, 440), data["bg"])
	draw_rect(Rect2(0, 400, 960, 40), (data["bg"] as Color).darkened(0.3))
	var mouse := get_global_mouse_position()
	var hover := _hot(mouse)
	var spots: Array = data["spots"]
	for i in spots.size():
		if taken.has(room + "/" + str(i)):
			continue
		var r: Rect2 = spots[i]["rect"]
		var c := Color("8a7a5a") if not spots[i].has("go") else Color("5a6a8a")
		draw_rect(r, c.darkened(0.2))
		if SHOW_HOTSPOTS or i == hover:
			draw_rect(r, Color(1, 1, 0.6, 0.9 if i == hover else 0.35), false, 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(16, 28), String(data["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	if hover >= 0:
		draw_string(font, mouse + Vector2(14, -8), String(spots[hover]["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_rect(Rect2(0, 440, 960, 100), Color("14161c"))
	for i in inventory.size():
		var r2 := Rect2(20 + i * 110, 452, 100, 36)
		draw_rect(r2, Color("3b4a6a") if inventory[i] == selected else Color("2b2f3a"))
		draw_string(font, r2.position + Vector2(8, 24), String(inventory[i]), HORIZONTAL_ALIGNMENT_LEFT, 90, 15)
	draw_string(font, Vector2(20, 520), message, HORIZONTAL_ALIGNMENT_LEFT, 920, 18)
