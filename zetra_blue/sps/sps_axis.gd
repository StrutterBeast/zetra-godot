@tool
class_name SpsAxis
extends RefCounted
## Which local axis a plug's length (or a socket's inward direction) runs along.
## The order matches the mapping in sps_deform.gdshaderinc, do not reorder.

enum Axis { POS_Z, NEG_Z, POS_X, NEG_X, POS_Y, NEG_Y }

const VECTORS: Array[Vector3] = [
	Vector3(0, 0, 1),
	Vector3(0, 0, -1),
	Vector3(1, 0, 0),
	Vector3(-1, 0, 0),
	Vector3(0, 1, 0),
	Vector3(0, -1, 0),
]


static func vector_for(axis: int) -> Vector3:
	return VECTORS[clampi(axis, 0, VECTORS.size() - 1)]


## Mean of the three axis scales, so lengths can move between local and world units.
static func mean_scale(node: Node3D) -> float:
	var s := node.global_transform.basis.get_scale()
	return maxf((absf(s.x) + absf(s.y) + absf(s.z)) / 3.0, 0.00001)
