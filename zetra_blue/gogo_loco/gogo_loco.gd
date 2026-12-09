class_name GogoLoco
extends Node
## Gogo Loco for Godot: a drop-in locomotion layer for a CharacterBody3D.
##
## Mirrors how VRChat's Gogo Loco is wired up:
##   * a set of named parameters (GogoParams)  ~ VRChat expression parameters
##   * a menu that writes those parameters      ~ VRChat expression menu (GogoLocoMenu)
##   * this controller reads them and drives the body, and mirrors them into an
##     AnimationTree                            ~ the avatar animator layers

signal stance_changed(stance: int)
signal flight_changed(enabled: bool)
signal lock_changed(locked: bool)

enum Stance { STAND, CROUCH, PRONE, SIT }

# Parameter names. Menus and AnimationTrees refer to these.
const P_STANCE := &"GogoStance"
const P_FLYING := &"GogoFlying"
const P_LOCKED := &"GogoLocked"
const P_SPEED := &"GogoSpeed"
const P_JUMP := &"GogoJump"
const P_FLY_SPEED := &"GogoFlySpeed"
const P_VIEW_HEIGHT := &"GogoViewHeight"
# Written by the controller every frame (read-only for menus, handy for animation).
const P_GROUNDED := &"Grounded"
const P_VELOCITY := &"VelocityMagnitude"
const P_VELOCITY_Y := &"VelocityY"

@export_group("Nodes")
## The body to drive. Its collision shape must be a CapsuleShape3D.
@export var body: CharacterBody3D
@export var collision_shape: CollisionShape3D
## Camera pivot. Moved up and down as the stance changes; also sets flight direction.
@export var head: Node3D
## Optional. Parameters are mirrored into it (see animator_map).
@export var animation_tree: AnimationTree

@export_group("Movement")
@export var walk_speed := 3.0
@export var run_speed := 5.5
@export var jump_velocity := 4.5
@export var acceleration := 12.0
## Fraction of ground acceleration available in the air.
@export var air_control := 0.3
@export var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

@export_group("Stances")
@export var stand_height := 1.8
@export var crouch_height := 1.1
@export var prone_height := 0.5
@export var sit_height := 0.9
@export var crouch_speed_scale := 0.5
@export var prone_speed_scale := 0.25
## Metres per second the capsule grows or shrinks.
@export var height_change_speed := 4.0
## Distance from the top of the capsule down to the eyes.
@export var eye_drop := 0.12

@export_group("Flight")
@export var fly_speed := 6.0
## Multiplier while the run key is held.
@export var fly_boost_scale := 2.0
@export var fly_acceleration := 6.0

@export_group("Input and animation")
@export var enable_input := true
## Parameter name -> AnimationTree property path, e.g.
## {"GogoStance": "parameters/Stance/blend_position"}.
## Unmapped parameters fall back to "parameters/<name>", and bool parameters
## also try "parameters/conditions/<name>".
@export var animator_map: Dictionary = {}
@export var animator_prefix := "parameters/"

## All parameters live here. Add your own with params.declare(...).
var params := GogoParams.new()
## The menu sets this while it is open so movement keys do nothing.
var input_blocked := false

var stance: int:
	get:
		return int(params.get_value(P_STANCE, Stance.STAND))
	set(value):
		params.set_value(P_STANCE, value)

var flying: bool:
	get:
		return bool(params.get_value(P_FLYING, false))
	set(value):
		params.set_value(P_FLYING, value)

var locked: bool:
	get:
		return bool(params.get_value(P_LOCKED, false))
	set(value):
		params.set_value(P_LOCKED, value)

var _applied_stance: int = Stance.STAND
var _current_height := 1.8
var _target_height := 1.8
var _anim_props: Dictionary = {}


func _ready() -> void:
	GogoInput.ensure_runtime_actions()
	_declare_defaults()
	if collision_shape != null and collision_shape.shape != null:
		# Don't resize a shape resource that other bodies may share.
		collision_shape.shape = collision_shape.shape.duplicate()
	_current_height = stand_height
	_target_height = stand_height
	_apply_height(_current_height)
	refresh_animator_properties()
	params.changed.connect(_on_param_changed)
	for param in params.all():
		_push_to_animator(param, params.get_value(param))


## Call again if you assign a new AnimationTree or tree_root at runtime.
func refresh_animator_properties() -> void:
	_anim_props.clear()
	if animation_tree == null:
		return
	for info in animation_tree.get_property_list():
		var prop_name: String = info["name"]
		if prop_name.begins_with("parameters/"):
			_anim_props[prop_name] = true


