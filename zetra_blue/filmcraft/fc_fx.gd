@tool
extends RefCounted
## FilmCraft's clip effects for sci-fi, horror and psychological-horror work.
##
## Each clip has a list of effects: {"id": String, "on": bool, "p": [value, value, value]} (clip["fx"]).
## The catalog below says what each one is called and what its (up to three) settings are.
##
## Preview: one shader (get_shader) that every clip layer uses; set_params() hands it the clip's effects and
## the time since the clip started, so effects that move (flicker, glitch, heartbeat...) are the same on every
## play and in an exported frame.
## Export: ffmpeg() turns the same effects into ffmpeg filters. Where ffmpeg has no exact equivalent the
## effect is approximated ("approx") or left out ("none"); the catalog says which, and the editor tells you.

## label, default, min, max, raw (true = the value is passed as is, otherwise value / 100)
const CATALOG: Array = [
	{"id": "holo", "u": "fx_holo", "group": "Sci-Fi", "name": "Hologram", "export": "approx",
		"p": [["Strength", 70, 0, 100, false], ["Scanlines", 50, 0, 100, false], ["Flicker", 30, 0, 100, false]]},
	{"id": "night", "u": "fx_night", "group": "Sci-Fi", "name": "Night Vision", "export": "approx",
		"p": [["Gain", 60, 0, 100, false], ["Noise", 40, 0, 100, false]]},
	{"id": "thermal", "u": "fx_thermal", "group": "Sci-Fi", "name": "Thermal Vision", "export": "approx",
		"p": [["Mix", 100, 0, 100, false], ["Contrast", 30, 0, 100, false]]},
	{"id": "glitch", "u": "fx_glitch", "group": "Sci-Fi", "name": "Glitch", "export": "approx",
		"p": [["Amount", 50, 0, 100, false], ["Block size", 40, 0, 100, false], ["Speed", 50, 0, 100, false]]},
	{"id": "crt", "u": "fx_crt", "group": "Sci-Fi", "name": "CRT Monitor", "export": "approx",
		"p": [["Scanlines", 50, 0, 100, false], ["Curvature", 30, 0, 100, false], ["RGB mask", 30, 0, 100, false]]},
	{"id": "chroma", "u": "fx_chroma", "group": "Sci-Fi", "name": "Chromatic Aberration", "export": "approx",
		"p": [["Amount", 30, 0, 100, false]]},
	{"id": "pixel", "u": "fx_pixel", "group": "Sci-Fi", "name": "Pixelate", "export": "ok",
		"p": [["Size", 15, 0, 100, false]]},
	{"id": "cyber", "u": "fx_cyber", "group": "Sci-Fi", "name": "Cyber Grade (teal and orange)", "export": "approx",
		"p": [["Amount", 70, 0, 100, false], ["Contrast", 30, 0, 100, false]]},
	{"id": "loss", "u": "fx_loss", "group": "Sci-Fi", "name": "Signal Loss", "export": "approx",
		"p": [["Amount", 40, 0, 100, false], ["Rate", 40, 0, 100, false]]},
	{"id": "grain", "u": "fx_grain", "group": "Horror", "name": "Film Grain", "export": "ok",
		"p": [["Amount", 35, 0, 100, false], ["Size", 20, 0, 100, false]]},
	{"id": "vhs", "u": "fx_vhs", "group": "Horror", "name": "VHS Tape", "export": "approx",
		"p": [["Tracking", 40, 0, 100, false], ["Colour bleed", 40, 0, 100, false], ["Noise", 40, 0, 100, false]]},
	{"id": "flicker", "u": "fx_flicker", "group": "Horror", "name": "Flicker", "export": "ok",
		"p": [["Amount", 40, 0, 100, false], ["Speed", 50, 0, 100, false]]},
	{"id": "vig", "u": "fx_vig", "group": "Horror", "name": "Dark Vignette", "export": "approx",
		"p": [["Darkness", 70, 0, 100, false], ["Size", 50, 0, 100, false], ["Red tint", 30, 0, 100, false]]},
	{"id": "dead", "u": "fx_dead", "group": "Horror", "name": "Dead Color", "export": "approx",
		"p": [["Desaturate", 70, 0, 100, false], ["Cold tint", 40, 0, 100, false], ["Crush blacks", 30, 0, 100, false]]},
	{"id": "found", "u": "fx_found", "group": "Horror", "name": "Found Footage", "export": "approx",
		"p": [["Shake", 40, 0, 100, false], ["Grain", 40, 0, 100, false], ["Vignette", 40, 0, 100, false]]},
	{"id": "strobe", "u": "fx_strobe", "group": "Horror", "name": "Strobe Flash", "export": "approx",
		"p": [["Rate", 30, 0, 100, false], ["Length", 40, 0, 100, false], ["Invert", 100, 0, 100, false]]},
	{"id": "heart", "u": "fx_heart", "group": "Psychological", "name": "Heartbeat", "export": "approx",
		"p": [["Rate (BPM)", 70, 30, 200, true], ["Pulse", 50, 0, 100, false], ["Vignette", 50, 0, 100, false]]},
	{"id": "ghost", "u": "fx_ghost", "group": "Psychological", "name": "Double Vision", "export": "approx",
		"p": [["Offset", 30, 0, 100, false], ["Opacity", 50, 0, 100, false], ["Drift", 30, 0, 100, false]]},
	{"id": "warp", "u": "fx_warp", "group": "Psychological", "name": "Dream Warp", "export": "approx",
		"p": [["Amount", 30, 0, 100, false], ["Detail", 40, 0, 100, false], ["Speed", 40, 0, 100, false]]},
	{"id": "fisheye", "u": "fx_fisheye", "group": "Psychological", "name": "Lens Distortion", "export": "approx",
		"p": [["Amount", 40, -100, 100, false]]},
	{"id": "dblur", "u": "fx_dblur", "group": "Psychological", "name": "Dream Blur", "export": "approx",
		"p": [["Blur", 40, 0, 100, false], ["Glow", 20, 0, 100, false]]},
	{"id": "breath", "u": "fx_breath", "group": "Psychological", "name": "Breathing Zoom", "export": "none",
		"p": [["Amount", 30, 0, 100, false], ["Rate (per min)", 12, 4, 60, true]]},
	{"id": "shake", "u": "fx_shake", "group": "Psychological", "name": "Camera Shake", "export": "approx",
		"p": [["Amount", 30, 0, 100, false], ["Speed", 50, 0, 100, false]]},
	{"id": "neg", "u": "fx_neg", "group": "Psychological", "name": "Negative", "export": "ok",
		"p": [["Amount", 100, 0, 100, false]]},
	{"id": "tear", "u": "fx_tear", "group": "Psychological", "name": "Reality Tear", "export": "none",
		"p": [["Amount", 50, 0, 100, false], ["Bands", 30, 0, 100, false], ["Speed", 40, 0, 100, false]]},
]

