@tool
extends RefCounted
## VectorCraft renderer. Draws leaves (see vc_geo.gd) onto a CanvasItem as batched triangles.
## Fills, strokes, gradients (as textures), gradient meshes and 3D revolves all end up as triangle
## arrays; the plan for each leaf is built once and kept on the leaf (the leaf cache drops it
## whenever the node changes).

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")

static var _tex := {}


# --- gradient textures ---------------------------------------------------------------------------------

static func _gradient_texture(fill: Dictionary) -> ImageTexture:
	var kind: String = String(fill.get("k", "lin"))
	var stops: Array = fill.get("stops", [])
	var key: int = hash([kind, stops])
	if _tex.has(key):
		return _tex[key]
	var img: Image
	if kind == "rad":
		var n := 128
		img = Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d: float = Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
				img.set_pixel(x, y, M.ramp_color(stops, clampf(d, 0.0, 1.0)))
	else:
		var w := 256
		img = Image.create(w, 1, false, Image.FORMAT_RGBA8)
		for x in w:
			img.set_pixel(x, 0, M.ramp_color(stops, float(x) / float(w - 1)))
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	if _tex.size() > 120:
		_tex.clear()
		_tex[key] = t
	return t


# --- plans ---------------------------------------------------------------------------------------------------

static func _closed_polys(leaf: Dictionary) -> Array:
	var polys: Array = []
	for o in leaf["outs"]:
		if bool(o["closed"]) and (o["poly"] as PackedVector2Array).size() >= 3:
			polys.append(o["poly"])
	return polys


static func _tri_item(region: Array, color: Color) -> Dictionary:
	var tri: Dictionary = M.triangulate(region, false)
	if (tri["idx"] as PackedInt32Array).is_empty():
		return {}
	return {"pts": tri["pts"], "idx": tri["idx"], "col": color}


static func shape_plan(leaf: Dictionary) -> Array:
	var items: Array = []
	var fill: Dictionary = leaf["fill"]
	var fk: String = String(fill.get("k", "none"))
	var clip: Variant = leaf["clip"]
	if fk != "none":
		var polys: Array = _closed_polys(leaf)
		if not polys.is_empty():
			var region: Array = M.normalize(polys)
			if clip != null:
				region = M.region_op("intersect", region, clip)
			if fk == "solid":
				var it: Dictionary = _tri_item(region, M.col(fill.get("c", "#000000")))
				if not it.is_empty():
					items.append(it)
			else:
				var it2: Dictionary = _tri_item(region, Color.WHITE)
				if not it2.is_empty():
					var bb: Rect2 = M.region_bounds(polys)
					var g: Array = fill.get("g", [0.0, 0.5, 1.0, 0.5])
					var from: Vector2 = bb.position + Vector2(float(g[0]), float(g[1])) * bb.size
					var to: Vector2 = bb.position + Vector2(float(g[2]), float(g[3])) * bb.size
					var uvs := PackedVector2Array()
					var pts: PackedVector2Array = it2["pts"]
					if fk == "lin":
						var axis: Vector2 = to - from
						var l2: float = maxf(axis.length_squared(), 0.0001)
						for p in pts:
							uvs.append(Vector2((p - from).dot(axis) / l2, 0.5))
					else:
						var r: float = maxf(from.distance_to(to), 0.001)
						for p in pts:
							uvs.append(Vector2(0.5, 0.5) + (p - from) / (2.0 * r))
					it2["uvs"] = uvs
					it2["tex"] = _gradient_texture(fill)
					items.append(it2)
	var st: Dictionary = leaf["stroke"]
	if String(st.get("k", "none")) != "none" and float(st.get("w", 1.0)) > 0.0 and not bool(leaf.get("stroke_as_fill", false)):
		var w: float = float(st.get("w", 1.0))
		var col: Color = M.col(st.get("c", "#000000"))
		var align: String = String(st.get("align", "center"))
		for o in leaf["outs"]:
			var poly: PackedVector2Array = o["poly"]
			var closed: bool = bool(o["closed"])
			var ww: float = w * (2.0 if (align != "center" and closed) else 1.0)
			var sp: Array = M.stroke_polys(poly, closed, ww, String(st.get("cap", "butt")), String(st.get("join", "miter")), st.get("dash", []), float(st.get("doff", 0.0)))
			if sp.is_empty():
				continue
			var region2: Array = M.normalize(sp)
			if closed and align == "inside":
				region2 = M.region_op("intersect", region2, [poly])
			elif closed and align == "outside":
				region2 = M.region_op("minus", region2, [poly])
			if clip != null:
				region2 = M.region_op("intersect", region2, clip)
			var si: Dictionary = _tri_item(region2, col)
			if not si.is_empty():
				items.append(si)
	return items


