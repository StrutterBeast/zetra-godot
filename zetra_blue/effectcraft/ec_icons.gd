@tool
## Procedural icons for EffectCraft.

static func draw_icon(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	var s: float = minf(r.size.x, r.size.y) / 24.0
	var o: Vector2 = r.position + (r.size - Vector2(24, 24) * s) * 0.5
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var w: float = maxf(1.0, 1.7 * s)
	match kind:
		"select":
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 3), P.call(6, 19), P.call(10.5, 15), P.call(14, 21.5), P.call(16.5, 20.3), P.call(13, 14), P.call(18.5, 14)]), col)
		"hand":
			ci.draw_rect(Rect2(P.call(7, 10), Vector2(10, 10) * s), col, false, w)
			for i in 4:
				ci.draw_line(P.call(8.6 + i * 2.6, 10), P.call(8.6 + i * 2.6, 4 + (i % 2) * 1.5), col, w, true)
		"zoom":
			ci.draw_arc(P.call(10, 10), 6.0 * s, 0, TAU, 20, col, w, true)
			ci.draw_line(P.call(14.5, 14.5), P.call(20, 20), col, w * 1.4, true)
		"rotate":
			ci.draw_arc(P.call(12, 12), 7.0 * s, deg_to_rad(-60), deg_to_rad(250), 20, col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(17, 3), P.call(20, 9), P.call(13, 8)]), col)
		"anchor":
			ci.draw_arc(P.call(12, 12), 5.0 * s, 0, TAU, 20, col, w, true)
			ci.draw_line(P.call(12, 2.5), P.call(12, 21.5), col, w, true)
			ci.draw_line(P.call(2.5, 12), P.call(21.5, 12), col, w, true)
		"rect":
			ci.draw_rect(Rect2(P.call(4, 6), Vector2(16, 12) * s), col, false, w)
		"ellipse":
			ci.draw_arc(P.call(12, 12), 8.0 * s, 0, TAU, 28, col, w, true)
		"star":
			var sp := PackedVector2Array()
			for i in 11:
				var a: float = -PI / 2 + TAU * i / 10.0
				var rr: float = 10.0 if i % 2 == 0 else 4.2
				sp.append(P.call(12 + cos(a) * rr, 12 + sin(a) * rr))
			ci.draw_polyline(sp, col, w, true)
		"star_fill":
			var sf := PackedVector2Array()
			for i in 10:
				var a2: float = -PI / 2 + TAU * i / 10.0
				var rr2: float = 10.0 if i % 2 == 0 else 4.4
				sf.append(P.call(12 + cos(a2) * rr2, 12 + sin(a2) * rr2))
			ci.draw_colored_polygon(sf, col)
		"pen":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 3), P.call(18, 12), P.call(14, 17), P.call(10, 17), P.call(6, 12)]), col)
			ci.draw_rect(Rect2(P.call(9, 19), Vector2(6, 2.5) * s), col)
		"text":
			ci.draw_line(P.call(5, 5), P.call(19, 5), col, w * 1.2, true)
			ci.draw_line(P.call(12, 5), P.call(12, 20), col, w * 1.2, true)
			ci.draw_line(P.call(9, 20), P.call(15, 20), col, w * 1.2, true)
		"solid":
			ci.draw_rect(Rect2(P.call(4, 5), Vector2(16, 14) * s), col)
		"null":
			ci.draw_dashed_line(P.call(5, 5), P.call(19, 5), col, w, 3.0 * s)
			ci.draw_dashed_line(P.call(19, 5), P.call(19, 19), col, w, 3.0 * s)
			ci.draw_dashed_line(P.call(19, 19), P.call(5, 19), col, w, 3.0 * s)
			ci.draw_dashed_line(P.call(5, 19), P.call(5, 5), col, w, 3.0 * s)
		"comp":
			ci.draw_rect(Rect2(P.call(3.5, 5), Vector2(17, 14) * s), col, false, w)
			ci.draw_line(P.call(3.5, 9), P.call(20.5, 9), col, w, true)
			ci.draw_line(P.call(9, 9), P.call(9, 19), col, w, true)
		"image":
			ci.draw_rect(Rect2(P.call(3.5, 5), Vector2(17, 14) * s), col, false, w)
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 17), P.call(10, 10.5), P.call(14, 15), P.call(16, 12.5), P.call(19, 17)]), col)
		"audio":
			ci.draw_colored_polygon(PackedVector2Array([P.call(4, 9.5), P.call(8, 9.5), P.call(13, 5), P.call(13, 19), P.call(8, 14.5), P.call(4, 14.5)]), col)
			ci.draw_arc(P.call(14, 12), 4.0 * s, deg_to_rad(-50), deg_to_rad(50), 8, col, w, true)
			ci.draw_arc(P.call(14, 12), 7.5 * s, deg_to_rad(-50), deg_to_rad(50), 10, col, w, true)
		"folder":
			ci.draw_colored_polygon(PackedVector2Array([P.call(3, 6), P.call(9.5, 6), P.call(11.5, 8.5), P.call(21, 8.5), P.call(21, 19), P.call(3, 19)]), col)
		"eye":
			ci.draw_arc(P.call(12, 12), 8.5 * s, deg_to_rad(210), deg_to_rad(330), 10, col, w, true)
			ci.draw_arc(P.call(12, 12), 8.5 * s, deg_to_rad(30), deg_to_rad(150), 10, col, w, true)
			ci.draw_circle(P.call(12, 12), 3.0 * s, col)
		"solo":
			ci.draw_circle(P.call(12, 12), 4.2 * s, col)
			ci.draw_arc(P.call(12, 12), 8.0 * s, 0, TAU, 24, col, w, true)
		"lock":
			ci.draw_rect(Rect2(P.call(6, 11), Vector2(12, 9) * s), col)
			ci.draw_arc(P.call(12, 11), 4.0 * s, PI, TAU, 10, col, w, true)
			ci.draw_line(P.call(8, 11), P.call(8, 8.5), col, w, true)
			ci.draw_line(P.call(16, 11), P.call(16, 8.5), col, w, true)
		"fx":
			ci.draw_line(P.call(6, 5), P.call(6, 19), col, w * 1.1, true)
			ci.draw_line(P.call(6, 5), P.call(13, 5), col, w * 1.1, true)
			ci.draw_line(P.call(6, 12), P.call(12, 12), col, w * 1.1, true)
			ci.draw_line(P.call(14, 10), P.call(20, 20), col, w, true)
			ci.draw_line(P.call(20, 10), P.call(14, 20), col, w, true)
		"arrow_r":
			ci.draw_colored_polygon(PackedVector2Array([P.call(8, 5), P.call(17, 12), P.call(8, 19)]), col)
		"arrow_d":
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 8), P.call(19, 8), P.call(12, 17)]), col)
		"stopwatch":
			ci.draw_arc(P.call(12, 13.5), 7.0 * s, 0, TAU, 22, col, w, true)
			ci.draw_line(P.call(12, 13.5), P.call(12, 9), col, w, true)
			ci.draw_line(P.call(12, 13.5), P.call(15, 15), col, w, true)
			ci.draw_line(P.call(10, 4.5), P.call(14, 4.5), col, w, true)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([P.call(7, 4), P.call(19, 12), P.call(7, 20)]), col)
		"pause":
			ci.draw_rect(Rect2(P.call(6.5, 5), Vector2(4, 14) * s), col)
			ci.draw_rect(Rect2(P.call(13.5, 5), Vector2(4, 14) * s), col)
		"first":
			ci.draw_rect(Rect2(P.call(5, 5), Vector2(2.4, 14) * s), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(19, 5), P.call(19, 19), P.call(9, 12)]), col)
		"last":
			ci.draw_rect(Rect2(P.call(16.6, 5), Vector2(2.4, 14) * s), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 5), P.call(5, 19), P.call(15, 12)]), col)
		"prev":
			ci.draw_rect(Rect2(P.call(6, 5), Vector2(2.4, 14) * s), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(18, 5), P.call(18, 19), P.call(9, 12)]), col)
		"next":
			ci.draw_rect(Rect2(P.call(15.6, 5), Vector2(2.4, 14) * s), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 5), P.call(6, 19), P.call(15, 12)]), col)
		"plus":
			ci.draw_line(P.call(12, 5), P.call(12, 19), col, w * 1.2, true)
			ci.draw_line(P.call(5, 12), P.call(19, 12), col, w * 1.2, true)
		"trash":
			ci.draw_rect(Rect2(P.call(7, 8), Vector2(10, 12) * s), col, false, w)
			ci.draw_line(P.call(5, 7), P.call(19, 7), col, w, true)
			ci.draw_line(P.call(10, 4.5), P.call(14, 4.5), col, w, true)
		"gear":
			ci.draw_arc(P.call(12, 12), 7.0 * s, 0, TAU, 24, col, w * 1.6, true)
			ci.draw_circle(P.call(12, 12), 2.5 * s, col)
		"camera":
			ci.draw_rect(Rect2(P.call(3.5, 7.5), Vector2(17, 11) * s), col, false, w)
			ci.draw_arc(P.call(12, 13), 3.2 * s, 0, TAU, 14, col, w, true)
			ci.draw_rect(Rect2(P.call(8.5, 5), Vector2(7, 2.5) * s), col)
		"grid":
			for i in 4:
				ci.draw_line(P.call(4 + i * 5.33, 4), P.call(4 + i * 5.33, 20), col, w * 0.8, true)
				ci.draw_line(P.call(4, 4 + i * 5.33), P.call(20, 4 + i * 5.33), col, w * 0.8, true)
		"safe":
			ci.draw_rect(Rect2(P.call(3.5, 5.5), Vector2(17, 13) * s), col, false, w)
			ci.draw_rect(Rect2(P.call(7, 8.5), Vector2(10, 7) * s), col, false, w)
		"checker":
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(8, 8) * s), col)
			ci.draw_rect(Rect2(P.call(12, 12), Vector2(8, 8) * s), col)
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(16, 16) * s), col, false, w)
		"channels":
			ci.draw_circle(P.call(9.5, 10), 5.0 * s, Color(col.r, col.g, col.b, 0.8))
			ci.draw_arc(P.call(14.5, 10), 5.0 * s, 0, TAU, 18, col, w, true)
			ci.draw_arc(P.call(12, 15), 5.0 * s, 0, TAU, 18, col, w, true)
		"search":
			ci.draw_arc(P.call(10, 10), 5.5 * s, 0, TAU, 18, col, w, true)
			ci.draw_line(P.call(14, 14), P.call(19, 19), col, w * 1.3, true)
		"home":
			ci.draw_polyline(PackedVector2Array([P.call(4, 12), P.call(12, 4.5), P.call(20, 12)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([P.call(6.5, 11), P.call(6.5, 19.5), P.call(17.5, 19.5), P.call(17.5, 11)]), col, w, true)
		"mount_s":
			ci.draw_colored_polygon(PackedVector2Array([P.call(2, 18), P.call(8, 9), P.call(13, 18)]), col)
		"mount_l":
			ci.draw_colored_polygon(PackedVector2Array([P.call(1, 19), P.call(9, 5), P.call(17, 19)]), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(11, 19), P.call(17, 10), P.call(23, 19)]), col)
		"key":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 4), P.call(20, 12), P.call(12, 20), P.call(4, 12)]), col)
		"link":
			ci.draw_arc(P.call(9, 12), 4.0 * s, deg_to_rad(90), deg_to_rad(270), 8, col, w, true)
			ci.draw_arc(P.call(15, 12), 4.0 * s, deg_to_rad(-90), deg_to_rad(90), 8, col, w, true)
			ci.draw_line(P.call(9, 8), P.call(15, 8), col, w, true)
			ci.draw_line(P.call(9, 16), P.call(15, 16), col, w, true)
		"ram":
			ci.draw_rect(Rect2(P.call(4, 7), Vector2(16, 10) * s), col, false, w)
			for i in 4:
				ci.draw_line(P.call(7 + i * 3.4, 17), P.call(7 + i * 3.4, 20), col, w, true)
		"render":
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 4), P.call(20, 12), P.call(5, 20)]), col)
		"x":
			ci.draw_line(P.call(6, 6), P.call(18, 18), col, w, true)
			ci.draw_line(P.call(18, 6), P.call(6, 18), col, w, true)
		"check":
			ci.draw_polyline(PackedVector2Array([P.call(5, 12.5), P.call(10, 17.5), P.call(19, 7)]), col, w * 1.3, true)
		_:
			ci.draw_rect(Rect2(P.call(5, 5), Vector2(14, 14) * s), col, false, w)


# --- controls ---------------------------------------------------------------------------------------------------

## A button that draws a procedural icon (or short text). Toggles keep their own state.
