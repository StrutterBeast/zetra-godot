@tool
extends RefCounted
## FilmCraft intros: 60 full-frame video openings (the kind you put at the start of a video), plus your own.
##
## An opening is a short animated scene (light sweeps, rings, panels, warp speed, a countdown, a retro sunset...)
## that fills the whole picture and ends by revealing your title and an optional subtitle. It is drawn from plain
## shapes, so the Effects tab boxes, the Program monitor and the export all show exactly the same picture.
##
## scene() turns (kind, settings, time) into a list of shapes. shapes_signature() paints those shapes onto a coarse
## grid so a test can prove that no two of the 60 look alike.
##
## Definition: {"id", "name", "group", "scene" (kind), "p" (settings of that kind), "pal" (palette name),
##   "bg" / "c1" / "c2" colours, "dur" seconds, "tstart" when the title appears, "tdef" (text motion), "custom"}

const Intros := preload("res://addons/zetra_blue/filmcraft/fc_intros.gd")
const Packs := preload("res://addons/zetra_blue/filmcraft/fc_packs.gd")

const W := 1920.0
const H := 1080.0

## background, accent 1, accent 2, text
const PALETTES: Dictionary = {
	"Midnight": ["#0b0d1a", "#4f7cff", "#9be7ff", "#ffffff"],
	"Gold": ["#120d05", "#f2c94c", "#ff9f1c", "#fff6dc"],
	"Crimson": ["#12060a", "#e63946", "#ff8fa3", "#ffffff"],
	"Emerald": ["#04120c", "#2ecc71", "#a8ffd0", "#f2fff7"],
	"Violet": ["#0e0716", "#9b5de5", "#f15bb5", "#ffffff"],
	"Ice": ["#06121a", "#48cae4", "#caf0f8", "#ffffff"],
	"Sunset": ["#160a0f", "#ff5e5b", "#ffd166", "#fff4e0"],
	"Mono": ["#0a0a0a", "#d9d9d9", "#7a7a7a", "#ffffff"],
	"Neon": ["#07050f", "#00f5d4", "#ff2e93", "#ffffff"],
	"Paper": ["#f1ece0", "#1d3557", "#e63946", "#14213d"],
}

## One entry per scene kind: its three variants as [name, palette, settings].
const KINDS: Array = [
	["rings", "Light Rings", [
		["Ripple Open", "Midnight", {"n": 7, "sides": 0, "dir": 1.0, "thick": 8.0, "dly": 0.14}],
		["Collapse", "Gold", {"n": 9, "sides": 0, "dir": -1.0, "thick": 5.0, "dly": 0.1}],
		["Hex Pulse", "Neon", {"n": 6, "sides": 6, "dir": 1.0, "thick": 7.0, "dly": 0.18, "spin": 0.6}]]],
	["panels", "Colour Panels", [
		["Blinds Up", "Crimson", {"n": 8, "orient": "v", "alt": true, "stag": 0.05}],
		["Shutter Wipe", "Ice", {"n": 5, "orient": "h", "alt": false, "stag": 0.08}],
		["Domino Cover", "Emerald", {"n": 12, "orient": "v", "alt": false, "stag": 0.03}]]],
	["burst", "Particle Burst", [
		["Confetti Pop", "Sunset", {"n": 90, "shape": "square", "speed": 900.0}],
		["Spark Shower", "Gold", {"n": 120, "shape": "streak", "speed": 1200.0}],
		["Bubble Bloom", "Ice", {"n": 50, "shape": "dot", "speed": 520.0}]]],
	["warp", "Warp Speed", [
		["Hyperspace", "Midnight", {"n": 140, "mode": "lines", "speed": 1.0}],
		["Tunnel Dive", "Violet", {"n": 18, "mode": "tunnel", "speed": 1.0}],
		["Light Speed Slow", "Mono", {"n": 80, "mode": "lines", "speed": 0.5}]]],
	["grid", "Dot Grid", [
		["Radar Dots", "Emerald", {"cols": 24, "rows": 14, "mode": "radial", "freq": 0.012}],
		["Scanline Dots", "Neon", {"cols": 32, "rows": 18, "mode": "x", "freq": 0.008}],
		["Diagonal Wave", "Sunset", {"cols": 16, "rows": 9, "mode": "diag", "freq": 0.01}]]],
	["eq", "Sound Bars", [
		["Equalizer", "Neon", {"n": 32, "mirror": false}],
		["Mirror Bars", "Violet", {"n": 24, "mirror": true}],
		["Chunky Bars", "Gold", {"n": 12, "mirror": false, "wide": true}]]],
	["blocks", "Falling Blocks", [
		["Stack Up", "Crimson", {"cols": 12, "rows": 6, "dir": 1.0}],
		["Block Rain", "Ice", {"cols": 8, "rows": 4, "dir": 1.0, "big": true}],
		["Rise Up Blocks", "Emerald", {"cols": 16, "rows": 8, "dir": -1.0}]]],
	["polyspin", "Spinning Shapes", [
		["Triangle Forge", "Gold", {"sides": 3, "layers": 3, "spd": 0.6}],
		["Hexagon Lock", "Midnight", {"sides": 6, "layers": 4, "spd": 0.4}],
		["Square Vortex", "Violet", {"sides": 4, "layers": 6, "spd": 0.9}]]],
	["doors", "Opening Doors", [
		["Vault Doors", "Mono", {"orient": "v"}],
		["Garage Open", "Sunset", {"orient": "h"}],
		["Four Corners", "Ice", {"orient": "quad"}]]],
	["synth", "Retro Sunset", [
		["Synthwave Drive", "Neon", {"sun_y": -120.0, "speed": 1.0, "mode": "grid"}],
		["Slow Horizon", "Sunset", {"sun_y": -40.0, "speed": 0.5, "mode": "rays"}],
		["Night Highway", "Violet", {"sun_y": -220.0, "speed": 1.6, "mode": "road"}]]],
	["static", "TV Static", [
		["Signal Found", "Mono", {"density": 160, "smode": "snow"}],
		["Channel Flip", "Neon", {"density": 90, "smode": "bars", "bars": 7}],
		["Snow Storm", "Ice", {"density": 90, "smode": "dots"}]]],
	["liquid", "Liquid Fill", [
		["Tide Rise", "Ice", {"dir": "up", "amp": 40.0, "freq": 5.0}],
		["Pour Down", "Gold", {"dir": "down", "amp": 28.0, "freq": 7.0}],
		["Side Flood", "Emerald", {"dir": "side", "amp": 50.0, "freq": 4.0}]]],
	["spots", "Spotlights", [
		["Premiere Night", "Gold", {"n": 3, "base": 0.0}],
		["Searchlights", "Midnight", {"n": 2, "base": 0.6}],
		["Stage Fan", "Crimson", {"n": 5, "base": -0.4}]]],
	["countdown", "Countdown", [
		["Film Leader", "Mono", {"from": 3, "ring": true, "cm": "leader"}],
		["Launch Count", "Sunset", {"from": 5, "ring": true, "cm": "launch"}],
		["Quick Three", "Neon", {"from": 3, "ring": false, "cm": "quick"}]]],
	["finder", "Viewfinder", [
		["Camera Focus", "Mono", {"inset": 260.0, "rec": true}],
		["Wide Frame", "Emerald", {"inset": 120.0, "rec": false}],
		["Tight Focus", "Crimson", {"inset": 420.0, "rec": true}]]],
	["firework", "Fireworks", [
		["Fireworks Night", "Midnight", {"bursts": 4, "sparks": 28}],
		["Grand Finale", "Gold", {"bursts": 7, "sparks": 20}],
		["Single Bloom", "Violet", {"bursts": 1, "sparks": 60}]]],
	["orbit", "Orbiting Dots", [
		["Atom", "Ice", {"n": 6, "rx": 520.0, "ry": 190.0}],
		["Planet Ring", "Gold", {"n": 24, "rx": 420.0, "ry": 420.0}],
		["Swarm", "Neon", {"n": 40, "rx": 700.0, "ry": 300.0}]]],
	["film", "Film Strip", [
		["Reel Roll", "Gold", {"frames": 6, "dir": 1.0, "mode": "h"}],
		["Vertical Reel", "Mono", {"frames": 4, "dir": -1.0, "mode": "v"}],
		["Contact Sheet", "Paper", {"frames": 9, "dir": 1.0, "mode": "sheet"}]]],
	["diag", "Diagonal Sweeps", [
		["Stripe Sweep", "Crimson", {"n": 6, "ang": 0.5}],
		["Steep Slash", "Neon", {"n": 4, "ang": 1.0}],
		["Shallow Slide", "Midnight", {"n": 9, "ang": 0.2}]]],
	["tiles", "Mosaic Tiles", [
		["Mosaic Flip", "Violet", {"cols": 16, "rows": 9}],
		["Pixel Reveal", "Emerald", {"cols": 32, "rows": 18}],
		["Big Tiles", "Sunset", {"cols": 6, "rows": 4}]]],
]

