@tool
extends RefCounted
## EffectCraft's built-in layer effects and the small shaders the renderer uses to blend layers.
##
## These shaders are internal to EffectCraft (they are how a layer effect gets drawn). They are not the
## FexCraft shader maker: custom shaders and shader animation live in the FexCraft tab.
##
## Every effect reads the layer picture as a texture with PREMULTIPLIED alpha (that is what a transparent
## viewport holds), turns it into straight colour where needed, and writes premultiplied colour back.

const HEADER := """shader_type canvas_item;
render_mode blend_premul_alpha;
uniform vec2 comp_size = vec2(1920.0, 1080.0);
vec4 unpremul(vec4 c) { return vec4(c.a > 0.0001 ? c.rgb / c.a : vec3(0.0), c.a); }
vec4 premul(vec4 c) { return vec4(c.rgb * c.a, c.a); }
"""

## The menu: [category, [effect ids]]
const MENU: Array = [
	["Blur & Sharpen", ["blur"]],
	["Color Correction", ["bc", "hue", "tint", "invert"]],
	["Generate", ["fill", "ramp"]],
	["Perspective", ["shadow"]],
	["Stylize", ["glow"]],
]

## id -> {title, params:[{name,label,kind,default,min,max,step,suffix,options}], code}
## kinds: float, color, vec2 (a point in composition pixels), choice, bool
const REG := {
	"blur": {
		"title": "Gaussian Blur",
		"params": [
			{"name": "radius", "label": "Blurriness", "kind": "float", "default": 10.0, "min": 0.0, "max": 250.0, "step": 0.1, "suffix": " px"},
		],
		"code": """
uniform float radius = 10.0;
void fragment() {
	vec2 r = vec2(radius * 2.0) / comp_size;
	vec4 acc = texture(TEXTURE, UV);
	float ws = 1.0;
	for (int i = 0; i < 48; i++) {
		float fi = float(i) + 0.5;
		float rad = sqrt(fi / 48.0);
		float ang = fi * 2.3999632;
		float w = exp(-rad * rad * 2.2);
		acc += texture(TEXTURE, UV + vec2(cos(ang), sin(ang)) * rad * r) * w;
		ws += w;
	}
	COLOR = acc / ws;
}
""",
	},
	"glow": {
		"title": "Glow",
		"params": [
			{"name": "threshold", "label": "Glow Threshold", "kind": "float", "default": 60.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
			{"name": "radius", "label": "Glow Radius", "kind": "float", "default": 40.0, "min": 0.0, "max": 400.0, "step": 0.1, "suffix": " px"},
			{"name": "intensity", "label": "Glow Intensity", "kind": "float", "default": 1.0, "min": 0.0, "max": 10.0, "step": 0.01},
			{"name": "tint", "label": "Glow Color", "kind": "color", "default": Color(1, 1, 1, 1)},
		],
		"code": """
uniform float threshold = 60.0;
uniform float radius = 40.0;
uniform float intensity = 1.0;
uniform vec4 tint = vec4(1.0);
vec4 bright(sampler2D tex, vec2 uv, float thr) {
	vec4 s = texture(tex, uv);
	vec3 st = s.a > 0.0001 ? s.rgb / s.a : vec3(0.0);
	float lum = max(st.r, max(st.g, st.b));
	return s * smoothstep(thr, thr + 0.15, lum);
}
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float thr = threshold / 100.0;
	vec4 acc = vec4(0.0);
	float ws = 0.0;
	for (int j = 0; j < 2; j++) {
		float sc = j == 0 ? 0.3 : 1.0;
		vec2 r = vec2(radius * sc) / comp_size;
		for (int i = 0; i < 32; i++) {
			float fi = float(i) + 0.5;
			float rad = sqrt(fi / 32.0);
			float ang = fi * 2.3999632 + float(j);
			float w = exp(-rad * rad * 2.0) * (j == 0 ? 0.6 : 0.4);
			acc += bright(TEXTURE, UV + vec2(cos(ang), sin(ang)) * rad * r, thr) * w;
			ws += w;
		}
	}
	vec4 g = acc / ws;
	g.rgb *= tint.rgb;
	g *= intensity * 1.5;
	g = min(g, vec4(1.0));
	COLOR = vec4(base.rgb + g.rgb, base.a + g.a * (1.0 - base.a));
}
""",
	},
	"shadow": {
		"title": "Drop Shadow",
		"params": [
			{"name": "color", "label": "Shadow Color", "kind": "color", "default": Color(0, 0, 0, 1)},
			{"name": "opacity", "label": "Opacity", "kind": "float", "default": 50.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
			{"name": "direction", "label": "Direction", "kind": "float", "default": 135.0, "min": -360.0, "max": 360.0, "step": 0.1, "suffix": "°"},
			{"name": "distance", "label": "Distance", "kind": "float", "default": 12.0, "min": 0.0, "max": 500.0, "step": 0.1, "suffix": " px"},
			{"name": "softness", "label": "Softness", "kind": "float", "default": 12.0, "min": 0.0, "max": 250.0, "step": 0.1, "suffix": " px"},
		],
		"code": """
uniform vec4 color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float opacity = 50.0;
uniform float direction = 135.0;
uniform float distance = 12.0;
uniform float softness = 12.0;
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float a = radians(direction);
	vec2 src = UV - vec2(sin(a), -cos(a)) * distance / comp_size;
	vec2 r = vec2(softness) / comp_size;
	float acc = texture(TEXTURE, src).a;
	float ws = 1.0;
	for (int i = 0; i < 32; i++) {
		float fi = float(i) + 0.5;
		float rad = sqrt(fi / 32.0);
		float ang = fi * 2.3999632;
		float w = exp(-rad * rad * 2.2);
		acc += texture(TEXTURE, src + vec2(cos(ang), sin(ang)) * rad * r).a * w;
		ws += w;
	}
	float sa = acc / ws * opacity / 100.0 * color.a;
	vec4 sh = vec4(color.rgb * sa, sa);
	COLOR = base + sh * (1.0 - base.a);
}
""",
	},
	"tint": {
		"title": "Tint",
		"params": [
			{"name": "map_black", "label": "Map Black To", "kind": "color", "default": Color(0, 0, 0, 1)},
			{"name": "map_white", "label": "Map White To", "kind": "color", "default": Color(1, 1, 1, 1)},
			{"name": "amount", "label": "Amount to Tint", "kind": "float", "default": 100.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
		],
		"code": """
uniform vec4 map_black = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 map_white = vec4(1.0);
uniform float amount = 100.0;
void fragment() {
	vec4 c = unpremul(texture(TEXTURE, UV));
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, mix(map_black.rgb, map_white.rgb, l), amount / 100.0);
	COLOR = premul(c);
}
""",
	},
	"fill": {
		"title": "Fill",
		"params": [
			{"name": "color", "label": "Color", "kind": "color", "default": Color(1, 0.2, 0.2, 1)},
			{"name": "opacity", "label": "Opacity", "kind": "float", "default": 100.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
		],
		"code": """
uniform vec4 color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float opacity = 100.0;
void fragment() {
	vec4 c = unpremul(texture(TEXTURE, UV));
	c.rgb = mix(c.rgb, color.rgb, opacity / 100.0);
	COLOR = premul(c);
}
""",
	},
	"bc": {
		"title": "Brightness & Contrast",
		"params": [
			{"name": "brightness", "label": "Brightness", "kind": "float", "default": 0.0, "min": -100.0, "max": 100.0, "step": 0.1},
			{"name": "contrast", "label": "Contrast", "kind": "float", "default": 0.0, "min": -100.0, "max": 100.0, "step": 0.1},
		],
		"code": """
uniform float brightness = 0.0;
uniform float contrast = 0.0;
void fragment() {
	vec4 c = unpremul(texture(TEXTURE, UV));
	float k = contrast >= 0.0 ? 1.0 / (1.0 - contrast / 100.0 * 0.99) : 1.0 + contrast / 100.0;
	c.rgb = clamp((c.rgb - 0.5) * k + 0.5 + brightness / 200.0, 0.0, 1.0);
	COLOR = premul(c);
}
""",
	},
	"hue": {
		"title": "Hue / Saturation",
		"params": [
			{"name": "hue", "label": "Master Hue", "kind": "float", "default": 0.0, "min": -180.0, "max": 180.0, "step": 0.1, "suffix": "°"},
			{"name": "saturation", "label": "Master Saturation", "kind": "float", "default": 0.0, "min": -100.0, "max": 100.0, "step": 0.1},
			{"name": "lightness", "label": "Master Lightness", "kind": "float", "default": 0.0, "min": -100.0, "max": 100.0, "step": 0.1},
		],
		"code": """
uniform float hue = 0.0;
uniform float saturation = 0.0;
uniform float lightness = 0.0;
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}
void fragment() {
	vec4 c = unpremul(texture(TEXTURE, UV));
	vec3 h = rgb2hsv(c.rgb);
	h.x = fract(h.x + hue / 360.0);
	h.y = clamp(h.y * (1.0 + saturation / 100.0), 0.0, 1.0);
	vec3 rgb = hsv2rgb(h);
	rgb = lightness >= 0.0 ? mix(rgb, vec3(1.0), lightness / 100.0) : mix(rgb, vec3(0.0), -lightness / 100.0);
	COLOR = premul(vec4(rgb, c.a));
}
""",
	},
	"invert": {
		"title": "Invert",
		"params": [
			{"name": "amount", "label": "Blend With Original", "kind": "float", "default": 100.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
		],
		"code": """
uniform float amount = 100.0;
void fragment() {
	vec4 c = unpremul(texture(TEXTURE, UV));
	c.rgb = mix(c.rgb, 1.0 - c.rgb, amount / 100.0);
	COLOR = premul(c);
}
""",
	},
	"ramp": {
		"title": "Gradient Ramp",
		"params": [
			{"name": "shape", "label": "Ramp Shape", "kind": "choice", "default": 0, "options": ["Linear Ramp", "Radial Ramp"]},
			{"name": "p0", "label": "Start of Ramp", "kind": "vec2", "default": Vector2(960, 0)},
			{"name": "c0", "label": "Start Color", "kind": "color", "default": Color(0.1, 0.2, 0.55, 1)},
			{"name": "p1", "label": "End of Ramp", "kind": "vec2", "default": Vector2(960, 1080)},
			{"name": "c1", "label": "End Color", "kind": "color", "default": Color(0.02, 0.03, 0.12, 1)},
			{"name": "blend", "label": "Blend With Original", "kind": "float", "default": 100.0, "min": 0.0, "max": 100.0, "step": 0.1, "suffix": "%"},
		],
		"code": """
uniform int shape = 0;
uniform vec2 p0 = vec2(960.0, 0.0);
uniform vec4 c0 = vec4(0.1, 0.2, 0.55, 1.0);
uniform vec2 p1 = vec2(960.0, 1080.0);
uniform vec4 c1 = vec4(0.02, 0.03, 0.12, 1.0);
uniform float blend = 100.0;
void fragment() {
	vec4 base = unpremul(texture(TEXTURE, UV));
	vec2 P = UV * comp_size;
	float t;
	if (shape == 0) {
		vec2 d = p1 - p0;
		t = dot(P - p0, d) / max(dot(d, d), 0.0001);
	} else {
		t = length(P - p0) / max(length(p1 - p0), 0.0001);
	}
	t = clamp(t, 0.0, 1.0);
	vec4 rc = mix(c0, c1, t);
	float k = blend / 100.0;
	vec3 rgb = mix(base.rgb, rc.rgb, k);
	float a = base.a * mix(1.0, rc.a, k);
	COLOR = premul(vec4(rgb, a));
}
""",
	},
}

## How a layer is blended into the composition when it goes through an offscreen pass.
## (Layers drawn directly use CanvasItemMaterial blend modes instead.)
const BLEND_CODE := {
	"normal": "render_mode blend_premul_alpha;\nuniform float opacity = 1.0;\nvoid fragment() { COLOR = texture(TEXTURE, UV) * opacity; }\n",
	"add": "render_mode blend_add;\nuniform float opacity = 1.0;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(c.a > 0.0001 ? c.rgb / c.a : vec3(0.0), c.a * opacity); }\n",
	"multiply": "render_mode blend_mul;\nuniform float opacity = 1.0;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); vec3 s = c.a > 0.0001 ? c.rgb / c.a : vec3(0.0); COLOR = vec4(mix(vec3(1.0), s, c.a * opacity), 1.0); }\n",
	"subtract": "render_mode blend_sub;\nuniform float opacity = 1.0;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(c.a > 0.0001 ? c.rgb / c.a : vec3(0.0), c.a * opacity); }\n",
}

static var _shaders: Dictionary = {}
static var _blend_shaders: Dictionary = {}
static var _canvas_mats: Dictionary = {}


static func shader_for(type: String) -> Shader:
	if _shaders.has(type):
		return _shaders[type]
	var s := Shader.new()
	s.code = HEADER + String((REG[type] as Dictionary)["code"])
	_shaders[type] = s
	return s


static func blend_shader(mode: String) -> Shader:
	var key := mode if BLEND_CODE.has(mode) else "normal"
	if _blend_shaders.has(key):
		return _blend_shaders[key]
	var s := Shader.new()
	s.code = "shader_type canvas_item;\n" + String(BLEND_CODE[key])
	_blend_shaders[key] = s
	return s


## Shared CanvasItemMaterial for drawing a layer straight into the composition.
static func canvas_material(mode: String) -> CanvasItemMaterial:
	if _canvas_mats.has(mode):
		return _canvas_mats[mode]
	var m := CanvasItemMaterial.new()
	match mode:
		"add":
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		"multiply":
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		"subtract":
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
		_:
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
	_canvas_mats[mode] = m
	return m


static func param_meta(type: String, pname: String) -> Dictionary:
	for p in (REG[type] as Dictionary)["params"]:
		if String(p["name"]) == pname:
			return p
	return {}
