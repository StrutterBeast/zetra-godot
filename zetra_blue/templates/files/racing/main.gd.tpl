extends Node2D
## {{TITLE}}: a top-down racing starter made with Zetra Templates.
## W / Up accelerate, S / Down brake, A D / Left Right steer. Stay on the grey road (grass slows you).
## Drive through the track in order to count a lap. The track is an ellipse of points (TRACK); replace
## make_track() with your own list of points for a different circuit. Enter restarts.

const LAPS := {{LAPS}}
const MAX_SPEED := {{TOP_SPEED}}
const ACCEL := 260.0
const TURN := 2.6
const ROAD_W := 120.0
const AI_COUNT := {{RIVALS}}
const AI_SKILL := {{AI_SKILL}}

var track: PackedVector2Array = PackedVector2Array()
var cars: Array = []      # {pos, ang, speed, next, laps, colour, ai, finished}
var t_race := -3.0
var hud: Label
var cam: Camera2D
var done := false


func make_track() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 56:
		var a := TAU * i / 56.0
		pts.append(Vector2(cos(a) * 900.0, sin(a) * 520.0) + Vector2(sin(a * 3.0) * 60.0, cos(a * 2.0) * 50.0))
	return pts


func _ready() -> void:
	track = make_track()
	var start := track[0]
	var ang := start.angle_to_point(track[1])
	for i in 1 + AI_COUNT:
		var off := Vector2.from_angle(ang + PI / 2.0) * (-30.0 + i * 36.0) - Vector2.from_angle(ang) * i * 40.0
		cars.append({"pos": start + off, "ang": ang, "speed": 0.0, "next": 1, "laps": 0,
				"colour": Color("e03c3c") if i == 0 else Color.from_hsv(0.1 + i * 0.17, 0.6, 1.0), "ai": i > 0, "finished": -1.0})
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	layer.add_child(hud)


func _road_distance(p: Vector2) -> float:
	var best := 1e9
	for i in track.size():
		var a := track[i]
		var b := track[(i + 1) % track.size()]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


func _physics_process(delta: float) -> void:
	t_race += delta
	for i in cars.size():
		var c: Dictionary = cars[i]
		if float(c["finished"]) >= 0.0:
			c["speed"] = move_toward(c["speed"], 0.0, 200.0 * delta)
		elif t_race >= 0.0:
			var steer := 0.0
			var gas := 0.0
			if c["ai"]:
				var target: Vector2 = track[c["next"]]
				var want := (c["pos"] as Vector2).angle_to_point(target)
				steer = clampf(angle_difference(c["ang"], want) * 3.0, -1.0, 1.0)
				gas = AI_SKILL * (0.5 if absf(steer) > 0.7 else 1.0)
			else:
				steer = float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
				gas = float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
			var limit := MAX_SPEED * (1.0 if _road_distance(c["pos"]) < ROAD_W / 2.0 else 0.4)
			c["speed"] = clampf(float(c["speed"]) + gas * ACCEL * delta - 40.0 * delta, -80.0, limit if gas >= 0.0 else MAX_SPEED)
			if float(c["speed"]) > limit:
				c["speed"] = move_toward(c["speed"], limit, 300.0 * delta)
			c["ang"] += steer * TURN * delta * clampf(absf(float(c["speed"])) / 200.0, 0.0, 1.0) * signf(float(c["speed"]))
		c["pos"] += Vector2.from_angle(c["ang"]) * float(c["speed"]) * delta
		if (c["pos"] as Vector2).distance_to(track[c["next"]]) < ROAD_W:
			c["next"] = (int(c["next"]) + 1) % track.size()
			if c["next"] == 1:
				c["laps"] += 1
				if int(c["laps"]) >= LAPS and float(c["finished"]) < 0.0:
					c["finished"] = t_race
	var me: Dictionary = cars[0]
	cam.position = me["pos"]
	var place := 1
	for i in range(1, cars.size()):
		if _progress(cars[i]) > _progress(me):
			place += 1
	if t_race < 0.0:
		hud.text = "Get ready... %d" % ceili(-t_race)
	elif float(me["finished"]) >= 0.0:
		hud.text = "Finished! Place %d, time %.1f s. Press Enter." % [place, me["finished"]]
		done = true
	else:
		hud.text = "Lap %d/%d   Place %d/%d   Speed %d   Time %.1f" % [mini(int(me["laps"]) + 1, LAPS), LAPS, place, cars.size(), absf(me["speed"]) * 0.36, t_race]
	queue_redraw()


func _progress(c: Dictionary) -> float:
	return float(c["laps"]) * 1000.0 + float(c["next"] if c["next"] != 0 else track.size()) - (c["pos"] as Vector2).distance_to(track[c["next"]]) / 2000.0


func _unhandled_input(event: InputEvent) -> void:
	if done and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _draw() -> void:
	draw_rect(Rect2(-2500, -1800, 5000, 3600), Color("3c6b3a"))
	var loop := track + PackedVector2Array([track[0]])
	draw_polyline(loop, Color("2b2f3a"), ROAD_W + 16.0, true)
	draw_polyline(loop, Color("555a66"), ROAD_W, true)
	draw_polyline(loop, Color(1, 1, 1, 0.25), 3.0, true)
	var a := track[0]
	var n := Vector2.from_angle(a.angle_to_point(track[1]) + PI / 2.0)
	draw_line(a - n * ROAD_W / 2.0, a + n * ROAD_W / 2.0, Color.WHITE, 6.0)
	for c in cars:
		var f := Vector2.from_angle(c["ang"])
		var s := Vector2.from_angle(c["ang"] + PI / 2.0)
		var p: Vector2 = c["pos"]
		draw_colored_polygon(PackedVector2Array([p + f * 14 + s * 7, p + f * 14 - s * 7, p - f * 14 - s * 7, p - f * 14 + s * 7]), c["colour"])