static var _builtin: Array = []


# ---------------------------------------------------------------------------------------------- catalog

static func builtin() -> Array:
	if _builtin.is_empty():
		var texts: Array = Intros.builtin()
		var n := 0
		for k in KINDS:
			var kind: Array = k
			for v in kind[2]:
				var row: Array = v
				var pal: Array = PALETTES[String(row[1])]
				var td: Dictionary = (texts[(n * 7 + 3) % texts.size()] as Dictionary).duplicate(true)
				td["c1"] = String(pal[3])
				td["c2"] = String(pal[2])
				td["deco"] = "none"
				td["fx"] = "none"
				td["glow"] = false
				td["caps"] = true
				td["track"] = 0.08
				_builtin.append({
					"id": "op_%02d" % n, "name": String(row[0]), "group": String(kind[1]), "scene": String(kind[0]),
					"p": (row[2] as Dictionary).duplicate(), "pal": String(row[1]),
					"bg": String(pal[0]), "c1": String(pal[1]), "c2": String(pal[2]), "tc": String(pal[3]),
					"dur": 6.0, "tstart": 1.6 + float(n % 4) * 0.25, "tdef": td, "custom": false, "cat": "Intros",
				})
				n += 1
		for cat in Packs.CATS:
			var ca: Array = cat
			var meta: Dictionary = ca[1]
			for k in ca[2]:
				var kind: Array = k
				for v in kind[2]:
					var row: Array = v
					var pal: Array = PALETTES[String(row[1])]
					var td: Dictionary = (texts[(n * 5 + 1) % texts.size()] as Dictionary).duplicate(true)
					td["c1"] = String(pal[3])
					td["c2"] = String(pal[2])
					td["deco"] = "none"
					td["fx"] = "none"
					td["glow"] = false
					td["track"] = 0.04
					_builtin.append({
						"id": "op_%02d" % n, "name": String(row[0]), "group": String(kind[1]), "scene": String(kind[0]),
						"p": (row[2] as Dictionary).duplicate(), "pal": String(row[1]),
						"bg": String(pal[0]), "c1": String(pal[1]), "c2": String(pal[2]), "tc": String(pal[3]),
						"dur": float(meta["dur"]), "tstart": float(meta["tstart"]), "tdef": td, "custom": false, "cat": String(ca[0]),
						"tpos": (meta["tpos"] as Array).duplicate(), "nobg": bool(meta["nobg"]), "notext": bool(meta["notext"]),
					})
					if String(ca[0]) == "Lower Thirds":
						(_builtin[-1]["tpos"] as Array)[0] = float((row[2] as Dictionary).get("x", -420.0))
						(_builtin[-1]["tpos"] as Array)[1] = float((row[2] as Dictionary).get("y", 345.0))
						_builtin[-1]["size"] = 70
					n += 1
	return _builtin


static func all() -> Array:
	return builtin()


static func find(id: String) -> Dictionary:
	for d in builtin():
		if String((d as Dictionary)["id"]) == id:
			return d
	return {}


static func duration(d: Dictionary) -> float:
	return maxf(2.0, float(d.get("dur", 6.0)))


# ---------------------------------------------------------------------------------------------- helpers

