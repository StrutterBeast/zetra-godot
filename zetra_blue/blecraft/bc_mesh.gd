extends RefCounted
## BCMesh: the editable mesh Blecraft's workspaces share (Modeling, Sculpting, UV Editing, Texture Paint,
## Geometry Nodes). It is a "triangle soup": every triangle owns its three corners, so each corner has
## its own UV. Corners that sit at the same place are grouped ("weld groups") so editing and sculpting
## move them together. Godot's front faces are clockwise; the helpers keep that.

var verts := PackedVector3Array()
var uvs := PackedVector2Array()
var smooth := false

var _group_of := PackedInt32Array()
var _members: Array = []
var _adj: Array = []
var _groups_ok := false


@warning_ignore("integer_division")
func tri_count() -> int:
	return verts.size() / 3


func clear() -> void:
	verts = PackedVector3Array()
	uvs = PackedVector2Array()
	_groups_ok = false


func copy_from(other) -> void:
	verts = other.verts.duplicate()
	uvs = other.uvs.duplicate()
	smooth = other.smooth
	_groups_ok = false


func set_uv(corner: int, uv: Vector2) -> void:
	uvs[corner] = uv


func set_vert(corner: int, p: Vector3) -> void:
	verts[corner] = p


func changed_topology() -> void:
	_groups_ok = false


func add_tri(a: Vector3, b: Vector3, c: Vector3, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO) -> void:
	verts.append(a)
	verts.append(b)
	verts.append(c)
	uvs.append(ua)
	uvs.append(ub)
	uvs.append(uc)
	_groups_ok = false


static func tri_normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a)


## Adds a triangle and flips it if needed so its front faces the direction "hint". Skips flat triangles.
func add_tri_facing(a: Vector3, b: Vector3, c: Vector3, hint: Vector3, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO) -> void:
	var n := tri_normal(a, b, c)
	if n.length_squared() < 1e-12:
		return
	if n.dot(hint) < 0.0:
		add_tri(a, c, b, ua, uc, ub)
	else:
		add_tri(a, b, c, ua, ub, uc)


func add_quad_facing(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO, ud: Vector2 = Vector2.ZERO) -> void:
	add_tri_facing(a, b, c, hint, ua, ub, uc)
	add_tri_facing(a, c, d, hint, ua, uc, ud)


# --- primitives ---------------------------------------------------------------------------------

func make_box(extent: Vector3) -> void:
	clear()
	var half := extent * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP],
	]
	for f in faces:
		var dir: Vector3 = f[0]
		var c := dir * half
		var ux: Vector3 = (f[1] as Vector3) * half
		var vx: Vector3 = (f[2] as Vector3) * half
		add_quad_facing(c - ux - vx, c + ux - vx, c + ux + vx, c - ux + vx, dir, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))


func make_grid(extent: Vector2, cols: int, rows: int) -> void:
	clear()
	cols = maxi(cols, 1)
	rows = maxi(rows, 1)
	for r in rows:
		for c in cols:
			var x0 := (float(c) / cols - 0.5) * extent.x
			var x1 := (float(c + 1) / cols - 0.5) * extent.x
			var z0 := (float(r) / rows - 0.5) * extent.y
			var z1 := (float(r + 1) / rows - 0.5) * extent.y
			add_quad_facing(Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP,
					Vector2(float(c) / cols, float(r) / rows), Vector2(float(c + 1) / cols, float(r) / rows),
					Vector2(float(c + 1) / cols, float(r + 1) / rows), Vector2(float(c) / cols, float(r + 1) / rows))


func make_sphere(radius: float, segs: int, rings: int) -> void:
	clear()
	segs = maxi(segs, 3)
	rings = maxi(rings, 2)
	for i in rings:
		for j in segs:
			var p00 := _sph(radius, i, j, segs, rings)
			var p01 := _sph(radius, i, j + 1, segs, rings)
			var p11 := _sph(radius, i + 1, j + 1, segs, rings)
			var p10 := _sph(radius, i + 1, j, segs, rings)
			var hint := (p00 + p01 + p11 + p10)
			add_quad_facing(p00, p01, p11, p10, hint,
					Vector2(float(j) / segs, float(i) / rings), Vector2(float(j + 1) / segs, float(i) / rings),
					Vector2(float(j + 1) / segs, float(i + 1) / rings), Vector2(float(j) / segs, float(i + 1) / rings))


