@tool
extends RefCounted
## The project EffectCraft opens with the first time: a small animated intro that shows layers, parenting,
## effects, text animators, trim paths and a nested composition.

const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const FPS := 30.0


static func _keys(layer: Dictionary, path: String, pairs: Array, e: String = "ease") -> void:
	var p: Dictionary = Doc.resolve(layer, path)
	p["k"] = []
	for pr in pairs:
		Doc.add_key(p, float(pr[0]), pr[1], FPS)
	for k in p["k"]:
		k["e"] = e
	p["v"] = p["k"][0]["v"]


static func _setv(layer: Dictionary, path: String, v) -> void:
	Doc.resolve(layer, path)["v"] = v


static func build() -> RefCounted:
	var d := Doc.new()
	var folder_pre := d.add_folder("Precomps")
	d.add_folder("Solids")
	var lower_id := d.add_comp("Lower Third", 1920, 1080, FPS, 4.0, Color(0, 0, 0, 0), folder_pre)
	var main_id := d.add_comp("EffectCraft Intro", 1920, 1080, FPS, 10.0, Color("#05081a"))
	_build_lower(d, d.item(lower_id))
	_build_main(d, d.item(main_id), lower_id)
	return d


static func _build_lower(d: RefCounted, c: Dictionary) -> void:
	c["work_out"] = 4.0
	var bar: Dictionary = d.make_layer("shape", c, {"name": "Bar", "kind": "rect", "size": Vector2(520, 8), "position": Vector2(150, 960)})
	_setv(bar, "fill", Color("#4a8cff"))
	_keys(bar, "scale", [[0.2, Vector2(0, 100)], [0.9, Vector2(100, 100)]])
	_keys(bar, "opacity", [[3.4, 100.0], [3.9, 0.0]], "lin")
	bar["shape"]["fill_on"] = true
	var p: Dictionary = bar["props"]["anchor"]
	p["v"] = Vector2(-260, 0)
	bar["props"]["position"]["v"] = Vector2(150 - 260 + 260, 960)
	var name_l: Dictionary = d.make_layer("text", c, {"name": "Name", "text": "ZETRA BLUE", "position": Vector2(150, 930)})
	name_l["text"]["size"] = 64.0
	name_l["text"]["style"] = "Bold"
	name_l["text"]["tracking"] = 80.0
	name_l["text"]["justify"] = "left"
	_keys(name_l, "opacity", [[0.4, 0.0], [1.0, 100.0], [3.4, 100.0], [3.9, 0.0]], "lin")
	_keys(name_l, "position", [[0.4, Vector2(110, 930)], [1.2, Vector2(150, 930)]])
	var sub: Dictionary = d.make_layer("text", c, {"name": "Subtitle", "text": "Made with EffectCraft", "position": Vector2(150, 1005)})
	sub["text"]["size"] = 30.0
	sub["text"]["tracking"] = 200.0
	sub["text"]["justify"] = "left"
	sub["text"]["fill"] = Color("#9db4ff")
	_keys(sub, "opacity", [[0.7, 0.0], [1.3, 100.0], [3.4, 100.0], [3.9, 0.0]], "lin")
	d.add_layer(c, sub)
	d.add_layer(c, name_l)
	d.add_layer(c, bar)


