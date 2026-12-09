@tool
extends RefCounted
## FexCraft's effect library and shader generator (no UI here, so it can be tested on its own).
##
## A FexCraft shader is a vertical STACK of effect layers. Each layer is one entry of MODULES below:
## a few parameters plus a small piece of shader code. generate() turns a stack into one
## `shader_type canvas_item` shader:
##   1. every Distort layer runs first and bends the sampling coordinate `uv`,
##   2. the picture is sampled once at the bent `uv`,
##   3. every Colour layer then changes `col`, top to bottom.
## Parameters become uniforms (with hint_range / source_color), so EffectCraft and the Godot inspector
## can animate and edit them. The code never uses anything that is not in Godot 4.7.2's canvas_item shaders.
##
## A layer in a stack is a Dictionary: {uid:int, module:String, visible:bool, locked:bool, name:String, values:{param:value}}.

const STAGE_UV := "uv"
const STAGE_COLOR := "color"

## Shared GLSL helpers, pasted once if any enabled layer lists them in "funcs".
const FUNCS := {
	"hash": "float fex_hash(vec2 p) {\n\treturn fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);\n}\n",
	"noise": "float fex_noise(vec2 p) {\n\tvec2 i = floor(p);\n\tvec2 f = fract(p);\n\tf = f * f * (3.0 - 2.0 * f);\n\tfloat a = fex_hash(i);\n\tfloat b = fex_hash(i + vec2(1.0, 0.0));\n\tfloat c = fex_hash(i + vec2(0.0, 1.0));\n\tfloat d = fex_hash(i + vec2(1.0, 1.0));\n\treturn mix(mix(a, b, f.x), mix(c, d, f.x), f.y);\n}\n",
}
## Helper order matters (noise needs hash).
const FUNC_ORDER: Array[String] = ["hash", "noise"]

