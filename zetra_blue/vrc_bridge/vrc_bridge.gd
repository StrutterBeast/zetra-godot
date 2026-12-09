@tool
class_name VRCBridge
extends RefCounted
## Talks to Avatar Importer, Dynamic Bones and Polygon Shaders without hard-depending
## on them. Their classes are looked up by name at runtime, so if one plugin is missing
## the bridge skips that feature and says so instead of failing to compile.

const AVATAR_CONTROLLER := "res://addons/zetra_blue/avatar_importer/player_controller.gd"
const FALLBACK := {
	"DynamicBone": "res://addons/zetra_blue/dynamic_bones/dynamic_bone.gd",
	"DynamicBoneCollider": "res://addons/zetra_blue/dynamic_bones/dynamic_bone_collider.gd",
	"ShaderPolygon2D": "res://addons/zetra_blue/polygon_shaders/shader_polygon_2d.gd",
	"UnityShaderConverter": "res://addons/zetra_blue/polygon_shaders/unity_shader_converter.gd",
}
const DEFAULT_SPRING_KEYWORDS: PackedStringArray = ["tail", "ear", "hair", "wing", "ribbon"]

static var _cache: Dictionary = {}


# --- Finding the other plugins ---------------------------------------------

static func script_for(cls: String) -> Script:
	if _cache.has(cls):
		return _cache[cls]
	var path := ""
	for entry in ProjectSettings.get_global_class_list():
		if entry.get("class", "") == cls:
			path = entry.get("path", "")
			break
	if path == "":
		path = FALLBACK.get(cls, "")
	if path != "" and ResourceLoader.exists(path):
		var s := load(path) as Script
		if s != null:
			_cache[cls] = s
			return s
	return null


static func status() -> Dictionary:
	return {
		"Avatar Importer": ResourceLoader.exists(AVATAR_CONTROLLER),
		"Dynamic Bones": script_for("DynamicBone") != null,
		"Polygon Shaders": script_for("ShaderPolygon2D") != null,
		"Unity shader converter": script_for("UnityShaderConverter") != null,
	}


static func status_text() -> String:
	var lines: Array[String] = []
	var st := status()
	for k in st:
		lines.append("%s %s" % ["[ok]" if st[k] else "[missing]", k])
	return "\n".join(lines)


# --- Scene helpers -----------------------------------------------------------

static func find_skeleton(root: Node) -> Skeleton3D:
	var all := find_all(root, "Skeleton3D")
	return all[0] as Skeleton3D if not all.is_empty() else null


static func find_all(node: Node, cls: String, out: Array = []) -> Array:
	if node.is_class(cls):
		out.append(node)
	for child in node.get_children():
		find_all(child, cls, out)
	return out


static func _norm(s: String) -> String:
	var out := ""
	for c in s.to_lower().replace("mixamorig", ""):
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out


## Exact name first, then case/separator-insensitive ("Hair_Root" matches "hair.root").
static func find_bone(skel: Skeleton3D, bone_name: String) -> int:
	if bone_name == "":
		return -1
	var i := skel.find_bone(bone_name)
	if i >= 0:
		return i
	var want := _norm(bone_name)
	for b in skel.get_bone_count():
		if _norm(skel.get_bone_name(b)) == want:
			return b
	return -1


static func _vec3(v: Variant) -> Vector3:
	if v is Array and v.size() >= 3:
		return Vector3(v[0], v[1], v[2])
	if v is Dictionary:
		return Vector3(v.get("x", 0.0), v.get("y", 0.0), v.get("z", 0.0))
	return Vector3.ZERO


# --- Avatar Importer link ------------------------------------------------------

