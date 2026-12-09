@tool
extends RefCounted
## Blend modes for PhotoCraft, ported from the PhotoCraft desktop app (crates/color/src/blend.rs,
## which follows the PDF / ISO 32000-2 and W3C Compositing formulas with Photoshop's variants).
## Ids "normal", "multiply" and "add" are the ones .photocraft files already used; "add" is Linear Dodge.

const MODES: Array[String] = [
	"normal", "darken", "multiply", "color_burn", "linear_burn", "darker_color",
	"lighten", "screen", "color_dodge", "add", "lighter_color",
	"overlay", "soft_light", "hard_light", "vivid_light", "linear_light", "pin_light", "hard_mix",
	"difference", "exclusion", "subtract", "divide",
	"hue", "saturation", "color", "luminosity",
]

const LABELS := {
	"normal": "Normal", "darken": "Darken", "multiply": "Multiply", "color_burn": "Color Burn",
	"linear_burn": "Linear Burn", "darker_color": "Darker Color", "lighten": "Lighten", "screen": "Screen",
	"color_dodge": "Color Dodge", "add": "Linear Dodge (Add)", "lighter_color": "Lighter Color",
	"overlay": "Overlay", "soft_light": "Soft Light", "hard_light": "Hard Light", "vivid_light": "Vivid Light",
	"linear_light": "Linear Light", "pin_light": "Pin Light", "hard_mix": "Hard Mix",
	"difference": "Difference", "exclusion": "Exclusion", "subtract": "Subtract", "divide": "Divide",
	"hue": "Hue", "saturation": "Saturation", "color": "Color", "luminosity": "Luminosity",
}

static var _shader: Shader


static func label(id: String) -> String:
	return String(LABELS.get(id, id.capitalize()))


# --- separable modes ---------------------------------------------------------------------------

static func _color_burn(cb: float, cs: float) -> float:
	if cb >= 1.0:
		return 1.0
	if cs <= 0.0:
		return 0.0
	return 1.0 - minf((1.0 - cb) / cs, 1.0)


static func _color_dodge(cb: float, cs: float) -> float:
	if cb <= 0.0:
		return 0.0
	if cs >= 1.0:
		return 1.0
	return minf(cb / (1.0 - cs), 1.0)


static func _hard_light(cb: float, cs: float) -> float:
	if cs <= 0.5:
		return cb * 2.0 * cs
	var s := 2.0 * cs - 1.0
	return cb + s - cb * s


## Photoshop's Soft Light: the W3C curve (cubic below a quarter, sqrt above).
static func _soft_light(cb: float, cs: float) -> float:
	if cs <= 0.5:
		return 2.0 * cb * cs + cb * cb * (1.0 - 2.0 * cs)
	var b := maxf(cb, 0.0)
	var d := ((16.0 * b - 12.0) * b + 4.0) * b if b <= 0.25 else sqrt(b)
	return 2.0 * cb * (1.0 - cs) + d * (2.0 * cs - 1.0)


static func _vivid_hard_mix(cb: float, cs: float) -> float:
	var edge := 1e-4
	if cs <= 0.5:
		if cb >= 1.0 - edge:
			return 1.0
		if cs <= 0.0:
			return 0.0
		return 1.0 - minf((1.0 - cb) / (2.0 * cs), 1.0)
	if cb <= edge:
		return 0.0
	if cs >= 1.0:
		return 1.0
	return minf(cb / (2.0 * (1.0 - cs)), 1.0)


## B(cb, cs) for one channel.
static func channel(id: String, cb: float, cs: float) -> float:
	match id:
		"darken":
			return minf(cb, cs)
		"multiply":
			return cb * cs
		"color_burn":
			return _color_burn(cb, cs)
		"linear_burn":
			return maxf(cb + cs - 1.0, 0.0)
		"lighten":
			return maxf(cb, cs)
		"screen":
			return cb + cs - cb * cs
		"color_dodge":
			return _color_dodge(cb, cs)
		"add":
			return minf(cb + cs, 1.0)
		"overlay":
			return _hard_light(cs, cb)
		"soft_light":
			return _soft_light(cb, cs)
		"hard_light":
			return _hard_light(cb, cs)
		"vivid_light":
			if cs <= 0.0:
				return 0.0
			if cs >= 1.0:
				return 1.0
			if cs <= 0.5:
				return _color_burn(cb, 2.0 * cs)
			return _color_dodge(cb, 2.0 * (cs - 0.5))
		"linear_light":
			return clampf(cb + 2.0 * cs - 1.0, 0.0, 1.0)
		"pin_light":
			if cs <= 0.5:
				return minf(cb, 2.0 * cs)
			return maxf(cb, 2.0 * cs - 1.0)
		"hard_mix":
			return 1.0 if _vivid_hard_mix(cb, cs) >= 0.5 - 1e-6 else 0.0
		"difference":
			return absf(cb - cs)
		"exclusion":
			return cb + cs - 2.0 * cb * cs
		"subtract":
			return maxf(cb - cs, 0.0)
		"divide":
			if cs <= 0.0:
				return 0.0 if cb <= 0.0 else 1.0
			return minf(cb / cs, 1.0)
	return cs