static func _build_main(d: RefCounted, c: Dictionary, lower_id: int) -> void:
	var center := Vector2(960, 540)
	# Bottom to top, so the order in the timeline matches the stack.
	var bg: Dictionary = d.make_layer("solid", c, {"name": "Background", "color": Color("#0a1030")})
	var ramp: Dictionary = d.make_effect(bg, "ramp")
	ramp["props"]["shape"]["v"] = 1
	ramp["props"]["p0"]["v"] = center
	ramp["props"]["p1"]["v"] = Vector2(1960, 540)
	ramp["props"]["c0"]["v"] = Color(0.13, 0.2, 0.5, 1)
	ramp["props"]["c1"]["v"] = Color(0.02, 0.03, 0.1, 1)
	bg["effects"].append(ramp)
	d.add_layer(c, bg)

	var ctl: Dictionary = d.make_layer("null", c, {"name": "Controller", "position": center})
	ctl["props"]["anchor"]["v"] = Vector2.ZERO
	_keys(ctl, "rotation", [[0.0, 0.0], [10.0, 360.0]], "lin")
	d.add_layer(c, ctl, 0)
	var ctl_id := int(ctl["id"])

	var rings: Dictionary = d.make_layer("shape", c, {"name": "Orbit Rings", "kind": "ellipse", "size": Vector2(716, 716), "position": Vector2.ZERO})
	rings["shape"]["fill_on"] = false
	rings["shape"]["stroke_on"] = true
	_setv(rings, "stroke", Color("#3b82f6"))
	_setv(rings, "stroke_w", 5.0)
	rings["parent"] = ctl_id
	_keys(rings, "scale", [[0.0, Vector2(0, 0)], [1.3, Vector2(100, 100)]])
	_keys(rings, "opacity", [[0.0, 0.0], [0.6, 100.0]], "lin")
	d.add_layer(c, rings, 0)

	var dashes: Dictionary = d.make_layer("shape", c, {"name": "Orbit Dashes", "kind": "ellipse", "size": Vector2(850, 850), "position": Vector2.ZERO})
	dashes["shape"]["fill_on"] = false
	dashes["shape"]["stroke_on"] = true
	_setv(dashes, "stroke", Color(0.46, 0.4, 0.95, 0.85))
	_setv(dashes, "stroke_w", 3.0)
	_setv(dashes, "dash", 14.0)
	_setv(dashes, "gap", 12.0)
	dashes["parent"] = ctl_id
	_keys(dashes, "opacity", [[0.4, 0.0], [1.4, 100.0]], "lin")
	d.add_layer(c, dashes, 0)

	var ticks: Dictionary = d.make_layer("shape", c, {"name": "Tick Burst", "kind": "ticks", "size": Vector2(980, 980), "position": Vector2.ZERO})
	_setv(ticks, "points", 72.0)
	_setv(ticks, "inner", 90.0)
	_setv(ticks, "stroke", Color("#a9c3ff"))
	_setv(ticks, "stroke_w", 4.0)
	ticks["parent"] = ctl_id
	_keys(ticks, "trim_end", [[0.2, 0.0], [2.2, 100.0]])
	d.add_layer(c, ticks, 0)

	var line: Dictionary = d.make_layer("shape", c, {"name": "Accent Line", "kind": "line", "size": Vector2(620, 0), "position": Vector2(960, 604)})
	_setv(line, "stroke", Color("#4a8cff"))
	_setv(line, "stroke_w", 4.0)
	_keys(line, "trim_end", [[0.9, 0.0], [1.9, 100.0]])
	d.add_layer(c, line, 0)

	var tag: Dictionary = d.make_layer("text", c, {"name": "Tagline", "text": "MOTION GRAPHICS  ·  VISUAL EFFECTS  ·  PURE GDSCRIPT", "position": Vector2(960, 672)})
	tag["text"]["size"] = 28.0
	tag["text"]["tracking"] = 300.0
	tag["text"]["fill"] = Color("#9db4ff")
	_keys(tag, "opacity", [[1.6, 0.0], [2.4, 100.0]], "lin")
	d.add_layer(c, tag, 0)

	var title: Dictionary = d.make_layer("text", c, {"name": "EFFECTCRAFT", "text": "EFFECTCRAFT", "position": Vector2(960, 560)})
	title["text"]["size"] = 148.0
	title["text"]["style"] = "Bold"
	title["text"]["tracking"] = 120.0
	var glow: Dictionary = d.make_effect(title, "glow")
	glow["props"]["threshold"]["v"] = 45.0
	glow["props"]["radius"]["v"] = 60.0
	glow["props"]["intensity"]["v"] = 1.2
	glow["props"]["tint"]["v"] = Color(0.55, 0.75, 1.0, 1.0)
	title["effects"].append(glow)
	var an: Dictionary = d.make_animator(title, "a_opacity")
	an["props"]["a_opacity"]["v"] = 0.0
	an["props"]["a_position"] = Doc.P(Vector2(0, 50))
	_keys_on(an["props"]["offset"], [[0.3, 0.0], [1.7, 100.0]], "lin")
	title["animators"].append(an)
	d.add_layer(c, title, 0)

	var lower: Dictionary = d.make_layer("comp", c, {"name": "Lower Third", "source": lower_id, "start": 5.0, "in": 5.0, "out": 9.0})
	lower["props"]["position"]["v"] = center
	d.add_layer(c, lower, 0)
	# Parent the dashes / ticks / rings chain visibly: Controller is below them.
	c["work_out"] = 10.0


static func _keys_on(p: Dictionary, pairs: Array, e: String) -> void:
	p["k"] = []
	for pr in pairs:
		Doc.add_key(p, float(pr[0]), pr[1], FPS)
	for k in p["k"]:
		k["e"] = e
	p["v"] = p["k"][0]["v"]