static func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0: Vector2 = b - a
	var v1: Vector2 = c - a
	var v2: Vector2 = p - a
	var den: float = v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1e-9:
		return Vector3(1, 0, 0)
	var v: float = (v2.x * v1.y - v1.x * v2.y) / den
	var w: float = (v0.x * v2.y - v2.x * v0.y) / den
	return Vector3(1.0 - v - w, v, w)


static func mesh_sample(pts: PackedVector2Array, cols: Array, rows: int, ncols: int, u: float, v: float) -> Array:
	var fu: float = clampf(u, 0.0, 1.0) * float(ncols - 1)
	var fv: float = clampf(v, 0.0, 1.0) * float(rows - 1)
	var ci: int = mini(int(fu), ncols - 2)
	var ri: int = mini(int(fv), rows - 2)
	var tu: float = fu - float(ci)
	var tv: float = fv - float(ri)
	var rp: Array = []
	for rr in range(ri - 1, ri + 3):
		var r: int = clampi(rr, 0, rows - 1)
		var pp: Array = []
		for cx in range(ci - 1, ci + 3):
			var c: int = clampi(cx, 0, ncols - 1)
			pp.append(pts[r * ncols + c])
		rp.append(M.catmull(pp[0], pp[1], pp[2], pp[3], tu))
	# colours: bilinear on the cell (smooth enough, never overshoots)
	var c00: Color = cols[ri * ncols + ci]
	var c10: Color = cols[ri * ncols + ci + 1]
	var c01: Color = cols[(ri + 1) * ncols + ci]
	var c11: Color = cols[(ri + 1) * ncols + ci + 1]
	var sx: float = tu * tu * (3.0 - 2.0 * tu)
	var sy: float = tv * tv * (3.0 - 2.0 * tv)
	var col_out: Color = c00.lerp(c10, sx).lerp(c01.lerp(c11, sx), sy)
	var pos: Vector2 = M.catmull(rp[0], rp[1], rp[2], rp[3], tv)
	return [pos, col_out]


static func mesh_plan(leaf: Dictionary) -> Array:
	var node: Dictionary = leaf["node"]
	var rows: int = int(node.get("rows", 2))
	var ncols: int = int(node.get("cols", 2))
	var mpts: PackedVector2Array = leaf["mpts"]
	if rows < 2 or ncols < 2 or mpts.size() != rows * ncols:
		return []
	var cols: Array = []
	for q in node["pts"]:
		cols.append(M.col(q[2]))
	var sub := 6
	var gw: int = (ncols - 1) * sub + 1
	var gh: int = (rows - 1) * sub + 1
	var gp := PackedVector2Array()
	var gc: Array = []
	for j in gh:
		for i in gw:
			var s: Array = mesh_sample(mpts, cols, rows, ncols, float(i) / float(gw - 1), float(j) / float(gh - 1))
			gp.append(s[0])
			gc.append(s[1])
	var outline: Array = leaf["outline"]
	var clip: Array = M.normalize(outline) if not outline.is_empty() else []
	var clip_b: PackedVector2Array = M.bridge(clip)
	var clip_rect: Rect2 = M.region_bounds(clip)
	var out_pts := PackedVector2Array()
	var out_col := PackedColorArray()
	var out_idx := PackedInt32Array()
	for j in gh - 1:
		for i in gw - 1:
			var ia: int = j * gw + i
			var tris: Array = [[ia, ia + 1, ia + gw], [ia + 1, ia + gw + 1, ia + gw]]
			for t in tris:
				var a: Vector2 = gp[t[0]]
				var b: Vector2 = gp[t[1]]
				var c: Vector2 = gp[t[2]]
				if clip.is_empty():
					var base: int = out_pts.size()
					out_pts.append_array(PackedVector2Array([a, b, c]))
					out_col.append_array(PackedColorArray([gc[t[0]], gc[t[1]], gc[t[2]]]))
					out_idx.append_array(PackedInt32Array([base, base + 1, base + 2]))
					continue
				var tri_rect := Rect2(a, Vector2.ZERO).expand(b).expand(c)
				if not clip_rect.intersects(tri_rect, true):
					continue
				var all_in: bool = Geometry2D.is_point_in_polygon(a, clip_b) and Geometry2D.is_point_in_polygon(b, clip_b) and Geometry2D.is_point_in_polygon(c, clip_b)
				if all_in and M.in_region((a + b + c) / 3.0, clip):
					var base2: int = out_pts.size()
					out_pts.append_array(PackedVector2Array([a, b, c]))
					out_col.append_array(PackedColorArray([gc[t[0]], gc[t[1]], gc[t[2]]]))
					out_idx.append_array(PackedInt32Array([base2, base2 + 1, base2 + 2]))
				else:
					var pieces: Array = Geometry2D.intersect_polygons(PackedVector2Array([a, b, c]), clip_b)
					for pc in pieces:
						var pp: PackedVector2Array = pc
						if pp.size() < 3 or Geometry2D.is_polygon_clockwise(pp):
							continue
						var ti: PackedInt32Array = Geometry2D.triangulate_polygon(pp)
						var base3: int = out_pts.size()
						for q in pp:
							var bw: Vector3 = _bary(q, a, b, c)
							out_pts.append(q)
							var cl: Color = (gc[t[0]] as Color) * bw.x + (gc[t[1]] as Color) * bw.y + (gc[t[2]] as Color) * bw.z
							out_col.append(cl)
						for k in ti:
							out_idx.append(base3 + k)
	if out_idx.is_empty():
		return []
	return [{"pts": out_pts, "idx": out_idx, "cols": out_col}]


