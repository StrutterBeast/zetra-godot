@tool
class_name SpsUnityMaterial
extends RefCounted
## Reads a text-serialised Unity .mat file and writes an equivalent Godot
## StandardMaterial3D as .tres text. Unity shaders (Standard, Poiyomi, lilToon,
## URP/Lit ...) are approximated by their common property names; anything
## fancier is listed in the notes so you know what was not carried over.

const ALBEDO_TEX := ["_MainTex", "_BaseMap", "_BaseColorMap", "_BaseTex", "_Albedo"]
const ALBEDO_COLOR := ["_Color", "_BaseColor", "_MainColor"]
const NORMAL_TEX := ["_BumpMap", "_NormalMap", "_Normal"]
const NORMAL_SCALE := ["_BumpScale", "_NormalScale"]
const EMISSION_TEX := ["_EmissionMap"]
const EMISSION_COLOR := ["_EmissionColor"]
const OCCLUSION_TEX := ["_OcclusionMap"]
const SMOOTHNESS := ["_Glossiness", "_Smoothness"]
const CULL := ["_Cull", "_CullMode"]
const CUTOFF := ["_Cutoff", "_AlphaCutoff", "_Cutout"]
## Texture slots we know we are not converting, only mentioned in notes when set.
const UNSUPPORTED_TEX := ["_MetallicGlossMap", "_SpecGlossMap", "_ParallaxMap", "_DetailAlbedoMap", "_DetailNormalMap", "_DetailMask", "_MatCap", "_MatCapTex", "_Mask", "_AlphaMask", "_ShadowColorTex", "_RimTex"]


static func parse(text: String) -> Dictionary:
	var out := {
		"name": "",
		"shader_guid": "",
		"keywords": PackedStringArray(),
		"textures": {},
		"floats": {},
		"colors": {},
		"valid": text.begins_with("%YAML") or text.contains("Material:"),
	}
	var rx_guid := RegEx.create_from_string("guid:\\s*([0-9a-fA-F]{32})")
	var rx_xy := RegEx.create_from_string("x:\\s*([-+0-9.eE]+),\\s*y:\\s*([-+0-9.eE]+)")
	var rx_color := RegEx.create_from_string("r:\\s*([-+0-9.eE]+),\\s*g:\\s*([-+0-9.eE]+),\\s*b:\\s*([-+0-9.eE]+),\\s*a:\\s*([-+0-9.eE]+)")
	var rx_item_name := RegEx.create_from_string("^-\\s+([^:\\s]+):\\s*$")
	var rx_item_value := RegEx.create_from_string("^-\\s+([^:\\s]+):\\s*(.+)$")

	var mode := ""
	var current_tex := ""
	for raw in text.split("\n"):
		var line := raw.trim_suffix("\r")
		var stripped := line.strip_edges()
		if stripped == "":
			continue
		var indent := line.length() - line.lstrip(" ").length()

		if stripped.begins_with("- "):
			match mode:
				"tex":
					var m := rx_item_name.search(stripped)
					if m != null:
						current_tex = m.get_string(1)
						out["textures"][current_tex] = {"guid": "", "scale": Vector2.ONE, "offset": Vector2.ZERO}
				"float":
					var m := rx_item_value.search(stripped)
					if m != null:
						out["floats"][m.get_string(1)] = m.get_string(2).to_float()
				"color":
					var m := rx_item_value.search(stripped)
					if m != null:
						var c := rx_color.search(m.get_string(2))
						if c != null:
							out["colors"][m.get_string(1)] = Color(c.get_string(1).to_float(), c.get_string(2).to_float(), c.get_string(3).to_float(), c.get_string(4).to_float())
				"keywords":
					out["keywords"].append(stripped.trim_prefix("- ").strip_edges())
			continue

		if mode == "tex" and current_tex != "" and indent >= 6:
			if stripped.begins_with("m_Texture:"):
				var g := rx_guid.search(stripped)
				if g != null and not stripped.contains("fileID: 0,") and not stripped.contains("fileID: 0}"):
					out["textures"][current_tex]["guid"] = g.get_string(1).to_lower()
			elif stripped.begins_with("m_Scale:"):
				var s := rx_xy.search(stripped)
				if s != null:
					out["textures"][current_tex]["scale"] = Vector2(s.get_string(1).to_float(), s.get_string(2).to_float())
			elif stripped.begins_with("m_Offset:"):
				var o := rx_xy.search(stripped)
				if o != null:
					out["textures"][current_tex]["offset"] = Vector2(o.get_string(1).to_float(), o.get_string(2).to_float())
			continue

		if indent <= 4:
			mode = ""
			current_tex = ""
			if indent == 2:
				if stripped.begins_with("m_Name:"):
					out["name"] = stripped.trim_prefix("m_Name:").strip_edges()
				elif stripped.begins_with("m_Shader:"):
					var g := rx_guid.search(stripped)
					if g != null:
						out["shader_guid"] = g.get_string(1).to_lower()
				elif stripped.begins_with("m_ShaderKeywords:"):
					for k in stripped.trim_prefix("m_ShaderKeywords:").strip_edges().split(" ", false):
						out["keywords"].append(k)
				elif stripped.begins_with("m_ValidKeywords:") or stripped.begins_with("m_InvalidKeywords:"):
					mode = "keywords" if stripped.begins_with("m_ValidKeywords:") else ""
			elif indent == 4:
				if stripped.begins_with("m_TexEnvs:"):
					mode = "tex"
				elif stripped.begins_with("m_Floats:") or stripped.begins_with("m_Ints:"):
					mode = "float"
				elif stripped.begins_with("m_Colors:"):
					mode = "color"
	return out