## Finds tail/ear/hair-style chains using the same keywords Avatar Importer uses
## (read from the avatar root if it has them), so the manifest can be pre-filled.
static func suggest_chains(root: Node, skel: Skeleton3D) -> Array:
	if skel == null:
		return []
	var keywords: PackedStringArray = DEFAULT_SPRING_KEYWORDS
	if "spring_keywords" in root:
		var kw: Variant = root.get("spring_keywords")
		if kw is PackedStringArray and not kw.is_empty():
			keywords = kw
	var count := skel.get_bone_count()
	var matches: Array[bool] = []
	for b in count:
		matches.append(_matches_keyword(skel.get_bone_name(b), keywords))
	var chains: Array = []
	for b in count:
		if not matches[b]:
			continue
		var parent := skel.get_bone_parent(b)
		if parent != -1 and matches[parent]:
			continue
		var end := b
		while true:
			var kids := skel.get_bone_children(end)
			if kids.is_empty():
				break
			end = kids[0]
		if end == b:
			continue
		chains.append({"root": skel.get_bone_name(b), "end": skel.get_bone_name(end)})
	return chains


static func _matches_keyword(bone_name: String, keywords: PackedStringArray) -> bool:
	var lower := bone_name.to_lower()
	for sep in [".", ":", "-", " "]:
		lower = lower.replace(sep, "_")
	for token in lower.split("_"):
		if token == "":
			continue
		for keyword in keywords:
			var k := keyword.to_lower()
			if token.begins_with(k) or (k.length() >= 4 and token.ends_with(k)):
				return true
	return false


## Avatar Importer builds its own spring chains at runtime. If we add Dynamic Bones
## for the same bones, both would write the same rotations, so turn its version off.
static func _disable_importer_springs(root: Node, log: Array[String]) -> void:
	if "spring_bones" in root and root.get("spring_bones"):
		root.set("spring_bones", false)
		log.append("Turned off Avatar Importer's built-in spring bones (Dynamic Bones takes over).")


# --- Dynamic Bones link --------------------------------------------------------

static func _build_colliders(skel: Skeleton3D, entries: Array, log: Array[String], warn: Array[String]) -> Dictionary:
	var out := {}
	if entries.is_empty():
		return out
	var collider_script := script_for("DynamicBoneCollider")
	if collider_script == null:
		warn.append("Dynamic Bones plugin not found; colliders skipped.")
		return out
	var attachments := {}
	for entry in entries:
		if not entry is Dictionary:
			continue
		var idx := find_bone(skel, String(entry.get("bone", "")))
		if idx < 0:
			warn.append("Collider bone '%s' not found; skipped." % entry.get("bone", ""))
			continue
		var actual := skel.get_bone_name(idx)
		var att: BoneAttachment3D = attachments.get(actual)
		if att == null:
			att = BoneAttachment3D.new()
			att.name = "VRC_Att_%s" % actual.validate_node_name()
			skel.add_child(att)
			att.bone_name = actual
			attachments[actual] = att
		var col: Node3D = collider_script.new()
		col.set("radius", float(entry.get("radius", 0.1)))
		col.set("height", float(entry.get("height", 0.0)))
		col.set("inside_bounds", bool(entry.get("inside_bounds", false)))
		var id := String(entry.get("id", actual))
		if out.has(id):
			id = "%s_%d" % [id, out.size()]
		col.name = "VRC_Col_%s" % id.validate_node_name()
		att.add_child(col)
		col.position = _vec3(entry.get("offset", [0, 0, 0]))
		out[id] = col
	log.append("Created %d collider(s)." % out.size())
	return out