static func revolve_plan(leaf: Dictionary) -> Array:
	var rev: Dictionary = leaf["rev"]
	var loops: Array = []
	for o in leaf["outs"]:
		var poly: PackedVector2Array = M.resample(o["poly"], bool(o["closed"]), clampi(int(M.poly_length(o["poly"], bool(o["closed"])) / 5.0), 12, 90)) if (o["poly"] as PackedVector2Array).size() > 90 else o["poly"]
		if poly.size() >= 2:
			loops.append({"poly": poly, "closed": bool(o["closed"])})
	if loops.is_empty():
		return []
	var all_pts := PackedVector2Array()
	for l in loops:
		all_pts.append_array(l["poly"])
	var bb: Rect2 = M.bounds_of(all_pts)
	var side: String = String(rev.get("side", "left"))
	var off: float = float(rev.get("off", 0.0))
	var axis_x: float = bb.position.x - off if side == "left" else bb.end.x + off
	var cy: float = bb.get_center().y
	var angle: float = clampf(float(rev.get("angle", 360.0)), 1.0, 360.0)
	var steps: int = clampi(int(ceil(angle / 7.5)), 4, 48)
	var rot := Basis.from_euler(Vector3(deg_to_rad(float(rev.get("rx", -16.0))), deg_to_rad(float(rev.get("ry", 0.0))), deg_to_rad(float(rev.get("rz", 0.0)))))
	var persp: float = float(rev.get("persp", 0.0))
	var dist: float = INF
	if persp > 0.5:
		dist = maxf(bb.size.x, bb.size.y) * 0.5 / tan(deg_to_rad(persp) * 0.5)
	var amb: float = float(rev.get("amb", 45.0)) / 100.0
	var inten: float = float(rev.get("int", 85.0)) / 100.0
	var az: float = deg_to_rad(float(rev.get("az", -35.0)))
	var el: float = deg_to_rad(float(rev.get("el", 35.0)))
	var light := Vector3(sin(az) * cos(el), -sin(el), cos(az) * cos(el)).normalized()
	var fill: Dictionary = leaf["fill"]
	var base_fallback: Color = D.fill_color(fill)
	if base_fallback.a <= 0.0:
		base_fallback = M.col((leaf["stroke"] as Dictionary).get("c", "#888888"))
	if base_fallback.a <= 0.0:
		base_fallback = Color(0.6, 0.6, 0.65)
	var two_sided: bool = angle < 359.0
	var quads: Array = []   # [depth, [p0,p1,p2,p3], [c0..c3]]
	var project := func(r: float, y: float, th: float) -> Array:
		var v := Vector3(r * cos(th) * (1.0 if side == "left" else -1.0), y - cy, r * sin(th))
		var w: Vector3 = rot * v
		var s: float = 1.0
		if dist < INF:
			s = dist / maxf(dist - w.z, dist * 0.1)
		return [Vector2(axis_x + w.x * s, cy + w.y * s), w.z]
	var shade := func(nr: float, ny: float, th: float, y: float) -> Color:
		var n := Vector3(nr * cos(th) * (1.0 if side == "left" else -1.0), ny, nr * sin(th)).normalized()
		var nw: Vector3 = (rot * n).normalized()
		var d: float = nw.dot(light)
		if two_sided:
			d = absf(d)
		else:
			d = maxf(d, 0.0)
		var base: Color = D.fill_color_at(fill, clampf((y - bb.position.y) / maxf(bb.size.y, 0.001), 0.0, 1.0)) if String(fill.get("k", "none")) in ["lin", "rad"] else base_fallback
		var k: float = clampf(amb + inten * d, 0.0, 1.4)
		var spec: float = pow(maxf(0.0, nw.dot((light + Vector3(0, 0, 1)).normalized())), 24.0) * 0.25
		return Color(clampf(base.r * k + spec, 0.0, 1.0), clampf(base.g * k + spec, 0.0, 1.0), clampf(base.b * k + spec, 0.0, 1.0), base.a)
	for l in loops:
		var poly2: PackedVector2Array = l["poly"]
		var closed: bool = bool(l["closed"])
		var n: int = poly2.size()
		var rad := PackedFloat32Array()
		for p in poly2:
			rad.append(maxf(0.0, (p.x - bb.position.x) if side == "left" else (bb.end.x - p.x)) + off)
		var cen := Vector2.ZERO
		for p in poly2:
			cen += p
		cen /= float(n)
		var segs: int = n if closed else n - 1
		var norms: Array = []
		for j in segs:
			var r0: float = rad[j]
			var r1: float = rad[(j + 1) % n]
			var y0: float = poly2[j].y
			var y1: float = poly2[(j + 1) % n].y
			var nv := Vector2(y1 - y0, -(r1 - r0))
			if nv.length() < 0.00001:
				nv = Vector2(1, 0)
			nv = nv.normalized()
			var mid_r: float = (r0 + r1) * 0.5
			var mid_y: float = (y0 + y1) * 0.5
			var cr: float = (cen.x - bb.position.x) if side == "left" else (bb.end.x - cen.x)
			var toward := Vector2(mid_r - (cr + off), mid_y - cen.y)
			if closed:
				if nv.dot(toward) < 0.0:
					nv = -nv
			elif nv.x < 0.0:
				nv = -nv
			norms.append(nv)
		for j in segs:
			var j1: int = (j + 1) % n
			var nj: Vector2 = norms[j]
			var np: Vector2 = norms[(j + segs - 1) % segs] if (closed or j > 0) else nj
			var nn: Vector2 = norms[(j + 1) % segs] if (closed or j < segs - 1) else nj
			var na: Vector2 = ((nj + np).normalized() if nj.dot(np) > 0.6 else nj)
			var nb: Vector2 = ((nj + nn).normalized() if nj.dot(nn) > 0.6 else nj)
			for i in steps:
				var t0: float = deg_to_rad(angle) * float(i) / float(steps)
				var t1: float = deg_to_rad(angle) * float(i + 1) / float(steps)
				var a0: Array = project.call(rad[j], poly2[j].y, t0)
				var a1: Array = project.call(rad[j1], poly2[j1].y, t0)
				var a2: Array = project.call(rad[j1], poly2[j1].y, t1)
				var a3: Array = project.call(rad[j], poly2[j].y, t1)
				var cols4: Array = [shade.call(na.x, na.y, t0, poly2[j].y), shade.call(nb.x, nb.y, t0, poly2[j1].y), shade.call(nb.x, nb.y, t1, poly2[j1].y), shade.call(na.x, na.y, t1, poly2[j].y)]
				var depth: float = (float(a0[1]) + float(a1[1]) + float(a2[1]) + float(a3[1])) * 0.25
				quads.append([depth, [a0[0], a1[0], a2[0], a3[0]], cols4])
	if bool(rev.get("cap", true)) and angle < 359.0:
		var closed_polys: Array = []
		for l in loops:
			if bool(l["closed"]):
				closed_polys.append(l["poly"])
		if not closed_polys.is_empty():
			var tri: Dictionary = M.triangulate(closed_polys)
			var tp: PackedVector2Array = tri["pts"]
			var ti: PackedInt32Array = tri["idx"]
			for e in 2:
				var th: float = 0.0 if e == 0 else deg_to_rad(angle)
				var nz: float = -1.0 if e == 0 else 1.0
				for k in range(0, ti.size(), 3):
					var ps: Array = []
					var cs: Array = []
					var dsum := 0.0
					for q in 3:
						var p: Vector2 = tp[ti[k + q]]
						var r: float = maxf(0.0, (p.x - bb.position.x) if side == "left" else (bb.end.x - p.x)) + off
						var pr: Array = project.call(r, p.y, th)
						ps.append(pr[0])
						dsum += float(pr[1])
						cs.append(_cap_color(base_fallback, fill, bb, p.y, rot, th, nz, light, amb, inten, side))
					quads.append([dsum / 3.0, [ps[0], ps[1], ps[2], ps[2]], [cs[0], cs[1], cs[2], cs[2]]])
	quads.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var pts := PackedVector2Array()
	var cols_out := PackedColorArray()
	var idx := PackedInt32Array()
	for q in quads:
		var qp: Array = q[1]
		var qc: Array = q[2]
		var base: int = pts.size()
		for k in 4:
			pts.append(qp[k])
			cols_out.append(qc[k])
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	return [{"pts": pts, "idx": idx, "cols": cols_out}]


