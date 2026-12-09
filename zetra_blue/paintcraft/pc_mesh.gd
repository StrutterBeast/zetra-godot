@tool
extends RefCounted
## PaintCraft mesh helper (original code): finds the UV under a ray, and builds the built-in shapes.
## Uses Godot's TriangleMesh (a native BVH), so picking stays fast on dense meshes.

const BUILTIN: PackedStringArray = ["Sphere", "Cube", "Cylinder", "Torus", "Capsule", "Plane"]

var mesh: Mesh
var has_uv: bool = false
var _tm: TriangleMesh
var _faces: PackedVector3Array = PackedVector3Array()
var _uvs: PackedVector2Array = PackedVector2Array()


static func builtin(shape: String) -> Mesh:
	match shape:
		"Cube":
			return BoxMesh.new()
		"Cylinder":
			var c := CylinderMesh.new()
			c.radial_segments = 64
			return c
		"Torus":
			var t := TorusMesh.new()
			t.inner_radius = 0.25
			t.outer_radius = 0.5
			return t
		"Capsule":
			var cap := CapsuleMesh.new()
			cap.radial_segments = 64
			return cap
		"Plane":
			var q := PlaneMesh.new()
			q.orientation = PlaneMesh.FACE_Z
			q.size = Vector2(1.5, 1.5)
			return q
		_:
			var s := SphereMesh.new()
			s.radial_segments = 96
			s.rings = 48
			return s


## First mesh with geometry inside a loaded scene (glb / gltf / fbx), or null.
static func find_mesh(node: Node) -> Mesh:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		return mi.mesh
	for child in node.get_children():
		var m: Mesh = find_mesh(child)
		if m != null:
			return m
	return null


## Builds the picking structure. False when the mesh has no triangles.
func setup(m: Mesh) -> bool:
	mesh = m
	_faces = PackedVector3Array()
	_uvs = PackedVector2Array()
	has_uv = false
	_tm = m.generate_triangle_mesh()
	if _tm == null:
		return false
	_faces = _tm.get_faces()
	# Same order Godot used for the faces: surface by surface, triangle lists (if the counts differ, has_uv stays false).
	for s in m.get_surface_count():
		var arrays: Array = m.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uv = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			idx = arrays[Mesh.ARRAY_INDEX]
		else:
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		for i in idx.size():
			var vi: int = idx[i]
			if vi < uv.size():
				_uvs.append(uv[vi])
			else:
				_uvs.append(Vector2.ZERO)
	has_uv = _uvs.size() == _faces.size() and _faces.size() > 0
	return has_uv


## Ray in the mesh's local space. Empty Dictionary on a miss; otherwise
## { uv, position, face, uv_area, mesh_area } where the areas are of the hit triangle.
func pick(origin: Vector3, direction: Vector3) -> Dictionary:
	if _tm == null or not has_uv:
		return {}
	var hit: Dictionary = _tm.intersect_ray(origin, direction)
	if hit.is_empty():
		return {}
	var f: int = int(hit["face_index"])
	var a: Vector3 = _faces[f * 3]
	var b: Vector3 = _faces[f * 3 + 1]
	var c: Vector3 = _faces[f * 3 + 2]
	var p: Vector3 = hit["position"]
	var bc: Vector3 = barycentric(p, a, b, c)
	var u0: Vector2 = _uvs[f * 3]
	var u1: Vector2 = _uvs[f * 3 + 1]
	var u2: Vector2 = _uvs[f * 3 + 2]
	var uv: Vector2 = u0 * bc.x + u1 * bc.y + u2 * bc.z
	var mesh_area: float = (b - a).cross(c - a).length() * 0.5
	var uv_area: float = absf((u1 - u0).cross(u2 - u0)) * 0.5
	return {"uv": uv, "position": p, "face": f, "uv_area": uv_area, "mesh_area": mesh_area}


static func barycentric(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var v0: Vector3 = b - a
	var v1: Vector3 = c - a
	var v2: Vector3 = p - a
	var d00: float = v0.dot(v0)
	var d01: float = v0.dot(v1)
	var d11: float = v1.dot(v1)
	var d20: float = v2.dot(v0)
	var d21: float = v2.dot(v1)
	var denom: float = d00 * d11 - d01 * d01
	if absf(denom) < 1e-20:
		return Vector3(1.0, 0.0, 0.0)
	var v: float = (d11 * d20 - d01 * d21) / denom
	var w: float = (d00 * d21 - d01 * d20) / denom
	return Vector3(1.0 - v - w, v, w)