## id -> {title, category, stage, hint, funcs, params:[{name,label,type,default,min,max,step}], code}
## In `code`, {p} is replaced with the layer's unique uniform prefix, e.g. fx3_ .
const MODULES := {
	# --- Distort (change where the picture is sampled) -------------------------------------
	"wave": {
		"title": "Wave", "category": "Distort", "stage": "uv",
		"hint": "Sine wobble. Sideways ripples that run up the picture.",
		"params": [
			{"name": "amplitude", "label": "Amplitude", "type": "float", "default": 0.02, "min": 0.0, "max": 0.3, "step": 0.001},
			{"name": "frequency", "label": "Frequency", "type": "float", "default": 8.0, "min": 0.0, "max": 60.0, "step": 0.1},
			{"name": "speed", "label": "Speed", "type": "float", "default": 2.0, "min": -20.0, "max": 20.0, "step": 0.1},
		],
		"code": "uv.x += sin(uv.y * {p}frequency + TIME * {p}speed) * {p}amplitude;",
	},
	"ripple": {
		"title": "Ripple", "category": "Distort", "stage": "uv",
		"hint": "Rings spreading out from a point.",
		"params": [
			{"name": "center_x", "label": "Centre X", "type": "float", "default": 0.5, "min": 0.0, "max": 1.0, "step": 0.01},
			{"name": "center_y", "label": "Centre Y", "type": "float", "default": 0.5, "min": 0.0, "max": 1.0, "step": 0.01},
			{"name": "amplitude", "label": "Amplitude", "type": "float", "default": 0.015, "min": 0.0, "max": 0.2, "step": 0.001},
			{"name": "frequency", "label": "Frequency", "type": "float", "default": 40.0, "min": 0.0, "max": 120.0, "step": 0.5},
			{"name": "speed", "label": "Speed", "type": "float", "default": 4.0, "min": -20.0, "max": 20.0, "step": 0.1},
		],
		"code": "vec2 d = uv - vec2({p}center_x, {p}center_y);\nfloat r = length(d);\nuv += (d / max(r, 0.0001)) * sin(r * {p}frequency - TIME * {p}speed) * {p}amplitude;",
	},
	"pixelate": {
		"title": "Pixelate", "category": "Distort", "stage": "uv",
		"hint": "Big square pixels. Lower number = bigger pixels.",
		"params": [
			{"name": "size", "label": "Pixels across", "type": "float", "default": 64.0, "min": 2.0, "max": 512.0, "step": 1.0},
		],
		"code": "uv = (floor(uv * {p}size) + 0.5) / {p}size;",
	},
	"shake": {
		"title": "Shake", "category": "Distort", "stage": "uv",
		"hint": "Whole picture jitters.",
		"params": [
			{"name": "amount", "label": "Amount", "type": "float", "default": 0.01, "min": 0.0, "max": 0.1, "step": 0.001},
			{"name": "speed", "label": "Speed", "type": "float", "default": 25.0, "min": 0.0, "max": 100.0, "step": 0.5},
		],
		"code": "uv += vec2(sin(TIME * {p}speed), cos(TIME * {p}speed * 1.3)) * {p}amount;",
	},
	"glitch": {
		"title": "Glitch slices", "category": "Distort", "stage": "uv", "funcs": ["hash"],
		"hint": "Horizontal bands jump sideways.",
		"params": [
			{"name": "bands", "label": "Bands", "type": "float", "default": 14.0, "min": 2.0, "max": 80.0, "step": 1.0},
			{"name": "strength", "label": "Strength", "type": "float", "default": 0.08, "min": 0.0, "max": 0.5, "step": 0.001},
			{"name": "speed", "label": "Jumps per second", "type": "float", "default": 6.0, "min": 0.0, "max": 30.0, "step": 0.5},
		],
		"code": "float band = floor(uv.y * {p}bands);\nfloat n = fex_hash(vec2(band, floor(TIME * {p}speed)));\nuv.x += (n - 0.5) * {p}strength * step(0.7, n);",
	},
	"mirror": {
		"title": "Mirror", "category": "Distort", "stage": "uv",
		"hint": "Right half becomes a mirror of the left half.",
		"params": [
			{"name": "amount", "label": "Amount", "type": "float", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "uv.x = mix(uv.x, 1.0 - uv.x, step(0.5, uv.x) * {p}amount);",
	},
	# --- Colour (change the colour after sampling) ----------------------------------------
	"tint": {
		"title": "Tint", "category": "Colour", "stage": "color",
		"hint": "Multiply the picture by a colour.",
		"params": [
			{"name": "tint_color", "label": "Colour", "type": "color", "default": Color(1.0, 0.55, 0.3, 1.0)},
			{"name": "strength", "label": "Strength", "type": "float", "default": 0.6, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "col.rgb = mix(col.rgb, col.rgb * {p}tint_color.rgb, {p}strength);",
	},
	"brightness": {
		"title": "Brightness / Contrast", "category": "Colour", "stage": "color",
		"hint": "Lighter, darker, flatter or punchier.",
		"params": [
			{"name": "brightness", "label": "Brightness", "type": "float", "default": 0.0, "min": -1.0, "max": 1.0, "step": 0.01},
			{"name": "contrast", "label": "Contrast", "type": "float", "default": 1.2, "min": 0.0, "max": 3.0, "step": 0.01},
		],
		"code": "col.rgb = clamp((col.rgb - 0.5) * {p}contrast + 0.5 + {p}brightness, 0.0, 1.0);",
	},
	"hue": {
		"title": "Hue shift", "category": "Colour", "stage": "color",
		"hint": "Rotate every colour round the colour wheel (0 to 1 = once round).",
		"params": [
			{"name": "shift", "label": "Shift", "type": "float", "default": 0.25, "min": 0.0, "max": 1.0, "step": 0.001},
		],
		"code": "float a = {p}shift * 6.2831853;\nfloat c = cos(a);\nfloat s = sin(a);\nvec3 o;\no.r = dot(col.rgb, vec3(0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928));\no.g = dot(col.rgb, vec3(0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283));\no.b = dot(col.rgb, vec3(0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072));\ncol.rgb = clamp(o, 0.0, 1.0);",
	},
	"saturation": {
		"title": "Saturation", "category": "Colour", "stage": "color",
		"hint": "0 = grey, 1 = unchanged, above 1 = vivid.",
		"params": [
			{"name": "amount", "label": "Amount", "type": "float", "default": 1.5, "min": 0.0, "max": 3.0, "step": 0.01},
		],
		"code": "float g = dot(col.rgb, vec3(0.299, 0.587, 0.114));\ncol.rgb = clamp(mix(vec3(g), col.rgb, {p}amount), 0.0, 1.0);",
	},
	"posterize": {
		"title": "Posterize", "category": "Colour", "stage": "color",
		"hint": "Fewer colour steps, like a screen print.",
		"params": [
			{"name": "levels", "label": "Levels", "type": "float", "default": 5.0, "min": 2.0, "max": 32.0, "step": 1.0},
		],
		"code": "col.rgb = floor(col.rgb * {p}levels + 0.5) / {p}levels;",
	},
	"gradient_map": {
		"title": "Gradient map", "category": "Colour", "stage": "color",
		"hint": "Re-colour by brightness: dark parts get one colour, light parts another.",
		"params": [
			{"name": "dark", "label": "Dark colour", "type": "color", "default": Color(0.08, 0.05, 0.25, 1.0)},
			{"name": "light", "label": "Light colour", "type": "color", "default": Color(1.0, 0.85, 0.55, 1.0)},
			{"name": "amount", "label": "Amount", "type": "float", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "float g = dot(col.rgb, vec3(0.299, 0.587, 0.114));\ncol.rgb = mix(col.rgb, mix({p}dark.rgb, {p}light.rgb, g), {p}amount);",
	},
	"toon": {
		"title": "Toon bands", "category": "Colour", "stage": "color",
		"hint": "Cel shading: brightness snaps to a few flat steps (the idea behind toon ramps).",
		"params": [
			{"name": "bands", "label": "Bands", "type": "float", "default": 4.0, "min": 2.0, "max": 16.0, "step": 1.0},
			{"name": "strength", "label": "Strength", "type": "float", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "float l = dot(col.rgb, vec3(0.299, 0.587, 0.114));\nfloat q = floor(l * {p}bands + 0.5) / {p}bands;\ncol.rgb = mix(col.rgb, clamp(col.rgb * (q / max(l, 0.001)), 0.0, 1.0), {p}strength);",
	},
	"chromatic": {
		"title": "Chromatic split", "category": "Colour", "stage": "color",
		"hint": "Red and blue slide apart (lens fringing).",
		"params": [
			{"name": "offset", "label": "Offset", "type": "float", "default": 0.006, "min": 0.0, "max": 0.05, "step": 0.0005},
		],
		"code": "col.r = texture(TEXTURE, uv + vec2({p}offset, 0.0)).r;\ncol.b = texture(TEXTURE, uv - vec2({p}offset, 0.0)).b;",
	},
	"scanlines": {
		"title": "Scanlines", "category": "Colour", "stage": "color",
		"hint": "CRT-style dark lines.",
		"params": [
			{"name": "count", "label": "Lines", "type": "float", "default": 120.0, "min": 2.0, "max": 400.0, "step": 1.0},
			{"name": "strength", "label": "Strength", "type": "float", "default": 0.3, "min": 0.0, "max": 1.0, "step": 0.01},
			{"name": "speed", "label": "Scroll speed", "type": "float", "default": 0.0, "min": -20.0, "max": 20.0, "step": 0.1},
		],
		"code": "col.rgb *= 1.0 - {p}strength * (0.5 + 0.5 * sin(uv.y * {p}count * 6.2831853 + TIME * {p}speed));",
	},
	"vignette": {
		"title": "Vignette", "category": "Colour", "stage": "color",
		"hint": "Darken the edges.",
		"params": [
			{"name": "radius", "label": "Radius", "type": "float", "default": 0.35, "min": 0.0, "max": 1.0, "step": 0.01},
			{"name": "softness", "label": "Softness", "type": "float", "default": 0.45, "min": 0.01, "max": 1.0, "step": 0.01},
			{"name": "strength", "label": "Strength", "type": "float", "default": 0.7, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "float d = distance(uv, vec2(0.5));\ncol.rgb *= 1.0 - smoothstep({p}radius, {p}radius + {p}softness, d) * {p}strength;",
	},
	"outline": {
		"title": "Outline", "category": "Colour", "stage": "color",
		"hint": "A coloured edge around the opaque part of the picture.",
		"params": [
			{"name": "outline_color", "label": "Colour", "type": "color", "default": Color(0.0, 0.0, 0.0, 1.0)},
			{"name": "width", "label": "Width (pixels)", "type": "float", "default": 3.0, "min": 0.0, "max": 16.0, "step": 0.1},
		],
		"code": "vec2 px = TEXTURE_PIXEL_SIZE * {p}width;\nfloat a = texture(TEXTURE, uv + vec2(px.x, 0.0)).a + texture(TEXTURE, uv - vec2(px.x, 0.0)).a + texture(TEXTURE, uv + vec2(0.0, px.y)).a + texture(TEXTURE, uv - vec2(0.0, px.y)).a;\na = clamp(a, 0.0, 1.0) * {p}outline_color.a;\ncol = vec4(mix({p}outline_color.rgb, col.rgb, col.a), max(col.a, a));",
	},
	"dissolve": {
		"title": "Dissolve", "category": "Colour", "stage": "color", "funcs": ["hash", "noise"],
		"hint": "Burn the picture away through noise. Animate Progress from 0 to 1.",
		"params": [
			{"name": "progress", "label": "Progress", "type": "float", "default": 0.4, "min": 0.0, "max": 1.0, "step": 0.001},
			{"name": "scale", "label": "Noise scale", "type": "float", "default": 8.0, "min": 1.0, "max": 60.0, "step": 0.5},
			{"name": "edge", "label": "Edge width", "type": "float", "default": 0.06, "min": 0.0, "max": 0.5, "step": 0.001},
			{"name": "edge_color", "label": "Edge colour", "type": "color", "default": Color(1.0, 0.55, 0.1, 1.0)},
		],
		"code": "float t = fex_noise(uv * {p}scale) - {p}progress;\nfloat alive = step(0.0, t);\nfloat rim = (1.0 - smoothstep(0.0, max({p}edge, 0.0001), t)) * alive;\ncol.rgb = mix(col.rgb, {p}edge_color.rgb, rim);\ncol.a *= alive;",
	},
	"opacity": {
		"title": "Opacity", "category": "Colour", "stage": "color",
		"hint": "Fade the whole picture.",
		"params": [
			{"name": "amount", "label": "Amount", "type": "float", "default": 0.8, "min": 0.0, "max": 1.0, "step": 0.01},
		],
		"code": "col.a *= {p}amount;",
	},
}

## Order shown in the Add menu.
const CATEGORIES: Array[String] = ["Distort", "Colour"]

## "Quick add" box: words you type -> modules that get added.
const KEYWORDS := {
	"wave": ["wave"], "wavy": ["wave"], "wobble": ["wave"], "water": ["ripple", "wave"], "ripple": ["ripple"],
	"pixel": ["pixelate"], "pixelate": ["pixelate"], "retro": ["pixelate", "posterize", "scanlines"],
	"shake": ["shake"], "jitter": ["shake"], "glitch": ["glitch", "chromatic"], "vhs": ["glitch", "scanlines", "chromatic"],
	"mirror": ["mirror"], "tint": ["tint"], "warm": ["tint"], "bright": ["brightness"], "contrast": ["brightness"],
	"hue": ["hue"], "rainbow": ["hue"], "saturate": ["saturation"], "vivid": ["saturation"], "grey": ["saturation"], "gray": ["saturation"],
	"poster": ["posterize"], "posterize": ["posterize"], "gradient": ["gradient_map"], "duotone": ["gradient_map"],
	"toon": ["toon"], "cel": ["toon"], "anime": ["toon", "outline"], "chromatic": ["chromatic"], "lens": ["chromatic", "vignette"],
	"scanline": ["scanlines"], "scanlines": ["scanlines"], "crt": ["scanlines", "vignette", "chromatic"],
	"vignette": ["vignette"], "dark": ["vignette"], "outline": ["outline"], "sticker": ["outline"],
	"dissolve": ["dissolve"], "burn": ["dissolve"], "fade": ["opacity"], "opacity": ["opacity"], "ghost": ["opacity", "wave"],
}


## A fresh layer for a module, with default values. uid must be unique inside the stack.
static func make_layer(module_id: String, uid: int) -> Dictionary:
	var m: Dictionary = MODULES[module_id]
	var values := {}
	for p in m["params"]:
		values[p["name"]] = p["default"]
	return {"uid": uid, "module": module_id, "visible": true, "locked": false, "name": m["title"], "values": values}


## Words -> list of module ids (no duplicates, in the order the words appear).
static func match_keywords(text: String) -> Array[String]:
	var out: Array[String] = []
	var words := text.to_lower().replace(",", " ").replace(".", " ").split(" ", false)
	for w in words:
		if KEYWORDS.has(w):
			for id in KEYWORDS[w]:
				if not out.has(id):
					out.append(id)
	return out


static func uniform_prefix(layer: Dictionary) -> String:
	return "fx%d_" % int(layer["uid"])


static func _float_text(v: float) -> String:
	var s := String.num(v, 6)
	if s.find(".") < 0 and s.find("e") < 0:
		s += ".0"
	return s


static func _uniform_line(layer: Dictionary, p: Dictionary) -> String:
	var pname: String = uniform_prefix(layer) + String(p["name"])
	var value = layer["values"].get(p["name"], p["default"])
	match String(p["type"]):
		"color":
			var c: Color = value if value is Color else p["default"]
			return "uniform vec4 %s : source_color = vec4(%s, %s, %s, %s);" % [pname, _float_text(c.r), _float_text(c.g), _float_text(c.b), _float_text(c.a)]
		_:
			var f := float(value)
			return "uniform float %s : hint_range(%s, %s, %s) = %s;" % [pname, _float_text(float(p["min"])), _float_text(float(p["max"])), _float_text(float(p["step"])), _float_text(f)]


## Builds the full .gdshader text for a stack. Hidden layers are left out completely.
static func generate(stack: Array, title: String = "FexCraft shader") -> String:
	var enabled: Array = []
	for layer in stack:
		if bool(layer.get("visible", true)) and MODULES.has(String(layer["module"])):
			enabled.append(layer)

	var out := PackedStringArray()
	out.append("shader_type canvas_item;")
	out.append("// %s" % title.replace("\n", " "))
	out.append("// Made with FexCraft (Zetra Blue). Layers run top to bottom: Distort layers first, then Colour layers.")
	out.append("")

	var uniforms := PackedStringArray()
	var funcs_used: Dictionary = {}
	for layer in enabled:
		var m: Dictionary = MODULES[layer["module"]]
		for f in m.get("funcs", []):
			funcs_used[f] = true
		if not m["params"].is_empty():
			uniforms.append("// %s" % String(layer["name"]).replace("\n", " "))
		for p in m["params"]:
			uniforms.append(_uniform_line(layer, p))
	if not uniforms.is_empty():
		out.append_array(uniforms)
		out.append("")
	for f in FUNC_ORDER:
		if funcs_used.has(f):
			out.append(FUNCS[f])

	out.append("void fragment() {")
	out.append("\tvec2 uv = UV;")
	for stage in [STAGE_UV, STAGE_COLOR]:
		if stage == STAGE_COLOR:
			out.append("\tvec4 col = texture(TEXTURE, uv);")
		for layer in enabled:
			var m: Dictionary = MODULES[layer["module"]]
			if m["stage"] != stage:
				continue
			out.append("\t// %s" % String(layer["name"]).replace("\n", " "))
			out.append("\t{")
			var code: String = String(m["code"]).replace("{p}", uniform_prefix(layer))
			for line in code.split("\n"):
				out.append("\t\t" + line)
			out.append("\t}")
	out.append("\tCOLOR *= col;")
	out.append("}")
	out.append("")
	return "\n".join(out)
