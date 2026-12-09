class_name AvatarCLink
extends Node
## Runtime glue AvatarC adds when Gogo Loco is put on an avatar made by Avatar Importer.
##
## Both the Avatar Importer controller and Gogo Loco want to move the same CharacterBody3D. This node
## lets Gogo Loco do the movement and keeps the controller for what it is good at: mouse look and
## animation. Each physics frame it
##   * turns the controller's camera yaw into body yaw (Gogo walks relative to the body),
##   * turns the model toward where it is moving,
##   * asks the controller to play idle / walk / run / jump / fall.
## Put it as a child of the avatar root, before the GogoLoco node.

@export var loco_path: NodePath = ^"../GogoLoco"
@export var turn_speed := 10.0

var _ctrl: CharacterBody3D
var _loco: Node
var _pivot: Node3D
var _holder: Node3D


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_ctrl = get_parent() as CharacterBody3D
	_loco = get_node_or_null(loco_path)
	if _ctrl == null or _loco == null or not ("animation_sources" in _ctrl):
		set_physics_process(false)
		return
	_pivot = _ctrl.get_node_or_null("CameraPivot") as Node3D
	_holder = _ctrl.get_node_or_null("Model") as Node3D
	# The controller's own movement is switched off; its mouse look (_unhandled_input) keeps working.
	_ctrl.set_physics_process(false)


func _physics_process(delta: float) -> void:
	if _pivot != null:
		_ctrl.rotation.y += _pivot.rotation.y
		_pivot.rotation.y = 0.0
	var flat := Vector3(_ctrl.velocity.x, 0.0, _ctrl.velocity.z)
	var moving := flat.length() > 0.2
	if moving and _holder != null:
		var local := _ctrl.global_transform.basis.inverse() * flat
		var offset: float = deg_to_rad(float(_ctrl.get("model_forward_offset_degrees")))
		_holder.rotation.y = lerp_angle(_holder.rotation.y, atan2(local.x, local.z) + offset, clampf(turn_speed * delta, 0.0, 1.0))
	var state := "idle"
	if not _ctrl.is_on_floor():
		state = "jump" if _ctrl.velocity.y > 0.1 else "fall"
	elif moving:
		state = "run" if flat.length() > float(_ctrl.get("run_speed")) * 0.7 else "walk"
	if _ctrl.has_method("_play"):
		_ctrl.call("_play", state)
