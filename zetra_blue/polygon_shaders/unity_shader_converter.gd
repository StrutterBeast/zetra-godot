@tool
class_name UnityShaderConverter
extends RefCounted
## Best-effort converter: Unity ShaderLab/HLSL (.shader, as used by most VRChat
## avatar/world shaders) -> Godot 4 canvas_item (.gdshader).
##
## Two paths:
##  * Poiyomi family (Poiyomi Toon 9.x/10.x from github.com/poiyomi/PoiyomiToonShader,
##    Poiyomi Pro, Thry-locked variants): the HLSL is far too large and 3D-specific to
##    translate, so the bundled 2D port (shaders/poiyomi_toon.gdshader) is used as a
##    template and your file's property defaults are copied into it.
##  * Everything else: Properties -> uniforms, simple fragment bodies, common
##    HLSL->GLSL renames, blend modes. Anything it can't translate is a warning.

const POIYOMI_TEMPLATE := "res://addons/zetra_blue/polygon_shaders/shaders/poiyomi_toon.gdshader"

const UNSUPPORTED := {
	"#pragma geometry": "Geometry shaders have no Godot equivalent (rebuild with vertex shader/particles/multimesh).",
	"[maxvertexcount": "Geometry shaders have no Godot equivalent.",
	"GrabPass": "GrabPass: use `uniform sampler2D screen_tex : hint_screen_texture;` instead.",
	"UnityObjectToClipPos": "Custom vertex transforms were skipped (only the fragment stage is converted).",
	"mul(": "Matrix math (mul) needs manual porting.",
	"_WorldSpaceCameraPos": "Camera position is not available in canvas_item shaders.",
	"tex2Dlod": "tex2Dlod: use textureLod() manually.",
	"UNITY_": "UNITY_* macros need manual porting.",
	"_MainTex_ST": "Texture tiling/offset (_ST) is not auto-converted.",
	"#pragma surface": "Surface shaders (Standard lighting) are 3D-only; only simple unlit logic can be ported.",
	"AudioLink": "AudioLink is VRChat-specific and has no Godot equivalent.",
}

const HELPERS := """float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2 saturate(vec2 x) { return clamp(x, vec2(0.0), vec2(1.0)); }
vec3 saturate(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }
vec4 saturate(vec4 x) { return clamp(x, vec4(0.0), vec4(1.0)); }
"""


static func convert_shader(src: String, use_local_uv := true) -> Dictionary:
	var name := _shader_name(src)
	if is_poiyomi(src, name):
		return _convert_poiyomi(src, name)
	return _convert_generic(src, name, use_local_uv)


## True for Poiyomi Toon / Pro / locked variants.
static func is_poiyomi(src: String, name: String = "") -> bool:
	if name == "":
		name = _shader_name(src)
	return name.to_lower().contains("poiyomi")


# ---------------------------------------------------------------------------
# Poiyomi path
# ---------------------------------------------------------------------------

