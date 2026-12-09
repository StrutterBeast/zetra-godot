@tool
class_name DynamicBone
extends Node3D
## VRChat/Unity-style DynamicBone for Godot 4 (Skeleton3D).
## Simulates a bone chain with Verlet integration and writes rotations back.
## Note: chain bones are driven from their REST pose (animation on hair/tail
## bones themselves is ignored; animation on parent bones is respected).

class Particle:
	var bone := -1               # skeleton bone index, -1 = virtual end particle
	var parent := -1             # particle index
	var child := -1              # first child particle
	var local_rest := Transform3D.IDENTITY
	var rest_world := Transform3D.IDENTITY
	var rest_len := 0.0
	var pos := Vector3.ZERO
	var prev := Vector3.ZERO

@export var skeleton_path: NodePath
@export var root_bone := ""
@export var exclude_bones: PackedStringArray = []
@export var enabled := true
@export var run_in_editor := false
@export_range(0.0, 1.0, 0.001) var blend_weight := 1.0

@export_group("Physics")
@export_range(0.0, 1.0, 0.001) var damping := 0.1
@export_range(0.0, 1.0, 0.001) var elasticity := 0.1
@export_range(0.0, 1.0, 0.001) var stiffness := 0.1
@export_range(0.0, 1.0, 0.001) var inertia := 0.0
@export var radius := 0.0
## Local-space offset of an extra tip particle (Unity "End Offset"/"End Length").
@export var end_offset := Vector3.ZERO
## Acceleration in m/s^2, e.g. (0,-9.8,0). Unity gravity values are usually much smaller.
@export var gravity := Vector3.ZERO
@export var force := Vector3.ZERO

@export_group("Collision")
@export var colliders: Array[NodePath] = []
@export var use_collider_group := true

var _skel: Skeleton3D
var _particles: Array[Particle] = []
var _root_parent_bone := -1
var _need_init := true
var _last_root := Vector3.ZERO

func _ready() -> void:
	process_priority = 100  # run after AnimationPlayer/AnimationTree
	rebuild()

func rebuild() -> void:
	_particles.clear()
	_skel = get_node_or_null(skeleton_path) as Skeleton3D
	if _skel == null:
		return
	var r := _skel.find_bone(root_bone)
	if r < 0:
		return
	_root_parent_bone = _skel.get_bone_parent(r)
	_append(r, -1)
	_need_init = true

func reset() -> void:
	_need_init = true

func reset_pose() -> void:
	if _skel == null:
		return
	for p in _particles:
		if p.bone >= 0:
			_skel.set_bone_pose_rotation(p.bone, p.local_rest.basis.get_rotation_quaternion())
	_need_init = true

func _append(bone: int, parent: int) -> void:
	if _skel.get_bone_name(bone) in exclude_bones:
		return
	var p := Particle.new()
	p.bone = bone
	p.parent = parent
	p.local_rest = _skel.get_bone_rest(bone)
	var idx := _particles.size()
	_particles.append(p)
	if parent >= 0 and _particles[parent].child < 0:
		_particles[parent].child = idx
	for k in _skel.get_bone_children(bone):
		_append(k, idx)
	if p.child < 0 and end_offset != Vector3.ZERO:
		var e := Particle.new()
		e.parent = idx
		e.local_rest = Transform3D(Basis.IDENTITY, end_offset)
		p.child = _particles.size()
		_particles.append(e)

## Accepts a Dictionary using Unity DynamicBone field names (m_Damping, m_Elasticity,
## m_Stiffness, m_Inert, m_Radius, m_Gravity, m_Force, m_EndOffset, m_Root) so you can
## export values from a VRChat/Unity avatar (e.g. via JSON) and load them here.
func apply_unity_dynamic_bone(d: Dictionary) -> void:
	damping = d.get("m_Damping", damping)
	elasticity = d.get("m_Elasticity", elasticity)
	stiffness = d.get("m_Stiffness", stiffness)
	inertia = d.get("m_Inert", inertia)
	radius = d.get("m_Radius", radius)
	root_bone = d.get("m_Root", root_bone)
	gravity = _vec(d.get("m_Gravity", gravity))
	force = _vec(d.get("m_Force", force))
	end_offset = _vec(d.get("m_EndOffset", end_offset))
	rebuild()

