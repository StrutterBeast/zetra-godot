@tool
class_name VRCFury
extends Node3D
## VRCFury-style avatar root, in a single file.
## Install: put this file anywhere in your project (e.g. res://addons/zetra_blue/vrcfury/vrcfury.gd).
## Add a "VRCFury" node from the Create Node dialog. No plugin enabling needed,
## because `class_name` registers the node type on its own (works on Godot 4.0+, incl. 4.7.2).
##
## Each toggle is a Dictionary entry in `toggles`:
##   {
##     "menu_path": "Toggles/Hat",
##     "default_on": false,
##     "targets": [NodePath("Body/Hat")],               # paths relative to this node
##     "blendshapes": {"Smile": 1.0}                     # if set, drives these shapes on MeshInstance3D targets instead of showing/hiding them
##   }

signal toggled(menu_path: String, is_on: bool)

@export var avatar_name: String = "Avatar"
@export var toggles: Array[Dictionary] = []

var _state: Dictionary = {}


func _ready() -> void:
	for t in toggles:
		set_toggle(str(t.get("menu_path", "")), bool(t.get("default_on", false)))


func set_toggle(menu_path: String, on: bool) -> void:
	for t in toggles:
		if str(t.get("menu_path", "")) != menu_path:
			continue
		_state[menu_path] = on
		_apply(t, on)
		toggled.emit(menu_path, on)
		return
	push_warning("VRCFury: no toggle with menu_path '%s'" % menu_path)


func flip_toggle(menu_path: String) -> void:
	set_toggle(menu_path, not bool(_state.get(menu_path, false)))


func get_toggle_state() -> Dictionary:
	return _state.duplicate()


func _apply(t: Dictionary, on: bool) -> void:
	var shapes: Dictionary = t.get("blendshapes", {})
	for path in t.get("targets", []):
		var n := get_node_or_null(NodePath(path))
		if n == null:
			continue
		# A toggle with blendshapes drives the shapes only; plain toggles show/hide the node.
		if n is Node3D and shapes.is_empty():
			n.visible = on
		if n is MeshInstance3D:
			for shape in shapes:
				var idx: int = n.find_blend_shape_by_name(String(shape))
				if idx >= 0:
					n.set_blend_shape_value(idx, float(shapes[shape]) if on else 0.0)