static func _convert_poiyomi(src: String, name: String) -> Dictionary:
	var warnings: Array[String] = []
	var template := FileAccess.get_file_as_string(POIYOMI_TEMPLATE)
	if template == "":
		warnings.append("Bundled template %s is missing; reinstall the plugin." % POIYOMI_TEMPLATE)
		return {"code": "shader_type canvas_item;\nvoid fragment() {}\n", "warnings": warnings, "name": name, "poiyomi": true}

	var edition := "Pro" if RegEx.create_from_string(r"(?i)\bpro\b").search(name) != null else "Toon"
	var version := ""
	var vm := RegEx.create_from_string(r"shader_master_label\s*\(\s*\"[^\"]*?Poiyomi\s+([0-9][0-9.]*)").search(src)
	if vm:
		version = vm.get_string(1)

	if name.begins_with("Hidden/Locked") or name.contains("/Locked/"):
		warnings.append("This is a Thry-locked (optimized) shader: many values are baked into its code and are NOT in its property list. Unlock the material in Unity and convert the original .poiyomi shader instead.")

	var props := parse_properties(src)
	var by_name := {}
	for p in props:
		by_name[p.name] = p

	# Copy defaults from the user's file into the template's matching uniforms.
	var line_rx := RegEx.create_from_string(r"^uniform\s+(float|int|vec4)\s+(\w+)([^=;]*)=\s*([^;]+);(.*)$")
	var out_lines: Array[String] = []
	var mapped := 0
	var mode_default := 0
	for line in template.split("\n"):
		var m := line_rx.search(line)
		if m != null and by_name.has(m.get_string(2)):
			var p: Dictionary = by_name[m.get_string(2)]
			var repl := _template_default(m.get_string(1), p)
			if repl != "":
				line = "uniform %s %s%s= %s;%s" % [m.get_string(1), m.get_string(2), m.get_string(3), repl, m.get_string(5)]
				mapped += 1
				if p.name == "_Mode":
					mode_default = int(repl)
		out_lines.append(line)
	var code := "\n".join(out_lines)

	# Additive / multiply _Mode values need a compile-time render_mode in Godot.
	var render_mode := ""
	match mode_default:
		4, 5: render_mode = "blend_add"
		6, 7: render_mode = "blend_mul"
	if render_mode != "":
		code = code.replace("shader_type canvas_item;", "shader_type canvas_item;\nrender_mode %s;" % render_mode)

	var real_props := 0
	for p in props:
		if not _is_ui_property(p.name):
			real_props += 1
	var label := "Poiyomi %s%s" % [edition, (" " + version) if version != "" else ""]
	warnings.append("Mapped %d of %d %s properties onto the 2D port. The rest (outlines, PBR/reflections, glitter, AudioLink, stencils, distortion, mesh/camera features) don't apply to a flat polygon and are ignored." % [mapped, real_props, label])
	if edition == "Pro":
		warnings.append("Pro-only features aren't part of the open-source shader's property set and are ignored; shared Toon features were converted normally.")
	warnings.append("2D has no surface normals: lighting, rim and matcap use a synthetic dome normal (see poly_bulge / poly_light_dir).")

	var header := "// Converted from %s (\"%s\") by the Polygon Shaders plugin.\n" % [label, name]
	header += "// Based on the bundled 2D port of Poiyomi Toon (MIT, Poiyomi Labs); defaults copied from your file.\n"
	for w in warnings:
		header += "// NOTE: %s\n" % w
	return {"code": header + code, "warnings": warnings, "name": name, "poiyomi": true,
			"edition": edition, "version": version, "mapped": mapped, "total": real_props}


## Format a parsed property's default for a template uniform of type `tt`, or "" if not applicable.
static func _template_default(tt: String, p: Dictionary) -> String:
	var t: String = p.type.to_lower()
	var raw: String = p.default_raw
	if tt == "vec4":
		if t != "color" and t != "vector":
			return ""
		var comps := _parse_tuple(raw, 1.0 if t == "color" else 0.0)
		if comps.is_empty():
			return ""
		return "vec4(%s, %s, %s, %s)" % [_f(comps[0]), _f(comps[1]), _f(comps[2]), _f(comps[3])]
	if t != "float" and t != "int" and t != "range":
		return ""
	if not raw.strip_edges().is_valid_float():
		return ""
	var v := raw.strip_edges().to_float()
	return str(int(round(v))) if tt == "int" else _f(v)


static func _parse_tuple(raw: String, fill_alpha: float) -> Array[float]:
	var s := raw.strip_edges()
	if not (s.begins_with("(") and s.contains(")")):
		return []
	var inner := s.substr(1, s.find(")") - 1)
	var out: Array[float] = []
	for part in inner.split(","):
		var q := part.strip_edges()
		if not q.is_valid_float():
			return []
		out.append(q.to_float())
	if out.size() < 1 or out.size() > 4:
		return []
	while out.size() < 4:
		out.append(fill_alpha if out.size() == 3 else 0.0)
	return out


static func _f(v: float) -> String:
	var s := String.num(v, 6)
	if not s.contains(".") and not s.contains("e"):
		s += ".0"
	return s


# ---------------------------------------------------------------------------
# ShaderLab parsing helpers
# ---------------------------------------------------------------------------

static func _shader_name(src: String) -> String:
	var m := RegEx.create_from_string(r'Shader\s+"([^"]+)"').search(src)
	return m.get_string(1) if m else "Unnamed"


## Thry/Poiyomi bookkeeping properties that only drive the Unity inspector.
static func _is_ui_property(pname: String) -> bool:
	for pre in ["m_", "s_", "ss_", "footer_", "shader_"]:
		if pname.begins_with(pre):
			return true
	return false


