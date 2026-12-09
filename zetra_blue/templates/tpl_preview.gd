@tool
extends Control
## A small looping animation drawn in code, shown at the top of each template so you can see the kind of
## game before you create it. Nothing here is the real game: it is a stylised sketch of it.

var kind := ""
var _t := 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color("1b2330"))
	var w := size.x
	var h := size.y
	match kind:
		"rpg":
			for y in range(0, int(h), 20):
				for x in range(0, int(w), 20):
					draw_rect(Rect2(x, y, 20, 20), Color("5c8f4a") if (x / 20 + y / 20) % 2 == 0 else Color("578a46"))
			draw_circle(Vector2(w * 0.7, h * 0.35), 9, Color("c44d4d"))
			draw_rect(Rect2(w * 0.2, h * 0.65, 14, 14), Color("e0b84a"))
			var hx := w * 0.45 + sin(_t * 1.3) * w * 0.2
			draw_circle(Vector2(hx, h * 0.5), 8, Color("4da3ff"))
		"pixel":
			draw_rect(Rect2(0, h - 28, w, 28), Color("8a5a2b"))
			draw_rect(Rect2(0, h - 28, w, 5), Color("4caf3a"))
			var px := fposmod(_t * 60.0, w + 40.0) - 20.0
			var jy := -absf(sin(_t * 4.0)) * 34.0
			draw_rect(Rect2(px, h - 44 + jy, 12, 16), Color("e03c3c"))
			for i in 4:
				draw_circle(Vector2(fposmod(i * 90.0 - _t * 20.0, w), h - 70 - (i % 2) * 14), 5, Color("ffd23c"))
		"block":
			var c := Vector2(w / 2.0, h / 2.0 + 14)
			for i in 5:
				for j in 5:
					var gx := (i - j) * 17.0
					var gy := (i + j) * 8.5 - 34.0
					var top := Color("5fae3f") if (i + j) % 3 else Color("8a8a90")
					var p := c + Vector2(gx, gy - sin(_t * 2.0 + i + j) * 2.0)
					draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(17, 0), p + Vector2(0, 9), p + Vector2(-17, 0)]), top)
					draw_colored_polygon(PackedVector2Array([p + Vector2(-17, 0), p + Vector2(0, 9), p + Vector2(0, 26), p + Vector2(-17, 17)]), Color("8a5a2b"))
					draw_colored_polygon(PackedVector2Array([p + Vector2(17, 0), p + Vector2(0, 9), p + Vector2(0, 26), p + Vector2(17, 17)]), Color("6e4520"))
		"mmo":
			for i in 7:
				var a := _t * (0.4 + i * 0.13) + i * 2.1
				draw_circle(Vector2(w * 0.5 + cos(a) * w * 0.38, h * 0.5 + sin(a * 1.3) * h * 0.32), 7, Color.from_hsv(i / 7.0, 0.6, 1.0))
			draw_rect(Rect2(8, h - 30, 150, 22), Color(0, 0, 0, 0.5))
			draw_string(ThemeDB.fallback_font, Vector2(12, h - 14), "Hero: hello!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		"shooter":
			var c2 := Vector2(w / 2.0, h / 2.0)
			draw_circle(c2, 8, Color("4da3ff"))
			for i in 6:
				var a2 := _t * 0.8 + i * TAU / 6.0
				var e := c2 + Vector2.from_angle(a2) * (60.0 + fposmod(_t * 30.0 + i * 20.0, 70.0))
				draw_circle(e, 6, Color("c44d4d"))
			for i in 3:
				var bt := fposmod(_t * 160.0 + i * 50.0, 150.0)
				draw_circle(c2 + Vector2.from_angle(_t * 0.8) * (10.0 + bt), 2.5, Color("ffd23c"))
		"tower":
			var pts := PackedVector2Array([Vector2(0, h * 0.7), Vector2(w * 0.3, h * 0.7), Vector2(w * 0.3, h * 0.25), Vector2(w * 0.7, h * 0.25), Vector2(w * 0.7, h * 0.75), Vector2(w, h * 0.75)])
			draw_polyline(pts, Color("a68a5a"), 18.0)
			draw_rect(Rect2(w * 0.4, h * 0.45, 18, 18), Color("4da3ff"))
			draw_rect(Rect2(w * 0.15, h * 0.35, 18, 18), Color("4cd964"))
			var d := fposmod(_t * 0.15, 1.0) * 5.0
			var seg := clampi(int(d), 0, 4)
			var ep := pts[seg].lerp(pts[seg + 1], d - seg)
			draw_circle(ep, 7, Color("c44d4d"))
		"racing":
			var cc := Vector2(w / 2.0, h / 2.0)
			draw_arc(cc, h * 0.33, 0, TAU, 48, Color("555a66"), 22.0)
			var ca := _t * 1.6
			draw_circle(cc + Vector2(cos(ca) * h * 0.33 * 1.5, sin(ca) * h * 0.33), 6, Color("e03c3c"))
			var cb := _t * 1.4 + 2.0
			draw_circle(cc + Vector2(cos(cb) * h * 0.33 * 1.5, sin(cb) * h * 0.33), 6, Color("4da3ff"))
		"cards":
			for i in 4:
				var cx := w * 0.5 + (i - 1.5) * 52.0
				var lift := -10.0 if int(_t * 0.8) % 4 == i else 0.0
				draw_rect(Rect2(cx - 20, h * 0.3 + lift, 40, 62), Color("e8e0cc"))
				draw_rect(Rect2(cx - 20, h * 0.3 + lift, 40, 62), Color("3b3b46"), false, 2.0)
				draw_circle(Vector2(cx, h * 0.3 + 30 + lift), 8, [Color("c44d4d"), Color("4da3ff"), Color("4cd964"), Color("ffd23c")][i])
		"farm":
			for y in 3:
				for x in 6:
					var grow := clampf(fposmod(_t * 0.3 + x * 0.1 + y * 0.17, 1.0), 0.0, 1.0)
					var pr := Rect2(w * 0.5 - 150 + x * 50, h * 0.2 + y * 38, 44, 32)
					draw_rect(pr, Color("6e4520"))
					draw_circle(pr.get_center(), 3.0 + grow * 9.0, Color("4caf3a") if grow < 0.9 else Color("f08a30"))
		"roguelike":
			for i in 40:
				var gx2 := (i % 10) * 28 + 20
				var gy2 := (i / 10) * 28 + 14
				draw_rect(Rect2(gx2, gy2, 24, 24), Color("2b2f3a"))
			draw_string(ThemeDB.fallback_font, Vector2(20 + int(_t) % 8 * 28, 40), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffd23c"))
			draw_string(ThemeDB.fallback_font, Vector2(240, 96), "g", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("c44d4d"))
			draw_string(ThemeDB.fallback_font, Vector2(150, 68), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("8cc0f0"))
		"adventure":
			draw_rect(Rect2(0, h * 0.7, w, h * 0.3), Color("3a3326"))
			draw_rect(Rect2(w * 0.65, h * 0.2, 46, h * 0.5), Color("6b4423"))
			draw_circle(Vector2(w * 0.65 + 38, h * 0.45), 3, Color("ffd23c"))
			var mx := w * 0.3 + sin(_t) * w * 0.15
			draw_rect(Rect2(mx - 6, h * 0.45, 12, 30), Color("4da3ff"))
			draw_circle(Vector2(mx, h * 0.4), 7, Color("f0c9a0"))
		"rhythm":
			for i in 4:
				draw_rect(Rect2(w * 0.5 - 100 + i * 50, 0, 46, h), Color(1, 1, 1, 0.05))
				var ny := fposmod(_t * 110.0 + i * 37.0, h + 30.0) - 15.0
				draw_rect(Rect2(w * 0.5 - 100 + i * 50 + 3, ny, 40, 10), Color.from_hsv(i / 4.0, 0.6, 1.0))
			draw_rect(Rect2(w * 0.5 - 100, h - 24, 196, 4), Color.WHITE)
		"chain":
			draw_rect(Rect2(10, 10, w * 0.45, h - 20), Color("2b3d5a"))
			draw_string(ThemeDB.fallback_font, Vector2(20, 34), "Intro  ->  Story  ->  Game", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			draw_rect(Rect2(w * 0.55, h * 0.45, w * 0.4, 38), Color(0, 0, 0, 0.6))
			draw_string(ThemeDB.fallback_font, Vector2(w * 0.55 + 8, h * 0.45 + 24), "Hello, traveller.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		_:
			draw_string(ThemeDB.fallback_font, Vector2(12, 24), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