static func _cap_color(base_fallback: Color, fill: Dictionary, bb: Rect2, y: float, rot: Basis, th: float, nz: float, light: Vector3, amb: float, inten: float, side: String) -> Color:
	var n := Vector3(sin(th) * nz * -1.0, 0.0, cos(th) * nz)
	if th == 0.0:
		n = Vector3(0, 0, -1)
	var nw: Vector3 = (rot * n).normalized()
	var d: float = absf(nw.dot(light))
	var base: Color = D.fill_color_at(fill, clampf((y - bb.position.y) / maxf(bb.size.y, 0.001), 0.0, 1.0)) if String(fill.get("k", "none")) in ["lin", "rad"] else base_fallback
	var k: float = clampf(amb + inten * d, 0.0, 1.4)
	return Color(clampf(base.r * k, 0.0, 1.0), clampf(base.g * k, 0.0, 1.0), clampf(base.b * k, 0.0, 1.0), base.a)


# --- drawing ------------------------------------------------------------------------------------------------------------

static func _add_tris(ci: CanvasItem, item: Dictionary, alpha: float) -> void:
	var idx: PackedInt32Array = item["idx"]
	var pts: PackedVector2Array = item["pts"]
	if idx.is_empty():
		return
	var rid: RID = ci.get_canvas_item()
	if item.has("cols"):
		var cols: PackedColorArray = item["cols"]
		if alpha < 0.999:
			var c2 := PackedColorArray()
			c2.resize(cols.size())
			for i in cols.size():
				var c: Color = cols[i]
				c2[i] = Color(c.r, c.g, c.b, c.a * alpha)
			cols = c2
		RenderingServer.canvas_item_add_triangle_array(rid, idx, pts, cols)
	elif item.has("tex"):
		var tex: ImageTexture = item["tex"]
		RenderingServer.canvas_item_add_triangle_array(rid, idx, pts, PackedColorArray([Color(1, 1, 1, alpha)]), item["uvs"], PackedInt32Array(), PackedFloat32Array(), tex.get_rid())
	else:
		var c3: Color = item["col"]
		RenderingServer.canvas_item_add_triangle_array(rid, idx, pts, PackedColorArray([Color(c3.r, c3.g, c3.b, c3.a * alpha)]))


