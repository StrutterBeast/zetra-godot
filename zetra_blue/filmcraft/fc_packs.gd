@tool
extends RefCounted
## FilmCraft graphics packs: Outros (end screens), Lower Thirds, Overlays, Backgrounds and Social call-outs.
## Same shape lists as fc_openings.gd (["rect"|"circle"|"ring"|"line"|"poly"|"text", ...], 1920 x 1080, (0, 0) = middle).
## fc_openings.gd owns the catalog, the drawing and the monitor / export hooks; this file only holds the rows and scenes.

const W := 1920.0
const H := 1080.0

## category -> [group name, kind, [[variant name, palette, settings], ...]]
## Row extras (in settings "x_*"): handled by Openings.builtin (dur, tstart, tpos, nobg, notext).
const CATS: Array = [
	["Outros", {"dur": 8.0, "tstart": 1.2, "tpos": [0.0, -40.0], "nobg": false, "notext": false}, [
		["endcard", "End Screen", [
			["Two Videos", "Midnight", {"layout": "two"}],
			["Big Video", "Violet", {"layout": "one"}],
			["Video Row", "Emerald", {"layout": "three"}]]],
		["credits", "Credits Roll", [
			["Centre Credits", "Mono", {"mode": "centre"}],
			["Split Credits", "Gold", {"mode": "split"}],
			["Small Print", "Ice", {"mode": "small"}]]],
		["starburst", "Thank You Burst", [
			["Sunburst", "Sunset", {"n": 14, "ringy": false}],
			["Fine Rays", "Neon", {"n": 40, "ringy": false}],
			["Ripple Thanks", "Ice", {"n": 8, "ringy": true}]]],
		["curtain", "Closing Covers", [
			["Stage Curtains", "Crimson", {"mode": "sides"}],
			["Blinds Down", "Mono", {"mode": "blinds"}],
			["Rising Columns", "Gold", {"mode": "cols"}]]],
		["iris", "Iris Close", [
			["Circle Iris", "Midnight", {"mode": "circle"}],
			["Square Iris", "Emerald", {"mode": "square"}],
			["Slit Close", "Violet", {"mode": "slit"}]]]]],
	["Lower Thirds", {"dur": 5.0, "tstart": 0.45, "tpos": [-420.0, 345.0], "nobg": true, "notext": false}, [
		["l3bar", "Name Bars", [
			["Solid Bar", "Midnight", {"x": -420.0, "y": 345.0, "w": 640.0}],
			["Right Bar", "Crimson", {"x": 420.0, "y": 345.0, "w": 640.0, "right": true}],
			["Slim Bar", "Gold", {"x": -420.0, "y": 380.0, "w": 600.0, "h": 70.0}]]],
		["l3box", "Boxed Titles", [
			["Pop Box", "Emerald", {"x": -420.0, "y": 340.0, "w": 600.0}],
			["Corner Box", "Violet", {"x": 420.0, "y": 340.0, "w": 600.0, "right": true}],
			["Outline Box", "Ice", {"x": -420.0, "y": 340.0, "w": 600.0, "outline": true}]]],
		["l3line", "Underline Titles", [
			["Sweep Line", "Neon", {"x": -420.0, "y": 345.0, "w": 600.0}],
			["Double Line", "Sunset", {"x": -420.0, "y": 345.0, "w": 600.0, "double": true}],
			["Dot Line", "Mono", {"x": 420.0, "y": 345.0, "w": 600.0, "right": true}]]],
		["l3tag", "Tags", [
			["Diagonal Tag", "Crimson", {"x": -420.0, "y": 340.0, "w": 620.0}],
			["Label Tag", "Gold", {"x": -420.0, "y": 340.0, "w": 620.0, "label": true}],
			["Arrow Tag", "Ice", {"x": 420.0, "y": 340.0, "w": 620.0, "right": true}]]],
		["l3ticker", "Tickers", [
			["News Ticker", "Crimson", {"x": 0.0, "y": 450.0, "w": 1920.0}],
			["Dark Ticker", "Midnight", {"x": 0.0, "y": 450.0, "w": 1920.0, "dark": true}],
			["Neon Ticker", "Neon", {"x": 0.0, "y": 450.0, "w": 1920.0, "neon": true}]]]]],
	["Overlays", {"dur": 6.0, "tstart": 99.0, "tpos": [0.0, 0.0], "nobg": true, "notext": true}, [
		["leak", "Light Leaks", [
			["Warm Leak", "Sunset", {"px": -700.0, "py": -320.0, "dir": 1.0}],
			["Cool Leak", "Ice", {"px": 700.0, "py": -150.0, "dir": -1.0}],
			["Golden Flare", "Gold", {"px": -100.0, "py": 400.0, "dir": 1.0}]]],
		["dust", "Film Damage", [
			["Dust", "Mono", {"mode": "dust"}],
			["Scratches", "Paper", {"mode": "scratch"}],
			["Film Burn", "Sunset", {"mode": "burn"}]]],
		["vhs", "Retro Video", [
			["VHS Tracking", "Neon", {"mode": "track"}],
			["Scanlines", "Emerald", {"mode": "lines"}],
			["Signal Drift", "Violet", {"mode": "drift"}]]],
		["cinema", "Frames and Bars", [
			["Letterbox", "Mono", {"mode": "bars", "bar": 130.0}],
			["Wide Letterbox", "Midnight", {"mode": "bars", "bar": 200.0}],
			["Snapshot Frame", "Paper", {"mode": "frame"}]]],
		["bokeh", "Bokeh", [
			["Soft Bokeh", "Gold", {"n": 18, "size": 70.0, "rise": 40.0}],
			["Big Bokeh", "Violet", {"n": 8, "size": 150.0, "rise": 25.0}],
			["Snowfall", "Ice", {"n": 60, "size": 14.0, "rise": -120.0}]]]]],
	["Backgrounds", {"dur": 10.0, "tstart": 99.0, "tpos": [0.0, 0.0], "nobg": false, "notext": true}, [
		["blobs", "Colour Blobs", [
			["Lava Lamp", "Sunset", {"n": 6}],
			["Aurora", "Emerald", {"n": 4}],
			["Deep Space", "Midnight", {"n": 2, "stars": true}]]],
		["stripes", "Moving Stripes", [
			["Diagonal Flow", "Violet", {"n": 12, "ang": 0.6}],
			["Slow Bands", "Mono", {"n": 6, "ang": 0.0}],
			["Steep Stripes", "Crimson", {"n": 16, "ang": 1.1}]]],
		["floaters", "Floating Shapes", [
			["Squares Drift", "Ice", {"sides": 4, "n": 14}],
			["Triangles Rise", "Gold", {"sides": 3, "n": 16}],
			["Hex Cloud", "Neon", {"sides": 6, "n": 12}]]],
		["waves", "Wave Lines", [
			["Calm Waves", "Ice", {"n": 7, "amp": 50.0}],
			["Rough Sea", "Midnight", {"n": 12, "amp": 110.0}],
			["Thin Ripples", "Emerald", {"n": 24, "amp": 30.0}]]],
		["rain", "Falling Streaks", [
			["Rain", "Ice", {"n": 70, "len": 110.0, "slant": 0.15}],
			["Code Fall", "Emerald", {"n": 50, "len": 260.0, "slant": 0.0}],
			["Embers", "Sunset", {"n": 40, "len": 40.0, "slant": -0.4}]]]]],
	["Social", {"dur": 4.0, "tstart": 99.0, "tpos": [0.0, 0.0], "nobg": true, "notext": true}, [
		["pill", "Call-out Buttons", [
			["Subscribe", "Crimson", {"label": "SUBSCRIBE", "x": 0.0, "y": 380.0}],
			["Like", "Ice", {"label": "LIKE", "x": -600.0, "y": 380.0}],
			["Follow", "Violet", {"label": "FOLLOW", "x": 600.0, "y": -380.0}]]],
		["bubble", "Speech Bubbles", [
			["New Video", "Gold", {"label": "NEW VIDEO", "x": -560.0, "y": -300.0}],
			["Thanks", "Emerald", {"label": "THANKS!", "x": 560.0, "y": -300.0}],
			["Link Below", "Neon", {"label": "LINK BELOW", "x": 0.0, "y": 300.0}]]],
		["arrow", "Pointers", [
			["Arrow Down", "Sunset", {"label": "CLICK HERE", "x": 0.0, "y": 150.0, "ang": 1.5708}],
			["Arrow Right", "Ice", {"label": "WATCH NEXT", "x": -300.0, "y": 0.0, "ang": 0.0}],
			["Arrow Left", "Neon", {"label": "MORE", "x": 300.0, "y": 0.0, "ang": 3.1416}]]]]],
]


