@tool
@icon("res://addons/zetra_blue/polygon_shaders/icon.svg")
class_name ShaderPolygon2D
extends Polygon2D
## A Polygon2D with shader presets. Every shader gets two uniforms filled in
## automatically: `poly_min` and `poly_size` (polygon bounding box, local space).
## Use them in vertex() to build a 0..1 coordinate across the polygon, regardless
## of texture or UV setup. Shader uniforms show up in the inspector as
## "Shader Parameter/..." properties.

# New presets are appended so existing scenes keep their saved values.
enum Preset { NONE, WAVE, GRADIENT, DISSOLVE, SCANLINES, CUSTOM, POIYOMI_TOON, POIYOMI_PRO }

const SHADER_DIR := "res://addons/zetra_blue/polygon_shaders/shaders/"
const HIDDEN := ["poly_min", "poly_size"]
const PREFIX := "shader_parameter/"

@export var preset: Preset = Preset.WAVE:
	set(v):
		preset = v
		_apply()
@export var custom_shader: Shader:
	set(v):
		custom_shader = v
		_apply()
## Used by the "Poiyomi Pro" preset: your own Poiyomi Pro .shader after running
## Tools > Convert Unity/VRChat Shader... (Pro is a paid, Patreon-only shader, so it
## can't be bundled). Left empty, the preset falls back to the bundled Poiyomi Toon port.
@export var poiyomi_pro_shader: Shader:
	set(v):
		poiyomi_pro_shader = v
		_apply()

var _params: Dictionary = {}
var _own: ShaderMaterial
var _warned_pro := false


func _enter_tree() -> void:
	if not draw.is_connected(_update_bounds):
		draw.connect(_update_bounds)
	_apply()


func _get_shader() -> Shader:
	match preset:
		Preset.WAVE: return load(SHADER_DIR + "wave.gdshader")
		Preset.GRADIENT: return load(SHADER_DIR + "gradient.gdshader")
		Preset.DISSOLVE: return load(SHADER_DIR + "dissolve.gdshader")
		Preset.SCANLINES: return load(SHADER_DIR + "scanlines.gdshader")
		Preset.CUSTOM: return custom_shader
		Preset.POIYOMI_TOON: return load(SHADER_DIR + "poiyomi_toon.gdshader")
		Preset.POIYOMI_PRO:
			if poiyomi_pro_shader != null:
				return poiyomi_pro_shader
			if is_inside_tree() and not _warned_pro:
				_warned_pro = true
				push_warning("ShaderPolygon2D: Poiyomi Pro preset has no 'Poiyomi Pro Shader' assigned; using the bundled Poiyomi Toon port. Convert your Pro .shader via Project > Tools > Convert Unity/VRChat Shader... and assign the result.")
			return load(SHADER_DIR + "poiyomi_toon.gdshader")
	return null


func _apply() -> void:
	if not is_inside_tree():
		return
	var shader := _get_shader()
	if shader == null:
		if _own != null and material == _own:
			material = null
		_own = null
		notify_property_list_changed()
		return
	if _own == null or material != _own:
		_own = ShaderMaterial.new()
		material = _own
	_own.shader = shader
	for key in _params:
		_own.set_shader_parameter(key, _params[key])
	_update_bounds()
	notify_property_list_changed()


func _update_bounds() -> void:
	if _own == null or polygon.is_empty():
		return
	var lo := polygon[0]
	var hi := polygon[0]
	for p in polygon:
		lo = lo.min(p)
		hi = hi.max(p)
	lo += offset
	hi += offset
	_own.set_shader_parameter("poly_min", lo)
	_own.set_shader_parameter("poly_size", (hi - lo).max(Vector2(0.001, 0.001)))


# --- Dynamic inspector properties for the shader's uniforms ---

func _get_property_list() -> Array:
	var out: Array = []
	if _own == null or _own.shader == null:
		return out
	for u in _own.shader.get_shader_uniform_list():
		if u.name in HIDDEN:
			continue
		out.append({
			"name": PREFIX + u.name,
			"type": u.type,
			"hint": u.get("hint", PROPERTY_HINT_NONE),
			"hint_string": u.get("hint_string", ""),
			"usage": PROPERTY_USAGE_DEFAULT,
		})
	return out


func _set(property: StringName, value: Variant) -> bool:
	if not String(property).begins_with(PREFIX):
		return false
	var key := String(property).trim_prefix(PREFIX)
	_params[key] = value
	if _own != null:
		_own.set_shader_parameter(key, value)
	return true


func _get(property: StringName) -> Variant:
	if not String(property).begins_with(PREFIX):
		return null
	var key := String(property).trim_prefix(PREFIX)
	if _params.has(key):
		return _params[key]
	if _own != null and _own.shader != null:
		return RenderingServer.shader_get_parameter_default(_own.shader.get_rid(), key)
	return null


func _property_can_revert(property: StringName) -> bool:
	return String(property).begins_with(PREFIX)


func _property_get_revert(property: StringName) -> Variant:
	if _own != null and _own.shader != null:
		return RenderingServer.shader_get_parameter_default(
			_own.shader.get_rid(), String(property).trim_prefix(PREFIX))
	return null