## Matching brace block starting at the first "{" at/after `from`. Skips string
## literals and // comments, so Poiyomi's labels (which contain stray braces) are safe.
static func _block(text: String, from: int) -> String:
	var open := text.find("{", from)
	if open < 0:
		return ""
	var depth := 0
	var k := open
	var n := text.length()
	while k < n:
		var c := text[k]
		if c == "\"":
			k += 1
			while k < n and text[k] != "\"":
				if text[k] == "\\":
					k += 1
				k += 1
		elif c == "/" and k + 1 < n and text[k + 1] == "/":
			while k < n and text[k] != "\n":
				k += 1
			continue
		elif c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
			if depth == 0:
				return text.substr(open + 1, k - open - 1)
		k += 1
	return ""


## Parse the ShaderLab Properties block into
## [{name, type, args, default_raw, label}]. Handles attributes ([Enum(..)], Thry tags),
## multi-line labels, trailing // comments and mixed-case types ("int").
static func parse_properties(src: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start := src.find("Properties")
	if start < 0:
		return out
	var block := _block(src, start)
	var rx := RegEx.create_from_string(
		r'(?m)^[ \t]*(?:\[[^\]\n]*\][ \t]*)*(\w+)[ \t]*\([ \t]*"((?:[^"\\]|\\.)*)"[ \t]*,[ \t]*(\w+)(?:[ \t]*\(([^)\n]*)\))?[ \t]*\)[ \t]*=[ \t]*(.*)$')
	for m in rx.search_all(block):
		var dflt := m.get_string(5).split("//")[0].strip_edges()
		out.append({
			"name": m.get_string(1),
			"label": m.get_string(2),
			"type": m.get_string(3),
			"args": m.get_string(4),
			"default_raw": dflt,
		})
	return out


# ---------------------------------------------------------------------------
# Generic path
# ---------------------------------------------------------------------------

static func _convert_generic(src: String, name: String, use_local_uv: bool) -> Dictionary:
	var warnings: Array[String] = []
	for key in UNSUPPORTED:
		if src.contains(key):
			warnings.append(UNSUPPORTED[key])

	var uniforms := _convert_properties(src, warnings)
	var render_mode := _render_mode(src)
	var body := _convert_fragment(src, use_local_uv, warnings)

	var out := "// Converted from Unity shader \"%s\" by the Polygon Shaders plugin (best effort).\n" % name
	for w in warnings:
		out += "// WARNING: %s\n" % w
	out += "shader_type canvas_item;\n"
	if render_mode != "":
		out += "render_mode %s;\n" % render_mode
	out += "\nuniform vec2 poly_min = vec2(0.0);\nuniform vec2 poly_size = vec2(1.0);\nvarying vec2 local_uv;\n\n"
	out += uniforms + "\n"
	if body.contains("saturate("):
		out += HELPERS + "\n"
	out += "void vertex() {\n\tlocal_uv = (VERTEX - poly_min) / poly_size;\n}\n\n"
	out += "void fragment() {\n%s}\n" % body
	return {"code": out, "warnings": warnings, "name": name, "poiyomi": false}


static func _float_lit(s: String) -> String:
	s = s.strip_edges()
	if s.is_valid_float():
		return _f(s.to_float())
	return s if s.contains(".") else s + ".0"


static func _convert_properties(src: String, warnings: Array[String]) -> String:
	var thry := src.contains("shader_is_using_thry_editor")
	var out := ""
	for p in parse_properties(src):
		var pname: String = p.name
		if thry and _is_ui_property(pname):
			continue
		var type: String = p.type
		var args: String = p.args
		var def: String = p.default_raw
		match type.to_lower():
			"color":
				var c := _parse_tuple(def, 1.0)
				if c.is_empty():
					continue
				out += "uniform vec4 %s : source_color = vec4(%s, %s, %s, %s);\n" % [pname, _f(c[0]), _f(c[1]), _f(c[2]), _f(c[3])]
			"vector":
				var v := _parse_tuple(def, 0.0)
				if v.is_empty():
					continue
				out += "uniform vec4 %s = vec4(%s, %s, %s, %s);\n" % [pname, _f(v[0]), _f(v[1]), _f(v[2]), _f(v[3])]
			"float", "int":
				out += "uniform float %s = %s;\n" % [pname, _float_lit(def)]
			"range":
				var r := args.split(",")
				if r.size() < 2:
					continue
				out += "uniform float %s : hint_range(%s, %s) = %s;\n" % [
					pname, _float_lit(r[0]), _float_lit(r[1]), _float_lit(def)]
			"2d":
				out += "uniform sampler2D %s : source_color, repeat_enable;\n" % pname
			_:
				warnings.append("Property %s (%s) is not supported and was skipped." % [pname, type])
	return out


static func _render_mode(src: String) -> String:
	var rx := RegEx.create_from_string(r"Blend\s+(\w+)\s+(\w+)")
	var m := rx.search(src)
	if m == null:
		return ""
	var pair := m.get_string(1) + " " + m.get_string(2)
	match pair:
		"One One", "SrcAlpha One": return "blend_add"
		"One OneMinusSrcAlpha": return "blend_premul_alpha"
		"DstColor Zero", "DstColor SrcColor": return "blend_mul"
		"One Zero": return "blend_disabled"
	return ""


static func _convert_fragment(src: String, use_local_uv: bool, warnings: Array[String]) -> String:
	var rx := RegEx.create_from_string(r"\w+\s+\w+\s*\(([^)]*)\)\s*:\s*SV_Target\w*\s*\{")
	var m := rx.search(src)
	if m == null:
		warnings.append("No fragment function (: SV_Target) found; fragment() is empty.")
		return "\tCOLOR *= texture(TEXTURE, UV);\n"
	var params := m.get_string(1).split(",")[0].strip_edges().split(" ")
	var pvar: String = params[params.size() - 1] if params.size() > 0 else ""
	var body := _block(src, m.get_end() - 1)

	var pairs := [
		[r"\btex2D\s*\(", "texture("], [r"\blerp\s*\(", "mix("],
		[r"\bfrac\s*\(", "fract("], [r"\batan2\s*\(", "atan("],
		[r"\bfmod\s*\(", "mod("], [r"\brsqrt\s*\(", "inversesqrt("],
		[r"\bddx\s*\(", "dFdx("], [r"\bddy\s*\(", "dFdy("],
		[r"\b_Time\.y\b", "TIME"], [r"\b_Time\.x\b", "(TIME / 20.0)"],
		[r"\b_Time\.z\b", "(TIME * 2.0)"], [r"\b_Time\.w\b", "(TIME * 3.0)"],
		[r"\b(?:fixed|half|float)([234])\b", "vec$1"],
		[r"\b(?:fixed|half)\b", "float"],
	]
	if pvar != "":
		pairs.append([r"\b%s\.(?:uv|uv0|texcoord)\b" % pvar, "local_uv" if use_local_uv else "UV"])
		pairs.append([r"\b%s\.color\b" % pvar, "COLOR"])
	for p in pairs:
		body = RegEx.create_from_string(p[0]).sub(body, p[1], true)

	# Report leftover interpolants (i.worldPos, i.normal, ...)
	if pvar != "":
		var seen := {}
		for mm in RegEx.create_from_string(r"\b%s\.(\w+)" % pvar).search_all(body):
			seen[mm.get_string(1)] = true
		for k in seen:
			warnings.append("Interpolant %s.%s is not available in Godot; replace manually." % [pvar, k])

	# Integer literals -> floats (Godot is strict), but not array indices/swizzles/identifiers
	body = RegEx.create_from_string(r"(?<![\w.\[])(\d+)(?![\w.\]])").sub(body, "$1.0", true)
	# Godot forbids `return` inside fragment(). Convert the final return into an assignment;
	# any earlier (early-out) returns can't be expressed and are reported.
	var ret_rx := RegEx.create_from_string(r"\breturn\s+([^;]+);")
	var rets := ret_rx.search_all(body)
	if rets.size() > 0:
		var last := rets[rets.size() - 1]
		body = body.substr(0, last.get_start()) + "COLOR = " + last.get_string(1) + ";" + body.substr(last.get_end())
		if rets.size() > 1:
			warnings.append("Early `return` statements can't be used in fragment(); restructure with if/else (or discard).")

	var out := ""
	for line in body.split("\n"):
		if line.strip_edges() != "":
			out += "\t" + line.strip_edges() + "\n"
	return out