static func _add_chain(skel: Skeleton3D, entry: Dictionary, is_physbone: bool, cols: Dictionary, warn: Array[String]) -> int:
	var key := "rootTransform" if is_physbone else "m_Root"
	var wanted_root := String(entry.get(key, entry.get("root", "")))
	var idx := find_bone(skel, wanted_root)
	if idx < 0:
		warn.append("Chain root '%s' not found on the skeleton; skipped." % wanted_root)
		return 0
	var actual := skel.get_bone_name(idx)
	var node: Node3D = script_for("DynamicBone").new()
	node.name = "VRC_Chain_%s" % actual.validate_node_name()
	skel.add_child(node)
	# DynamicBone resolves skeleton_path relative to itself; it's a child of the skeleton.
	node.set("skeleton_path", NodePath(".."))
	node.set("root_bone", actual)
	if entry.has("exclude"):
		node.set("exclude_bones", PackedStringArray(entry["exclude"]))
	var data := entry.duplicate()
	data[key] = actual
	if is_physbone:
		node.call("apply_physbone", data)
	else:
		node.call("apply_unity_dynamic_bone", data)

	var wanted_cols: Array = entry.get("colliders", [])
	if not wanted_cols.is_empty():
		var paths: Array[NodePath] = []
		for id in wanted_cols:
			var c: Node = cols.get(String(id))
			if c == null:
				warn.append("Chain '%s' lists collider '%s' which doesn't exist." % [actual, id])
			else:
				paths.append(node.get_path_to(c))
		node.set("colliders", paths)
		node.set("use_collider_group", false)
	return 1


# --- Polygon Shaders link --------------------------------------------------------

static func _match_key(map: Dictionary, material_name: String, mesh_name: String) -> String:
	var mat := material_name.to_lower()
	var mesh := mesh_name.to_lower()
	for key in map:
		var k := String(key).to_lower()
		if k == mat or k == mesh:
			return key
	for key in map:
		var k := String(key).to_lower()
		if mat != "" and mat.contains(k):
			return key
	return ""


## The converter targets 2D (canvas_item). Avatars are 3D, so this re-wraps its
## fragment body in a spatial unshaded shader. Best effort: check the Output panel
## for shader compile errors the first time you run the avatar.
static func spatial_from_canvas(code: String) -> String:
	var head_end := code.find("shader_type")
	var comments := code.substr(0, head_end) if head_end > 0 else ""
	var blend := ""
	for mode in ["blend_add", "blend_mul", "blend_premul_alpha"]:
		if code.contains(mode):
			blend = ", " + mode

	var marker := "varying vec2 local_uv;"
	var uni_start := code.find(marker)
	var vert := code.find("void vertex()")
	var uniforms := ""
	if uni_start >= 0 and vert > uni_start:
		var from := uni_start + marker.length()
		uniforms = code.substr(from, vert - from)

	var frag_marker := "void fragment() {"
	var frag := code.find(frag_marker)
	var body := ""
	if frag >= 0:
		body = code.substr(frag + frag_marker.length()).strip_edges()
		if body.ends_with("}"):
			body = body.substr(0, body.length() - 1)
	var swaps := [
		[r"\bCOLOR\b", "vrc_color"],
		[r"\bTEXTURE\b", "vrc_main_tex"],
		[r"\blocal_uv\b", "vrc_uv"],
		[r"\bUV\b", "vrc_uv"],
		[r"\breturn\s*;", "return vrc_color;"],
	]
	for p in swaps:
		body = RegEx.create_from_string(p[0]).sub(body, p[1], true)

	var out := comments
	out += "shader_type spatial;\nrender_mode unshaded%s;\n\n" % blend
	out += "uniform sampler2D vrc_main_tex : source_color, hint_default_white;\n"
	out += uniforms + "\n"
	out += "vec4 vrc_frag(vec2 vrc_uv) {\n\tvec4 vrc_color = vec4(1.0);\n"
	out += body + "\n\treturn vrc_color;\n}\n\n"
	out += "void fragment() {\n\tvec4 c = vrc_frag(UV);\n\tALBEDO = c.rgb;\n\tALPHA = c.a;\n}\n"
	return out


static func convert_unity_shader(path: String, warn: Array[String]) -> String:
	var converter := script_for("UnityShaderConverter")
	if converter == null:
		warn.append("Polygon Shaders plugin not found; can't convert %s." % path.get_file())
		return ""
	var result: Dictionary = converter.call("convert_shader", FileAccess.get_file_as_string(path), false)
	for w in result.get("warnings", []):
		warn.append("%s: %s" % [path.get_file(), w])
	return spatial_from_canvas(String(result.get("code", "")))