# --- non-separable modes (W3C Compositing Level 1) ----------------------------------------------

static func lum(c: Vector3) -> float:
	return 0.3 * c.x + 0.59 * c.y + 0.11 * c.z


static func _clip_color(c: Vector3) -> Vector3:
	var l := lum(c)
	var n := minf(c.x, minf(c.y, c.z))
	var x := maxf(c.x, maxf(c.y, c.z))
	var out := c
	if n < 0.0:
		var d := l - n
		if l > 0.0 and d > 0.0:
			out = Vector3(l, l, l) + (out - Vector3(l, l, l)) * (l / d)
		else:
			out = Vector3(l, l, l)
	if x > 1.0:
		var d2 := x - l
		if l < 1.0 and d2 > 0.0:
			out = Vector3(l, l, l) + (out - Vector3(l, l, l)) * ((1.0 - l) / d2)
		else:
			out = Vector3(l, l, l)
	return out


static func _set_lum(c: Vector3, l: float) -> Vector3:
	var d := l - lum(c)
	return _clip_color(Vector3(c.x + d, c.y + d, c.z + d))


static func _sat(c: Vector3) -> float:
	return maxf(c.x, maxf(c.y, c.z)) - minf(c.x, minf(c.y, c.z))


static func _set_sat(c: Vector3, s: float) -> Vector3:
	var mx := maxf(c.x, maxf(c.y, c.z))
	var mn := minf(c.x, minf(c.y, c.z))
	if mx <= mn:
		return Vector3.ZERO
	return (c - Vector3(mn, mn, mn)) * (s / (mx - mn))


## B(Cb, Cs) for a whole RGB triple, including the non-separable modes.
static func rgb(id: String, cb: Vector3, cs: Vector3) -> Vector3:
	match id:
		"hue":
			return _set_lum(_set_sat(cs, _sat(cb)), lum(cb))
		"saturation":
			return _set_lum(_set_sat(cb, _sat(cs)), lum(cb))
		"color":
			return _set_lum(cs, lum(cb))
		"luminosity":
			return _set_lum(cb, lum(cs))
		"darker_color":
			return cs if lum(cs) < lum(cb) else cb
		"lighter_color":
			return cs if lum(cs) > lum(cb) else cb
	return Vector3(channel(id, cb.x, cs.x), channel(id, cb.y, cs.y), channel(id, cb.z, cs.z))


## Straight-alpha source over straight-alpha backdrop with a blend mode and opacity
## (αo = αs + αb(1 − αs); αo·Co = (1 − αs)·αb·Cb + (1 − αb)·αs·Cs + αs·αb·B(Cb, Cs)).
static func composite_px(d: Color, s: Color, opacity: float, id: String) -> Color:
	var a_s := s.a * opacity
	if a_s <= 0.0:
		return d
	var ab := d.a
	var cb := Vector3(d.r, d.g, d.b)
	var cs := Vector3(s.r, s.g, s.b)
	var b := rgb(id, cb, cs)
	var ao := a_s + ab * (1.0 - a_s)
	if ao <= 0.0:
		return Color(0, 0, 0, 0)
	var c := (cb * ((1.0 - a_s) * ab) + cs * ((1.0 - ab) * a_s) + b * (a_s * ab)) / ao
	return Color(clampf(c.x, 0.0, 1.0), clampf(c.y, 0.0, 1.0), clampf(c.z, 0.0, 1.0), ao)


# --- live canvas -------------------------------------------------------------------------------