static func _hash(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


static func _eo(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


static func _io(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _back(x: float) -> float:
	var c := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + 2.70158 * c * c * c + 1.70158 * c * c


static func _col(hex: String, a: float = 1.0) -> Color:
	var c := Color.from_string(hex, Color.WHITE)
	c.a *= clampf(a, 0.0, 1.0)
	return c


static func _ngon(center: Vector2, r: float, sides: int, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(center + Vector2.from_angle(rot + TAU * float(i) / float(sides)) * r)
	return out


static func _outline(out: Array, pts: PackedVector2Array, col: Color, w: float, upto: float = 1.0) -> void:
	var n := pts.size()
	var edges := upto * float(n)
	for i in n:
		var f := clampf(edges - float(i), 0.0, 1.0)
		if f <= 0.0:
			break
		out.append(["line", pts[i], pts[i].lerp(pts[(i + 1) % n], f), col, w])


static func _rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func scene(d: Dictionary, t: float, dur: float) -> Array:
	var out: Array = []
	var p: Dictionary = d.get("p", {})
	var u := clampf(t / dur, 0.0, 1.0)
	var a1 := String(d.get("c1", "#4f7cff"))
	var a2 := String(d.get("c2", "#9be7ff"))
	var bg := String(d.get("bg", "#0b0d1a"))
	var tc := String(d.get("tc", "#ffffff"))
	var env := _io(u / 0.1) * (1.0 - _io((u - 0.9) / 0.1))
	match String(d.get("scene", "")):
		# ------------------------------------------------------------------------------------------ outros
		"endcard":
			var layout := String(p.get("layout", "two"))
			var boxes: Array = []
			var avatar := Vector2(0, -330)
			if layout == "two":
				boxes = [Rect2(-880, -150, 800, 450), Rect2(80, -150, 800, 450)]
			elif layout == "one":
				boxes = [Rect2(-880, -250, 1160, 650)]
				avatar = Vector2(560, -80)
			else:
				boxes = [Rect2(-900, -90, 570, 320), Rect2(-285, -90, 570, 320), Rect2(330, -90, 570, 320)]
			for i in boxes.size():
				var k := _eo((u - 0.05 - float(i) * 0.05) / 0.2)
				var r: Rect2 = boxes[i]
				out.append(["rect", r, _col(a1, 0.14 * k)])
				_outline(out, _rect_pts(r), _col(a2, k), 6.0, k)
				out.append(["text", r.get_center(), "VIDEO", 56, _col(a2, 0.6 * k)])
			var ka := _back((u - 0.12) / 0.15)
			out.append(["circle", avatar, 95.0 * ka, _col(a1, 0.25)])
			out.append(["ring", avatar, maxf(95.0 * ka, 1.0), _col(a2), 8.0])
			out.append(["rect", Rect2(avatar.x - 150.0, avatar.y + 120.0, 300.0 * _eo((u - 0.2) / 0.15), 56.0), _col(a1)])
			out.append(["text", Vector2(avatar.x, avatar.y + 148.0), "SUBSCRIBE", 30, _col(tc, _eo((u - 0.3) / 0.1))])
		"credits":
			var mode := String(p.get("mode", "centre"))
			var names: Array = ["DIRECTED BY", "Your Name", "EDITED BY", "Your Name", "MUSIC BY", "Artist Name", "CAMERA", "Your Name", "SPECIAL THANKS", "Everyone"]
			var speed := 95.0 if mode != "small" else 70.0
			for i in names.size():
				var y := 620.0 - t * speed + float(i) * (110.0 if mode != "small" else 80.0)
				if y < -620.0 or y > 620.0:
					continue
				var head := i % 2 == 0
				var fade := clampf(1.0 - absf(y) / 620.0, 0.0, 1.0) * 2.0
				var colr := _col(a2 if head else tc, minf(fade, 1.0) * env)
				if mode == "split":
					out.append(["text", Vector2(-330.0 if head else 330.0, y - (0.0 if head else 110.0)), String(names[i]), 44, colr])
				else:
					out.append(["text", Vector2(0, y), String(names[i]), 40 if head else 54, colr])
				if mode == "small" and head:
					out.append(["line", Vector2(-120, y + 34.0), Vector2(120, y + 34.0), _col(a1, 0.5 * env), 2.0])
		"starburst":
			var n := int(p.get("n", 14))
			var grow := _eo(u / 0.35)
			var spin := t * 0.15
			for i in n:
				var ang := spin + TAU * float(i) / float(n)
				var ln := (260.0 + 360.0 * float(i % 2)) * grow
				out.append(["line", Vector2.from_angle(ang) * 160.0, Vector2.from_angle(ang) * (160.0 + ln), _col(a1 if i % 2 == 0 else a2, 0.9 * env), 10.0 if n < 20 else 4.0])
			if bool(p.get("ringy", false)):
				for k in 4:
					var s := fposmod(t * 0.4 + float(k) * 0.25, 1.0)
					out.append(["ring", Vector2.ZERO, 120.0 + s * 700.0, _col(a2, (1.0 - s) * env), 6.0])
			out.append(["circle", Vector2.ZERO, 150.0 * grow, _col(a1, 0.2 * env)])
		"curtain":
			var mode2 := String(p.get("mode", "sides"))
			var close := _io((u - 0.05) / 0.3)
			if mode2 == "sides":
				var hw := W * 0.5 * close
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, hw, H), _col(a1)])
				out.append(["rect", Rect2(W * 0.5 - hw, -H * 0.5, hw, H), _col(a1)])
				for i in 10:
					var x := -W * 0.5 + hw - float(i) * 0.0
					out.append(["line", Vector2(-W * 0.5 + hw * float(i) / 9.0, -H * 0.5), Vector2(-W * 0.5 + hw * float(i) / 9.0, H * 0.5), _col(a2, 0.3), 4.0])
					out.append(["line", Vector2(W * 0.5 - hw * float(i) / 9.0, -H * 0.5), Vector2(W * 0.5 - hw * float(i) / 9.0, H * 0.5), _col(a2, 0.3), 4.0])
					x = x
			elif mode2 == "blinds":
				for i in 9:
					var k2 := _io((u - 0.04 - float(i) * 0.03) / 0.25)
					out.append(["rect", Rect2(-W * 0.5, -H * 0.5 + float(i) * H / 9.0, W, H / 9.0 * k2 + 1.0), _col(a1 if i % 2 == 0 else a2)])
			else:
				for i in 12:
					var k3 := _io((u - 0.04 - float(i) * 0.02) / 0.25)
					out.append(["rect", Rect2(-W * 0.5 + float(i) * W / 12.0, H * 0.5 - H * k3, W / 12.0 + 1.0, H * k3), _col(a1 if i % 2 == 0 else a2)])
		"iris":
			var mode3 := String(p.get("mode", "circle"))
			var k4 := _io((u - 0.05) / 0.35)
			if mode3 == "circle":
				var hole := 1250.0 * (1.0 - k4) + 1.0
				var wid := 1500.0
				out.append(["ring", Vector2.ZERO, hole + wid * 0.5, _col(a1), wid])
			elif mode3 == "square":
				var hh := 540.0 * (1.0 - k4)
				var hw2 := 960.0 * (1.0 - k4)
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, W, H * 0.5 - hh), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, hh, W, H * 0.5 - hh), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, -hh, W * 0.5 - hw2, hh * 2.0), _col(a1)])
				out.append(["rect", Rect2(hw2, -hh, W * 0.5 - hw2, hh * 2.0), _col(a1)])
			else:
				var hh2 := 540.0 * (1.0 - k4)
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, W, H * 0.5 - hh2), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, hh2, W, H * 0.5 - hh2), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, -hh2 * 0.0 - 3.0, W, 6.0), _col(a2, 1.0 - k4)])
		# ------------------------------------------------------------------------------------------ lower thirds
		"l3bar":
			var w := float(p.get("w", 640.0))
			var h := float(p.get("h", 110.0))
			var x := float(p.get("x", -420.0))
			var y := float(p.get("y", 345.0))
			var sgn := 1.0 if bool(p.get("right", false)) else -1.0
			var k5 := _eo(u / 0.12) * (1.0 - _io((u - 0.86) / 0.14))
			var left := x - w * 0.5
			out.append(["rect", Rect2(left, y - h * 0.5, w * k5, h), _col(a1, 0.95)])
			out.append(["rect", Rect2(left if sgn < 0.0 else left + w * k5 - 10.0, y - h * 0.5, 10.0, h), _col(a2, k5)])
		"l3box":
			var w2 := float(p.get("w", 600.0))
			var x2 := float(p.get("x", -420.0))
			var y2 := float(p.get("y", 340.0))
			var k6 := _back(u / 0.12) * (1.0 - _io((u - 0.86) / 0.14))
			var r2 := Rect2(x2 - w2 * 0.5 * k6, y2 - 62.0 * k6, w2 * k6, 124.0 * k6)
			if bool(p.get("outline", false)):
				_outline(out, _rect_pts(r2), _col(a2, 1.0), 6.0)
				out.append(["rect", r2, _col(a1, 0.1)])
			else:
				out.append(["rect", r2, _col(a1, 0.95)])
				out.append(["rect", Rect2(r2.position.x - 14.0, r2.position.y, 14.0, r2.size.y), _col(a2)])
		"l3line":
			var w3 := float(p.get("w", 600.0))
			var x3 := float(p.get("x", -420.0))
			var y3 := float(p.get("y", 345.0))
			var k7 := _eo(u / 0.15) * (1.0 - _io((u - 0.86) / 0.14))
			var l := x3 - w3 * 0.5
			out.append(["line", Vector2(l, y3 + 52.0), Vector2(l + w3 * k7, y3 + 52.0), _col(a1), 6.0])
			if bool(p.get("double", false)):
				out.append(["line", Vector2(l, y3 - 52.0), Vector2(l + w3 * k7, y3 - 52.0), _col(a2), 3.0])
			if bool(p.get("right", false)):
				for i in 6:
					out.append(["circle", Vector2(l + w3 * k7 * float(i) / 5.0, y3 + 52.0), 9.0, _col(a2, k7)])
		"l3tag":
			var w4 := float(p.get("w", 620.0))
			var x4 := float(p.get("x", -420.0))
			var y4 := float(p.get("y", 340.0))
			var k8 := _eo(u / 0.14) * (1.0 - _io((u - 0.86) / 0.14))
			var l4 := x4 - w4 * 0.5
			out.append(["poly", PackedVector2Array([Vector2(l4, y4 - 55.0), Vector2(l4 + w4 * k8, y4 - 55.0), Vector2(l4 + w4 * k8 - 40.0, y4 + 55.0), Vector2(l4 - 40.0, y4 + 55.0)]), _col(a1, 0.95)])
			if bool(p.get("label", false)):
				out.append(["rect", Rect2(l4 - 40.0, y4 - 55.0 - 34.0 * k8, 150.0, 34.0 * k8), _col(a2)])
			else:
				out.append(["poly", PackedVector2Array([Vector2(l4 + w4 * k8, y4 - 55.0), Vector2(l4 + w4 * k8 + 40.0 * k8, y4), Vector2(l4 + w4 * k8, y4 + 55.0)]), _col(a2)])
		"l3ticker":
			var k9 := _eo(u / 0.1) * (1.0 - _io((u - 0.88) / 0.12))
			var y5 := float(p.get("y", 450.0))
			var slide := (1.0 - k9) * 140.0
			if bool(p.get("dark", false)):
				out.append(["rect", Rect2(-W * 0.5, y5 - 110.0 + slide, W, 200.0), _col(bg, 0.95)])
				out.append(["rect", Rect2(-W * 0.5, y5 - 110.0 + slide, W, 10.0), _col(a1)])
				for i in 5:
					out.append(["rect", Rect2(-W * 0.5 + 40.0 + float(i) * 22.0, y5 - 70.0 + slide, 12.0, 60.0), _col(a2, 0.4 + 0.12 * float(i))])
			elif bool(p.get("neon", false)):
				out.append(["line", Vector2(-W * 0.5, y5 - 56.0 + slide), Vector2(W * 0.5 * k9 * 2.0 - W * 0.5, y5 - 56.0 + slide), _col(a1), 6.0])
				out.append(["line", Vector2(-W * 0.5, y5 + 56.0 + slide), Vector2(W * 0.5 * k9 * 2.0 - W * 0.5, y5 + 56.0 + slide), _col(a2), 6.0])
			else:
				out.append(["rect", Rect2(-W * 0.5, y5 - 56.0 + slide, W, 112.0), _col(a1, 0.95)])
				out.append(["rect", Rect2(-W * 0.5, y5 - 56.0 + slide, 260.0, 112.0), _col(a2)])
				for i in 14:
					var dx := fposmod(float(i) * 150.0 - t * 160.0, 2100.0) - 1000.0
					if dx > -700.0:
						out.append(["circle", Vector2(dx, y5 + slide), 7.0, _col(tc, 0.6 * k9)])
		# ------------------------------------------------------------------------------------------ overlays
		"leak":
			var px := float(p.get("px", 0.0))
			var py := float(p.get("py", 0.0))
			var dirl := float(p.get("dir", 1.0))
			var en := sin(u * PI)
			for k in 6:
				var cx := px + dirl * (u - 0.5) * 400.0 + float(k) * 40.0 * dirl
				var cy := py + sin(t * 0.7 + float(k)) * 40.0
				for layer in 7:
					out.append(["circle", Vector2(cx, cy), 70.0 + float(layer) * 45.0 + float(k) * 10.0, _col(a1 if k % 2 == 0 else a2, 0.04 * en)])
			out.append(["rect", Rect2(-W * 0.5, -H * 0.5, W, H), _col(a2, 0.08 * en * (0.6 + 0.4 * sin(t * 9.0)))])
		"dust":
			var mode4 := String(p.get("mode", "dust"))
			var seed := floorf(t * 12.0)
			if mode4 == "dust":
				for i in 60:
					var pos := Vector2((_hash(seed + float(i) * 3.1) - 0.5) * W, (_hash(seed * 1.7 + float(i) * 5.3) - 0.5) * H)
					out.append(["circle", pos, 2.0 + _hash(float(i) + seed) * 4.0, _col(a1, 0.5 * env)])
			elif mode4 == "scratch":
				for i in 6:
					var x5 := (_hash(seed * 2.1 + float(i) * 7.3) - 0.5) * W
					var l0 := _hash(seed + float(i) * 1.9) * 400.0 + 200.0
					var y6 := (_hash(seed * 4.3 + float(i)) - 0.5) * H
					out.append(["line", Vector2(x5, y6), Vector2(x5 + 4.0, y6 + l0), _col(a1, 0.45 * env), 2.0])
			else:
				var bx := -W * 0.5 + fposmod(u * 3.0, 1.0) * W
				for k in 5:
					out.append(["rect", Rect2(bx - 160.0 + float(k) * 25.0, -H * 0.5, 160.0 - float(k) * 25.0, H), _col(a1 if k % 2 == 0 else a2, 0.2 * env)])
		"vhs":
			var mode5 := String(p.get("mode", "track"))
			if mode5 == "lines" or mode5 == "track":
				for i in 90:
					out.append(["rect", Rect2(-W * 0.5, -H * 0.5 + float(i) * 12.0, W, 4.0), _col(a1, 0.10 * env)])
			if mode5 == "track":
				var by := fposmod(t * 0.25, 1.0) * H - H * 0.5
				out.append(["rect", Rect2(-W * 0.5, by, W, 28.0 + 30.0 * sin(t * 5.0) * sin(t * 5.0)), _col(a2, 0.22 * env)])
				var jit := floorf(t * 14.0)
				for i in 4:
					var yy := (_hash(jit + float(i) * 2.0) - 0.5) * H
					out.append(["rect", Rect2(-W * 0.5, yy, W, 6.0), _col(a1, 0.3 * env)])
			if mode5 == "drift":
				var jit2 := floorf(t * 8.0)
				for i in 5:
					var bw := 300.0 + _hash(jit2 + float(i)) * 700.0
					out.append(["rect", Rect2((_hash(jit2 * 2.0 + float(i) * 3.0) - 0.5) * W, (_hash(jit2 + float(i) * 7.0) - 0.5) * H, bw, 36.0), _col(a1 if i % 2 == 0 else a2, 0.3 * env)])
				out.append(["rect", Rect2(-W * 0.5 + 12.0 * sin(t * 3.0), -H * 0.5, 8.0, H), _col("#ff2d55", 0.12 * env)])
				out.append(["rect", Rect2(W * 0.5 - 20.0 - 12.0 * sin(t * 3.0), -H * 0.5, 8.0, H), _col("#00e5ff", 0.12 * env)])
		"cinema":
			var mode6 := String(p.get("mode", "bars"))
			var k10 := _eo(u / 0.15) * (1.0 - _io((u - 0.88) / 0.12))
			if mode6 == "bars":
				var bar := float(p.get("bar", 130.0))
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5 - bar * (1.0 - k10), W, bar), _col("#000000")])
				out.append(["rect", Rect2(-W * 0.5, H * 0.5 - bar * k10, W, bar), _col("#000000")])
				out.append(["ring", Vector2.ZERO, 1180.0, _col("#000000", 0.35 * k10), 560.0])
			else:
				var b := 70.0 * k10
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, W, b), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, H * 0.5 - b * 2.2, W, b * 2.2), _col(a1)])
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, b, H), _col(a1)])
				out.append(["rect", Rect2(W * 0.5 - b, -H * 0.5, b, H), _col(a1)])
		"bokeh":
			var n2 := int(p.get("n", 18))
			var size := float(p.get("size", 70.0))
			var rise := float(p.get("rise", 40.0))
			for i in n2:
				var bx2 := (_hash(float(i) * 3.7) - 0.5) * W + sin(t * 0.6 + float(i)) * 40.0
				var by2 := fposmod(_hash(float(i) * 6.1) * H - t * rise * (0.5 + _hash(float(i))) , H + 200.0) - H * 0.5 - 100.0
				var rad := size * (0.5 + _hash(float(i) * 9.7))
				out.append(["circle", Vector2(bx2, by2), rad, _col(a1 if i % 3 != 0 else a2, 0.22 * env)])
				if size > 40.0:
					out.append(["ring", Vector2(bx2, by2), rad, _col(a2, 0.25 * env), 3.0])
		# ------------------------------------------------------------------------------------------ backgrounds
		"blobs":
			var n3 := int(p.get("n", 6))
			if bool(p.get("stars", false)):
				for i in 90:
					var sx := fposmod((_hash(float(i) * 4.3) - 0.5) * W - t * (10.0 + _hash(float(i)) * 40.0) + W * 0.5, W) - W * 0.5
					out.append(["circle", Vector2(sx, (_hash(float(i) * 9.1) - 0.5) * H), 2.0 + _hash(float(i) * 2.2) * 4.0 * (0.6 + 0.4 * sin(t * 3.0 + float(i))), _col(tc, 0.8)])
			for i in n3:
				var c := Vector2(sin(t * (0.25 + _hash(float(i)) * 0.3) + float(i) * 2.0) * 700.0, cos(t * (0.2 + _hash(float(i) * 3.0) * 0.3) + float(i)) * 380.0)
				for layer in 5:
					out.append(["circle", c, 130.0 + float(layer) * 55.0 + _hash(float(i) * 7.0) * 80.0, _col(a1 if i % 2 == 0 else a2, 0.07)])
		"stripes":
			var n4 := int(p.get("n", 12))
			var ang := float(p.get("ang", 0.6))
			var dv := Vector2(cos(ang), sin(ang))
			var pv := Vector2(-dv.y, dv.x)
			var wb := 2800.0 / float(n4)
			var off := fposmod(t * 90.0, wb * 2.0)
			for i in n4 + 2:
				var cpos := pv * (-1500.0 + float(i) * wb * 2.0 + off)
				out.append(["poly", PackedVector2Array([cpos - dv * 2200.0 - pv * wb * 0.5, cpos + dv * 2200.0 - pv * wb * 0.5, cpos + dv * 2200.0 + pv * wb * 0.5, cpos - dv * 2200.0 + pv * wb * 0.5]), _col(a1 if i % 2 == 0 else a2, 0.55)])
		"floaters":
			var sides := int(p.get("sides", 4))
			var n5 := int(p.get("n", 14))
			for i in n5:
				var x6 := (_hash(float(i) * 3.3) - 0.5) * W
				var y7 := fposmod(_hash(float(i) * 5.9) * H - t * (30.0 + _hash(float(i)) * 50.0), H + 300.0) - H * 0.5 - 150.0
				var r := 40.0 + _hash(float(i) * 8.1) * 90.0
				_outline(out, _ngon(Vector2(x6, y7), r, sides, t * (0.3 + _hash(float(i))) * (1.0 if i % 2 == 0 else -1.0)), _col(a1 if i % 2 == 0 else a2, 0.7), 5.0)
		"waves":
			var n6 := int(p.get("n", 7))
			var amp := float(p.get("amp", 50.0))
			for i in n6:
				var pts := PackedVector2Array()
				var y8 := -H * 0.4 + H * 0.8 * float(i) / float(maxi(1, n6 - 1))
				for k in 41:
					var xx := -W * 0.5 + W * float(k) / 40.0
					pts.append(Vector2(xx, y8 + sin(xx * 0.004 + t * 0.9 + float(i) * 0.6) * amp))
				for k in 40:
					out.append(["line", pts[k], pts[k + 1], _col(a1 if i % 2 == 0 else a2, 0.7), 4.0])
		"rain":
			var n7 := int(p.get("n", 70))
			var ln := float(p.get("len", 110.0))
			var sl := float(p.get("slant", 0.15))
			for i in n7:
				var spd := 500.0 + _hash(float(i) * 2.7) * 600.0
				var x7 := (_hash(float(i) * 3.9) - 0.5) * (W + 400.0)
				var y9 := fposmod(_hash(float(i) * 8.3) * (H + 400.0) + t * spd, H + 400.0) - H * 0.5 - 200.0
				var a := Vector2(x7 + y9 * sl, y9)
				out.append(["line", a, a - Vector2(sl, 1.0).normalized() * ln, _col(a1 if i % 4 != 0 else a2, 0.55), 3.0])
		# ------------------------------------------------------------------------------------------ social
		"pill":
			var k11 := _back(u / 0.15) * (1.0 - _io((u - 0.85) / 0.15))
			var x8 := float(p.get("x", 0.0))
			var y10 := float(p.get("y", 380.0))
			var label := String(p.get("label", "SUBSCRIBE"))
			var wp := (260.0 + float(label.length()) * 20.0) * k11
			out.append(["rect", Rect2(x8 - wp * 0.5, y10 - 50.0 * k11, wp, 100.0 * k11), _col(a1)])
			out.append(["circle", Vector2(x8 - wp * 0.5, y10), 50.0 * k11, _col(a1)])
			out.append(["circle", Vector2(x8 + wp * 0.5, y10), 50.0 * k11, _col(a1)])
			out.append(["text", Vector2(x8, y10), label, 52, _col(tc, k11)])
			var click := clampf((u - 0.45) / 0.15, 0.0, 1.0)
			var cur := Vector2(x8 + 150.0 - click * 90.0 + (1.0 - click) * 140.0, y10 + 130.0 - click * 90.0)
			out.append(["poly", PackedVector2Array([cur, cur + Vector2(0, 62.0), cur + Vector2(17.0, 48.0), cur + Vector2(42.0, 46.0)]), _col("#ffffff", k11)])
			if click > 0.95 and u < 0.65:
				out.append(["ring", Vector2(cur.x, cur.y), 20.0 + (u - 0.6) * 800.0, _col(a2, 0.6), 4.0])
		"bubble":
			var k12 := _back(u / 0.14) * (1.0 - _io((u - 0.86) / 0.14))
			var x9 := float(p.get("x", 0.0))
			var y11 := float(p.get("y", 300.0))
			var lb := String(p.get("label", "HELLO"))
			var wb2: float = (240.0 + float(lb.length()) * 24.0) * k12
			out.append(["rect", Rect2(x9 - wb2 * 0.5, y11 - 60.0 * k12, wb2, 120.0 * k12), _col(a1)])
			out.append(["poly", PackedVector2Array([Vector2(x9 - 40.0 * k12, y11 + 58.0 * k12), Vector2(x9 + 40.0 * k12, y11 + 58.0 * k12), Vector2(x9 - 10.0 * k12, y11 + 120.0 * k12)]), _col(a1)])
			out.append(["text", Vector2(x9, y11), lb, 46, _col(bg if _lum(a1) > 0.6 else tc, k12)])
		"arrow":
			var k13 := _eo(u / 0.12) * (1.0 - _io((u - 0.86) / 0.14))
			var ang2 := float(p.get("ang", 0.0))
			var bob := sin(t * 6.0) * 26.0
			var c2 := Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
			var dir := Vector2.from_angle(ang2)
			var side := Vector2(-dir.y, dir.x)
			var tip := c2 + dir * (140.0 + bob)
			out.append(["poly", PackedVector2Array([tip, tip - dir * 90.0 + side * 80.0, tip - dir * 90.0 + side * 30.0, tip - dir * 260.0 + side * 30.0, tip - dir * 260.0 - side * 30.0, tip - dir * 90.0 - side * 30.0, tip - dir * 90.0 - side * 80.0]), _col(a1, k13)])
			var tp := c2 - dir * 330.0
			out.append(["text", tp, String(p.get("label", "")), 46, _col(a2, k13)])
		_:
			pass
	return out


static func _lum(hex: String) -> float:
	var c := Color.from_string(hex, Color.BLACK)
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