## Editor-time: turns every Unity .shader in the manifest into a saved .gdshader
## next to the scene, and points the manifest at it (so exported games don't need
## the raw Unity file). Returns warnings.
static func bake_shaders(manifest: Dictionary, out_dir: String) -> Array[String]:
	var warn: Array[String] = []
	var shaders: Dictionary = manifest.get("shaders", {})
	for key in shaders.keys():
		var path := String(shaders[key])
		if path.get_extension().to_lower() != "shader":
			continue
		if not FileAccess.file_exists(path):
			warn.append("Shader file '%s' not found." % path)
			continue
		var code := convert_unity_shader(path, warn)
		if code == "":
			continue
		var out_path := out_dir.path_join(path.get_file().get_basename() + ".avatar.gdshader")
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f == null:
			warn.append("Couldn't write %s." % out_path)
			continue
		f.store_string(code)
		f.close()
		shaders[key] = out_path
	manifest["shaders"] = shaders
	return warn


static func _load_shader(path: String, warn: Array[String]) -> Shader:
	if path.get_extension().to_lower() == "shader":
		# Unity source: only readable while running from the editor.
		var code := convert_unity_shader(path, warn)
		if code == "":
			return null
		var sh := Shader.new()
		sh.code = code
		return sh
	if not ResourceLoader.exists(path):
		warn.append("Shader '%s' not found." % path)
		return null
	return load(path) as Shader


static func _copy_params(src: Material, dst: ShaderMaterial, shader: Shader) -> void:
	var names := {}
	for u in shader.get_shader_uniform_list():
		names[u["name"]] = true
	var base := src as BaseMaterial3D
	if base == null:
		return
	for tex_name in ["vrc_main_tex", "_MainTex", "albedo_texture"]:
		if names.has(tex_name):
			dst.set_shader_parameter(tex_name, base.albedo_texture)
	for col_name in ["_Color", "albedo_color"]:
		if names.has(col_name):
			dst.set_shader_parameter(col_name, base.albedo_color)


static func _apply_shaders(root: Node, map: Dictionary, warn: Array[String]) -> int:
	var cache := {}
	var applied := 0
	for node in find_all(root, "MeshInstance3D"):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			var mat_name := src.resource_name if src != null else ""
			var key := _match_key(map, mat_name, String(mi.name))
			if key == "":
				continue
			if not cache.has(key):
				cache[key] = _load_shader(String(map[key]), warn)
			var shader: Shader = cache[key]
			if shader == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = shader
			_copy_params(src, m, shader)
			mi.set_surface_override_material(s, m)
			applied += 1
	return applied


# --- The one call the runtime node makes ------------------------------------------

static func apply(root: Node, manifest: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var log: Array[String] = []
	var warn: Array[String] = []
	var skel := find_skeleton(root)
	if skel == null:
		warn.append("No Skeleton3D found under '%s'; bone chains and colliders skipped." % root.name)

	var chains_db: Array = manifest.get("dynamic_bones", [])
	var chains_pb: Array = manifest.get("physbones", [])
	if opts.get("dynamic_bones", true) and skel != null and not (chains_db.is_empty() and chains_pb.is_empty()):
		if script_for("DynamicBone") == null:
			warn.append("Dynamic Bones plugin not found; secondary motion skipped.")
		else:
			_disable_importer_springs(root, log)
			var cols := _build_colliders(skel, manifest.get("colliders", []), log, warn)
			var made := 0
			for entry in chains_db:
				if entry is Dictionary:
					made += _add_chain(skel, entry, false, cols, warn)
			for entry in chains_pb:
				if entry is Dictionary:
					made += _add_chain(skel, entry, true, cols, warn)
			log.append("Created %d dynamic bone chain(s)." % made)

	var shader_map: Dictionary = manifest.get("shaders", {})
	if opts.get("shaders", true) and not shader_map.is_empty():
		var n := _apply_shaders(root, shader_map, warn)
		log.append("Applied custom shaders to %d material slot(s)." % n)

	return {"log": log, "warnings": warn}
