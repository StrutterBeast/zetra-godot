@tool
extends RefCounted
## FilmCraft intros: 60 built-in animated title intros plus the ones you create yourself.
##
## An intro is a title clip with an "intro" id (and an optional "sub" subtitle line). The same paint() routine
## draws it in the Effects tab boxes, the Program monitor and, frame by frame, the export, so what you see is
## what you get. Your own intros are kept in user:// (this editor only), not in the project.
##
## Every built-in has its OWN motion: a mechanic (fly, flip, swing, orbit, scatter, scramble, slot, glitch...) with
## its own direction, letter order, easing, rotation, scale, skew, trail and an optional overlay effect (flash, ring,
## sweep, bars, scan, burst, frame, corners). glyph_state() is the one function that turns those settings into the
## position / rotation / scale / opacity of each letter at time t, and signature() samples it so a test can prove
## that no two intros move alike.
##
## Definition: {"id", "name", "group", "anim" (mechanic), "c1" / "c2" colours, "deco", "glow", "caps", "track",
##   "speed", "dir", "fx", "custom", plus motion settings: order, spread, gdur, ease, dx, dy, dxw, rot, sc0, sx0,
##   sy0, sk, zf, radx, rnd, arc, rad, pivot, amp, freq, ghost, alt, flick, strength, wdir, ak}


## Mechanics you can pick when creating your own intro: id, name. (The first 12 are the original names and keep working.)
const ANIMS: Array = [
	["rise", "Rise"], ["type", "Typewriter"], ["zoom", "Zoom"], ["slide", "Slide"], ["drop", "Drop"], ["spread", "Spread"],
	["wipe", "Wipe"], ["spin", "Spin"], ["glitch", "Glitch"], ["neon", "Neon On"], ["split", "Split"], ["wave", "Wave"],
	["scramble", "Scramble"], ["slot", "Slot Roll"], ["flip", "Card Flip"], ["swing", "Swing"], ["orbit", "Orbit"],
	["scatter", "Scatter"], ["elastic", "Elastic Pop"], ["whip", "Whip"], ["strobe", "Strobe Cut"], ["pulse", "Heartbeat"],
]

const DECOS := ["none", "bar", "box", "brackets", "lines", "dot"]

## Overlay effects drawn on top of the title.
const FXS := ["none", "flash", "ring", "sweep", "bars", "scan", "burst", "frame", "corners"]

## name, text colour, accent colour, decoration, glow, capitals, letter spacing
const LOOKS: Dictionary = {
	"Classic": ["#ffffff", "#f2c94c", "bar", false, false, 0.0],
	"Neon": ["#7ef9ff", "#ff3df2", "none", true, true, 0.04],
	"Cinema": ["#f5efe0", "#c23b3b", "lines", false, true, 0.12],
	"Retro": ["#ffd166", "#ef476f", "box", false, true, 0.06],
	"Mono": ["#ffffff", "#9a9a9a", "brackets", false, false, 0.02],
	"Sunset": ["#ffd9a8", "#ff5e7e", "bar", true, false, 0.02],
	"Ocean": ["#d6f6ff", "#2f9bff", "lines", false, false, 0.03],
	"Forest": ["#e6ffe0", "#43c463", "dot", false, true, 0.05],
	"Royal": ["#f4e3ff", "#b46cff", "brackets", true, false, 0.04],
	"Ember": ["#fff1d6", "#ff7a18", "box", true, true, 0.05],
}

