class_name GogoParams
extends RefCounted
## Tiny stand-in for VRChat's "expression parameters".
## Menus write values here, the controller (and your AnimationTree) read them.

signal changed(param: StringName, value: Variant)

var _values: Dictionary = {}
var _types: Dictionary = {}


## Registers a parameter and fixes its type (bool / int / float) from the default.
## Later writes are coerced to that type, so a menu toggle can write 1.0 into a bool.
func declare(param: StringName, default_value: Variant) -> void:
	if not _values.has(param):
		_types[param] = typeof(default_value)
		_values[param] = default_value


func set_value(param: StringName, value: Variant) -> void:
	if not _types.has(param):
		_types[param] = typeof(value)
	value = _coerce(param, value)
	if _values.has(param) and _values[param] == value:
		return
	_values[param] = value
	changed.emit(param, value)


func _coerce(param: StringName, value: Variant) -> Variant:
	match _types.get(param, TYPE_NIL):
		TYPE_BOOL:
			return bool(value)
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return float(value)
	return value


func get_value(param: StringName, fallback: Variant = null) -> Variant:
	return _values.get(param, fallback)


func has_param(param: StringName) -> bool:
	return _values.has(param)


func all() -> Dictionary:
	return _values.duplicate()
