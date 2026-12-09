@tool
extends RefCounted
## Procedural icons for VectorCraft (so the toolbox does not depend on which icons the editor theme has)
## plus a few colour helpers shared by the custom controls in vc_widgets.gd.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")

static var icon_color := Color(0.86, 0.88, 0.92)
static var accent := Color(0.30, 0.55, 0.95)
static var panel_bg := Color(0.2, 0.22, 0.26)


## Draws an icon of `kind` inside `r`. Everything is laid out on a 24 x 24 grid.
static func draw_icon(ci: CanvasItem, kind: String, r: Rect2, col: Color) -> void:
	var s: float = minf(r.size.x, r.size.y) / 24.0
	var o: Vector2 = r.position + (r.size - Vector2(24, 24) * s) * 0.5
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var w: float = maxf(1.0, 1.6 * s)
	match kind:
		"select":
			ci.draw_colored_polygon(PackedVector2Array([P.call(6, 3), P.call(6, 19), P.call(10.5, 15), P.call(14, 21.5), P.call(16.5, 20.3), P.call(13, 14), P.call(18.5, 14)]), col)
		"direct":
			ci.draw_polyline(PackedVector2Array([P.call(6, 3), P.call(6, 19), P.call(10.5, 15), P.call(14, 21.5), P.call(16.5, 20.3), P.call(13, 14), P.call(18.5, 14), P.call(6, 3)]), col, w, true)
		"lasso":
			ci.draw_arc(P.call(12, 10), 8.0 * s, 0, TAU, 24, col, w, true)
			ci.draw_line(P.call(10, 17.5), P.call(8, 22), col, w, true)
			ci.draw_circle(P.call(8, 22), 1.4 * s, col)
		"rect":
			ci.draw_rect(Rect2(P.call(4, 6), Vector2(16, 12) * s), col, false, w)
		"rrect":
			ci.draw_rect(Rect2(P.call(4, 6), Vector2(16, 12) * s), col, false, w)
			ci.draw_rect(Rect2(P.call(4, 6), Vector2(3, 3) * s), Color(0, 0, 0, 0), false)
		"ellipse":
			_ellipse(ci, P.call(12, 12), Vector2(9, 6.5) * s, col, w)
		"polygon":
			var pts := PackedVector2Array()
			for i in 7:
				var a: float = -PI / 2 + TAU * i / 6.0
				pts.append(P.call(12 + cos(a) * 9, 12 + sin(a) * 9))
			ci.draw_polyline(pts, col, w, true)
		"star":
			var sp := PackedVector2Array()
			for i in 11:
				var a2: float = -PI / 2 + TAU * i / 10.0
				var rr: float = 10.0 if i % 2 == 0 else 4.2
				sp.append(P.call(12 + cos(a2) * rr, 12 + sin(a2) * rr))
			ci.draw_polyline(sp, col, w, true)
		"line":
			ci.draw_line(P.call(5, 19), P.call(19, 5), col, w * 1.2, true)
		"pencil":
			ci.draw_colored_polygon(PackedVector2Array([P.call(5, 19), P.call(6.5, 14), P.call(16, 4.5), P.call(19.5, 8), P.call(10, 17.5)]), col)
			ci.draw_line(P.call(5, 20.5), P.call(12, 20.5), col, w, true)
		"brush":
			ci.draw_colored_polygon(PackedVector2Array([P.call(15, 3), P.call(20, 8), P.call(12, 16), P.call(8, 12)]), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(7, 13.5), P.call(10.5, 17), P.call(8, 21), P.call(3.5, 21.5), P.call(5, 17)]), col)
		"blob":
			ci.draw_circle(P.call(9, 14), 5.0 * s, col)
			ci.draw_circle(P.call(15, 9), 4.0 * s, col)
			ci.draw_line(P.call(9, 14), P.call(15, 9), col, 6.0 * s, true)
		"eraser":
			ci.draw_colored_polygon(PackedVector2Array([P.call(4, 15), P.call(13, 5), P.call(20, 11), P.call(13, 19), P.call(8, 19)]), col)
			ci.draw_line(P.call(4, 21), P.call(20, 21), col, w, true)
		"scissors":
			ci.draw_arc(P.call(7, 18), 3.0 * s, 0, TAU, 12, col, w, true)
			ci.draw_arc(P.call(17, 18), 3.0 * s, 0, TAU, 12, col, w, true)
			ci.draw_line(P.call(9, 15.5), P.call(17, 3), col, w, true)
			ci.draw_line(P.call(15, 15.5), P.call(7, 3), col, w, true)
		"pen":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 3), P.call(18, 12), P.call(14, 17), P.call(10, 17), P.call(6, 12)]), col)
			ci.draw_rect(Rect2(P.call(9, 19), Vector2(6, 2.5) * s), col)
		"addpt":
			ci.draw_colored_polygon(PackedVector2Array([P.call(10, 3), P.call(15, 11), P.call(12, 15), P.call(8, 15), P.call(5, 11)]), col)
			ci.draw_line(P.call(17, 17), P.call(23, 17), col, w, true)
			ci.draw_line(P.call(20, 14), P.call(20, 20), col, w, true)
		"delpt":
			ci.draw_colored_polygon(PackedVector2Array([P.call(10, 3), P.call(15, 11), P.call(12, 15), P.call(8, 15), P.call(5, 11)]), col)
			ci.draw_line(P.call(17, 17), P.call(23, 17), col, w, true)
		"convert":
			ci.draw_polyline(PackedVector2Array([P.call(4, 18), P.call(12, 6), P.call(20, 18)]), col, w, true)
			ci.draw_circle(P.call(12, 6), 2.2 * s, col)
		"curv":
			var cp := PackedVector2Array()
			for i in 21:
				var t: float = float(i) / 20.0
				cp.append(P.call(4 + 16 * t, 16 - 10 * sin(t * PI)))
			ci.draw_polyline(cp, col, w, true)
			ci.draw_circle(P.call(4, 16), 1.8 * s, col)
			ci.draw_circle(P.call(20, 16), 1.8 * s, col)
		"rotate":
			ci.draw_arc(P.call(12, 12), 7.0 * s, deg_to_rad(-60), deg_to_rad(250), 20, col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(17, 3), P.call(20, 9), P.call(13, 8)]), col)
		"scale":
			ci.draw_rect(Rect2(P.call(4, 11), Vector2(9, 9) * s), col, false, w)
			ci.draw_line(P.call(11, 13), P.call(20, 4), col, w, true)
			ci.draw_polyline(PackedVector2Array([P.call(14, 4), P.call(20, 4), P.call(20, 10)]), col, w, true)
		"reflect":
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(9, 7), P.call(9, 18), P.call(3, 18)]), col)
			ci.draw_polyline(PackedVector2Array([P.call(15, 7), P.call(15, 18), P.call(21, 18), P.call(15, 7)]), col, w, true)
		"type":
			ci.draw_line(P.call(5, 5), P.call(19, 5), col, w, true)
			ci.draw_line(P.call(12, 5), P.call(12, 20), col, w, true)
			ci.draw_line(P.call(9, 20), P.call(15, 20), col, w, true)
		"dim":
			ci.draw_line(P.call(4, 12), P.call(20, 12), col, w, true)
			ci.draw_line(P.call(4, 7), P.call(4, 17), col, w, true)
			ci.draw_line(P.call(20, 7), P.call(20, 17), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(4, 12), P.call(8, 10), P.call(8, 14)]), col)
			ci.draw_colored_polygon(PackedVector2Array([P.call(20, 12), P.call(16, 10), P.call(16, 14)]), col)
		"zoom":
			ci.draw_arc(P.call(10, 10), 6.0 * s, 0, TAU, 20, col, w, true)
			ci.draw_line(P.call(14.5, 14.5), P.call(20, 20), col, w * 1.4, true)
		"hand":
			ci.draw_rect(Rect2(P.call(7, 10), Vector2(10, 10) * s), col, false, w)
			for i in 4:
				ci.draw_line(P.call(8.5 + i * 2.6, 10), P.call(8.5 + i * 2.6, 4 + (i % 2) * 1.5), col, w, true)
		"rview":
			ci.draw_arc(P.call(12, 12), 8.0 * s, deg_to_rad(20), deg_to_rad(330), 20, col, w, true)
			ci.draw_line(P.call(12, 12), P.call(16, 8), col, w, true)
		"gradient":
			ci.draw_rect(Rect2(P.call(4, 5), Vector2(16, 14) * s), col, false, w)
			for i in 6:
				ci.draw_line(P.call(5 + i * 2.8, 6), P.call(5 + i * 2.8, 18), Color(col.r, col.g, col.b, 0.15 + i * 0.15), 2.6 * s)
		"mesh":
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(16, 16) * s), col, false, w)
			ci.draw_line(P.call(12, 4), P.call(12, 20), col, w * 0.8, true)
			ci.draw_line(P.call(4, 12), P.call(20, 12), col, w * 0.8, true)
			ci.draw_circle(P.call(12, 12), 1.8 * s, col)
		"eyedrop":
			ci.draw_line(P.call(5, 19), P.call(14, 10), col, w * 1.6, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(13, 6), P.call(18, 11), P.call(20, 9), P.call(15, 4)]), col)
		"blend":
			ci.draw_rect(Rect2(P.call(3, 8), Vector2(7, 8) * s), col, false, w)
			ci.draw_circle(P.call(17, 12), 4.2 * s, col)
			ci.draw_line(P.call(11, 12), P.call(12.5, 12), col, w, true)
			ci.draw_line(P.call(13.5, 12), P.call(15, 12), Color(col.r, col.g, col.b, 0.5), w, true)
		"persp":
			ci.draw_polyline(PackedVector2Array([P.call(3, 16), P.call(12, 8), P.call(21, 16)]), col, w, true)
			ci.draw_line(P.call(3, 16), P.call(21, 16), col, w, true)
			ci.draw_line(P.call(12, 8), P.call(12, 21), col, w, true)
			ci.draw_line(P.call(7, 12), P.call(7, 20), Color(col.r, col.g, col.b, 0.6), w * 0.8, true)
			ci.draw_line(P.call(17, 12), P.call(17, 20), Color(col.r, col.g, col.b, 0.6), w * 0.8, true)
		"pselect":
			ci.draw_polyline(PackedVector2Array([P.call(3, 20), P.call(12, 12), P.call(21, 20)]), col, w * 0.8, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(9, 3), P.call(9, 15), P.call(12, 12), P.call(14, 17), P.call(15.8, 16), P.call(13.8, 11), P.call(17.5, 11)]), col)
		"artboard":
			ci.draw_rect(Rect2(P.call(6, 6), Vector2(12, 12) * s), col, false, w)
			ci.draw_line(P.call(3, 6), P.call(8, 6), col, w, true)
			ci.draw_line(P.call(6, 3), P.call(6, 8), col, w, true)
			ci.draw_line(P.call(16, 18), P.call(21, 18), col, w, true)
			ci.draw_line(P.call(18, 16), P.call(18, 21), col, w, true)
		"shapebuilder":
			ci.draw_circle(P.call(9, 12), 6.0 * s, Color(col.r, col.g, col.b, 0.5))
			ci.draw_circle(P.call(15, 12), 6.0 * s, Color(col.r, col.g, col.b, 0.5))
		"warp":
			var wp := PackedVector2Array()
			for i in 17:
				var t2: float = float(i) / 16.0
				wp.append(P.call(3 + 18 * t2, 8 + 3 * sin(t2 * TAU)))
			ci.draw_polyline(wp, col, w, true)
			var wp2 := PackedVector2Array()
			for i in 17:
				var t3: float = float(i) / 16.0
				wp2.append(P.call(3 + 18 * t3, 16 + 3 * sin(t3 * TAU)))
			ci.draw_polyline(wp2, col, w, true)
		"align_l":
			ci.draw_line(P.call(4, 3), P.call(4, 21), col, w, true)
			ci.draw_rect(Rect2(P.call(6, 6), Vector2(13, 4) * s), col)
			ci.draw_rect(Rect2(P.call(6, 14), Vector2(8, 4) * s), col)
		"align_hc":
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_rect(Rect2(P.call(5, 6), Vector2(14, 4) * s), col)
			ci.draw_rect(Rect2(P.call(8, 14), Vector2(8, 4) * s), col)
		"align_r":
			ci.draw_line(P.call(20, 3), P.call(20, 21), col, w, true)
			ci.draw_rect(Rect2(P.call(5, 6), Vector2(13, 4) * s), col)
			ci.draw_rect(Rect2(P.call(10, 14), Vector2(8, 4) * s), col)
		"align_t":
			ci.draw_line(P.call(3, 4), P.call(21, 4), col, w, true)
			ci.draw_rect(Rect2(P.call(6, 6), Vector2(4, 13) * s), col)
			ci.draw_rect(Rect2(P.call(14, 6), Vector2(4, 8) * s), col)
		"align_vc":
			ci.draw_line(P.call(3, 12), P.call(21, 12), col, w, true)
			ci.draw_rect(Rect2(P.call(6, 5), Vector2(4, 14) * s), col)
			ci.draw_rect(Rect2(P.call(14, 8), Vector2(4, 8) * s), col)
		"align_b":
			ci.draw_line(P.call(3, 20), P.call(21, 20), col, w, true)
			ci.draw_rect(Rect2(P.call(6, 5), Vector2(4, 13) * s), col)
			ci.draw_rect(Rect2(P.call(14, 10), Vector2(4, 8) * s), col)
		"dist_h":
			ci.draw_line(P.call(4, 3), P.call(4, 21), col, w, true)
			ci.draw_line(P.call(20, 3), P.call(20, 21), col, w, true)
			ci.draw_rect(Rect2(P.call(9, 7), Vector2(6, 10) * s), col)
		"dist_v":
			ci.draw_line(P.call(3, 4), P.call(21, 4), col, w, true)
			ci.draw_line(P.call(3, 20), P.call(21, 20), col, w, true)
			ci.draw_rect(Rect2(P.call(7, 9), Vector2(10, 6) * s), col)
		"flip_h":
			ci.draw_line(P.call(12, 3), P.call(12, 21), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(9, 7), P.call(9, 18), P.call(3, 18)]), col)
			ci.draw_polyline(PackedVector2Array([P.call(15, 7), P.call(15, 18), P.call(21, 18), P.call(15, 7)]), col, w, true)
		"flip_v":
			ci.draw_line(P.call(3, 12), P.call(21, 12), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([P.call(7, 9), P.call(18, 9), P.call(18, 3)]), col)
			ci.draw_polyline(PackedVector2Array([P.call(7, 15), P.call(18, 15), P.call(18, 21), P.call(7, 15)]), col, w, true)
		"link":
			ci.draw_arc(P.call(8, 12), 4.5 * s, deg_to_rad(90), deg_to_rad(270), 10, col, w, true)
			ci.draw_arc(P.call(16, 12), 4.5 * s, deg_to_rad(-90), deg_to_rad(90), 10, col, w, true)
			ci.draw_line(P.call(8, 7.5), P.call(16, 7.5), col, w, true)
			ci.draw_line(P.call(8, 16.5), P.call(16, 16.5), col, w, true)
		"unlink":
			ci.draw_arc(P.call(7, 12), 4.5 * s, deg_to_rad(90), deg_to_rad(270), 10, col, w, true)
			ci.draw_arc(P.call(17, 12), 4.5 * s, deg_to_rad(-90), deg_to_rad(90), 10, col, w, true)
			ci.draw_line(P.call(7, 7.5), P.call(10, 7.5), col, w, true)
			ci.draw_line(P.call(14, 7.5), P.call(17, 7.5), col, w, true)
			ci.draw_line(P.call(7, 16.5), P.call(10, 16.5), col, w, true)
			ci.draw_line(P.call(14, 16.5), P.call(17, 16.5), col, w, true)
		"eye":
			_ellipse(ci, P.call(12, 12), Vector2(9, 5.5) * s, col, w)
			ci.draw_circle(P.call(12, 12), 2.6 * s, col)
		"eye_off":
			_ellipse(ci, P.call(12, 12), Vector2(9, 5.5) * s, Color(col.r, col.g, col.b, 0.35), w)
		"lock":
			ci.draw_rect(Rect2(P.call(6, 11), Vector2(12, 9) * s), col)
			ci.draw_arc(P.call(12, 11), 4.0 * s, PI, TAU, 12, col, w, true)
		"unlock":
			ci.draw_rect(Rect2(P.call(6, 11), Vector2(12, 9) * s), Color(col.r, col.g, col.b, 0.35), false, w)
			ci.draw_arc(P.call(15, 8), 4.0 * s, PI, TAU - 0.4, 12, Color(col.r, col.g, col.b, 0.35), w, true)
		"plus":
			ci.draw_line(P.call(12, 5), P.call(12, 19), col, w * 1.2, true)
			ci.draw_line(P.call(5, 12), P.call(19, 12), col, w * 1.2, true)
		"minus":
			ci.draw_line(P.call(5, 12), P.call(19, 12), col, w * 1.2, true)
		"trash":
			ci.draw_polyline(PackedVector2Array([P.call(6, 8), P.call(7.5, 20), P.call(16.5, 20), P.call(18, 8)]), col, w, true)
			ci.draw_line(P.call(4, 8), P.call(20, 8), col, w, true)
			ci.draw_line(P.call(10, 5), P.call(14, 5), col, w, true)
		"more":
			for i in 3:
				ci.draw_circle(P.call(6 + i * 6, 12), 1.5 * s, col)
		"layers":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 4), P.call(21, 9), P.call(12, 14), P.call(3, 9)]), col)
			ci.draw_polyline(PackedVector2Array([P.call(3, 13), P.call(12, 18), P.call(21, 13)]), col, w, true)
		"search":
			ci.draw_arc(P.call(10, 10), 5.5 * s, 0, TAU, 16, col, w, true)
			ci.draw_line(P.call(14, 14), P.call(20, 20), col, w * 1.3, true)
		"locate":
			ci.draw_arc(P.call(12, 12), 5.0 * s, 0, TAU, 16, col, w, true)
			ci.draw_line(P.call(12, 2), P.call(12, 7), col, w, true)
			ci.draw_line(P.call(12, 17), P.call(12, 22), col, w, true)
			ci.draw_line(P.call(2, 12), P.call(7, 12), col, w, true)
			ci.draw_line(P.call(17, 12), P.call(22, 12), col, w, true)
		"mask":
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(16, 16) * s), col, false, w)
			ci.draw_circle(P.call(12, 12), 5.0 * s, col)
		"fx":
			ci.draw_colored_polygon(PackedVector2Array([P.call(12, 3), P.call(14, 10), P.call(21, 12), P.call(14, 14), P.call(12, 21), P.call(10, 14), P.call(3, 12), P.call(10, 10)]), col)
		"swap":
			ci.draw_arc(P.call(12, 12), 7.0 * s, deg_to_rad(200), deg_to_rad(340), 10, col, w, true)
			ci.draw_arc(P.call(12, 12), 7.0 * s, deg_to_rad(20), deg_to_rad(160), 10, col, w, true)
		"palette":
			ci.draw_circle(P.call(12, 12), 8.5 * s, col)
			ci.draw_circle(P.call(8.5, 10), 1.5 * s, Color(0, 0, 0, 0.55))
			ci.draw_circle(P.call(13, 8), 1.5 * s, Color(0, 0, 0, 0.55))
			ci.draw_circle(P.call(16, 12.5), 1.5 * s, Color(0, 0, 0, 0.55))
		"offset":
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(16, 16) * s), col, false, w)
			ci.draw_rect(Rect2(P.call(8, 8), Vector2(8, 8) * s), col, false, w * 0.7)
		"simplify":
			var pp := PackedVector2Array([P.call(4, 18), P.call(9, 8), P.call(13, 15), P.call(20, 5)])
			ci.draw_polyline(pp, col, w, true)
			for q in pp:
				ci.draw_circle(q, 1.5 * s, col)
		"dup":
			ci.draw_rect(Rect2(P.call(4, 4), Vector2(11, 11) * s), col, false, w)
			ci.draw_rect(Rect2(P.call(9, 9), Vector2(11, 11) * s), col, false, w)
		"chevron_d":
			ci.draw_polyline(PackedVector2Array([P.call(6, 9), P.call(12, 15), P.call(18, 9)]), col, w, true)
		"chevron_r":
			ci.draw_polyline(PackedVector2Array([P.call(9, 6), P.call(15, 12), P.call(9, 18)]), col, w, true)
		"pf_unite":
			ci.draw_circle(P.call(9, 12), 6.0 * s, col)
			ci.draw_circle(P.call(15, 12), 6.0 * s, col)
		"pf_minus_front":
			ci.draw_circle(P.call(9, 12), 6.0 * s, col)
			ci.draw_circle(P.call(15, 12), 6.0 * s, panel_bg)
			ci.draw_arc(P.call(15, 12), 6.0 * s, 0, TAU, 16, col, w * 0.7, true)
		"pf_intersect":
			ci.draw_arc(P.call(9, 12), 6.0 * s, 0, TAU, 16, col, w * 0.7, true)
			ci.draw_arc(P.call(15, 12), 6.0 * s, 0, TAU, 16, col, w * 0.7, true)
			ci.draw_arc(P.call(12, 12), 3.2 * s, 0, TAU, 12, col, w * 1.6, true)
		"pf_exclude":
			ci.draw_circle(P.call(9, 12), 6.0 * s, col)
			ci.draw_circle(P.call(15, 12), 6.0 * s, col)
			ci.draw_circle(P.call(12, 12), 3.0 * s, panel_bg)
		"pf_divide":
			ci.draw_arc(P.call(9, 12), 6.0 * s, 0, TAU, 16, col, w, true)
			ci.draw_arc(P.call(15, 12), 6.0 * s, 0, TAU, 16, col, w, true)
			ci.draw_line(P.call(12, 4), P.call(12, 20), col, w, true)
		"pf_trim":
			ci.draw_circle(P.call(9, 12), 6.0 * s, Color(col.r, col.g, col.b, 0.6))
			ci.draw_arc(P.call(15, 12), 6.0 * s, 0, TAU, 16, col, w, true)
		"pf_merge":
			ci.draw_circle(P.call(9, 12), 6.0 * s, Color(col.r, col.g, col.b, 0.6))
			ci.draw_circle(P.call(15, 12), 6.0 * s, col)
		"pf_crop":
			ci.draw_arc(P.call(9, 12), 6.0 * s, 0, TAU, 16, col, w * 0.6, true)
			ci.draw_rect(Rect2(P.call(10, 6), Vector2(10, 12) * s), col, false, w)
		"pf_outline":
			ci.draw_arc(P.call(9, 12), 6.0 * s, 0, TAU, 16, col, w, true)
			ci.draw_arc(P.call(15, 12), 6.0 * s, 0, TAU, 16, col, w, true)
		"pf_minus_back":
			ci.draw_circle(P.call(15, 12), 6.0 * s, col)
			ci.draw_circle(P.call(9, 12), 6.0 * s, panel_bg)
			ci.draw_arc(P.call(9, 12), 6.0 * s, 0, TAU, 16, col, w * 0.7, true)
		_:
			ci.draw_rect(Rect2(P.call(5, 5), Vector2(14, 14) * s), col, false, w)


static func _ellipse(ci: CanvasItem, c: Vector2, r: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a: float = TAU * float(i) / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	ci.draw_polyline(pts, col, w, true)


static func ramp(stops: Array, t: float) -> Color:
	return M.ramp_color(stops, t)


static func col_of(s: Variant) -> Color:
	return M.col(s)


static func hex_of(c: Color) -> String:
	return M.hexs(c)