## Approximate VRChat PhysBones mapping: pull->elasticity, spring->damping inverse,
## immobile->inertia, stiffness->stiffness, radius->radius, gravity (fraction of 9.8).
func apply_physbone(d: Dictionary) -> void:
	elasticity = d.get("pull", elasticity)
	damping = 1.0 - float(d.get("spring", 1.0 - damping))
	inertia = d.get("immobile", inertia)
	stiffness = d.get("stiffness", stiffness)
	radius = d.get("radius", radius)
	gravity = Vector3(0, -9.8 * float(d.get("gravity", 0.0)), 0)
	root_bone = d.get("rootTransform", root_bone)
	rebuild()

func _vec(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Dictionary:
		return Vector3(v.get("x", 0.0), v.get("y", 0.0), v.get("z", 0.0))
	if v is Array and v.size() >= 3:
		return Vector3(v[0], v[1], v[2])
	return Vector3.ZERO

func _process(delta: float) -> void:
	if not enabled or _skel == null or _particles.is_empty():
		return
	if Engine.is_editor_hint() and not run_in_editor:
		return
	_simulate(clampf(delta, 0.0001, 0.05))

func _frame_factor(v: float, dt: float) -> float:
	if v >= 1.0:
		return 1.0
	return 1.0 - pow(1.0 - v, dt * 60.0)

func _simulate(dt: float) -> void:
	var skel_xf := _skel.global_transform
	var parent_xf := skel_xf
	if _root_parent_bone >= 0:
		parent_xf = skel_xf * _skel.get_bone_global_pose(_root_parent_bone)

	# Rest-pose world transforms (follow animated parents)
	for p in _particles:
		var pw: Transform3D = parent_xf if p.parent < 0 else _particles[p.parent].rest_world
		p.rest_world = pw * p.local_rest
		p.rest_len = (p.rest_world.origin - pw.origin).length()

	var root := _particles[0]
	if _need_init:
		for p in _particles:
			p.pos = p.rest_world.origin
			p.prev = p.pos
		_last_root = root.rest_world.origin
		_need_init = false
	var move := root.rest_world.origin - _last_root
	_last_root = root.rest_world.origin

	var damp := _frame_factor(damping, dt)
	var elast := _frame_factor(elasticity, dt)
	var accel := (gravity + force) * dt * dt
	var cols := _gather_colliders()

	# Integrate
	for i in _particles.size():
		var p := _particles[i]
		if i == 0:
			p.prev = p.rest_world.origin
			p.pos = p.rest_world.origin
			continue
		var v := p.pos - p.prev
		var rmove := move * inertia
		p.prev = p.pos + rmove
		p.pos += v * (1.0 - damp) + accel + rmove

	# Constraints
	for i in range(1, _particles.size()):
		var p := _particles[i]
		var par := _particles[p.parent]
		var rest_pos := p.rest_world.origin
		var d := rest_pos - p.pos
		p.pos += d * elast
		if stiffness > 0.0:
			d = rest_pos - p.pos
			var l := d.length()
			var max_len := p.rest_len * (1.0 - stiffness) * 2.0
			if l > max_len and l > 1e-6:
				p.pos += d * ((l - max_len) / l)
		for c in cols:
			p.pos = c.collide(p.pos, radius)
		var dd := p.pos - par.pos
		var dl := dd.length()
		if dl > 1e-6:
			p.pos = par.pos + dd * (p.rest_len / dl)

	# Write rotations back to the skeleton
	var world: Array[Transform3D] = []
	world.resize(_particles.size())
	for i in _particles.size():
		var p := _particles[i]
		var aparent: Transform3D = parent_xf if p.parent < 0 else world[p.parent]
		var a := aparent * p.local_rest
		if p.child >= 0:
			var c := _particles[p.child]
			var implied := a.basis * c.local_rest.origin
			var target := c.pos - p.pos
			if implied.length() > 1e-6 and target.length() > 1e-6:
				var q := Quaternion(implied.normalized(), target.normalized())
				a.basis = Basis(q) * a.basis
		world[i] = a
		if p.bone >= 0:
			var local := aparent.affine_inverse() * a
			var rot := local.basis.orthonormalized().get_rotation_quaternion()
			if blend_weight < 1.0:
				rot = p.local_rest.basis.get_rotation_quaternion().slerp(rot, blend_weight)
			_skel.set_bone_pose_rotation(p.bone, rot)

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