## The 60 built-in intros. [group, name, look, mechanic, motion settings, overlay effect]
const ROWS: Array = [
	# ---- Rise and drop ----
	["Rise & Drop", "Skyline Rise", "Classic", "fly", {"dy": 0.9, "order": "ltr", "ease": "out"}, "none"],
	["Rise & Drop", "Elevator Down", "Ocean", "fly", {"dy": -1.3, "order": "center", "ease": "back", "spread": 0.45}, "none"],
	["Rise & Drop", "Rain Fall", "Mono", "fly", {"dy": -3.2, "order": "rand", "ease": "out", "spread": 0.8, "gdur": 0.7}, "none"],
	["Rise & Drop", "Rubber Drop", "Retro", "fly", {"dy": -2.4, "order": "ltr", "ease": "bounce", "spread": 0.45}, "flash"],
	["Rise & Drop", "Launch Pad", "Ember", "fly", {"dy": 3.0, "order": "ltr", "ease": "expo", "spread": 0.35, "gdur": 0.5}, "burst"],
	["Rise & Drop", "Falling Leaves", "Forest", "fly", {"dy": -3.0, "rot": 2.0, "rnd": 1.6, "order": "rand", "ease": "out", "spread": 0.9, "gdur": 0.9}, "none"],
	["Rise & Drop", "Domino Tip", "Ocean", "swing", {"pivot": -0.55, "rot": -1.5708, "order": "ltr", "ease": "bounce", "spread": 0.6}, "none"],
	["Rise & Drop", "Stairs", "Mono", "fly", {"dx": -1.6, "dy": 1.6, "order": "ltr", "ease": "lin", "spread": 0.7, "gdur": 0.45}, "none"],
	# ---- Slides and zooms ----
	["Slides & Zooms", "Slide Left", "Cinema", "fly", {"dxw": -0.6, "order": "whole", "ease": "out", "spread": 0.0, "gdur": 1.0}, "bars"],
	["Slides & Zooms", "Slide Right Stack", "Ember", "fly", {"dxw": 0.6, "order": "rtl", "ease": "expo", "spread": 0.4, "gdur": 0.7}, "sweep"],
	["Slides & Zooms", "Zoom Through", "Neon", "fly", {"zf": 3.4, "order": "whole", "spread": 0.0, "gdur": 1.1, "ease": "out"}, "ring"],
	["Slides & Zooms", "Grow From Dot", "Royal", "fly", {"zf": 0.05, "order": "whole", "spread": 0.0, "gdur": 1.2, "ease": "back"}, "flash"],
	["Slides & Zooms", "Crash Zoom", "Cinema", "fly", {"zf": 6.0, "rot": -0.25, "order": "whole", "spread": 0.0, "gdur": 0.45, "ease": "expo"}, "flash"],
	["Slides & Zooms", "Letter Spread", "Sunset", "fly", {"radx": 0.9, "order": "whole", "spread": 0.0, "gdur": 1.2, "ease": "out"}, "none"],
	["Slides & Zooms", "Squeeze In", "Forest", "fly", {"radx": -0.85, "rot": 0.6, "order": "edges", "spread": 0.5, "gdur": 0.8, "ease": "back"}, "none"],
	["Slides & Zooms", "Skew Slide", "Sunset", "fly", {"dxw": -0.4, "sk": 0.8, "order": "ltr", "ease": "out", "spread": 0.35}, "none"],
	# ---- Type and reveal ----
	["Type & Reveal", "Typewriter", "Mono", "type", {}, "none"],
	["Type & Reveal", "Terminal", "Forest", "type", {"block": true, "chunk": 3.0}, "scan"],
	["Type & Reveal", "Wipe Right", "Cinema", "wipe", {"wdir": "right"}, "none"],
	["Type & Reveal", "Wipe Left", "Retro", "wipe", {"wdir": "left"}, "none"],
	["Type & Reveal", "Center Opening", "Royal", "wipe", {"wdir": "center"}, "bars"],
	["Type & Reveal", "Closing Doors", "Ember", "wipe", {"wdir": "edges"}, "none"],
	["Type & Reveal", "Curtain Call", "Royal", "wipe", {"wdir": "alt", "soft": 2.0}, "sweep"],
	["Type & Reveal", "Spotlight", "Cinema", "neon", {"flick": 0.15, "neon_seq": "center"}, "ring"],
	# ---- Glitch and neon ----
	["Glitch & Neon", "Glitch Classic", "Neon", "glitch", {}, "none"],
	["Glitch & Neon", "Data Corrupt", "Mono", "glitch", {"strength": 1.8, "gspeed": 12.0}, "scan"],
	["Glitch & Neon", "VHS Tear", "Retro", "glitch", {"strength": 1.2, "ymul": 0.0, "xmul": 2.0, "gspeed": 30.0}, "flash"],
	["Glitch & Neon", "Neon Sign", "Neon", "neon", {}, "none"],
	["Glitch & Neon", "Dying Bulb", "Sunset", "neon", {"flick": 0.8, "speed": 0.6, "neon_seq": "rtl"}, "frame"],
	["Glitch & Neon", "Strobe Cut", "Mono", "strobe", {}, "flash"],
	["Glitch & Neon", "Heartbeat", "Sunset", "pulse", {}, "none"],
	["Glitch & Neon", "Pulse Rings", "Neon", "pulse", {"beats": 4, "amp": 0.35, "ripple": true}, "ring"],
	# ---- Decode ----
	["Decode", "Scramble Decode", "Mono", "scramble", {"order": "ltr"}, "none"],
	["Decode", "Hacker Resolve", "Forest", "scramble", {"order": "rand", "spread": 0.9}, "scan"],
	["Decode", "Cipher", "Royal", "scramble", {"order": "center"}, "ring"],
	["Decode", "Slot Machine", "Retro", "slot", {"order": "ltr", "spread": 0.9}, "none"],
	["Decode", "Odometer", "Cinema", "slot", {"order": "rtl", "spread": 0.2, "gdur": 0.9}, "bars"],
	["Decode", "Matrix Rain", "Forest", "fly", {"dy": -6.0, "ghost": 3, "order": "rand", "ease": "lin", "spread": 0.9, "gdur": 0.5}, "scan"],
	# ---- Flips and swings ----
	["Flips & Swings", "Card Flip", "Classic", "flip", {"sx0": 0.0, "order": "ltr", "ease": "back"}, "none"],
	["Flips & Swings", "Flap Over", "Ocean", "flip", {"sx0": 1.0, "sy0": 0.0, "order": "rtl", "ease": "back", "dy": -0.6}, "none"],
	["Flips & Swings", "Venetian Blinds", "Mono", "flip", {"sx0": 1.0, "sy0": 0.0, "order": "alt", "ease": "out", "dy": 0.5, "spread": 0.5}, "none"],
	["Flips & Swings", "Pendulum", "Ember", "swing", {"pivot": 1.4, "rot": 2.2, "order": "alt", "ease": "elastic", "spread": 0.7}, "none"],
	["Flips & Swings", "Wrecking Swing", "Cinema", "swing", {"pivot": 1.6, "rot": -2.4, "order": "rtl", "ease": "back"}, "flash"],
	["Flips & Swings", "Disco Spin", "Neon", "flip", {"sx0": 0.0, "rot": 6.2832, "order": "alt", "ease": "out"}, "burst"],
	["Flips & Swings", "Pinwheel", "Ocean", "fly", {"rot": -6.2832, "sc0": 0.0, "order": "center", "ease": "out"}, "burst"],
	["Flips & Swings", "Spin Stack", "Classic", "fly", {"rot": 3.1416, "sc0": 0.0, "order": "ltr", "ease": "back"}, "none"],
	# ---- Orbit and scatter ----
	["Orbit & Scatter", "Orbit In", "Royal", "orbit", {"arc": 3.5, "rad": 3.0, "order": "ltr"}, "none"],
	["Orbit & Scatter", "Satellite", "Neon", "orbit", {"arc": -5.0, "rad": 5.0, "order": "center", "spread": 0.7}, "ring"],
	["Orbit & Scatter", "Scatter Assemble", "Sunset", "scatter", {"rnd": 6.0, "rrot": 4.0, "ease": "out"}, "none"],
	["Orbit & Scatter", "Shatter Back", "Classic", "scatter", {"rnd": 10.0, "rrot": 8.0, "ease": "back", "gdur": 0.8}, "flash"],
	["Orbit & Scatter", "Finale Burst", "Ember", "scatter", {"rnd": 3.0, "zf": 2.2, "rrot": 1.0, "ease": "expo"}, "burst"],
	# ---- Pop and wave ----
	["Pop & Wave", "Elastic Pop", "Forest", "elastic", {"order": "ltr"}, "none"],
	["Pop & Wave", "Jelly Center", "Retro", "elastic", {"order": "center", "sx0": 2.6, "sy0": 0.15, "sc0": 1.0}, "none"],
	["Pop & Wave", "Sine Wave", "Mono", "wave", {}, "none"],
	["Pop & Wave", "Ocean Swell", "Ocean", "wave", {"amp": 0.6, "freq": 0.35, "spread": 0.9, "gdur": 1.1}, "corners"],
	# ---- Speed ----
	["Speed", "Whip In", "Ocean", "whip", {"dxw": -0.7, "sx0": 3.0, "order": "ltr"}, "none"],
	["Speed", "Whip Back", "Cinema", "whip", {"dxw": 0.7, "sx0": 3.0, "order": "rtl"}, "sweep"],
	["Speed", "Soft Focus", "Royal", "fly", {"dx": -6.0, "ghost": 3, "order": "ltr", "ease": "out", "spread": 0.5}, "none"],
	["Speed", "Comet Trail", "Neon", "fly", {"dxw": -0.8, "dy": 0.4, "ghost": 3, "order": "ltr", "ease": "expo", "spread": 0.4}, "none"],
	["Speed", "Italic Snap", "Retro", "fly", {"sk": -1.0, "order": "rand", "ease": "back", "spread": 0.5, "gdur": 0.45}, "none"],
]