static func _hash(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


static func _eo(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


static func _io(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _col(hex: String, a: float = 1.0) -> Color:
	var c := Color.from_string(hex, Color.WHITE)
	c.a *= clampf(a, 0.0, 1.0)
	return c


static func _ngon(center: Vector2, r: float, sides: int, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(center + Vector2.from_angle(rot + TAU * float(i) / float(sides)) * r)
	return out


## Outline of a polygon as line shapes.
static func _outline(out: Array, pts: PackedVector2Array, col: Color, w: float, upto: float = 1.0) -> void:
	var n := pts.size()
	var edges := upto * float(n)
	for i in n:
		var f := clampf(edges - float(i), 0.0, 1.0)
		if f <= 0.0:
			break
		var a := pts[i]
		var b := pts[(i + 1) % n]
		out.append(["line", a, a.lerp(b, f), col, w])


# ---------------------------------------------------------------------------------------------- scenes

## The shapes of the background scene at time t. A shape is ["rect", Rect2, Color], ["circle", pos, r, Color],
## ["ring", pos, r, Color, width], ["line", a, b, Color, width], ["poly", points, Color] or
## ["text", pos (centre), string, size, Color]. (0, 0) is the middle of the picture, 1920 x 1080.
static func scene(d: Dictionary, t: float) -> Array:
	var out: Array = []
	var p: Dictionary = d.get("p", {})
	var D := duration(d)
	var u := clampf(t / D, 0.0, 1.0)
	var a1 := String(d.get("c1", "#4f7cff"))
	var a2 := String(d.get("c2", "#9be7ff"))
	var bg := String(d.get("bg", "#0b0d1a"))
	match String(d.get("scene", "rings")):
		"rings":
			var n := int(p.get("n", 7))
			var dir := float(p.get("dir", 1.0))
			var sides := int(p.get("sides", 0))
			for i in n:
				var s := clampf((t - float(i) * float(p.get("dly", 0.14))) / (D * 0.5), 0.0, 1.0)
				if s <= 0.0 or s >= 1.0:
					continue
				var rad := (s if dir > 0.0 else 1.0 - s) * 1150.0
				var col := _col(a1 if i % 2 == 0 else a2, 1.0 - s)
				if sides == 0:
					out.append(["ring", Vector2.ZERO, maxf(rad, 4.0), col, float(p.get("thick", 8.0))])
				else:
					_outline(out, _ngon(Vector2.ZERO, maxf(rad, 4.0), sides, float(i) * 0.2 + t * float(p.get("spin", 0.5))), col, float(p.get("thick", 8.0)))
		"panels":
			var n2 := int(p.get("n", 8))
			var vert := String(p.get("orient", "v")) == "v"
			var stag := float(p.get("stag", 0.05))
			for i in n2:
				var ein := _eo((u - float(i) * stag) / 0.22)
				var eout := _eo((u - 0.5 - float(i) * stag) / 0.22)
				var ext := ein * (1.0 - eout)
				if ext <= 0.001:
					continue
				var col2 := _col(a1 if i % 2 == 0 else a2)
				var from_far := bool(p.get("alt", false)) and i % 2 == 1
				if vert:
					var w := W / float(n2)
					var x := -W * 0.5 + w * float(i)
					var hh := H * ext
					out.append(["rect", Rect2(x, (H * 0.5 - hh) if from_far else (-H * 0.5), w + 1.0, hh), col2])
				else:
					var hgt := H / float(n2)
					var y := -H * 0.5 + hgt * float(i)
					var ww := W * ext
					out.append(["rect", Rect2((W * 0.5 - ww) if from_far else (-W * 0.5), y, ww, hgt + 1.0), col2])
		"burst":
			var n3 := int(p.get("n", 90))
			var shape := String(p.get("shape", "dot"))
			var life := D * 0.75
			for i in n3:
				var ang := _hash(float(i) * 1.3) * TAU
				var spd := (0.35 + _hash(float(i) * 2.9) * 0.65) * float(p.get("speed", 900.0))
				var delay := _hash(float(i) * 4.1) * 0.5
				var s2 := clampf((t - 0.2 - delay) / life, 0.0, 1.0)
				if s2 <= 0.0:
					continue
				var dirv := Vector2.from_angle(ang)
				var pos := dirv * spd * _eo(s2) * 1.5 + Vector2(0, s2 * s2 * 260.0)
				var col3 := _col(a1 if i % 3 != 0 else a2, 1.0 - s2)
				var sz := 6.0 + _hash(float(i) * 5.7) * 14.0
				match shape:
					"square":
						out.append(["poly", _ngon(pos, sz * 1.1, 4, ang + s2 * 6.0), col3])
					"streak":
						out.append(["line", pos, pos - dirv * (40.0 + spd * 0.08) * (1.0 - s2), col3, 4.0])
					_:
						out.append(["circle", pos, sz, col3])
		"warp":
			var n4 := int(p.get("n", 140))
			var sp := float(p.get("speed", 1.0))
			var fade := 1.0 - _io((u - 0.75) / 0.25)
			for i in n4:
				var ang2 := _hash(float(i) * 3.3) * TAU
				var r0 := 30.0 + _hash(float(i) * 1.9) * 500.0
				var run: float = fposmod(t * sp * (0.6 + _hash(float(i) * 7.7)), 1.0)
				var rr := r0 + pow(run, 2.2) * 1300.0
				if String(p.get("mode", "lines")) == "tunnel":
					if i < 18:
						var z2: float = fposmod(float(i) / 18.0 - t * 0.35 * sp, 1.0)
						var side: float = 60.0 + pow(z2, 2.4) * 1700.0
						_outline(out, _ngon(Vector2.ZERO, side, 4, t * 0.3 + float(i) * 0.08), _col(a1 if i % 2 == 0 else a2, fade * (0.2 + z2 * 0.8)), 3.0 + z2 * 8.0)
					continue
				var dv := Vector2.from_angle(ang2)
				out.append(["line", dv * rr, dv * (rr + 20.0 + run * 220.0), _col(a1 if i % 4 != 0 else a2, fade * (0.3 + run * 0.7)), 2.0 + run * 4.0])
		"grid":
			var cols := int(p.get("cols", 24))
			var rows := int(p.get("rows", 14))
			var mode := String(p.get("mode", "radial"))
			var env := _io(u / 0.25) * (1.0 - _io((u - 0.8) / 0.2))
			for cx in cols:
				for cy in rows:
					var pos2 := Vector2(-W * 0.5 + (float(cx) + 0.5) * W / float(cols), -H * 0.5 + (float(cy) + 0.5) * H / float(rows))
					var dist := pos2.length()
					if mode == "x":
						dist = pos2.x + W * 0.5
					elif mode == "diag":
						dist = (pos2.x + pos2.y) + W * 0.5
					var wave := 0.5 + 0.5 * sin(dist * float(p.get("freq", 0.012)) * TAU * 0.5 - t * 4.0)
					var rad2 := (4.0 + wave * 0.22 * minf(W / float(cols), H / float(rows)) * 2.0) * env
					if rad2 > 0.5:
						out.append(["circle", pos2, rad2, _col(a1 if wave > 0.6 else a2, 0.35 + wave * 0.65)])
		"eq":
			var n5 := int(p.get("n", 32))
			var wide := bool(p.get("wide", false))
			var env2 := _io(u / 0.2) * (1.0 - _io((u - 0.62) / 0.2))
			var bw := W * 0.7 / float(n5)
			for i in n5:
				var hgt2 := (0.25 + 0.75 * absf(sin(t * (2.0 + _hash(float(i) * 2.1) * 4.0) + float(i)))) * H * 0.42 * env2 + 3.0
				var x2 := -W * 0.35 + bw * float(i)
				var wdt := bw * (0.9 if wide else 0.6)
				var col5 := _col(a1 if i % 2 == 0 else a2)
				if bool(p.get("mirror", false)):
					out.append(["rect", Rect2(x2, -hgt2, wdt, hgt2 * 2.0), col5])
				else:
					out.append(["rect", Rect2(x2, H * 0.3 - hgt2, wdt, hgt2), col5])
		"blocks":
			var cols2 := int(p.get("cols", 12))
			var rows2 := int(p.get("rows", 6))
			var cw := W / float(cols2)
			var ch := H / float(rows2)
			var dirb := float(p.get("dir", 1.0))
			var gone := _io((u - 0.62) / 0.2)
			for cx2 in cols2:
				for cy2 in rows2:
					var idx := cx2 * rows2 + cy2
					var delay2 := _hash(float(idx) * 1.7) * 0.3 + float(rows2 - cy2 if dirb > 0.0 else cy2) * 0.02
					var s3 := clampf((u - delay2 * 0.8) / 0.25, 0.0, 1.0)
					if s3 <= 0.0:
						continue
					var drop := (1.0 - _eo(s3)) * H * 1.2 * -dirb
					var sz2 := (1.0 - gone) * 0.96
					if sz2 <= 0.01:
						continue
					var rect := Rect2(-W * 0.5 + cw * float(cx2) + cw * (1.0 - sz2) * 0.5, -H * 0.5 + ch * float(cy2) + ch * (1.0 - sz2) * 0.5 + drop, cw * sz2, ch * sz2)
					out.append(["rect", rect, _col(a1 if (cx2 + cy2) % 2 == 0 else a2, 0.9)])
		"polyspin":
			var sides2 := int(p.get("sides", 4))
			var layers := int(p.get("layers", 3))
			var env3 := 1.0 - _io((u - 0.78) / 0.22)
			for k in layers:
				var draw := _eo((u - float(k) * 0.07) / 0.3)
				var rr2 := (150.0 + float(k) * 85.0) * (0.6 + 0.4 * _eo(u / 0.4))
				var rot := t * float(p.get("spd", 0.6)) * (1.0 if k % 2 == 0 else -1.0) + float(k) * 0.3
				_outline(out, _ngon(Vector2.ZERO, rr2, sides2, rot), _col(a1 if k % 2 == 0 else a2, env3), 7.0, draw)
		"doors":
			var open := _io((u - 0.18) / 0.45)
			var orient := String(p.get("orient", "v"))
			var cd := _col(a1)
			if orient == "v":
				var hw := W * 0.5 * (1.0 - open)
				out.append(["rect", Rect2(-W * 0.5, -H * 0.5, hw, H), cd])
				out.append(["rect", Rect2(W * 0.5 - hw, -H * 0.5, hw, H), cd])
				if open < 0.98:
					out.append(["rect", Rect2(-hw - 8.0 + 0.0, -H * 0.5, 8.0, H), _col(a2)])
					out.append(["rect", Rect2(hw * 0.0 + W * 0.5 - hw, -H * 0.5, 8.0, H), _col(a2)])
					out.append(["circle", Vector2(-hw * 0.5, 0), 90.0 * (1.0 - open), _col(a2)])
					out.append(["circle", Vector2(W * 0.5 - hw * 0.5, 0), 90.0 * (1.0 - open), _col(a2)])
			elif orient == "h":
				var slats := 8
				var sh := H / float(slats)
				for i in slats:
					var lift := _io((u - 0.15 - float(slats - 1 - i) * 0.03) / 0.35)
					var hgt3 := sh * (1.0 - lift)
					if hgt3 > 1.0:
						out.append(["rect", Rect2(-W * 0.5, -H * 0.5 + sh * float(i), W, hgt3 - 4.0), _col(a1 if i % 2 == 0 else a2)])
			else:
				var cs: Array = [Vector2(-W * 0.5, -H * 0.5), Vector2(W * 0.5, -H * 0.5), Vector2(W * 0.5, H * 0.5), Vector2(-W * 0.5, H * 0.5)]
				for i in 4:
					var cp: Vector2 = cs[i]
					var nx: Vector2 = cs[(i + 1) % 4]
					var push: Vector2 = ((cp + nx) * 0.5).normalized() * open * 1500.0
					if open < 0.98:
						out.append(["poly", PackedVector2Array([cp + push, nx + push, Vector2.ZERO + push]), _col(a1 if i % 2 == 0 else a2)])
		"synth":
			var env4 := _io(u / 0.2) * (1.0 - _io((u - 0.85) / 0.15))
			var hor := float(p.get("sun_y", -120.0)) + 260.0
			var sun_r := 280.0
			var sun_c := Vector2(0.0, hor - sun_r * 0.55 - (1.0 - _eo(u / 0.35)) * 400.0)
			out.append(["circle", sun_c, sun_r, _col(a2, env4)])
			for i in 7:
				var yy := sun_c.y + 20.0 + float(i) * 38.0
				if yy < hor:
					out.append(["rect", Rect2(-sun_r, yy, sun_r * 2.0, 6.0 + float(i) * 3.0), _col(bg)])
			out.append(["rect", Rect2(-W * 0.5, hor, W, H * 0.5 - hor + 4.0), _col(bg)])
			out.append(["line", Vector2(-W * 0.5, hor), Vector2(W * 0.5, hor), _col(a1, env4), 4.0])
			var smode2 := String(p.get("mode", "grid"))
			if smode2 == "grid":
				for i in range(-12, 13):
					out.append(["line", Vector2(0, hor), Vector2(float(i) * 220.0, H * 0.5), _col(a1, env4 * 0.8), 2.0])
				for i in 9:
					var z := fposmod(float(i) / 9.0 - t * 0.4 * float(p.get("speed", 1.0)), 1.0)
					var yy2 := hor + pow(z, 2.0) * (H * 0.5 - hor)
					out.append(["line", Vector2(-W * 0.5, yy2), Vector2(W * 0.5, yy2), _col(a1, env4 * 0.8), 2.0 + z * 3.0])
			elif smode2 == "rays":
				for i in 24:
					var ar := PI + PI * float(i) / 23.0 + sin(t * 0.5) * 0.03
					out.append(["line", sun_c + Vector2.from_angle(ar) * (sun_r + 30.0), sun_c + Vector2.from_angle(ar) * (sun_r + 260.0 + 80.0 * sin(t * 2.0 + float(i))), _col(a1, env4 * 0.9), 6.0])
				for i in 5:
					var yw := hor + 40.0 + float(i) * 55.0
					out.append(["line", Vector2(-420.0 + sin(t * 2.0 + float(i)) * 60.0, yw), Vector2(420.0 + sin(t * 2.0 + float(i)) * 60.0, yw), _col(a2, env4 * 0.5), 6.0])
			else:
				out.append(["poly", PackedVector2Array([Vector2(-30.0, hor), Vector2(30.0, hor), Vector2(520.0, H * 0.5), Vector2(-520.0, H * 0.5)]), _col(a1, env4 * 0.25)])
				for i in 7:
					var z3: float = fposmod(float(i) / 7.0 - t * 0.5 * float(p.get("speed", 1.0)), 1.0)
					var y3: float = hor + pow(z3, 2.0) * (H * 0.5 - hor)
					var w3: float = 4.0 + z3 * 18.0
					out.append(["line", Vector2(0, y3), Vector2(0, y3 + 20.0 + z3 * 90.0), _col(a2, env4), w3])
					out.append(["line", Vector2(-40.0 - z3 * 520.0, y3), Vector2(-40.0 - z3 * 520.0, y3 - 40.0 - z3 * 260.0), _col(a1, env4), w3])
					out.append(["line", Vector2(40.0 + z3 * 520.0, y3), Vector2(40.0 + z3 * 520.0, y3 - 40.0 - z3 * 260.0), _col(a1, env4), w3])
		"static":
			var amt := (1.0 - _io((u - 0.15) / 0.5))
			var seed := floorf(t * 20.0)
			var smode := String(p.get("smode", "snow"))
			var n6 := int(float(p.get("density", 160)) * amt)
			if smode == "snow":
				for i in n6:
					var rx := (_hash(seed * 7.1 + float(i) * 1.3) - 0.5) * W
					var ry := (_hash(seed * 3.7 + float(i) * 2.9) - 0.5) * H
					out.append(["rect", Rect2(rx, ry, 14.0 + _hash(float(i) * 5.1 + seed) * 50.0, 10.0 + _hash(float(i) * 9.1) * 16.0), _col(a1 if i % 2 == 0 else a2, 0.6 * amt)])
			elif smode == "bars":
				for i in int(p.get("bars", 8)):
					var by := fposmod(_hash(float(i) * 11.0) + t * 0.6 * (0.5 + _hash(float(i))), 1.0) * H - H * 0.5
					out.append(["rect", Rect2(-W * 0.5, by, W, 30.0 + _hash(float(i) * 3.0) * 90.0), _col(a1 if i % 2 == 0 else a2, 0.8 * amt)])
			else:
				for i in n6:
					out.append(["circle", Vector2((_hash(seed * 7.1 + float(i) * 1.3) - 0.5) * W, (_hash(seed * 3.7 + float(i) * 2.9) - 0.5) * H), 5.0 + _hash(float(i)) * 6.0, _col(a1 if i % 2 == 0 else a2, 0.8 * amt)])
		"liquid":
			var level := 1.0 - _io((u - 0.05) / 0.5)
			var mode2 := String(p.get("dir", "up"))
			var out_phase := _io((u - 0.72) / 0.28)
			for layer in 2:
				var pts := PackedVector2Array()
				var amp := float(p.get("amp", 40.0)) * (1.0 if layer == 0 else 0.7)
				var ph := t * (2.0 + float(layer)) + float(layer) * 2.0
				var fr := float(p.get("freq", 5.0))
				var lv := clampf(level + float(layer) * 0.04, 0.0, 1.0)
				if mode2 == "up":
					var base_y := -H * 0.5 + H * (lv + out_phase * 0.0) - 0.0
					base_y = H * 0.5 - (1.0 - lv) * H * 1.15 - (out_phase * H * 1.2)
					for i in 25:
						var x3 := -W * 0.5 + W * float(i) / 24.0
						pts.append(Vector2(x3, base_y + sin(x3 / W * fr * TAU * 0.5 + ph) * amp))
					pts.append(Vector2(W * 0.5, H * 0.5 + 300.0))
					pts.append(Vector2(-W * 0.5, H * 0.5 + 300.0))
				elif mode2 == "down":
					var base_y2 := -H * 0.5 + (1.0 - lv) * -H * 1.15 + (1.0 - _io(u / 0.55)) * -H * 0.0
					base_y2 = -H * 0.5 - (lv) * H * 0.0 + (1.0 - lv) * 0.0
					var fill := _io((u - 0.05) / 0.5) * (1.0 - out_phase)
					base_y2 = -H * 0.5 + fill * H * 1.15 - (1.0 - _io((u - 0.72) / 0.28)) * 0.0
					for i in 25:
						var x4 := -W * 0.5 + W * float(i) / 24.0
						pts.append(Vector2(x4, base_y2 + sin(x4 / W * fr * TAU * 0.5 + ph) * amp))
					pts.append(Vector2(W * 0.5, -H * 0.5 - 300.0))
					pts.append(Vector2(-W * 0.5, -H * 0.5 - 300.0))
				else:
					var fill2 := _io((u - 0.05) / 0.5) * (1.0 - out_phase)
					var base_x := -W * 0.5 + fill2 * W * 1.15
					for i in 25:
						var y4 := -H * 0.5 + H * float(i) / 24.0
						pts.append(Vector2(base_x + sin(y4 / H * fr * TAU * 0.5 + ph) * amp, y4))
					pts.append(Vector2(-W * 0.5 - 300.0, H * 0.5))
					pts.append(Vector2(-W * 0.5 - 300.0, -H * 0.5))
				if pts.size() > 3 and out_phase < 0.98 and (mode2 != "up" or lv < 1.0):
					out.append(["poly", pts, _col(a1 if layer == 0 else a2, 0.85)])
		"spots":
			var n7 := int(p.get("n", 3))
			var env5 := _io(u / 0.15) * (1.0 - _io((u - 0.8) / 0.2))
			for i in n7:
				var from := Vector2(-W * 0.4 + W * 0.8 * float(i) / float(maxi(1, n7 - 1)) if n7 > 1 else 0.0, H * 0.55)
				var sweep := sin(t * 1.3 + float(i) * 1.7) * 0.5 + float(p.get("base", 0.0))
				var dirv2 := Vector2(sin(sweep), -cos(sweep))
				var perp := Vector2(-dirv2.y, dirv2.x)
				var tip := from + dirv2 * 1500.0
				out.append(["poly", PackedVector2Array([from + perp * 14.0, tip + perp * 220.0, tip - perp * 220.0, from - perp * 14.0]), _col(a1 if i % 2 == 0 else a2, 0.22 * env5)])
				out.append(["circle", from, 18.0, _col(a2, env5)])
		"countdown":
			var from_n := int(p.get("from", 3))
			var step_len := minf(D * 0.7, float(from_n) * 0.85) / float(from_n)
			var idx2 := mini(int(t / step_len), from_n - 1)
			var local := fposmod(t, step_len) / step_len
			var show := t < step_len * float(from_n)
			if show:
				var num := from_n - idx2
				var cm := String(p.get("cm", "leader"))
				if cm == "leader":
					out.append(["ring", Vector2.ZERO, 330.0, _col(a2, 0.4), 6.0])
					out.append(["ring", Vector2.ZERO, 330.0, _col(a1), 10.0])
					out.append(["line", Vector2(-W * 0.5, 0), Vector2(W * 0.5, 0), _col(a2, 0.35), 3.0])
					out.append(["line", Vector2(0, -H * 0.5), Vector2(0, H * 0.5), _col(a2, 0.35), 3.0])
					for i in 36:
						if float(i) / 36.0 > local:
							var ang3 := -PI * 0.5 + TAU * float(i) / 36.0
							out.append(["line", Vector2.from_angle(ang3) * 300.0, Vector2.from_angle(ang3) * 360.0, _col(bg, 0.9), 14.0])
				elif cm == "launch":
					for i in 60:
						var ang7 := -PI * 0.5 + TAU * float(i) / 60.0
						var done := float(i) / 60.0 <= local
						out.append(["line", Vector2.from_angle(ang7) * 420.0, Vector2.from_angle(ang7) * (500.0 if i % 5 == 0 else 460.0), _col(a1 if done else a2, 1.0 if done else 0.35), 6.0])
					out.append(["rect", Rect2(-460.0, 300.0, 920.0 * (1.0 - float(idx2) / float(from_n)), 14.0), _col(a1)])
				else:
					for i in 4:
						var side2 := 300.0 + float(i) * 130.0 * local + float(i) * 40.0
						_outline(out, _ngon(Vector2.ZERO, side2, 4, PI * 0.25), _col(a1 if i % 2 == 0 else a2, (1.0 - local) * 0.8), 8.0)
				out.append(["text", Vector2(0, 0), str(num), 420, _col(a1, 1.0 - local * 0.5)])
		"finder":
			var inset := float(p.get("inset", 260.0))
			var s4 := _eo(u / 0.35)
			var bx := W * 0.5 - inset * s4 - 60.0 * (1.0 - s4)
			var by2 := H * 0.5 - inset * 0.5 * s4 - 40.0 * (1.0 - s4)
			var env6 := 1.0 - _io((u - 0.82) / 0.18)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var cpos := Vector2(float(sx) * bx, float(sy) * by2)
					out.append(["line", cpos, cpos + Vector2(-float(sx) * 120.0, 0), _col(a1, env6), 8.0])
					out.append(["line", cpos, cpos + Vector2(0, -float(sy) * 120.0), _col(a1, env6), 8.0])
			out.append(["line", Vector2(-40, 0), Vector2(40, 0), _col(a2, env6), 4.0])
			out.append(["line", Vector2(0, -40), Vector2(0, 40), _col(a2, env6), 4.0])
			if bool(p.get("rec", true)) and fposmod(t, 1.0) < 0.6:
				out.append(["circle", Vector2(-bx + 40.0, -by2 + 60.0), 16.0, _col("#ff2d2d", env6)])
				out.append(["text", Vector2(-bx + 130.0, -by2 + 60.0), "REC", 40, _col(a1, env6)])
			out.append(["text", Vector2(bx - 150.0, by2 - 40.0), "00:00:%02d" % int(fposmod(t * 25.0, 60.0)), 36, _col(a1, env6)])
		"firework":
			var nb := int(p.get("bursts", 4))
			var sparks := int(p.get("sparks", 28))
			for b in nb:
				var t0 := 0.3 + float(b) * (D * 0.5 / float(maxi(1, nb)))
				var s5 := clampf((t - t0) / 1.6, 0.0, 1.0)
				if s5 <= 0.0 or s5 >= 1.0:
					continue
				var centre := Vector2((_hash(float(b) * 3.1) - 0.5) * W * 0.7, (_hash(float(b) * 6.7) - 0.7) * H * 0.55)
				if nb == 1:
					centre = Vector2(0, -60)
				for i in sparks:
					var ang4 := TAU * float(i) / float(sparks) + float(b)
					var reach := (300.0 + _hash(float(i) + float(b) * 9.0) * 180.0) * _eo(s5)
					var pos3 := centre + Vector2.from_angle(ang4) * reach + Vector2(0, s5 * s5 * 160.0)
					out.append(["line", pos3, pos3 - Vector2.from_angle(ang4) * 26.0 * (1.0 - s5), _col(a1 if i % 2 == 0 else a2, 1.0 - s5), 5.0])
		"orbit":
			var n8 := int(p.get("n", 6))
			var conv := _io((u - 0.45) / 0.3)
			var env7 := 1.0 - _io((u - 0.85) / 0.15)
			for i in n8:
				var ang5 := t * (1.2 + 0.6 * float(i % 3)) + TAU * float(i) / float(n8)
				var rx2 := float(p.get("rx", 520.0)) * (1.0 - conv * 0.65)
				var ry2 := float(p.get("ry", 190.0)) * (1.0 - conv * 0.65)
				var tilt := float(i) * 0.5 if n8 <= 8 else 0.0
				var v := Vector2(cos(ang5) * rx2, sin(ang5) * ry2).rotated(tilt)
				out.append(["circle", v, 14.0 + 6.0 * float(i % 3), _col(a1 if i % 2 == 0 else a2, env7)])
				out.append(["ring", Vector2.ZERO, 0.0001, _col(a1, 0.0), 1.0])
			if conv > 0.0:
				out.append(["ring", Vector2.ZERO, float(p.get("rx", 520.0)) * 0.35 * (0.6 + conv * 0.4), _col(a2, env7 * conv), 6.0])
		"film":
			var frames := int(p.get("frames", 6))
			var dirf := float(p.get("dir", 1.0))
			var fmode := String(p.get("mode", "h"))
			var env8 := _io(u / 0.15) * (1.0 - _io((u - 0.8) / 0.2))
			if fmode == "h":
				var fw := W / float(frames) * 1.2
				var off := fposmod(t * 320.0 * dirf, fw)
				out.append(["rect", Rect2(-W * 0.5, -230.0, W, 460.0), _col(a2, 0.9 * env8)])
				for i in frames + 2:
					var fx := -W * 0.5 - fw + float(i) * fw + off
					out.append(["rect", Rect2(fx + 18.0, -170.0, fw - 36.0, 340.0), _col(bg, env8)])
					out.append(["rect", Rect2(fx + 30.0, -154.0, fw - 60.0, 308.0), _col(a1, 0.22 * env8)])
					for h in 3:
						out.append(["rect", Rect2(fx + fw * (0.2 + 0.3 * float(h)), -214.0, 26.0, 22.0), _col(bg, env8)])
						out.append(["rect", Rect2(fx + fw * (0.2 + 0.3 * float(h)), 192.0, 26.0, 22.0), _col(bg, env8)])
			elif fmode == "v":
				var fh := H / float(frames) * 1.3
				var offv := fposmod(t * 300.0 * dirf, fh)
				out.append(["rect", Rect2(-330.0, -H * 0.5, 660.0, H), _col(a2, 0.9 * env8)])
				for i in frames + 2:
					var fy := -H * 0.5 - fh + float(i) * fh + offv
					out.append(["rect", Rect2(-270.0, fy + 16.0, 540.0, fh - 32.0), _col(bg, env8)])
					out.append(["rect", Rect2(-250.0, fy + 28.0, 500.0, fh - 56.0), _col(a1, 0.25 * env8)])
					for h in 2:
						out.append(["rect", Rect2(-312.0, fy + fh * (0.3 + 0.4 * float(h)), 22.0, 26.0), _col(bg, env8)])
						out.append(["rect", Rect2(290.0, fy + fh * (0.3 + 0.4 * float(h)), 22.0, 26.0), _col(bg, env8)])
			else:
				var cols4 := 3
				var rows4 := 3
				for cx4 in cols4:
					for cy4 in rows4:
						var k4 := cx4 + cy4 * cols4
						var sk := _eo((u - float(k4) * 0.05) / 0.2) * (1.0 - _eo((u - 0.6 - float(k4) * 0.02) / 0.2))
						if sk <= 0.01:
							continue
						var cc2 := Vector2(-400.0 + float(cx4) * 400.0, -300.0 + float(cy4) * 300.0)
						out.append(["rect", Rect2(cc2.x - 175.0 * sk, cc2.y - 125.0 * sk, 350.0 * sk, 250.0 * sk), _col(a2, 0.9)])
						out.append(["rect", Rect2(cc2.x - 155.0 * sk, cc2.y - 105.0 * sk, 310.0 * sk, 210.0 * sk), _col(a1 if k4 % 2 == 0 else bg, 0.5)])
		"diag":
			var n9 := int(p.get("n", 6))
			var ang6 := float(p.get("ang", 0.5))
			var dirv3 := Vector2(cos(ang6), -sin(ang6)).normalized()
			var perp2 := Vector2(-dirv3.y, dirv3.x)
			for i in n9:
				var ein2 := _eo((u - float(i) * 0.06) / 0.22)
				var eout2 := _eo((u - 0.5 - float(i) * 0.06) / 0.22)
				if ein2 <= 0.001:
					continue
				var wband := 2600.0 / float(n9)
				var centre_off := -1300.0 + wband * (float(i) + 0.5)
				var c0 := perp2 * centre_off
				var len_a := -1500.0 + 3000.0 * (ein2 - eout2) * 0.5
				var s0 := dirv3 * (-1500.0 + 3000.0 * eout2)
				var s1 := dirv3 * (-1500.0 + 3000.0 * ein2)
				if s1.distance_to(s0) < 2.0:
					continue
				var hw3 := perp2 * wband * 0.5
				out.append(["poly", PackedVector2Array([c0 + s0 - hw3, c0 + s1 - hw3, c0 + s1 + hw3, c0 + s0 + hw3]), _col(a1 if i % 2 == 0 else a2, 0.95)])
				len_a = 0.0
		"tiles":
			var cols3 := int(p.get("cols", 16))
			var rows3 := int(p.get("rows", 9))
			var cw2 := W / float(cols3)
			var ch2 := H / float(rows3)
			for cx3 in cols3:
				for cy3 in rows3:
					var idx3 := cx3 * rows3 + cy3
					var order := _hash(float(idx3) * 2.3) * 0.45
					var sin_ := _eo((u - order * 0.5) / 0.2)
					var sout := _eo((u - 0.5 - order * 0.5) / 0.2)
					var sz3 := sin_ * (1.0 - sout)
					if sz3 <= 0.01:
						continue
					var cc := Vector2(-W * 0.5 + (float(cx3) + 0.5) * cw2, -H * 0.5 + (float(cy3) + 0.5) * ch2)
					out.append(["rect", Rect2(cc.x - cw2 * 0.5 * sz3, cc.y - ch2 * 0.5 * sz3, cw2 * sz3 + 1.0, ch2 * sz3 + 1.0), _col(a1 if (cx3 + cy3) % 2 == 0 else a2, 0.92)])
		_:
			return Packs.scene(d, t, D)
	return out


# ---------------------------------------------------------------------------------------------- drawing

static func _draw_shapes(ci: CanvasItem, font: Font, shapes: Array, op: float) -> void:
	for sh in shapes:
		var s: Array = sh
		match String(s[0]):
			"rect":
				var c: Color = s[2]
				if c.a > 0.001:
					ci.draw_rect(s[1], Color(c, c.a * op))
			"circle":
				var c2: Color = s[3]
				if c2.a > 0.001 and float(s[2]) > 0.0:
					ci.draw_circle(s[1], float(s[2]), Color(c2, c2.a * op))
			"ring":
				var c3: Color = s[3]
				if c3.a > 0.001 and float(s[2]) > 0.5:
					ci.draw_arc(s[1], float(s[2]), 0.0, TAU, 72, Color(c3, c3.a * op), float(s[4]))
			"line":
				var c4: Color = s[3]
				if c4.a > 0.001:
					ci.draw_line(s[1], s[2], Color(c4, c4.a * op), float(s[4]))
			"poly":
				var c5: Color = s[2]
				var pts: PackedVector2Array = s[1]
				if c5.a > 0.001 and pts.size() >= 3 and _area(pts) > 4.0:
					ci.draw_colored_polygon(pts, Color(c5, c5.a * op))
			"text":
				var c6: Color = s[4]
				if c6.a > 0.001 and font != null:
					var sz := int(s[3])
					var tw := font.get_string_size(String(s[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
					var pos: Vector2 = s[1]
					ci.draw_string(font, pos + Vector2(-tw * 0.5, float(sz) * 0.35), String(s[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(c6, c6.a * op))


static func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


## Draws the opening at time t: background, scene, then the title and subtitle. `base` puts (0, 0) at the middle of
## the picture (design size 1920 x 1080). The title uses one of the animated text motions.
static func paint(ci: CanvasItem, font: Font, base: Transform2D, d: Dictionary, text: String, sub: String, fs: int, t: float, canvas: Vector2, op: float) -> void:
	var D := duration(d)
	var out_fade := clampf((D - t) / 0.4, 0.0, 1.0)
	var o := op * out_fade
	ci.draw_set_transform_matrix(base)
	if not bool(d.get("nobg", false)):
		ci.draw_rect(Rect2(-canvas * 0.5, canvas), _col(String(d.get("bg", "#0b0d1a")), o))
	var k := maxf(canvas.x / W, canvas.y / H)
	ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO))
	_draw_shapes(ci, font, scene(d, t), o)
	var tt := t - float(d.get("tstart", 1.8))
	if tt >= 0.0 and text != "" and not bool(d.get("notext", false)):
		var td: Dictionary = d.get("tdef", {})
		var tp: Array = d.get("tpos", [0.0, 0.0])
		var tb := base * Transform2D(0.0, Vector2.ONE, 0.0, Vector2(float(tp[0]), float(tp[1])) * maxf(canvas.x / W, canvas.y / H))
		Intros.paint(ci, font, tb, td, text, sub, fs, tt, canvas, o)
	ci.draw_set_transform_matrix(base)


# ---------------------------------------------------------------------------------------------- uniqueness

## Paints the opening's shapes (not the title, not the colours) at a few moments onto a coarse grid. Two openings
## that look alike produce nearly the same grids.
static func shapes_signature(d: Dictionary) -> Array:
	var grids: Array = []
	var gw := 48
	var gh := 27
	var D := duration(d)
	for fr in [0.08, 0.18, 0.28, 0.38, 0.5, 0.62, 0.74, 0.86]:
		var cells := PackedByteArray()
		cells.resize(gw * gh)
		for sh in scene(d, D * fr):
			_mark(cells, gw, gh, sh)
		grids.append(cells)
	return grids


static func _mark(cells: PackedByteArray, gw: int, gh: int, sh: Array) -> void:
	var kind := String(sh[0])
	if kind == "text":
		var tpos: Vector2 = sh[1]
		var tw := float(String(sh[2]).length()) * float(sh[3]) * 0.55
		var trect := Rect2(tpos.x - tw * 0.5, tpos.y - float(sh[3]) * 0.5, tw, float(sh[3]))
		for cy in gh:
			for cx in gw:
				if trect.has_point(Vector2(-W * 0.5 + (float(cx) + 0.5) * W / float(gw), -H * 0.5 + (float(cy) + 0.5) * H / float(gh))):
					cells[cy * gw + cx] = 1
		return
	var cw := W / float(gw)
	var chh := H / float(gh)
	for cy in gh:
		for cx in gw:
			var c := Vector2(-W * 0.5 + (float(cx) + 0.5) * cw, -H * 0.5 + (float(cy) + 0.5) * chh)
			var hit := false
			match kind:
				"rect":
					hit = (sh[2] as Color).a >= 0.15 and (sh[1] as Rect2).abs().has_point(c)
				"circle":
					hit = c.distance_to(sh[1]) <= float(sh[2])
				"ring":
					hit = absf(c.distance_to(sh[1]) - float(sh[2])) <= maxf(float(sh[4]) * 0.5, 16.0)
				"line":
					var a: Vector2 = sh[1]
					var b: Vector2 = sh[2]
					var cp := Geometry2D.get_closest_point_to_segment(c, a, b)
					hit = c.distance_to(cp) <= maxf(float(sh[4]) * 0.5, 16.0)
				"poly":
					var pts: PackedVector2Array = sh[1]
					if pts.size() >= 3:
						hit = Geometry2D.is_point_in_polygon(c, pts)
			if hit:
				cells[cy * gw + cx] = 1


## 0 = identical pictures, 1 = nothing in common (average over the sampled moments of 1 - overlap / union).
static func distance(a: Array, b: Array) -> float:
	var total := 0.0
	var n := mini(a.size(), b.size())
	for i in n:
		var ga: PackedByteArray = a[i]
		var gb: PackedByteArray = b[i]
		var both := 0
		var either := 0
		for k in ga.size():
			var x := ga[k] > 0
			var y := gb[k] > 0
			if x and y:
				both += 1
			if x or y:
				either += 1
		total += 1.0 - float(both) / float(maxi(1, either)) if either > 0 else 0.0
	return total / float(maxi(1, n))