static func _first_texture(parsed: Dictionary, names: Array, tex_paths: Dictionary, notes: PackedStringArray) -> Dictionary:
	for n in names:
		if not parsed["textures"].has(n):
			continue
		var tex: Dictionary = parsed["textures"][n]
		if tex["guid"] == "":
			continue
		if tex_paths.has(tex["guid"]):
			return {"path": tex_paths[tex["guid"]], "scale": tex["scale"], "offset": tex["offset"], "prop": n}
		notes.append("%s points at a texture that is not inside this package." % n)
	return {}


static func _first_float(parsed: Dictionary, names: Array, fallback: float) -> float:
	for n in names:
		if parsed["floats"].has(n):
			return parsed["floats"][n]
	return fallback


static func _first_color(parsed: Dictionary, names: Array, fallback: Color) -> Color:
	for n in names:
		if parsed["colors"].has(n):
			return parsed["colors"][n]
	return fallback


static func _fmt(v: float) -> String:
	return String.num(v, 5)


static func _color(c: Color) -> String:
	return "Color(%s, %s, %s, %s)" % [_fmt(c.r), _fmt(c.g), _fmt(c.b), _fmt(c.a)]


## `tex_paths` maps lowercase Unity GUIDs to res:// texture paths that exist.
## Returns {"text": .tres text, "notes": PackedStringArray}.
static func to_tres(parsed: Dictionary, tex_paths: Dictionary, shader_name: String, fallback_name: String) -> Dictionary:
	var notes := PackedStringArray()
	var ext: Array[String] = []   # "[ext_resource ...]" lines
	var props: Array[String] = []
	var ids := {}

	var add_tex := func(path: String, tag: String) -> String:
		if not ids.has(path):
			var id := "%d_%s" % [ids.size() + 1, tag]
			ids[path] = id
			ext.append('[ext_resource type="Texture2D" path="%s" id="%s"]' % [path, id])
		return 'ExtResource("%s")' % ids[path]

	var keywords: PackedStringArray = parsed["keywords"]
	var lower_shader := shader_name.to_lower()

	var albedo := _first_texture(parsed, ALBEDO_TEX, tex_paths, notes)
	var color := _first_color(parsed, ALBEDO_COLOR, Color.WHITE)
	props.append("albedo_color = " + _color(color))
	if not albedo.is_empty():
		props.append("albedo_texture = " + add_tex.call(albedo["path"], "albedo"))
		var sc: Vector2 = albedo["scale"]
		var off: Vector2 = albedo["offset"]
		if sc != Vector2.ONE:
			props.append("uv1_scale = Vector3(%s, %s, 1)" % [_fmt(sc.x), _fmt(sc.y)])
		if off != Vector2.ZERO:
			props.append("uv1_offset = Vector3(%s, %s, 0)" % [_fmt(off.x), _fmt(off.y)])

	var metallic := clampf(_first_float(parsed, ["_Metallic"], 0.0), 0.0, 1.0)
	var smooth := clampf(_first_float(parsed, SMOOTHNESS, 0.2), 0.0, 1.0)
	props.append("metallic = " + _fmt(metallic))
	props.append("roughness = " + _fmt(1.0 - smooth))

	var normal := _first_texture(parsed, NORMAL_TEX, tex_paths, notes)
	if not normal.is_empty():
		props.append("normal_enabled = true")
		props.append("normal_texture = " + add_tex.call(normal["path"], "normal"))
		var ns := _first_float(parsed, NORMAL_SCALE, 1.0)
		if not is_equal_approx(ns, 1.0):
			props.append("normal_scale = " + _fmt(ns))
		notes.append("If the normal map looks flat or inverted, set Normal Map to Enabled in the texture's Import tab.")

	var emission_tex := _first_texture(parsed, EMISSION_TEX, tex_paths, notes)
	var emission_col := _first_color(parsed, EMISSION_COLOR, Color(0, 0, 0, 1))
	var emission_on := keywords.has("_EMISSION") or _first_float(parsed, ["_EnableEmission", "_UseEmission"], 0.0) > 0.5
	if (emission_on or not emission_tex.is_empty()) and (emission_col.r + emission_col.g + emission_col.b) > 0.001:
		props.append("emission_enabled = true")
		props.append("emission = " + _color(Color(emission_col.r, emission_col.g, emission_col.b, 1.0)))
		if not emission_tex.is_empty():
			props.append("emission_texture = " + add_tex.call(emission_tex["path"], "emission"))

	var occlusion := _first_texture(parsed, OCCLUSION_TEX, tex_paths, notes)
	if not occlusion.is_empty():
		props.append("ao_enabled = true")
		props.append("ao_texture = " + add_tex.call(occlusion["path"], "ao"))

	# Transparency: Standard uses _Mode (0 opaque, 1 cutout, 2 fade, 3 transparent);
	# lilToon uses _TransparentMode (0 opaque, 1 cutout, 2 transparent).
	var mode := int(_first_float(parsed, ["_Mode", "_TransparentMode", "_Surface"], 0.0))
	var scissor := keywords.has("_ALPHATEST_ON") or lower_shader.contains("cutout") or mode == 1
	var blend := keywords.has("_ALPHABLEND_ON") or keywords.has("_ALPHAPREMULTIPLY_ON") or lower_shader.contains("transparent") or lower_shader.contains("fade") or mode >= 2
	if scissor:
		props.append("transparency = 2")
		props.append("alpha_scissor_threshold = " + _fmt(_first_float(parsed, CUTOFF, 0.5)))
	elif blend:
		props.append("transparency = 1")

	var cull := int(_first_float(parsed, CULL, 2.0))
	if cull == 0:
		props.append("cull_mode = 2")
	elif cull == 1:
		props.append("cull_mode = 1")

	for n in UNSUPPORTED_TEX:
		if parsed["textures"].has(n) and parsed["textures"][n]["guid"] != "":
			notes.append("%s was not converted (no Godot equivalent in StandardMaterial3D)." % n)

	var name: String = parsed["name"] if parsed["name"] != "" else fallback_name
	var text := '[gd_resource type="StandardMaterial3D" load_steps=%d format=3]\n\n' % (ext.size() + 1)
	for line in ext:
		text += line + "\n"
	if not ext.is_empty():
		text += "\n"
	text += "[resource]\n"
	text += 'resource_name = "%s"\n' % name.replace('"', "'")
	for p in props:
		text += p + "\n"
	return {"text": text, "notes": notes}