static var _builtin: Array = []


# ---------------------------------------------------------------------------------------------- catalog

static func builtin() -> Array:
	if _builtin.is_empty():
		var n := 0
		for r in ROWS:
			var row: Array = r
			var look: Array = LOOKS[String(row[2])]
			var d: Dictionary = (row[4] as Dictionary).duplicate()
			d["id"] = "in_%02d" % n
			d["group"] = String(row[0])
			d["name"] = String(row[1])
			d["look"] = String(row[0])
			d["anim"] = String(row[3])
			d["fx"] = String(row[5])
			d["c1"] = String(look[0])
			d["c2"] = String(look[1])
			d["deco"] = String(look[2])
			d["glow"] = bool(look[3])
			d["caps"] = bool(look[4])
			d["track"] = float(look[5])
			if not d.has("speed"):
				d["speed"] = 1.0
			d["dir"] = 1.0
			d["custom"] = false
			_builtin.append(d)
			n += 1
	return _builtin


static func all() -> Array:
	return builtin()


static func find(id: String) -> Dictionary:
	for d in builtin():
		if String((d as Dictionary)["id"]) == id:
			return d
	return {}


# ---------------------------------------------------------------------------------------------- motion settings

## The settings of an intro with every missing value filled in from its mechanic (the 12 original names map to
## the generic "fly" mechanic with the matching settings).
static func resolve(d: Dictionary) -> Dictionary:
	var m := String(d.get("anim", "rise"))
	var r: Dictionary = {"mech": "fly", "order": "ltr", "spread": 0.5, "gdur": 0.6, "ease": "out", "ak": 4.0}
	match m:
		"rise":
			r.merge({"dy": 0.9}, true)
		"zoom":
			r.merge({"zf": 2.8, "order": "whole", "spread": 0.0, "gdur": 1.2}, true)
		"slide":
			r.merge({"dxw": -0.55, "order": "whole", "spread": 0.0, "gdur": 1.2}, true)
		"drop":
			r.merge({"dy": -2.4, "ease": "bounce"}, true)
		"spread":
			r.merge({"radx": 0.7, "order": "whole", "spread": 0.0, "gdur": 1.2}, true)
		"spin":
			r.merge({"rot": 3.1416, "sc0": 0.0, "ease": "back"}, true)
		"split":
			r.merge({"dy": 1.4, "alt": true, "order": "whole", "spread": 0.0, "gdur": 1.2}, true)
		"wave":
			r.merge({"mech": "wave", "amp": 0.35, "freq": 0.8, "spread": 0.5}, true)
		"swing":
			r.merge({"mech": "fly", "pivot": 1.2, "rot": 1.6, "ease": "elastic"}, true)
		"flip":
			r.merge({"sx0": 0.0, "ease": "back"}, true)
		"orbit":
			r.merge({"arc": 3.5, "rad": 3.0}, true)
		"scatter":
			r.merge({"rnd": 6.0, "rrot": 4.0}, true)
		"elastic":
			r.merge({"sc0": 0.0, "ease": "elastic", "gdur": 0.8}, true)
		"whip":
			r.merge({"dxw": -0.7, "sx0": 3.0, "ease": "expo"}, true)
		"type":
			r.merge({"mech": "type"}, true)
		"wipe":
			r.merge({"mech": "wipe", "wdir": "right"}, true)
		"glitch":
			r.merge({"mech": "glitch"}, true)
		"neon":
			r.merge({"mech": "neon"}, true)
		"scramble":
			r.merge({"mech": "scramble", "spread": 0.7, "gdur": 0.5}, true)
		"slot":
			r.merge({"mech": "slot", "spread": 0.7, "gdur": 0.7}, true)
		"strobe":
			r.merge({"mech": "strobe"}, true)
		"pulse":
			r.merge({"mech": "pulse"}, true)
		_:
			pass
	if m == "swing" or m == "orbit" or m == "scatter" or m == "flip" or m == "whip" or m == "elastic":
		r["mech"] = "fly"
	for k in d:
		r[k] = d[k]
	if m == "swing":
		r["mech"] = "fly"
	# "anim" (the name you pick) can be one of the swing / orbit / ... names, all of which are generic fly settings
	return r


