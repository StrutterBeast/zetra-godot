@tool
class_name SpsMaterials
extends RefCounted
## Turns StandardMaterial3D into a ShaderMaterial that understands SPS deformation.
## Godot can't change cull mode or alpha handling with uniforms, so each
## combination gets its own copy of the shader text (cached).

const SHADER_PATH := "res://addons/zetra_blue/sps/shaders/sps.gdshader"

static var _shader_cache: Dictionary = {}


static func is_sps_material(material: Material) -> bool:
	if material == null:
		return false
	if material.has_meta(&"sps"):
		return true
	if material is ShaderMaterial and material.shader != null:
		return material.shader.code.contains("sps_deform.gdshaderinc") or material.shader.code.contains("sps_apply(")
	return false


## Returns a NEW SPS-capable material built from `source`, or `source` itself if it
## already is one (or is a kind we don't know how to convert). Never shared between
## meshes, because each plug / body mesh stores its own deformation values in it.
static func to_sps(source: Material) -> Material:
	if source == null or is_sps_material(source):
		return source
	if not source is BaseMaterial3D:
		return source
	var std := source as BaseMaterial3D
	var alpha_kind := _alpha_kind(std)
	var shader := _shader_variant(std.cull_mode == BaseMaterial3D.CULL_DISABLED, alpha_kind)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.resource_name = source.resource_name
	mat.set_shader_parameter("albedo_color", std.albedo_color)
	if std.albedo_texture != null:
		mat.set_shader_parameter("albedo_texture", std.albedo_texture)
	mat.set_shader_parameter("uv1_scale", std.uv1_scale)
	mat.set_shader_parameter("uv1_offset", std.uv1_offset)
	mat.set_shader_parameter("metallic", std.metallic)
	mat.set_shader_parameter("roughness", std.roughness)
	if std.normal_enabled and std.normal_texture != null:
		mat.set_shader_parameter("use_normal_map", true)
		mat.set_shader_parameter("normal_texture", std.normal_texture)
		mat.set_shader_parameter("normal_scale", std.normal_scale)
	if std.emission_enabled:
		mat.set_shader_parameter("use_emission", true)
		mat.set_shader_parameter("emission_color", std.emission)
		mat.set_shader_parameter("emission_energy", std.emission_energy_multiplier)
		if std.emission_texture != null:
			mat.set_shader_parameter("emission_texture", std.emission_texture)
	mat.set_shader_parameter("alpha_scissor", std.alpha_scissor_threshold)
	mat.set_meta(&"sps", true)
	return mat


## Upgrades every surface of `mesh_instance` in place (as surface overrides, so
## the original mesh resource is untouched). Returns how many surfaces changed.
static func upgrade_mesh_instance(mesh_instance: MeshInstance3D) -> int:
	if mesh_instance == null or mesh_instance.mesh == null:
		return 0
	var changed := 0
	if mesh_instance.material_override != null:
		# The override wins over per-surface materials, so that is the one to upgrade.
		var upgraded_override := to_sps(mesh_instance.material_override)
		if upgraded_override != mesh_instance.material_override:
			mesh_instance.material_override = upgraded_override
			changed += 1
		return changed
	for i in mesh_instance.mesh.get_surface_count():
		var current := mesh_instance.get_active_material(i)
		if current == null or is_sps_material(current):
			continue
		var upgraded := to_sps(current)
		if upgraded != current:
			mesh_instance.set_surface_override_material(i, upgraded)
			changed += 1
	return changed


## Writes one shader parameter on every SPS material the mesh is drawn with.
static func set_param(mesh_instance: MeshInstance3D, param: StringName, value: Variant) -> void:
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	if mesh_instance.material_override != null:
		if is_sps_material(mesh_instance.material_override):
			(mesh_instance.material_override as ShaderMaterial).set_shader_parameter(param, value)
		return
	for i in mesh_instance.mesh.get_surface_count():
		var material := mesh_instance.get_active_material(i)
		if material is ShaderMaterial and is_sps_material(material):
			(material as ShaderMaterial).set_shader_parameter(param, value)


static func _alpha_kind(std: BaseMaterial3D) -> int:
	match std.transparency:
		BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			return 1
		BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
			return 2
		BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
			return 3
	return 0


static func _shader_variant(double_sided: bool, alpha_kind: int) -> Shader:
	var key := "%s_%d" % [double_sided, alpha_kind]
	if _shader_cache.has(key):
		return _shader_cache[key]
	var base: Shader = load(SHADER_PATH)
	var shader := Shader.new()
	var code := base.code
	code = code.replace("//@RENDER_MODE", "render_mode cull_disabled;" if double_sided else "render_mode cull_back;")
	var alpha_code := ""
	match alpha_kind:
		1:
			alpha_code = "ALPHA = albedo.a; ALPHA_SCISSOR_THRESHOLD = alpha_scissor;"
		2:
			alpha_code = "ALPHA = albedo.a;"
		3:
			alpha_code = "ALPHA = albedo.a; ALPHA_HASH_SCALE = 1.0;"
	code = code.replace("//@ALPHA_CODE", alpha_code)
	shader.code = code
	_shader_cache[key] = shader
	return shader