func _declare_defaults() -> void:
	params.declare(P_STANCE, int(Stance.STAND))
	params.declare(P_FLYING, false)
	params.declare(P_LOCKED, false)
	params.declare(P_SPEED, 1.0)
	params.declare(P_JUMP, 1.0)
	params.declare(P_FLY_SPEED, 1.0)
	params.declare(P_VIEW_HEIGHT, 0.0)
	params.declare(P_GROUNDED, true)
	params.declare(P_VELOCITY, 0.0)
	params.declare(P_VELOCITY_Y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not enable_input or input_blocked:
		return
	if event.is_action_pressed(&"gogo_fly"):
		flying = not flying
	elif event.is_action_pressed(&"gogo_lock"):
		locked = not locked
	elif flying:
		return # crouch doubles as "descend" while flying
	elif event.is_action_pressed(&"gogo_crouch"):
		_toggle_stance(Stance.CROUCH)
	elif event.is_action_pressed(&"gogo_prone"):
		_toggle_stance(Stance.PRONE)
	elif event.is_action_pressed(&"gogo_sit"):
		_toggle_stance(Stance.SIT)


func _toggle_stance(target: int) -> void:
	stance = Stance.STAND if stance == target else target


func _physics_process(delta: float) -> void:
	if body == null:
		return
	_update_height(delta)

	var move := Vector2.ZERO
	var want_jump := false
	var want_run := false
	var want_down := false
	if enable_input and not input_blocked and not locked:
		move = Input.get_vector(&"gogo_left", &"gogo_right", &"gogo_forward", &"gogo_back")
		want_jump = Input.is_action_pressed(&"gogo_jump")
		want_run = Input.is_action_pressed(&"gogo_run")
		want_down = Input.is_action_pressed(&"gogo_crouch")

	if flying:
		_fly(delta, move, want_jump, want_down, want_run)
	else:
		_walk(delta, move, want_jump, want_run)

	body.move_and_slide()
	_publish_motion()


func _walk(delta: float, move: Vector2, want_jump: bool, want_run: bool) -> void:
	var speed := run_speed if want_run else walk_speed
	speed *= float(params.get_value(P_SPEED, 1.0)) * _stance_speed_scale()
	var direction := body.global_transform.basis * Vector3(move.x, 0.0, move.y)
	var target := direction.normalized() * speed
	var grip := clampf(acceleration * (1.0 if body.is_on_floor() else air_control) * delta, 0.0, 1.0)
	body.velocity.x = lerpf(body.velocity.x, target.x, grip)
	body.velocity.z = lerpf(body.velocity.z, target.z, grip)

	if body.is_on_floor():
		if want_jump and stance == Stance.STAND:
			body.velocity.y = jump_velocity * float(params.get_value(P_JUMP, 1.0))
	else:
		body.velocity.y -= gravity * delta


func _fly(delta: float, move: Vector2, want_up: bool, want_down: bool, want_boost: bool) -> void:
	var look := head.global_transform.basis if head != null else body.global_transform.basis
	var direction := look * Vector3(move.x, 0.0, move.y)
	direction.y += (1.0 if want_up else 0.0) - (1.0 if want_down else 0.0)
	if direction.length() > 1.0:
		direction = direction.normalized()
	var speed := fly_speed * float(params.get_value(P_FLY_SPEED, 1.0))
	if want_boost:
		speed *= fly_boost_scale
	body.velocity = body.velocity.lerp(direction * speed, clampf(fly_acceleration * delta, 0.0, 1.0))


func _stance_speed_scale() -> float:
	match stance:
		Stance.CROUCH:
			return crouch_speed_scale
		Stance.PRONE:
			return prone_speed_scale
		Stance.SIT:
			return 0.0
	return 1.0


func _height_for(which: int) -> float:
	match which:
		Stance.CROUCH:
			return crouch_height
		Stance.PRONE:
			return prone_height
		Stance.SIT:
			return sit_height
	return stand_height


func _update_height(delta: float) -> void:
	if is_equal_approx(_current_height, _target_height):
		return
	_current_height = move_toward(_current_height, _target_height, height_change_speed * delta)
	_apply_height(_current_height)


func _apply_height(height: float) -> void:
	if collision_shape != null and collision_shape.shape is CapsuleShape3D:
		var capsule := collision_shape.shape as CapsuleShape3D
		capsule.height = maxf(height, capsule.radius * 2.0)
		collision_shape.position.y = capsule.height * 0.5
	if head != null:
		head.position.y = maxf(height - eye_drop, 0.1) + float(params.get_value(P_VIEW_HEIGHT, 0.0))


## True if the capsule can grow to `height` without hitting the ceiling.
func _can_fit(height: float) -> bool:
	if body == null:
		return true
	var extra := height - _current_height
	if extra <= 0.001:
		return true
	return not body.test_move(body.global_transform, Vector3.UP * extra)


func _publish_motion() -> void:
	params.set_value(P_GROUNDED, body.is_on_floor())
	params.set_value(P_VELOCITY, snappedf(Vector2(body.velocity.x, body.velocity.z).length(), 0.01))
	params.set_value(P_VELOCITY_Y, snappedf(body.velocity.y, 0.01))


func _on_param_changed(param: StringName, _value: Variant) -> void:
	match param:
		P_STANCE:
			_on_stance_param(int(params.get_value(P_STANCE)))
		P_FLYING:
			_on_flying_param(bool(params.get_value(P_FLYING)))
		P_LOCKED:
			lock_changed.emit(bool(params.get_value(P_LOCKED)))
		P_VIEW_HEIGHT:
			_apply_height(_current_height)
	# Re-read instead of trusting the signal value: a refused stance was reverted above.
	_push_to_animator(param, params.get_value(param))


func _on_stance_param(requested: int) -> void:
	requested = clampi(requested, Stance.STAND, Stance.SIT)
	if requested == _applied_stance:
		return
	var height := _height_for(requested)
	if height > _current_height + 0.001 and not _can_fit(height):
		# Something overhead: stay in the lower stance.
		params.set_value(P_STANCE, _applied_stance)
		return
	_applied_stance = requested
	_target_height = height
	stance_changed.emit(requested)


func _on_flying_param(enabled: bool) -> void:
	if enabled:
		if stance != Stance.STAND:
			stance = Stance.STAND
		if body != null:
			body.velocity.y = 0.0
	flight_changed.emit(enabled)


func _push_to_animator(param: StringName, value: Variant) -> void:
	if animation_tree == null:
		return
	var mapped: String = animator_map.get(String(param), "")
	if mapped != "":
		if _anim_props.has(mapped):
			animation_tree.set(mapped, value)
		return
	var path := animator_prefix + String(param)
	if _anim_props.has(path):
		animation_tree.set(path, value)
	if value is bool:
		var condition := animator_prefix + "conditions/" + String(param)
		if _anim_props.has(condition):
			animation_tree.set(condition, value)