func _sph(radius: float, i: int, j: int, segs: int, rings: int) -> Vector3:
	var phi := PI * float(i) / rings
	var theta := TAU * float(j) / segs
	return Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta)) * radius


func make_cylinder(radius: float, height: float, segs: int) -> void:
	clear()
	segs = maxi(segs, 3)
	var h := height * 0.5
	for j in segs:
		var a0 := TAU * float(j) / segs
		var a1 := TAU * float(j + 1) / segs
		var p0 := Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var hint := p0 + p1
		add_quad_facing(p0 + Vector3(0, -h, 0), p1 + Vector3(0, -h, 0), p1 + Vector3(0, h, 0), p0 + Vector3(0, h, 0), hint,
				Vector2(float(j) / segs, 1), Vector2(float(j + 1) / segs, 1), Vector2(float(j + 1) / segs, 0), Vector2(float(j) / segs, 0))
		add_tri_facing(Vector3(0, h, 0), p0 + Vector3(0, h, 0), p1 + Vector3(0, h, 0), Vector3.UP)
		add_tri_facing(Vector3(0, -h, 0), p0 + Vector3(0, -h, 0), p1 + Vector3(0, -h, 0), Vector3.DOWN)


func from_mesh(m: Mesh) -> void:
	clear()
	if m == null or m.get_surface_count() == 0:
		return
	var arrays: Array = m.surface_get_arrays(0)
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array
	var src_uv := PackedVector2Array()
	if has_uv:
		src_uv = arrays[Mesh.ARRAY_TEX_UV]
	var idx := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		idx = arrays[Mesh.ARRAY_INDEX]
	else:
		for i in vs.size():
			idx.append(i)
	var t := 0
	while t + 2 < idx.size():
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		if has_uv:
			add_tri(vs[a], vs[b], vs[c], src_uv[a], src_uv[b], src_uv[c])
		else:
			add_tri(vs[a], vs[b], vs[c])
		t += 3


# --- building the Godot mesh --------------------------------------------------------------------

func normals() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(verts.size())
	var n_tri := tri_count()
	if not smooth:
		for t in n_tri:
			var n := tri_normal(verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2]).normalized()
			out[t * 3] = n
			out[t * 3 + 1] = n
			out[t * 3 + 2] = n
		return out
	_ensure_groups()
	var acc := PackedVector3Array()
	acc.resize(_members.size())
	for t in n_tri:
		var n2 := tri_normal(verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2])
		for k in 3:
			var g := _group_of[t * 3 + k]
			acc[g] = acc[g] + n2
	for i in verts.size():
		out[i] = acc[_group_of[i]].normalized()
	return out


func to_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if verts.size() < 3:
		return m
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals()
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func bounds() -> AABB:
	if verts.is_empty():
		return AABB()
	var lo := verts[0]
	var hi := verts[0]
	for v in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	return AABB(lo, hi - lo)


# --- weld groups (corners at the same place move together) -------------------------------------

func _ensure_groups() -> void:
	if _groups_ok and _group_of.size() == verts.size():
		return
	_group_of = PackedInt32Array()
	_group_of.resize(verts.size())
	_members = []
	var lookup := {}
	for i in verts.size():
		var v := verts[i]
		var key := Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))
		var g: int = lookup.get(key, -1)
		if g < 0:
			g = _members.size()
			lookup[key] = g
			_members.append([])
		(_members[g] as Array).append(i)
		_group_of[i] = g
	_adj = []
	var sets: Array = []
	for g in _members.size():
		sets.append({})
	for t in tri_count():
		var ga := _group_of[t * 3]
		var gb := _group_of[t * 3 + 1]
		var gc := _group_of[t * 3 + 2]
		(sets[ga] as Dictionary)[gb] = true
		(sets[ga] as Dictionary)[gc] = true
		(sets[gb] as Dictionary)[ga] = true
		(sets[gb] as Dictionary)[gc] = true
		(sets[gc] as Dictionary)[ga] = true
		(sets[gc] as Dictionary)[gb] = true
	for g in sets.size():
		_adj.append((sets[g] as Dictionary).keys())
	_groups_ok = true


func group_count() -> int:
	_ensure_groups()
	return _members.size()


func group_of(corner: int) -> int:
	_ensure_groups()
	return _group_of[corner]