const KINDS_WITH_FX: Array[String] = ["video", "image", "matte"]


static func def(id: String) -> Dictionary:
	for e in CATALOG:
		if String((e as Dictionary)["id"]) == id:
			return e
	return {}


static func new_instance(id: String) -> Dictionary:
	var d := def(id)
	var p: Array = []
	for pr in (d.get("p", []) as Array):
		p.append(float((pr as Array)[1]))
	return {"id": id, "on": true, "p": p}


## Entries for FilmCraft's Effects tab: {"group", "name", "id"}.
static func tree_entries() -> Array:
	var out: Array = []
	for e in CATALOG:
		var d: Dictionary = e
		out.append({"group": String(d["group"]), "name": String(d["name"]), "id": "fx:" + String(d["id"])})
	out.append({"group": "Sci-Fi", "name": "Clear Effects", "id": "fx_clear"})
	return out


static func any_on(list: Array) -> bool:
	for i in list:
		if bool((i as Dictionary).get("on", true)):
			return true
	return false


## A short text that changes when the list of effects (or which are on) changes; forms rebuild when it does.
static func signature(c: Dictionary) -> String:
	var s := ""
	for i in (c.get("fx", []) as Array):
		s += "%s%d," % [String((i as Dictionary)["id"]), 1 if bool((i as Dictionary).get("on", true)) else 0]
	return s


static func kind_supported(kind: String) -> bool:
	return KINDS_WITH_FX.has(kind)


