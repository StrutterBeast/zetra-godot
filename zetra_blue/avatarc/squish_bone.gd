@tool
class_name SquishBone
extends Node3D
## Squishy bone: spring-driven squash and stretch for one bone (belly, cheeks, chest, thighs, ear
## roots, tail tips...). Original Zetra component, in the spirit of the squish / stretch options of
## VRChat PhysBones.
##
## What it does each frame:
##   * measures how the bone is accelerating along its own axis (walking, jumping, being moved)
##   * runs that through a spring, so soft tissue lags, overshoots and settles
##   * writes the result as bone scale: the bone gets longer (stretch) or shorter (squash) along its
##     axis, and thinner or fatter across it so the volume stays about the same
##   * colliders (DynamicBoneCollider) pushing on the tip of the bone squash it
##
## Put it anywhere in the avatar; point skeleton_path at the Skeleton3D and name the bone.
## Note: it replaces the animated scale of that bone (it uses the rest scale as its base).

enum Axis { X, Y, Z }

@export var skeleton_path: NodePath
@export var bone := ""
@export var enabled := true
@export var run_in_editor := false
@export_range(0.0, 1.0, 0.01) var blend_weight := 1.0
## Local bone axis that gets longer or shorter. Godot bones usually point along Y.
@export var axis: Axis = Axis.Y

@export_group("Motion")
## How much acceleration along the axis changes the length (1 = about 10% at 10 m/s^2 with the default spring).
@export_range(0.0, 5.0, 0.01) var stretch := 1.0
## Spring strength: higher = snappier, smaller wobble.
@export_range(1.0, 400.0, 0.5) var spring := 90.0
## Friction: higher = settles faster.
@export_range(0.0, 60.0, 0.1) var damping := 8.0
## How strongly acceleration drives the spring.
@export_range(0.0, 5.0, 0.01) var response := 1.0
## 0 = only the axis changes, 1 = the width changes to keep the volume constant.
@export_range(0.0, 1.0, 0.01) var volume := 0.8
## Largest change of length, as a fraction (0.3 = between 70% and 130%).
@export_range(0.02, 0.9, 0.01) var max_deviation := 0.3

@export_group("Collision")
## Length of the bone in its own units; 0 = measure to the first child bone (or 0.1 if it has none).
@export var length := 0.0
@export var radius := 0.03
@export var colliders: Array[NodePath] = []
## Off by default: the avatar's own body colliders would squash the bone all the time. List only the
## colliders that should press on it (hands, a prop), or turn this on to use every collider.
@export var use_collider_group := false

var _skel: Skeleton3D
var _idx := -1
var _x := 0.0          # elongation, 0 = rest
var _v := 0.0
var _last_pos := Vector3.ZERO
var _last_vel := Vector3.ZERO
var _fresh := true
var _len_local := 0.1


func _ready() -> void:
	process_priority = 100  # after animation and DynamicBone
	rebuild()


func rebuild() -> void:
	reset()
	_skel = get_node_or_null(skeleton_path) as Skeleton3D
	_idx = _skel.find_bone(bone) if _skel != null else -1
	if _idx < 0:
		return
	_len_local = length
	if _len_local <= 0.0:
		var kids := _skel.get_bone_children(_idx)
		_len_local = _skel.get_bone_rest(kids[0]).origin.length() if not kids.is_empty() else 0.1
	_len_local = maxf(_len_local, 0.001)


## Puts the bone back to its rest scale and clears the spring.
func reset() -> void:
	_x = 0.0
	_v = 0.0
	_fresh = true
	if _skel != null and _idx >= 0:
		_skel.set_bone_pose_scale(_idx, _skel.get_bone_rest(_idx).basis.get_scale())


func get_elongation() -> float:
	return _x


func _process(delta: float) -> void:
	if not enabled or _skel == null or _idx < 0:
		return
	if Engine.is_editor_hint() and not run_in_editor:
		return
	step(clampf(delta, 0.0001, 0.05))


## One simulation step (also called by the process loop; public so tests can drive it).
func step(dt: float) -> void:
	var xf := _skel.global_transform * _skel.get_bone_global_pose(_idx)
	var axis_vec := Vector3.ZERO
	axis_vec[int(axis)] = 1.0
	var tip := xf * (axis_vec * _len_local)
	var pos := xf.origin
	var dir := tip - pos
	var len_w := dir.length()
	if len_w < 1e-6:
		return
	dir /= len_w

	if _fresh:
		_last_pos = pos
		_last_vel = Vector3.ZERO
		_fresh = false
	var vel := (pos - _last_pos) / dt
	var acc := (vel - _last_vel) / dt
	_last_pos = pos
	_last_vel = vel
	var a_axis := clampf(acc.dot(dir), -300.0, 300.0)

	# Colliders pressing on the tip squash the bone.
	var target := 0.0
	for c in _gather_colliders():
		var pushed: Vector3 = c.collide(tip, radius)
		target += (pushed - tip).dot(dir) / len_w
	target = clampf(target, -max_deviation, 0.0)

	var accel := -spring * (_x - target) - damping * _v + response * a_axis
	_v += accel * dt
	_x += _v * dt
	_x = clampf(_x, -max_deviation, max_deviation)

	var s := 1.0 + _x * stretch
	s = clampf(s, 1.0 - max_deviation, 1.0 + max_deviation)
	var across := lerpf(1.0, 1.0 / sqrt(s), volume)
	var factor := Vector3(across, across, across)
	factor[int(axis)] = s
	factor = Vector3.ONE.lerp(factor, blend_weight)
	_skel.set_bone_pose_scale(_idx, _skel.get_bone_rest(_idx).basis.get_scale() * factor)


func _gather_colliders() -> Array:
	var out: Array = []
	for path in colliders:
		var n := get_node_or_null(path)
		if n is DynamicBoneCollider:
			out.append(n)
	if use_collider_group and is_inside_tree():
		for n in get_tree().get_nodes_in_group(DynamicBoneCollider.GROUP):
			if n is DynamicBoneCollider and not out.has(n):
				out.append(n)
	return out