const SHADER_CODE := """shader_type canvas_item;
uniform int mode = 0;
uniform sampler2D backdrop : hint_screen_texture, filter_nearest;
uniform sampler2D mask_tex : filter_nearest;
uniform bool use_mask = false;

float lum(vec3 c) { return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b; }
vec3 clip_color(vec3 c) {
	float l = lum(c);
	float n = min(c.r, min(c.g, c.b));
	float x = max(c.r, max(c.g, c.b));
	vec3 o = c;
	if (n < 0.0) {
		float d = l - n;
		o = (l > 0.0 && d > 0.0) ? vec3(l) + (o - vec3(l)) * (l / d) : vec3(l);
	}
	if (x > 1.0) {
		float d2 = x - l;
		o = (l < 1.0 && d2 > 0.0) ? vec3(l) + (o - vec3(l)) * ((1.0 - l) / d2) : vec3(l);
	}
	return o;
}
vec3 set_lum(vec3 c, float l) { return clip_color(c + vec3(l - lum(c))); }
float sat(vec3 c) { return max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)); }
vec3 set_sat(vec3 c, float s) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	if (mx <= mn) { return vec3(0.0); }
	return (c - vec3(mn)) * (s / (mx - mn));
}
float cburn(float cb, float cs) {
	if (cb >= 1.0) { return 1.0; }
	if (cs <= 0.0) { return 0.0; }
	return 1.0 - min((1.0 - cb) / cs, 1.0);
}
float cdodge(float cb, float cs) {
	if (cb <= 0.0) { return 0.0; }
	if (cs >= 1.0) { return 1.0; }
	return min(cb / (1.0 - cs), 1.0);
}
float hlight(float cb, float cs) {
	if (cs <= 0.5) { return cb * 2.0 * cs; }
	float s = 2.0 * cs - 1.0;
	return cb + s - cb * s;
}
float slight(float cb, float cs) {
	if (cs <= 0.5) { return 2.0 * cb * cs + cb * cb * (1.0 - 2.0 * cs); }
	float b = max(cb, 0.0);
	float d = (b <= 0.25) ? ((16.0 * b - 12.0) * b + 4.0) * b : sqrt(b);
	return 2.0 * cb * (1.0 - cs) + d * (2.0 * cs - 1.0);
}
float vhm(float cb, float cs) {
	float e = 0.0001;
	if (cs <= 0.5) {
		if (cb >= 1.0 - e) { return 1.0; }
		if (cs <= 0.0) { return 0.0; }
		return 1.0 - min((1.0 - cb) / (2.0 * cs), 1.0);
	}
	if (cb <= e) { return 0.0; }
	if (cs >= 1.0) { return 1.0; }
	return min(cb / (2.0 * (1.0 - cs)), 1.0);
}
float chan(int m, float cb, float cs) {
	if (m == 1) { return min(cb, cs); }
	if (m == 2) { return cb * cs; }
	if (m == 3) { return cburn(cb, cs); }
	if (m == 4) { return max(cb + cs - 1.0, 0.0); }
	if (m == 6) { return max(cb, cs); }
	if (m == 7) { return cb + cs - cb * cs; }
	if (m == 8) { return cdodge(cb, cs); }
	if (m == 9) { return min(cb + cs, 1.0); }
	if (m == 11) { return hlight(cs, cb); }
	if (m == 12) { return slight(cb, cs); }
	if (m == 13) { return hlight(cb, cs); }
	if (m == 14) {
		if (cs <= 0.0) { return 0.0; }
		if (cs >= 1.0) { return 1.0; }
		if (cs <= 0.5) { return cburn(cb, 2.0 * cs); }
		return cdodge(cb, 2.0 * (cs - 0.5));
	}
	if (m == 15) { return clamp(cb + 2.0 * cs - 1.0, 0.0, 1.0); }
	if (m == 16) {
		if (cs <= 0.5) { return min(cb, 2.0 * cs); }
		return max(cb, 2.0 * cs - 1.0);
	}
	if (m == 17) { return (vhm(cb, cs) >= 0.499999) ? 1.0 : 0.0; }
	if (m == 18) { return abs(cb - cs); }
	if (m == 19) { return cb + cs - 2.0 * cb * cs; }
	if (m == 20) { return max(cb - cs, 0.0); }
	if (m == 21) {
		if (cs <= 0.0) { return (cb <= 0.0) ? 0.0 : 1.0; }
		return min(cb / cs, 1.0);
	}
	return cs;
}
vec3 blend_rgb(int m, vec3 cb, vec3 cs) {
	if (m == 5) { return (lum(cs) < lum(cb)) ? cs : cb; }
	if (m == 10) { return (lum(cs) > lum(cb)) ? cs : cb; }
	if (m == 22) { return set_lum(set_sat(cs, sat(cb)), lum(cb)); }
	if (m == 23) { return set_lum(set_sat(cb, sat(cs)), lum(cb)); }
	if (m == 24) { return set_lum(cs, lum(cb)); }
	if (m == 25) { return set_lum(cb, lum(cs)); }
	return vec3(chan(m, cb.r, cs.r), chan(m, cb.g, cs.g), chan(m, cb.b, cs.b));
}
void fragment() {
	vec4 s = COLOR;
	if (use_mask) { s.a *= texture(mask_tex, UV).r; }
	vec3 cb = texture(backdrop, SCREEN_UV).rgb;
	COLOR = vec4(blend_rgb(mode, cb, s.rgb), s.a);
}
"""


## A material that blends a layer's TextureRect with what is already drawn under it.
## Mode indexes follow MODES.
static func make_material(id: String, mask_tex: Texture2D = null) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("mode", maxi(0, MODES.find(id)))
	if mask_tex != null:
		mat.set_shader_parameter("mask_tex", mask_tex)
		mat.set_shader_parameter("use_mask", true)
	return mat