## st: {"alpha": float, "outline": bool, "zoom": float, "base": Transform2D, "images": Dictionary, "dctx": Dictionary}
static func draw_leaf(ci: CanvasItem, leaf: Dictionary, st: Dictionary) -> void:
	var kind: String = String(leaf["kind"])
	var alpha: float = float(leaf.get("alpha", 1.0)) * float(st.get("alpha", 1.0))
	if bool(st.get("outline", false)):
		_draw_outline_leaf(ci, leaf, st)
		return
	match kind:
		"shape":
			if not leaf.has("plan"):
				leaf["plan"] = shape_plan(leaf)
			for it in leaf["plan"]:
				_add_tris(ci, it, alpha)
		"mesh":
			if not leaf.has("plan"):
				leaf["plan"] = mesh_plan(leaf)
			for it in leaf["plan"]:
				_add_tris(ci, it, alpha)
		"revolve":
			if not leaf.has("plan"):
				leaf["plan"] = revolve_plan(leaf)
			for it in leaf["plan"]:
				_add_tris(ci, it, alpha)
		"image":
			var key: String = String((leaf["node"] as Dictionary).get("img", ""))
			var tex: Variant = (st.get("images", {}) as Dictionary).get(key)
			var node: Dictionary = leaf["node"]
			if tex is Texture2D:
				ci.draw_texture_rect(tex, Rect2(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"])), false, Color(1, 1, 1, alpha))
			else:
				ci.draw_rect(Rect2(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"])), Color(0.5, 0.5, 0.5, 0.4 * alpha), false, 1.0)
		"dim":
			draw_dim(ci, leaf["node"], st, alpha)


static func _draw_outline_leaf(ci: CanvasItem, leaf: Dictionary, st: Dictionary) -> void:
	var w: float = 1.0 / maxf(0.01, float(st.get("zoom", 1.0)))
	var col := Color(0.15, 0.55, 1.0, 0.95)
	var kind: String = String(leaf["kind"])
	if bool(leaf.get("shadow", false)):
		return
	if kind == "shape" or kind == "image":
		for o in leaf["outs"]:
			var poly: PackedVector2Array = o["poly"]
			if poly.size() < 2:
				continue
			var line := PackedVector2Array(poly)
			if bool(o["closed"]):
				line.append(poly[0])
			ci.draw_polyline(line, col, w)
	else:
		ci.draw_rect(leaf.get("bounds", Rect2()), col, false, w)


static func draw_dim(ci: CanvasItem, node: Dictionary, st: Dictionary, alpha: float) -> void:
	var dctx: Dictionary = st.get("dctx", {})
	var lay: Dictionary = G.dim_layout(node, dctx)
	var col: Color = M.col(node.get("c", "#e04a2f"))
	col.a *= alpha
	var w: float = float(node.get("w", 1.0))
	for l in lay["lines"]:
		ci.draw_line(l[0], l[1], col, w, true)
	var style: String = String(node.get("arrow", "filled"))
	var asz: float = maxf(4.0, float(node.get("asz", 7.0)))
	for a in lay["arrows"]:
		var tip: Vector2 = a[0]
		var d: Vector2 = a[1]
		var nor := Vector2(-d.y, d.x)
		if style == "dot":
			ci.draw_circle(tip, asz * 0.35, col)
		elif style == "open":
			ci.draw_polyline(PackedVector2Array([tip - d * asz + nor * asz * 0.35, tip, tip - d * asz - nor * asz * 0.35]).duplicate(), col, w, true)
		elif style != "none":
			ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * asz + nor * asz * 0.33, tip - d * asz - nor * asz * 0.33]), col)
	var font: Font = G.font_main if G.font_main != null else ThemeDB.fallback_font
	var fsize: int = int(node.get("fsize", 12.0))
	var text: String = String(lay["text"])
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var tcol: Color = M.col(node.get("tc", "#1b2a52"))
	tcol.a *= alpha
	var at: Vector2 = lay["text_at"]
	var ang: float = float(lay["text_ang"])
	var pos_mode: String = String(node.get("pos", "away"))
	var align: String = String(node.get("align", "center"))
	var base: Transform2D = st.get("base", Transform2D.IDENTITY)
	var local := Transform2D(ang, at)
	ci.draw_set_transform_matrix(base * local)
	var dy: float = -fsize * 0.35 if pos_mode == "away" else fsize * 0.35
	if String(node.get("kind", "linear")) == "radial":
		dy = fsize * 0.35
	var dx: float = -tw * 0.5
	if align == "left":
		dx = -tw * 0.5 - 20.0
	elif align == "right":
		dx = -tw * 0.5 + 20.0
	if pos_mode == "on":
		ci.draw_rect(Rect2(dx - 2.0, -fsize * 0.65, tw + 4.0, fsize * 1.0), Color(1, 1, 1, 0.92))
	ci.draw_string(font, Vector2(dx, dy), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tcol)
	ci.draw_set_transform_matrix(base)