# --- demo boxes (Effects tab) -----------------------------------------------------------------

static var _demo_tex: Texture2D = null


## A small made-up scene (sky, sun, hills, a figure, a few bright dots) that every demo box runs its effect on.
## It has detail and strong colours so that grain, glitch, warp, hue and vignette effects all show up clearly.
static func demo_texture() -> Texture2D:
	if _demo_tex != null:
		return _demo_tex
	var w := 192
	var h := 108
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var top := Color("#2a3f8f")
	var low := Color("#f0a35a")
	for y in h:
		var row := top.lerp(low, pow(float(y) / float(h), 1.4))
		for x in w:
			img.set_pixel(x, y, row)
	# sun
	_demo_disc(img, 138, 38, 17, Color("#fff2c0"))
	# hills
	for x in w:
		var hy := int(74.0 + sin(float(x) * 0.045) * 9.0 + sin(float(x) * 0.13) * 3.0)
		for y in range(hy, h):
			img.set_pixel(x, y, Color("#1f5a45").lerp(Color("#0d2a22"), float(y - hy) / float(h - hy)))
	# a figure in the middle (head and body) so faces / edges / doubles read well
	_demo_disc(img, 70, 52, 7, Color("#f3d2b0"))
	for y in range(60, 92):
		for x in range(62, 79):
			if x >= 62 + (y - 60) / 8 and x <= 78 - (y - 60) / 8:
				img.set_pixel(x, y, Color("#c23b3b"))
	# thin lines and bright dots for the effects that smear, split or pixelate
	for x in range(8, w - 8):
		img.set_pixel(x, 14, Color("#e8e8e8"))
		img.set_pixel(x, 15, Color("#e8e8e8"))
	for i in 9:
		_demo_disc(img, 14 + i * 20, 98, 2, Color.from_hsv(float(i) / 9.0, 0.8, 1.0))
	_demo_tex = ImageTexture.create_from_image(img)
	return _demo_tex