func group_pos(g: int) -> Vector3:
	_ensure_groups()
	return verts[(_members[g] as Array)[0]]


func set_group_pos(g: int, p: Vector3) -> void:
	_ensure_groups()
	for i in (_members[g] as Array):
		verts[int(i)] = p


func move_group(g: int, delta: Vector3) -> void:
	_ensure_groups()
	for i in (_members[g] as Array):
		verts[int(i)] = verts[int(i)] + delta


func neighbours(g: int) -> Array:
	_ensure_groups()
	return _adj[g]


func group_normals() -> PackedVector3Array:
	_ensure_groups()
	var acc := PackedVector3Array()
	acc.resize(_members.size())
	for t in tri_count():
		var n := tri_normal(verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2])
		for k in 3:
			var g := _group_of[t * 3 + k]
			acc[g] = acc[g] + n
	for g in acc.size():
		acc[g] = acc[g].normalized()
	return acc


# --- picking ------------------------------------------------------------------------------------

## Nearest triangle hit by a ray in this mesh's own space: {"tri": int, "point": Vector3, "dist": float} or {}.
func ray(from: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for t in tri_count():
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2])
		if hit != null:
			var p: Vector3 = hit
			var d := from.distance_to(p)
			if d < best_d:
				best_d = d
				best = {"tri": t, "point": p, "dist": d}
	return best


## UV at a point of a triangle (barycentric blend of its three corner UVs).
func uv_at(t: int, p: Vector3) -> Vector2:
	var a := verts[t * 3]
	var b := verts[t * 3 + 1]
	var c := verts[t * 3 + 2]
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var den := d00 * d11 - d01 * d01
	if absf(den) < 1e-12:
		return uvs[t * 3]
	var w1 := (d11 * d20 - d01 * d21) / den
	var w2 := (d00 * d21 - d01 * d20) / den
	var w0 := 1.0 - w1 - w2
	return uvs[t * 3] * w0 + uvs[t * 3 + 1] * w1 + uvs[t * 3 + 2] * w2


# --- editing operations -------------------------------------------------------------------------

## Splits every triangle into four.
func subdivide() -> void:
	var nv := PackedVector3Array()
	var nu := PackedVector2Array()
	for t in tri_count():
		var a := verts[t * 3]
		var b := verts[t * 3 + 1]
		var c := verts[t * 3 + 2]
		var ua := uvs[t * 3]
		var ub := uvs[t * 3 + 1]
		var uc := uvs[t * 3 + 2]
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		var uab := (ua + ub) * 0.5
		var ubc := (ub + uc) * 0.5
		var uca := (uc + ua) * 0.5
		for tri in [[a, ab, ca, ua, uab, uca], [ab, b, bc, uab, ub, ubc], [ca, bc, c, uca, ubc, uc], [ab, bc, ca, uab, ubc, uca]]:
			nv.append(tri[0])
			nv.append(tri[1])
			nv.append(tri[2])
			nu.append(tri[3])
			nu.append(tri[4])
			nu.append(tri[5])
	verts = nv
	uvs = nu
	_groups_ok = false


## Removes the listed triangles.
func delete_tris(sel: Array) -> void:
	var drop := {}
	for t in sel:
		drop[int(t)] = true
	var nv := PackedVector3Array()
	var nu := PackedVector2Array()
	for t in tri_count():
		if drop.has(t):
			continue
		for k in 3:
			nv.append(verts[t * 3 + k])
			nu.append(uvs[t * 3 + k])
	verts = nv
	uvs = nu
	_groups_ok = false


## Swaps the facing of the listed triangles (all of them when the list is empty).
func flip(sel: Array) -> void:
	var which: Array = sel
	if which.is_empty():
		which = range(tri_count())
	for t in which:
		var i := int(t) * 3
		var tmp := verts[i + 1]
		verts[i + 1] = verts[i + 2]
		verts[i + 2] = tmp
		var tu := uvs[i + 1]
		uvs[i + 1] = uvs[i + 2]
		uvs[i + 2] = tu
	_groups_ok = false


func average_normal(sel: Array) -> Vector3:
	var n := Vector3.ZERO
	for t in sel:
		var i := int(t) * 3
		n += tri_normal(verts[i], verts[i + 1], verts[i + 2])
	return n.normalized()