## Seconds the motion takes (after that the title just sits there).
static func anim_len(d: Dictionary, text: String = "Title") -> float:
	var r := resolve(d)
	var n := maxi(1, text.replace("\n", "").length())
	var sp := maxf(0.4, float(d.get("speed", 1.0)))
	match String(r["mech"]):
		"type":
			return (0.5 + minf(float(n), 40.0) * 0.07) / sp
		"neon":
			return 1.6 / sp
		"wipe":
			return 1.4 / sp
		"glitch":
			return 1.3 / sp
		"strobe":
			return 1.2 / sp
		"pulse":
			return 1.8 / sp
		_:
			var spread := float(r["spread"]) * minf(float(n), 20.0) / 8.0
			return (spread + float(r["gdur"])) / sp + 0.1


# ---------------------------------------------------------------------------------------------- easing

static func _ease(kind: String, p: float) -> float:
	var x := clampf(p, 0.0, 1.0)
	match kind:
		"lin":
			return x
		"back":
			var c1 := 1.70158
			var c3 := c1 + 1.0
			var q := x - 1.0
			return 1.0 + c3 * q * q * q + c1 * q * q
		"bounce":
			if x < 1.0 / 2.75:
				return 7.5625 * x * x
			if x < 2.0 / 2.75:
				x -= 1.5 / 2.75
				return 7.5625 * x * x + 0.75
			if x < 2.5 / 2.75:
				x -= 2.25 / 2.75
				return 7.5625 * x * x + 0.9375
			x -= 2.625 / 2.75
			return 7.5625 * x * x + 0.984375
		"elastic":
			if x <= 0.0:
				return 0.0
			if x >= 1.0:
				return 1.0
			return pow(2.0, -10.0 * x) * sin((x * 10.0 - 0.75) * (TAU / 3.0)) + 1.0
		"expo":
			return 1.0 if x >= 1.0 else 1.0 - pow(2.0, -10.0 * x)
		"inout":
			return 3.0 * x * x - 2.0 * x * x * x
		_:
			return 1.0 - pow(1.0 - x, 3.0)