static func _demo_disc(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for y in range(maxi(0, cy - r), mini(img.get_height(), cy + r + 1)):
		for x in range(maxi(0, cx - r), mini(img.get_width(), cx + r + 1)):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r:
				img.set_pixel(x, y, col)


## A material that shows one effect (at its default settings) on demo_texture(). Update its "t" to play it.
static func demo_material(id: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = get_shader()
	set_params(mat, [new_instance(id)], 0.0)
	return mat


# --- preview ----------------------------------------------------------------------------------

static var _shader: Shader = null


static func get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		var decl := ""
		for e in CATALOG:
			decl += "uniform vec4 %s = vec4(0.0);\n" % String((e as Dictionary)["u"])
		_shader.code = CODE.replace("//UNIFORMS", decl)
	return _shader


## Hands the clip's effects to the shader. t = seconds since the clip started.
static func set_params(mat: ShaderMaterial, list: Array, t: float) -> void:
	mat.set_shader_parameter("t", t)
	var active := {}
	for inst in list:
		var i: Dictionary = inst
		if bool(i.get("on", true)):
			active[String(i["id"])] = i
	for e in CATALOG:
		var d: Dictionary = e
		var v := Vector4(0, 0, 0, 0)
		if active.has(String(d["id"])):
			var ps: Array = (active[String(d["id"])] as Dictionary)["p"]
			v.x = 1.0
			var prs: Array = d["p"]
			for k in range(mini(3, prs.size())):
				var raw: bool = (prs[k] as Array)[4]
				var val := float(ps[k]) if k < ps.size() else float((prs[k] as Array)[1])
				var scaled := val if raw else val / 100.0
				match k:
					0:
						v.y = scaled
					1:
						v.z = scaled
					2:
						v.w = scaled
		mat.set_shader_parameter(String(d["u"]), v)


const CODE := """
shader_type canvas_item;
uniform float bright = 0.0;
uniform float contrast = 1.0;
uniform float sat = 1.0;
uniform float t = 0.0;
//UNIFORMS

float h11(float p) { return fract(sin(p * 127.1) * 43758.5453); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 sat_mix(vec3 c, float s) { float g = dot(c, vec3(0.299, 0.587, 0.114)); return mix(vec3(g), c, s); }

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 uv = UV;

	// ---- where each pixel is read from -------------------------------------------------------------
	if (fx_shake.x > 0.5) {
		float a = fx_shake.y * 0.02;
		float sp = 20.0 + fx_shake.z * 60.0;
		uv += vec2(sin(t * sp * 1.3) + 0.5 * sin(t * sp * 2.7), cos(t * sp * 1.1) + 0.5 * cos(t * sp * 3.1)) * a;
	}
	if (fx_found.x > 0.5) {
		float a = fx_found.y * 0.015;
		uv += vec2(sin(t * 23.0) + 0.5 * sin(t * 57.0), cos(t * 19.0) + 0.5 * cos(t * 47.0)) * a;
	}
	if (fx_breath.x > 0.5) {
		float z = 1.0 - (0.5 + 0.5 * sin(t * TAU * fx_breath.z / 60.0)) * fx_breath.y * 0.12;
		uv = (uv - 0.5) * z + 0.5;
	}
	if (fx_fisheye.x > 0.5) {
		vec2 cc = uv - 0.5;
		uv = 0.5 + cc * (1.0 + fx_fisheye.y * dot(cc, cc) * 2.0);
	}
	if (fx_crt.x > 0.5) {
		vec2 cc = uv - 0.5;
		uv = 0.5 + cc * (1.0 + fx_crt.z * dot(cc, cc) * 0.8);
	}
	if (fx_warp.x > 0.5) {
		float k = 4.0 + fx_warp.z * 24.0;
		float sp = 0.5 + fx_warp.w * 3.0;
		uv += vec2(sin(uv.y * k + t * sp), cos(uv.x * k + t * sp)) * fx_warp.y * 0.03;
	}
	if (fx_tear.x > 0.5) {
		float bands = 4.0 + fx_tear.z * 40.0;
		float tt = floor(t * (2.0 + fx_tear.w * 14.0));
		float b = floor(uv.y * bands);
		if (h21(vec2(b, tt)) > 1.0 - fx_tear.y * 0.5) {
			uv.x += (h21(vec2(b + 3.0, tt)) - 0.5) * fx_tear.y * 0.4;
		}
	}
	if (fx_glitch.x > 0.5) {
		float tt = floor(t * (4.0 + fx_glitch.w * 20.0));
		vec2 bl = floor(uv * vec2(4.0 + fx_glitch.z * 16.0, 3.0 + fx_glitch.z * 30.0));
		if (h21(bl + tt) > 1.0 - fx_glitch.y * 0.3) {
			uv.x += (h21(bl + tt + 9.0) - 0.5) * 0.25 * fx_glitch.y;
		}
	}
	if (fx_vhs.x > 0.5) {
		float wob = sin(uv.y * 60.0 + t * 8.0) * 0.0015 * fx_vhs.y;
		float d = abs(uv.y - (1.0 - fract(t * 0.18)));
		float bar = smoothstep(0.08, 0.0, d);
		uv.x += bar * fx_vhs.y * 0.05 * (h11(floor(uv.y * 200.0) + floor(t * 20.0)) - 0.3) + wob;
	}
	if (fx_pixel.x > 0.5) {
		float s = 1.0 + fx_pixel.y * 60.0;
		vec2 cell = px * s;
		uv = (floor(uv / cell) + 0.5) * cell;
	}

	// ---- reading the picture -----------------------------------------------------------------------
	vec4 base = texture(TEXTURE, uv);
	vec3 col = base.rgb;
	float alpha = base.a;
	float ca = 0.0;
	if (fx_chroma.x > 0.5) { ca += fx_chroma.y * 0.02; }
	if (fx_glitch.x > 0.5) { ca += fx_glitch.y * 0.01; }
	if (fx_vhs.x > 0.5) { ca += fx_vhs.z * 0.006; }
	if (ca > 0.0) {
		vec2 off = (uv - 0.5) * ca * 4.0 + vec2(ca * 0.5, 0.0);
		col.r = texture(TEXTURE, uv + off).r;
		col.b = texture(TEXTURE, uv - off).b;
	}
	if (fx_ghost.x > 0.5) {
		vec2 go = vec2(0.02 + fx_ghost.y * 0.06, 0.004) + vec2(sin(t * 0.9), cos(t * 1.1)) * fx_ghost.w * 0.03;
		col = mix(col, texture(TEXTURE, uv + go).rgb, fx_ghost.z * 0.6);
	}
	if (fx_dblur.x > 0.5) {
		float r = fx_dblur.y * 0.012;
		vec3 s = col;
		s += texture(TEXTURE, uv + vec2(r, 0.0)).rgb;
		s += texture(TEXTURE, uv - vec2(r, 0.0)).rgb;
		s += texture(TEXTURE, uv + vec2(0.0, r)).rgb;
		s += texture(TEXTURE, uv - vec2(0.0, r)).rgb;
		s += texture(TEXTURE, uv + vec2(r, r) * 0.7).rgb;
		s += texture(TEXTURE, uv - vec2(r, r) * 0.7).rgb;
		s += texture(TEXTURE, uv + vec2(r, -r) * 0.7).rgb;
		s += texture(TEXTURE, uv - vec2(r, -r) * 0.7).rgb;
		s /= 9.0;
		col = s + fx_dblur.z * 0.35 * max(s - vec3(0.6), vec3(0.0));
	}

	// ---- the clip's own colour settings, then the colour effects ----------------------------------
	col = col + vec3(bright);
	col = (col - vec3(0.5)) * contrast + vec3(0.5);
	col = sat_mix(col, sat);

	if (fx_dead.x > 0.5) {
		col = sat_mix(col, 1.0 - fx_dead.y);
		col = mix(col, col * vec3(0.85, 1.0, 1.15), fx_dead.z);
		float cr = fx_dead.w * 0.15;
		col = max(col - vec3(cr), vec3(0.0)) / (1.0 - cr);
	}
	if (fx_cyber.x > 0.5) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 g = mix(col * vec3(0.7, 1.0, 1.1), mix(vec3(0.0, 0.35, 0.45), vec3(1.0, 0.62, 0.3), l), 0.5);
		col = mix(col, g, fx_cyber.y);
		col = (col - vec3(0.5)) * (1.0 + fx_cyber.z * 0.4) + vec3(0.5);
	}
	if (fx_night.x > 0.5) {
		float l = clamp(dot(col, vec3(0.299, 0.587, 0.114)) * (1.0 + fx_night.y * 2.0), 0.0, 1.0);
		vec3 g = vec3(0.05, 1.0, 0.25) * l;
		g += (h21(UV * vec2(900.0, 700.0) + t * 37.0) - 0.5) * fx_night.z * 0.4;
		float vg = 1.0 - smoothstep(0.35, 0.75, length(UV - 0.5));
		col = g * mix(1.0, vg, 0.8);
	}
	if (fx_thermal.x > 0.5) {
		float l = clamp((dot(col, vec3(0.299, 0.587, 0.114)) - 0.5) * (1.0 + fx_thermal.z) + 0.5, 0.0, 1.0);
		vec3 c0 = vec3(0.0, 0.0, 0.25);
		vec3 c1 = vec3(0.5, 0.0, 0.6);
		vec3 c2 = vec3(0.9, 0.2, 0.1);
		vec3 c3 = vec3(1.0, 0.8, 0.0);
		vec3 c4 = vec3(1.0, 1.0, 0.9);
		vec3 hm = l < 0.25 ? mix(c0, c1, l * 4.0) : (l < 0.5 ? mix(c1, c2, (l - 0.25) * 4.0) : (l < 0.75 ? mix(c2, c3, (l - 0.5) * 4.0) : mix(c3, c4, (l - 0.75) * 4.0)));
		col = mix(col, hm, fx_thermal.y);
	}
	if (fx_holo.x > 0.5) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(0.2, 0.9, 1.0) * (0.3 + l * 1.1), fx_holo.y);
		float lines = 80.0 + fx_holo.z * 400.0;
		float sl = 0.65 + 0.35 * sin(UV.y * lines * 3.14159 - t * 3.0);
		col *= mix(1.0, sl, fx_holo.y);
		col *= 1.0 - fx_holo.w * 0.4 * h11(floor(t * 24.0));
	}
	if (fx_crt.x > 0.5) {
		float ph = 1.0 / px.y;
		float pw = 1.0 / px.x;
		float scan = step(1.0, mod(floor(UV.y * ph), 3.0));
		col *= 1.0 - fx_crt.y * 0.4 * (1.0 - scan);
		float xi = mod(floor(UV.x * pw), 3.0);
		vec3 m = vec3(xi < 0.5 ? 1.0 : 0.6, (xi > 0.5 && xi < 1.5) ? 1.0 : 0.6, xi > 1.5 ? 1.0 : 0.6);
		col *= mix(vec3(1.0), m, fx_crt.w);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { col = vec3(0.0); }
	}

	// ---- things laid over the picture ---------------------------------------------------------------
	if (fx_grain.x > 0.5) {
		float s = 1.0 + fx_grain.z * 3.0;
		col += (h21(floor(UV / (px * s)) + floor(t * 24.0) * 17.0) - 0.5) * fx_grain.y * 0.6;
	}
	if (fx_found.x > 0.5) {
		col += (h21(floor(UV / (px * 2.0)) + floor(t * 24.0) * 17.0) - 0.5) * fx_found.z * 0.5;
		col *= 1.0 - fx_found.w * smoothstep(0.3, 0.85, length(UV - 0.5) * 1.2);
	}
	if (fx_vhs.x > 0.5) {
		col += (h21(UV * vec2(700.0, 500.0) + t * 40.0) - 0.5) * fx_vhs.w * 0.5;
		col += step(0.97, h21(vec2(floor(UV.y * 240.0), floor(t * 15.0)))) * fx_vhs.w * 0.35;
		col = sat_mix(col, 1.15);
		col *= 0.92 + 0.08 * sin(UV.y / px.y * 3.14159);
	}
	if (fx_flicker.x > 0.5) {
		col *= 1.0 - fx_flicker.y * 0.6 * h11(floor(t * (6.0 + fx_flicker.z * 30.0)));
	}
	if (fx_heart.x > 0.5) {
		float ph = fract(t * fx_heart.y / 60.0);
		float beat = pow(max(sin(ph * TAU), 0.0), 6.0) + 0.6 * pow(max(sin((ph - 0.18) * TAU), 0.0), 8.0);
		float v = smoothstep(0.25, 0.85, length(UV - 0.5) * 1.2);
		col *= 1.0 - fx_heart.w * v * (0.3 + 0.7 * beat);
		col *= 1.0 + fx_heart.z * 0.25 * beat;
	}
	if (fx_vig.x > 0.5) {
		float v = smoothstep(0.15 + (1.0 - fx_vig.z) * 0.45, 0.85, length(UV - 0.5) * 1.25);
		col = mix(col, vec3(0.5, 0.0, 0.0) * fx_vig.w, v * fx_vig.y);
	}
	if (fx_strobe.x > 0.5) {
		if (fract(t * (0.5 + fx_strobe.y * 8.0)) < fx_strobe.z * 0.5) { col = mix(col, vec3(1.0) - col, fx_strobe.w); }
	}
	if (fx_neg.x > 0.5) { col = mix(col, vec3(1.0) - col, fx_neg.y); }
	if (fx_loss.x > 0.5) {
		float tt = floor(t * (2.0 + fx_loss.z * 14.0));
		float on = step(1.0 - fx_loss.y * 0.5, h11(tt));
		col = mix(col, vec3(h21(UV * vec2(800.0, 600.0) + t * 61.0)), on * 0.9);
	}

	vec4 tint = COLOR;
	COLOR = vec4(clamp(col, 0.0, 1.0) * tint.rgb, alpha * tint.a);
}
"""


# --- export (ffmpeg) --------------------------------------------------------------------------

static func _n(v: float) -> String:
	var s := "%.4f" % v
	return s.rstrip("0").rstrip(".") if "." in s else s


static func _pv(inst: Dictionary, k: int) -> float:
	var d := def(String(inst["id"]))
	var prs: Array = d["p"]
	var ps: Array = inst["p"]
	var val := float(ps[k]) if k < ps.size() else float((prs[k] as Array)[1])
	return val if bool((prs[k] as Array)[4]) else val / 100.0


## ffmpeg filters for a clip's effects, in order. Returns {"filters": Array[String], "notes": Array[String]}.
## Notes say which effects are only approximated, or left out of the export.
static func ffmpeg(list: Array, W: int, H: int) -> Dictionary:
	var f: Array = []
	var notes: Array = []
	for inst in list:
		var i: Dictionary = inst
		if not bool(i.get("on", true)):
			continue
		var id := String(i["id"])
		var d := def(id)
		if d.is_empty():
			continue
		match String(d["export"]):
			"approx":
				notes.append("%s is approximated in the export (the preview is exact)." % String(d["name"]))
			"none":
				notes.append("%s is shown in the preview only and is left out of the export." % String(d["name"]))
		match id:
			"holo":
				var s := _pv(i, 0)
				var tm := [[0.06, 0.118, 0.022], [0.27, 0.531, 0.099], [0.3, 0.59, 0.11]]
				var ident := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
				var m: Array = []
				for r in range(3):
					for c in range(3):
						m.append(_n(lerpf(float(ident[r][c]), float(tm[r][c]), s)))
				f.append("colorchannelmixer=rr=%s:rg=%s:rb=%s:gr=%s:gg=%s:gb=%s:br=%s:bg=%s:bb=%s" % m)
				f.append("drawgrid=w=iw:h=%d:t=1:c=black@%s" % [maxi(2, int(round(7.0 - _pv(i, 1) * 5.0))), _n(0.35 * s)])
				if _pv(i, 2) > 0.01:
					f.append("eq=brightness='-%s*random(0)':eval=frame" % _n(0.2 * _pv(i, 2)))
			"night":
				var g := _pv(i, 0)
				f.append("colorchannelmixer=rr=0:rg=0:rb=0:gr=0.3:gg=0.59:gb=0.11:br=0:bg=0:bb=0")
				f.append("eq=brightness=%s:contrast=%s" % [_n(0.04 + 0.12 * g), _n(1.0 + g * 1.5)])
				if _pv(i, 1) > 0.01:
					f.append("noise=alls=%d:allf=t" % int(_pv(i, 1) * 40.0))
				f.append("vignette=PI/4")
			"thermal":
				f.append("hue=s=0")
				f.append("curves=r='0/0 0.4/0.2 0.7/0.95 1/1':g='0/0 0.5/0 0.75/0.8 1/1':b='0/0.25 0.3/0.5 0.5/0 1/0.4'")
			"glitch":
				var a := _pv(i, 0)
				var sh := int(a * 0.04 * float(W))
				if sh > 0:
					f.append("rgbashift=rh=%d:bh=-%d" % [sh, sh])
				f.append("hue=h='if(gt(random(0),%s),%s*(random(1)-0.5),0)'" % [_n(1.0 - a * 0.25), _n(a * 120.0)])
				f.append("noise=alls=%d:allf=t" % int(a * 12.0))
			"crt":
				if _pv(i, 0) > 0.01:
					f.append("drawgrid=w=iw:h=3:t=1:c=black@%s" % _n(0.4 * _pv(i, 0)))
				if _pv(i, 1) > 0.02:
					f.append("lenscorrection=k1=%s:k2=0" % _n(-_pv(i, 1) * 0.3))
				f.append("vignette=PI/3.5")
			"chroma":
				var n := maxi(1, int(_pv(i, 0) * 0.012 * float(W)))
				f.append("rgbashift=rh=%d:bh=-%d" % [n, n])
			"pixel":
				var s2 := maxi(2, int(1.0 + _pv(i, 0) * 60.0))
				f.append("scale=trunc(iw/%d/2)*2:trunc(ih/%d/2)*2:flags=neighbor" % [s2, s2])
				f.append("scale=iw*%d:ih*%d:flags=neighbor" % [s2, s2])
			"cyber":
				var a2 := _pv(i, 0)
				f.append("colorbalance=rs=%s:bs=%s:rh=%s:bh=%s" % [_n(-0.3 * a2), _n(0.3 * a2), _n(0.3 * a2), _n(-0.3 * a2)])
				f.append("eq=contrast=%s" % _n(1.0 + 0.4 * _pv(i, 1)))
			"loss":
				f.append("noise=alls=90:allf=t:enable='lt(mod(t*%s,1),%s)'" % [_n(2.0 + _pv(i, 1) * 14.0), _n(_pv(i, 0) * 0.4)])
			"grain":
				f.append("noise=alls=%d:allf=t+u" % int(_pv(i, 0) * 45.0))
			"vhs":
				var k := int(1.0 + _pv(i, 1) * 4.0)
				f.append("noise=alls=%d:allf=t" % int(_pv(i, 2) * 35.0))
				f.append("rgbashift=rh=%d:bh=-%d" % [k, k])
				f.append("eq=saturation=1.15:contrast=1.05")
				f.append("drawgrid=w=iw:h=3:t=1:c=black@0.12")
			"flicker":
				f.append("eq=brightness='-%s*random(0)':eval=frame" % _n(_pv(i, 0) * 0.5))
			"vig":
				f.append("vignette=angle=PI/%s" % _n(2.0 + _pv(i, 0) * 5.0 + _pv(i, 1) * 2.5))
				if _pv(i, 2) > 0.02:
					f.append("colorbalance=rs=%s:rm=%s" % [_n(_pv(i, 2) * 0.15), _n(_pv(i, 2) * 0.08)])
			"dead":
				f.append("eq=saturation=%s:contrast=1.05" % _n(1.0 - _pv(i, 0)))
				f.append("colorbalance=bs=%s:bm=%s" % [_n(_pv(i, 1) * 0.2), _n(_pv(i, 1) * 0.1)])
				if _pv(i, 2) > 0.01:
					f.append("curves=all='0/0 %s/0 1/1'" % _n(_pv(i, 2) * 0.15))
			"found", "shake":
				var amp := 0.0
				var sp := 23.0
				if id == "found":
					amp = minf(_pv(i, 0) * 0.012 * float(W), 0.04 * float(W))
				else:
					amp = minf(_pv(i, 0) * 0.015 * float(W), 0.04 * float(W))
					sp = 20.0 + _pv(i, 1) * 60.0
				f.append("scale=trunc(iw*1.1/2)*2:trunc(ih*1.1/2)*2")
				f.append("crop=trunc(iw/1.1/2)*2:trunc(ih/1.1/2)*2:x='(iw-ow)/2+%s*(sin(t*%s)+0.5*sin(t*%s))':y='(ih-oh)/2+%s*(cos(t*%s)+0.5*cos(t*%s))'" % [
					_n(amp), _n(sp), _n(sp * 2.5), _n(amp), _n(sp * 0.85), _n(sp * 2.1)])
				if id == "found":
					f.append("noise=alls=%d:allf=t" % int(_pv(i, 1) * 40.0))
					f.append("vignette=PI/%s" % _n(2.0 + _pv(i, 2) * 5.0))
			"strobe":
				f.append("negate=enable='lt(mod(t*%s,1),%s)'" % [_n(0.5 + _pv(i, 0) * 8.0), _n(_pv(i, 1) * 0.5)])
			"heart":
				f.append("eq=brightness='%s*pow(max(sin(2*PI*t*%s/60),0),6)':eval=frame" % [_n(_pv(i, 1) * 0.2), _n(_pv(i, 0))])
				if _pv(i, 2) > 0.02:
					f.append("vignette=PI/%s" % _n(2.0 + _pv(i, 2) * 5.0))
			"ghost":
				f.append("tmix=frames=3:weights='%s %s 1'" % [_n(_pv(i, 1) * 0.6), _n(_pv(i, 1) * 0.3)])
			"warp":
				f.append("rotate=a='%s*sin(t*%s)':ow=iw:oh=ih:c=black" % [_n(_pv(i, 0) * 0.06), _n(1.0 + _pv(i, 2) * 4.0)])
			"fisheye":
				f.append("lenscorrection=k1=%s:k2=0" % _n(-_pv(i, 0) * 0.4))
			"dblur":
				f.append("gblur=sigma=%s" % _n(maxf(0.1, _pv(i, 0) * 8.0)))
				if _pv(i, 1) > 0.02:
					f.append("eq=brightness=%s" % _n(_pv(i, 1) * 0.08))
			"neg":
				if _pv(i, 0) > 0.5:
					f.append("negate")
	return {"filters": f, "notes": notes}