## Pushes the listed triangles out along their average normal and closes the gap with side walls.
func extrude(sel: Array, amount: float) -> void:
	if sel.is_empty():
		return
	_ensure_groups()
	var off := average_normal(sel) * amount
	var count := {}
	var directed: Array = []
	for t in sel:
		var i := int(t) * 3
		for k in 3:
			var ia := i + k
			var ib := i + (k + 1) % 3
			var ga := _group_of[ia]
			var gb := _group_of[ib]
			var key := Vector2i(mini(ga, gb), maxi(ga, gb))
			count[key] = int(count.get(key, 0)) + 1
			directed.append([key, verts[ia], verts[ib], uvs[ia], uvs[ib]])
	var walls: Array = []
	for e in directed:
		if int(count[e[0]]) == 1:
			walls.append(e)
	for t in sel:
		var i2 := int(t) * 3
		for k in 3:
			verts[i2 + k] = verts[i2 + k] + off
	for w in walls:
		var pa: Vector3 = w[1]
		var pb: Vector3 = w[2]
		add_tri(pa, pb, pb + off, w[3], w[4], w[4])
		add_tri(pa, pb + off, pa + off, w[3], w[4], w[3])
	_groups_ok = false


# --- UV unwrapping ------------------------------------------------------------------------------

func unwrap(kind: String) -> void:
	var bb := bounds()
	var sz := Vector3(maxf(bb.size.x, 0.0001), maxf(bb.size.y, 0.0001), maxf(bb.size.z, 0.0001))
	var lo := bb.position
	var n := tri_count()
	if uvs.size() != verts.size():
		uvs.resize(verts.size())
	if kind == "planar":
		for i in verts.size():
			uvs[i] = Vector2((verts[i].x - lo.x) / sz.x, (verts[i].z - lo.z) / sz.z)
	elif kind == "sphere":
		for i in verts.size():
			var d := (verts[i] - bb.get_center()).normalized()
			uvs[i] = Vector2(atan2(d.z, d.x) / TAU + 0.5, acos(clampf(d.y, -1.0, 1.0)) / PI)
	elif kind == "cylinder":
		for i in verts.size():
			var d2 := verts[i] - bb.get_center()
			uvs[i] = Vector2(atan2(d2.z, d2.x) / TAU + 0.5, (verts[i].y - lo.y) / sz.y)
	elif kind == "box":
		for t in n:
			var nr := tri_normal(verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2])
			var ax := 0
			if absf(nr.y) >= absf(nr.x) and absf(nr.y) >= absf(nr.z):
				ax = 1
			elif absf(nr.z) >= absf(nr.x):
				ax = 2
			var cell := ax * 2 + (1 if nr[ax] < 0.0 else 0)
			var cx := cell % 3
			var cy := cell / 3
			for k in 3:
				var p := verts[t * 3 + k] - lo
				var uv := Vector2.ZERO
				if ax == 0:
					uv = Vector2(p.z / sz.z, 1.0 - p.y / sz.y)
				elif ax == 1:
					uv = Vector2(p.x / sz.x, p.z / sz.z)
				else:
					uv = Vector2(p.x / sz.x, 1.0 - p.y / sz.y)
				uvs[t * 3 + k] = Vector2((cx + uv.x * 0.96 + 0.02) / 3.0, (cy + uv.y * 0.96 + 0.02) / 2.0)
	else:
		# "lightmap": every triangle is flattened and packed into its own cell, so nothing overlaps.
		var per_row := maxi(1, int(ceil(sqrt(float(n)))))
		for t in n:
			var a := verts[t * 3]
			var b := verts[t * 3 + 1]
			var c := verts[t * 3 + 2]
			var la := maxf((b - a).length(), 1e-6)
			var cxx := (c - a).dot(b - a) / la
			var cyy := sqrt(maxf((c - a).length_squared() - cxx * cxx, 0.0))
			var minx := minf(0.0, cxx)
			var w := maxf(la, cxx) - minx
			var s := 0.9 / maxf(maxf(w, cyy), 1e-6)
			var o := Vector2(float(t % per_row), float(t / per_row))
			var f := 1.0 / per_row
			uvs[t * 3] = (o + Vector2((0.0 - minx) * s + 0.05, 0.05)) * f
			uvs[t * 3 + 1] = (o + Vector2((la - minx) * s + 0.05, 0.05)) * f
			uvs[t * 3 + 2] = (o + Vector2((cxx - minx) * s + 0.05, cyy * s + 0.05)) * f