static func _hash(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


static func _rank(order: String, gi: int, n: int, cxn: float) -> float:
	var f := float(gi) / float(maxi(1, n - 1))
	match order:
		"rtl":
			return 1.0 - f
		"center":
			return absf(cxn)
		"edges":
			return 1.0 - absf(cxn)
		"rand":
			return _hash(float(gi) * 7.3)
		"alt":
			return float(gi % 2) * 0.5 + f * 0.5
		"whole":
			return 0.0
		_:
			return f


const SCRAMBLE := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#%&@$?*"


## The state of one letter at time t: {"off": Vector2, "rot", "scx", "scy", "sk", "a", "vis", "split", "x", "ch",
## "pos"}. `cx` / `cy` is where the letter sits, `tw` the width of its line. Paint, the monitor, export and the
## uniqueness test all use this one function.
static func glyph_state(d: Dictionary, r: Dictionary, gi: int, n: int, cx: float, cy: float, tw: float, t: float, fs: int, canvas: Vector2, real_ch: String) -> Dictionary:
	var f := float(fs)
	var sp := maxf(0.4, float(d.get("speed", 1.0)))
	var mech := String(r["mech"])
	var cxn := clampf(cx / maxf(1.0, tw * 0.5), -1.0, 1.0)
	var s := {"off": Vector2.ZERO, "rot": 0.0, "scx": 1.0, "scy": 1.0, "sk": 0.0, "a": 1.0, "vis": true, "split": 0.0, "pos": Vector2(cx, cy), "ch": real_ch, "tint": false, "caret": false}
	var len_s := anim_len(d, "x".repeat(n))
	var whole := clampf(t / len_s, 0.0, 1.0)
	match mech:
		"type":
			var chunk := float(r.get("chunk", 1.0))
			s["vis"] = float(gi) < floorf(floorf(whole * float(n) / chunk + 0.999) * chunk) + (0.0 if chunk <= 1.0 else 0.0)
		"wipe":
			var edge := 0.0
			var soft := float(r.get("soft", 1.0))
			var wd := String(r.get("wdir", "right"))
			var e := _ease("out", whole)
			var dist := 0.0
			match wd:
				"left":
					dist = (tw * 0.5 - cx) / maxf(1.0, tw + f)
				"center":
					dist = absf(cx) / maxf(1.0, tw * 0.5 + f * 0.5)
				"edges":
					dist = 1.0 - absf(cx) / maxf(1.0, tw * 0.5 + f * 0.5)
				"alt":
					dist = float(gi % 2) * 0.5 + float(gi) / float(maxi(1, n)) * 0.45
				_:
					dist = (cx + tw * 0.5) / maxf(1.0, tw + f)
			edge = e * 1.25 - 0.1
			s["a"] = clampf((edge - dist) * (3.0 * soft) + 0.1, 0.0, 1.0)
		"glitch":
			var k := 1.0 - _ease("out", whole)
			var gs := float(r.get("strength", 1.0))
			var gsp := float(r.get("gspeed", 24.0))
			var shake := floorf(t * gsp)
			if k > 0.02:
				s["off"] = Vector2((_hash(shake + float(gi)) - 0.5) * f * 0.9 * k * gs * float(r.get("xmul", 1.0)), (_hash(shake * 1.7 + float(gi)) - 0.5) * f * 0.25 * k * gs * float(r.get("ymul", 1.0)))
				s["split"] = f * 0.1 * k * gs
				s["a"] = 0.0 if _hash(shake * 3.1 + float(gi) * 0.5) < k * 0.5 else 1.0
		"neon":
			var fl := float(r.get("flick", 0.5))
			var wl := whole
			var seq := String(r.get("neon_seq", ""))
			if seq != "":
				wl = clampf((whole - _rank(seq, gi, n, cxn) * 0.6) / 0.4, 0.0, 1.0)
			if wl < 1.0:
				var h := _hash(floorf(t * 18.0 * sp) + float(gi) * 3.0)
				s["a"] = 1.0 if (wl > 0.7 or h > fl * 1.1 - wl * 0.5) and wl > 0.12 else (0.12 if seq == "" else 0.0)
		"strobe":
			var step := floorf(t * 14.0)
			var appear := _hash(float(gi) * 5.3) * 0.7
			if whole * 1.0 < appear:
				s["a"] = 0.0
			elif whole < 1.0:
				s["a"] = 1.0 if _hash(step + float(gi)) > 0.35 else 0.15
		"pulse":
			var base := clampf(t / 0.5, 0.0, 1.0)
			var beats := float(r.get("beats", 2))
			var amp := float(r.get("amp", 0.12))
			var tb := clampf((t - 0.5) / 1.2, 0.0, 1.0)
			var ph := 0.0
			if bool(r.get("ripple", false)):
				ph = float(gi) * 0.7
			var pulse := sin(tb * PI * beats * 2.0 + ph) * amp * (1.0 - tb)
			s["a"] = _ease("out", base)
			var sc := 1.0 + pulse
			s["scx"] = sc
			s["scy"] = sc
		"scramble", "slot":
			var order := String(r.get("order", "ltr"))
			var rk := _rank(order, gi, n, cxn)
			var spread_s := float(r["spread"]) * minf(float(n), 20.0) / 8.0 / sp
			var gd := float(r["gdur"]) / sp
			var p := clampf((t - rk * spread_s) / gd, 0.0, 1.0)
			if p < 1.0:
				var seed := floorf(t * 22.0) + float(gi) * 3.7
				s["ch"] = SCRAMBLE.substr(int(_hash(seed) * float(SCRAMBLE.length())) % SCRAMBLE.length(), 1)
				s["tint"] = true
				s["a"] = 1.0 if p > 0.0 else 0.0
				if mech == "slot":
					s["off"] = Vector2(0.0, (1.0 - p) * f * 2.2 * (1.0 if gi % 2 == 0 else -1.0) * sin(p * 40.0 + float(gi)))
		_:
			# generic fly
			var order2 := String(r["order"])
			var spread2 := float(r["spread"]) * minf(float(n), 20.0) / 8.0 / sp
			var gd2 := float(r["gdur"]) / sp
			var rk2 := _rank(order2, gi, n, cxn)
			var p2 := clampf((t - rk2 * spread2) / gd2, 0.0, 1.0)
			var e2 := _ease(String(r["ease"]), p2)
			var inv := 1.0 - e2
			var alt_sign := -1.0 if (bool(r.get("alt", false)) and gi % 2 == 1) else 1.0
			var dirv := float(d.get("dir", 1.0))
			var off := Vector2((float(r.get("dx", 0.0)) * f + float(r.get("dxw", 0.0)) * canvas.x * dirv), float(r.get("dy", 0.0)) * f * alt_sign) * inv
			var rot := float(r.get("rot", 0.0)) * inv * dirv
			var rnd := float(r.get("rnd", 0.0))
			if rnd > 0.0:
				off += Vector2(_hash(float(gi) * 3.1) - 0.5, _hash(float(gi) * 5.7) - 0.5) * rnd * f * 2.0 * inv
				rot += (_hash(float(gi) * 9.1) - 0.5) * float(r.get("rrot", 0.0)) * inv
			var arc := float(r.get("arc", 0.0))
			if arc != 0.0:
				off += Vector2(float(r.get("rad", 3.0)) * f, 0.0).rotated(inv * arc + float(gi) * 0.45) * inv
			var pv := float(r.get("pivot", 0.0))
			if pv != 0.0:
				off += Vector2(0.0, pv * f).rotated(rot) - Vector2(0.0, pv * f)
			var wamp := float(r.get("amp", 0.0))
			if String(r["mech"]) == "wave":
				off.y += sin(float(gi) * float(r.get("freq", 0.8)) * 3.0 + t * 8.0 * sp) * f * wamp * (1.0 - p2)
			var sc := 1.0 + (float(r.get("sc0", 1.0)) - 1.0) * inv
			var scx := (1.0 + (float(r.get("sx0", 1.0)) - 1.0) * inv) * sc
			var scy := (1.0 + (float(r.get("sy0", 1.0)) - 1.0) * inv) * sc
			var pos := Vector2(cx, cy)
			var radx := float(r.get("radx", 0.0))
			if radx != 0.0:
				pos.x = cx * (1.0 + radx * inv)
			var zf := float(r.get("zf", 1.0))
			if zf != 1.0:
				var zs := 1.0 + (zf - 1.0) * inv
				pos = Vector2(cx, cy) * zs
				scx *= zs
				scy *= zs
			s["pos"] = pos
			s["off"] = off
			s["rot"] = rot
			s["scx"] = scx
			s["scy"] = scy
			s["sk"] = float(r.get("sk", 0.0)) * inv
			s["a"] = clampf(p2 * float(r.get("ak", 4.0)), 0.0, 1.0)
	return s


# ---------------------------------------------------------------------------------------------- uniqueness

## A list of numbers describing how an intro moves (letter positions, turns, scales and opacity sampled over time).
## Two intros that move alike have nearly the same signature; colours and decorations are not part of it.
static func signature(d: Dictionary) -> PackedFloat32Array:
	var r := resolve(d)
	var out := PackedFloat32Array()
	var fs := 100
	var n := 9
	var tw := 540.0
	var canvas := Vector2(1920, 1080)
	var len_s := anim_len(d, "x".repeat(n))
	for fr in [0.04, 0.12, 0.2, 0.3, 0.42, 0.55, 0.7, 0.85, 1.0]:
		var t: float = len_s * fr
		for gi in [0, 2, 4, 6, 8]:
			var cx := -tw * 0.5 + tw * float(gi) / float(n - 1)
			var st := glyph_state(d, r, gi, n, cx, 0.0, tw, t, fs, canvas, "A")
			var off: Vector2 = st["off"]
			var pos: Vector2 = st["pos"]
			out.append((pos.x + off.x - cx) / 100.0)
			out.append((pos.y + off.y) / 100.0)
			out.append(float(st["rot"]) * 1.5)
			out.append((float(st["scx"]) - 1.0) * 2.0)
			out.append((float(st["scy"]) - 1.0) * 2.0)
			out.append(float(st["sk"]) * 1.5)
			out.append(float(st["a"]) if bool(st["vis"]) else 0.0)
			out.append(0.7 if bool(st["tint"]) else 0.0)
			out.append(float(st["split"]) / 20.0)
	# things the sampling cannot see: the mechanic itself, the overlay effect, trails and the caret
	var mech := String(r["mech"])
	out.append(float(mech.hash() % 997) / 400.0)
	out.append(float(String(d.get("fx", "none")).hash() % 991) / 500.0)
	out.append(float(r.get("ghost", 0)) * 0.6)
	out.append(1.0 if bool(r.get("block", false)) else 0.0)
	var variant := "%s|%s|%s|%s" % [r.get("wdir", ""), r.get("neon_seq", ""), r.get("chunk", ""), r.get("ripple", "")]
	out.append(float(variant.hash() % 983) / 600.0)
	return out


## 0 = the same motion, 1 = nothing alike: the share of samples (a letter at a moment) where the two intros have it
## in clearly different places / turns / sizes / opacity, plus a bonus for a different mechanic or overlay effect.
static func distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var comps := 9
	var extras := 5
	var n := mini(a.size(), b.size()) - extras
	var samples := n / comps
	var differ := 0
	for i in samples:
		var s := 0.0
		for c in comps:
			var dv := a[i * comps + c] - b[i * comps + c]
			s += dv * dv
		if sqrt(s) > 0.2:
			differ += 1
	var frac := float(differ) / float(maxi(1, samples))
	var bonus := 0.0
	for k in range(n, n + extras):
		if absf(a[k] - b[k]) > 0.001:
			bonus += 0.12
	return frac + bonus


# ---------------------------------------------------------------------------------------------- drawing

## Paints the intro. `base` puts (0, 0) at the middle of the picture; `canvas` is the picture size in the same units
## as `fs` (font size); `t` is seconds since the clip started.
static func paint(ci: CanvasItem, font: Font, base: Transform2D, d: Dictionary, text: String, sub: String, fs: int, t: float, canvas: Vector2, op: float) -> void:
	if font == null or text == "":
		return
	var r := resolve(d)
	var c1 := Color.from_string(String(d.get("c1", "#ffffff")), Color.WHITE)
	var c2 := Color.from_string(String(d.get("c2", "#f2c94c")), Color.WHITE)
	var caps := bool(d.get("caps", false))
	var glow := bool(d.get("glow", false))
	var f := float(fs)
	var tr := float(d.get("track", 0.0)) * f
	var shown := text.to_upper() if caps else text
	var lines: PackedStringArray = shown.split("\n")
	var len_s := anim_len(d, shown)
	var whole := clampf(t / len_s, 0.0, 1.0)
	var lh := f * 1.15
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	var mid_off := (asc - desc) * 0.5
	var total_h := lh * float(lines.size())
	var sub_fs := maxi(8, int(f * 0.34))
	var n_glyphs := 0
	for ln in lines:
		n_glyphs += ln.length()
	n_glyphs = maxi(1, n_glyphs)
	var mech := String(r["mech"])
	var ghost := int(r.get("ghost", 0))
	var max_w := 0.0
	var gi := 0
	for li in lines.size():
		var ln: String = lines[li]
		var ws: Array = []
		var tw := 0.0
		for ch in ln:
			var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ws.append(w)
			tw += w + tr
		tw -= tr
		max_w = maxf(max_w, tw)
		var cy := -total_h * 0.5 + lh * (float(li) + 0.5)
		var x := -tw * 0.5
		for k in ln.length():
			var w2: float = ws[k]
			var cx := x + w2 * 0.5
			x += w2 + tr
			var real := ln.substr(k, 1)
			for gh in range(ghost, -1, -1):
				var tt := t - float(gh) * 0.06
				if tt < 0.0:
					continue
				var st := glyph_state(d, r, gi, n_glyphs, cx, cy, tw, tt, fs, canvas, real)
				if not bool(st["vis"]) or float(st["a"]) <= 0.003:
					continue
				var al := float(st["a"]) * op * (1.0 if gh == 0 else 0.3 / float(gh))
				var gp: Vector2 = (st["pos"] as Vector2) + (st["off"] as Vector2)
				ci.draw_set_transform_matrix(base * Transform2D(float(st["rot"]), Vector2(float(st["scx"]), float(st["scy"])), float(st["sk"]), gp))
				var chs := String(st["ch"])
				var dp := Vector2(-w2 * 0.5, mid_off)
				var col := c2 if bool(st["tint"]) else c1
				if gh == 0:
					ci.draw_string(font, dp + Vector2(f * 0.04, f * 0.04), chs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.5 * al))
					if glow:
						for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
							ci.draw_string(font, dp + (o as Vector2) * f * 0.05, chs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 0.22 * al))
					var sr := float(st["split"])
					if sr > 0.0:
						ci.draw_string(font, dp + Vector2(-sr, 0), chs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.1, 0.2, 0.7 * al))
						ci.draw_string(font, dp + Vector2(sr, 0), chs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.9, 1, 0.7 * al))
				ci.draw_string(font, dp, chs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, col.a * al))
			gi += 1
	ci.draw_set_transform_matrix(base)
	# typewriter caret
	if mech == "type" and t < len_s + 0.8 and fposmod(t, 0.5) < 0.3:
		var last: String = lines[lines.size() - 1]
		var lw := font.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + tr * float(last.length())
		var cyl := total_h * 0.5 - lh * 0.5
		var frac := clampf(whole * float(n_glyphs) / float(maxi(1, last.length())), 0.0, 1.0)
		var cxl := -lw * 0.5 + lw * frac if lines.size() == 1 else lw * 0.5
		var cw := f * 0.5 if bool(r.get("block", false)) else maxf(3.0, f * 0.05)
		ci.draw_rect(Rect2(cxl + 4.0, cyl - f * 0.4, cw, f * 0.8), Color(c2, op * (0.7 if bool(r.get("block", false)) else 1.0)))
	# wipe bar
	if mech == "wipe" and whole < 1.0:
		var wd := String(r.get("wdir", "right"))
		var e := _ease("out", whole) * 1.25 - 0.1
		var span := max_w + f
		var bw := maxf(3.0, f * 0.04)
		match wd:
			"left":
				ci.draw_rect(Rect2(max_w * 0.5 + f * 0.5 - span * e, -total_h * 0.5, bw, total_h), Color(c2, op))
			"center":
				for sg in [-1.0, 1.0]:
					ci.draw_rect(Rect2(float(sg) * (span * 0.5 * e), -total_h * 0.5, bw, total_h), Color(c2, op))
			"edges":
				for sg2 in [-1.0, 1.0]:
					ci.draw_rect(Rect2(float(sg2) * (span * 0.5 * (1.0 - e)), -total_h * 0.5, bw, total_h), Color(c2, op))
			_:
				ci.draw_rect(Rect2(-max_w * 0.5 - f * 0.5 + span * e, -total_h * 0.5, bw, total_h), Color(c2, op))
	_draw_fx(ci, base, String(d.get("fx", "none")), c1, c2, t, len_s, max_w, total_h, f, canvas, op)
	ci.draw_set_transform_matrix(base)
	# decoration
	var dprog := _ease("out", clampf((t - len_s * 0.45) / maxf(0.3, len_s * 0.55), 0.0, 1.0))
	var th := maxf(3.0, f * 0.045)
	var pad := f * 0.28
	var deco := String(d.get("deco", "none"))
	if dprog > 0.0:
		match deco:
			"bar":
				ci.draw_rect(Rect2(-max_w * 0.5, total_h * 0.5 + pad * 0.2, max_w * dprog, th), Color(c2, op))
			"box":
				ci.draw_rect(Rect2(-max_w * 0.5 - pad, -total_h * 0.5 - pad * 0.4, max_w + pad * 2.0, total_h + pad * 0.8), Color(c2, op * dprog), false, th)
			"brackets":
				var bx := max_w * 0.5 + pad + (1.0 - dprog) * f * 0.8
				var bh := total_h * 0.5 + pad * 0.3
				for sgn in [-1.0, 1.0]:
					var sg: float = sgn
					ci.draw_line(Vector2(sg * bx, -bh), Vector2(sg * bx, bh), Color(c2, op * dprog), th)
					ci.draw_line(Vector2(sg * bx, -bh), Vector2(sg * (bx - f * 0.22), -bh), Color(c2, op * dprog), th)
					ci.draw_line(Vector2(sg * bx, bh), Vector2(sg * (bx - f * 0.22), bh), Color(c2, op * dprog), th)
			"lines":
				var lw2 := max_w * dprog
				ci.draw_rect(Rect2(-lw2 * 0.5, -total_h * 0.5 - pad * 0.7, lw2, th * 0.6), Color(c2, op))
				ci.draw_rect(Rect2(-lw2 * 0.5, total_h * 0.5 + pad * 0.4, lw2, th * 0.6), Color(c2, op))
			"dot":
				ci.draw_circle(Vector2(-max_w * 0.5 - pad * 1.2, 0), f * 0.1 * dprog, Color(c2, op))
	# subtitle line
	if sub != "":
		var sp_a := _ease("out", clampf((t - len_s * 0.55) / 0.5, 0.0, 1.0))
		if sp_a > 0.0:
			var st2 := sub.to_upper() if caps else sub
			var sw := font.get_string_size(st2, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
			var sy := total_h * 0.5 + pad * 1.1 + float(sub_fs) * 0.8 + (1.0 - sp_a) * float(sub_fs) * 0.8
			ci.draw_string(font, Vector2(-sw * 0.5, sy), st2, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color(c2, c2.a * sp_a * op))
	ci.draw_set_transform_matrix(base)


## The overlay effects (flash, ring, sweep, bars, scan, burst, frame, corners).
static func _draw_fx(ci: CanvasItem, _base: Transform2D, fx: String, c1: Color, c2: Color, t: float, len_s: float, w: float, h: float, f: float, canvas: Vector2, op: float) -> void:
	match fx:
		"flash":
			var a := clampf(1.0 - t / 0.35, 0.0, 1.0)
			if a > 0.0:
				ci.draw_rect(Rect2(-canvas * 0.5, canvas), Color(1, 1, 1, a * 0.55 * op))
		"ring":
			var p := clampf(t / 0.9, 0.0, 1.0)
			if p < 1.0:
				ci.draw_arc(Vector2.ZERO, f * (0.3 + p * 3.2), 0.0, TAU, 64, Color(c2, (1.0 - p) * op), maxf(3.0, f * 0.05))
		"sweep":
			var p2 := clampf((t - len_s * 0.7) / 0.8, 0.0, 1.0)
			if p2 > 0.0 and p2 < 1.0:
				var x := -w * 0.5 - f + (w + f * 2.0) * p2
				var sk := f * 0.5
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, -h * 0.6), Vector2(x + f * 0.35, -h * 0.6), Vector2(x + f * 0.35 - sk, h * 0.6), Vector2(x - sk, h * 0.6)]), Color(1, 1, 1, 0.35 * op))
		"bars":
			var p3 := _ease("out", clampf(t / 0.7, 0.0, 1.0))
			var hold := 1.0 - clampf((t - len_s) / 0.6, 0.0, 1.0)
			var bh := f * 0.09
			var bw := (canvas.x * 0.9) * p3 * hold
			ci.draw_rect(Rect2(-bw * 0.5, -h * 0.5 - f * 0.45, bw, bh), Color(c2, op))
			ci.draw_rect(Rect2(-bw * 0.5, h * 0.5 + f * 0.38, bw, bh), Color(c2, op))
		"scan":
			var p4 := clampf(t / (len_s * 1.1), 0.0, 1.0)
			if p4 < 1.0:
				var y := -h * 0.8 + h * 1.6 * p4
				ci.draw_rect(Rect2(-w * 0.6, y, w * 1.2, maxf(2.0, f * 0.03)), Color(c2, 0.85 * op))
		"burst":
			var p5 := clampf(t / 0.8, 0.0, 1.0)
			if p5 < 1.0:
				for i in 16:
					var ang := TAU * float(i) / 16.0
					var r0 := f * (0.4 + p5 * 1.2)
					var r1 := f * (0.8 + p5 * 2.4)
					ci.draw_line(Vector2.from_angle(ang) * r0, Vector2.from_angle(ang) * r1, Color(c2, (1.0 - p5) * op), maxf(2.0, f * 0.03))
		"frame":
			var p6 := _ease("out", clampf(t / 1.0, 0.0, 1.0))
			var fw := (w + f * 1.2) * p6
			var fh := (h + f * 0.9) * p6
			ci.draw_rect(Rect2(-fw * 0.5, -fh * 0.5, fw, fh), Color(c2, op * 0.9), false, maxf(2.0, f * 0.03))
		"corners":
			var p7 := _ease("out", clampf(t / 0.9, 0.0, 1.0))
			var cw := (w * 0.5 + f * 0.6)
			var ch := (h * 0.5 + f * 0.45)
			var ll := f * 0.35 * p7
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := Vector2(float(sx) * cw, float(sy) * ch)
					ci.draw_line(corner, corner + Vector2(-float(sx) * ll, 0.0), Color(c2, op), maxf(3.0, f * 0.04))
					ci.draw_line(corner, corner + Vector2(0.0, -float(sy) * ll), Color(c2, op), maxf(3.0, f * 0.04))
