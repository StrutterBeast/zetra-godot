@tool
class_name DynamicBoneCollider
extends Node3D
## Capsule/sphere collider for DynamicBone. Attach under a bone (BoneAttachment3D)
## so it follows the body. Capsule axis is local Y. height = 0 makes a sphere.

const GROUP := &"dynamic_bone_colliders"

@export var radius := 0.1
@export var height := 0.0
## true = keeps bones INSIDE the shape instead of pushing them out.
@export var inside_bounds := false

func _enter_tree() -> void:
	add_to_group(GROUP)

func collide(p: Vector3, r: float) -> Vector3:
	var xf := global_transform
	var sc := xf.basis.get_scale().abs()
	var s := maxf(maxf(sc.x, sc.y), maxf(sc.z, 0.0001))
	var rad := radius * s
	var up := xf.basis.y.normalized()
	var half := maxf(height * 0.5 - radius, 0.0) * s
	var a := xf.origin + up * half
	var b := xf.origin - up * half
	var closest := Geometry3D.get_closest_point_to_segment(p, a, b)
	var dir := p - closest
	var d := dir.length()
	var n := dir / d if d > 1e-6 else up
	if inside_bounds:
		var max_d := rad - r
		if d > max_d:
			return closest + n * maxf(max_d, 0.0)
	else:
		var min_d := rad + r
		if d < min_d:
			return closest + n * min_d
	return p
