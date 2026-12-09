@tool
extends RefCounted
## Text layers: fonts, layout (one line at a time, tracking, leading, alignment) and drawing,
## including the per-character text animators. Used by the renderer and by the viewer (for the selection box).

const STYLES: Array[String] = ["Regular", "Bold", "Italic", "Bold Italic"]
const JUSTIFY: Array[String] = ["left", "center", "right"]

static var _fonts: Dictionary = {}
static var _layouts: Dictionary = {}
static var _families: Array[String] = []


## "Inter" is the font of the Godot editor, so it is always there. Everything else comes from the system.
static func families() -> Array[String]:
	if _families.is_empty():
		var list: Array[String] = ["Inter"]
		var sys := OS.get_system_fonts()
		var names: Array[String] = []
		for f in sys:
			if f != "Inter":
				names.append(String(f))
		names.sort()
		list.append_array(names)
		_families = list
	return _families


static func get_font(family: String, style: String) -> Font:
	var key := family + "|" + style
	if _fonts.has(key):
		return _fonts[key]
	var bold := style.begins_with("Bold")
	var italic := style.ends_with("Italic")
	var base: Font = null
	if family == "Inter" or family == "":
		if Engine.is_editor_hint():
			var th := EditorInterface.get_editor_theme()
			if th != null:
				base = th.get_font("bold" if bold else "main", "EditorFonts")
		if base == null:
			base = ThemeDB.fallback_font
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([family])
		sf.font_weight = 700 if bold else 400
		sf.font_italic = italic
		base = sf
	var out: Font = base
	if italic and (family == "Inter" or family == ""):
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
		out = fv
	_fonts[key] = out
	return out


static func clear_cache() -> void:
	_fonts.clear()
	_layouts.clear()


## Lays out the text. Returns {glyphs:[{ch,x,y,w,line}], rect:Rect2, font, size, n}.
## The origin (0, 0) is the baseline start of the first line, shifted by the alignment (centre = middle of the line).
static func layout(tx: Dictionary) -> Dictionary:
	var key := "%s|%s|%s|%s|%s|%s|%s" % [tx["text"], tx["font"], tx["style"], tx["size"], tx["tracking"], tx["leading"], tx["justify"]]
	if _layouts.has(key):
		return _layouts[key]
	if _layouts.size() > 300:
		_layouts.clear()
	var font := get_font(String(tx["font"]), String(tx["style"]))
	var size := maxi(1, int(round(float(tx["size"]))))
	var track := float(tx["tracking"]) * float(size) / 1000.0
	var auto_h := font.get_height(size)
	var lead := float(tx["leading"]) if float(tx["leading"]) > 0.0 else auto_h
	var lines := String(tx["text"]).split("\n")
	var glyphs: Array = []
	var minx := INF
	var maxx := -INF
	var n := 0
	for li in lines.size():
		var line := lines[li]
		var count := line.length()
		var line_w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + float(maxi(0, count - 1)) * track
		var x0 := 0.0
		match String(tx["justify"]):
			"center":
				x0 = -line_w * 0.5
			"right":
				x0 = -line_w
		var y := float(li) * lead
		for ci in count:
			var ch := line.substr(ci, 1)
			var pre := font.get_string_size(line.substr(0, ci), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if ci > 0 else 0.0
			var w := font.get_char_size(ch.unicode_at(0), size).x
			glyphs.append({"ch": ch, "x": x0 + pre + float(ci) * track, "y": y, "w": w, "line": li})
			n += 1
		minx = minf(minx, x0)
		maxx = maxf(maxx, x0 + line_w)
	if minx == INF:
		minx = 0.0
		maxx = 0.0
	var top := -font.get_ascent(size)
	var bottom := float(lines.size() - 1) * lead + font.get_descent(size)
	var res := {"glyphs": glyphs, "rect": Rect2(minx, top, maxx - minx, bottom - top), "font": font, "size": size, "n": n, "track": track}
	_layouts[key] = res
	return res


static func bounds(layer: Dictionary) -> Rect2:
	var lay := layout(layer["text"])
	var r: Rect2 = lay["rect"]
	if r.size.x < 8.0:
		r.size.x = 8.0
	return r


## Share of each glyph (0..1) covered by an animator's range selector.
static func coverage(i: int, n: int, a: Dictionary) -> float:
	var s := float(a["start"])
	var e := float(a["end"])
	var o := float(a["offset"])
	var lo := minf(s, e) + o
	var hi := maxf(s, e) + o
	var g0 := float(i) / float(n) * 100.0
	var g1 := float(i + 1) / float(n) * 100.0
	var overlap := minf(g1, hi) - maxf(g0, lo)
	return clampf(overlap / (g1 - g0), 0.0, 1.0)


## animators: evaluated animators, each {start, end, offset, a_position?, a_scale?, ...}.
static func draw(ci: CanvasItem, layer: Dictionary, animators: Array) -> void:
	var tx: Dictionary = layer["text"]
	var lay := layout(tx)
	var font: Font = lay["font"]
	var size: int = lay["size"]
	var glyphs: Array = lay["glyphs"]
	var n: int = lay["n"]
	if n == 0:
		return
	var fill: Color = tx["fill"]
	var stroke: Color = tx["stroke"]
	var fill_on: bool = tx["fill_on"]
	var stroke_on: bool = tx["stroke_on"] and float(tx["stroke_w"]) > 0.0
	var sw := int(round(float(tx["stroke_w"])))
	var track_unit := float(size) / 1000.0
	var plain := animators.is_empty()
	var accum := 0.0
	var last_line := -1
	for i in glyphs.size():
		var g: Dictionary = glyphs[i]
		var ch: String = g["ch"]
		var code := ch.unicode_at(0)
		var gx: float = g["x"]
		var gy: float = g["y"]
		if plain:
			var p := Vector2(gx, gy)
			if stroke_on:
				ci.draw_char_outline(font, p, ch, size, sw, stroke)
			if fill_on:
				ci.draw_char(font, p, ch, size, fill)
			continue
		if int(g["line"]) != last_line:
			last_line = int(g["line"])
			accum = 0.0
		var off := Vector2.ZERO
		var rot := 0.0
		var sc := Vector2.ONE
		var alpha := 1.0
		var col := fill
		var scol := stroke
		var extra := 0.0
		for a in animators:
			var f := coverage(i, n, a)
			if f <= 0.0:
				continue
			if a.has("a_position"):
				off += (a["a_position"] as Vector2) * f
			if a.has("a_rotation"):
				rot += deg_to_rad(float(a["a_rotation"])) * f
			if a.has("a_scale"):
				sc *= Vector2.ONE.lerp((a["a_scale"] as Vector2) / 100.0, f)
			if a.has("a_opacity"):
				alpha *= lerpf(1.0, float(a["a_opacity"]) / 100.0, f)
			if a.has("a_fill"):
				col = col.lerp(a["a_fill"], f)
			if a.has("a_tracking"):
				extra += float(a["a_tracking"]) * track_unit * f
		var w: float = g["w"]
		var center := Vector2(gx + accum + w * 0.5, gy - float(size) * 0.3) + off
		ci.draw_set_transform(center, rot, sc)
		var lp := Vector2(-w * 0.5, float(size) * 0.3)
		if stroke_on:
			var sc2 := Color(scol.r, scol.g, scol.b, scol.a * alpha)
			ci.draw_char_outline(font, lp, ch, size, sw, sc2)
		if fill_on:
			ci.draw_char(font, lp, ch, size, Color(col.r, col.g, col.b, col.a * alpha))
		accum += extra
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
