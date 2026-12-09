@tool
extends RefCounted
## VectorCraft geometry: Bezier paths, polygon booleans (through Geometry2D), strokes and dashes,
## triangulation with holes, curve fitting, warps and projective maps. Everything here is static and
## works on plain data, so the editor, the renderer and the SVG code can share it.
##
## A path is {"closed": bool, "pts": [anchor, ...]} and an anchor is [x, y, in_x, in_y, out_x, out_y]
## (handles are offsets from the anchor). A "region" is an Array of PackedVector2Array read with the
## even-odd rule, which is how compound paths and Pathfinder results are stored.

const KAPPA := 0.5522847498
const EPS := 0.0001


# --- colours ----------------------------------------------------------------------------------

static func col(s: Variant, fallback: Color = Color(0, 0, 0, 0)) -> Color:
	if s is Color:
		return s
	var t := String(s)
	if t == "" or t == "none":
		return Color(0, 0, 0, 0)
	if Color.html_is_valid(t):
		return Color.html(t)
	return fallback


static func hexs(c: Color) -> String:
	return "#" + c.to_html(c.a < 0.999)


# --- anchors and sub-paths ---------------------------------------------------------------------

static func anc(x: float, y: float, ix: float = 0.0, iy: float = 0.0, ox: float = 0.0, oy: float = 0.0) -> Array:
	return [x, y, ix, iy, ox, oy]


static func sub_from_poly(poly: PackedVector2Array, closed: bool) -> Dictionary:
	var pts: Array = []
	for p in poly:
		pts.append([p.x, p.y, 0.0, 0.0, 0.0, 0.0])
	return {"closed": closed, "pts": pts}


static func sub_rect(x: float, y: float, w: float, h: float, r: float = 0.0) -> Dictionary:
	var x0: float = minf(x, x + w)
	var y0: float = minf(y, y + h)
	var ww: float = absf(w)
	var hh: float = absf(h)
	r = clampf(r, 0.0, minf(ww, hh) * 0.5)
	if r <= 0.001:
		return sub_from_poly(PackedVector2Array([Vector2(x0, y0), Vector2(x0 + ww, y0), Vector2(x0 + ww, y0 + hh), Vector2(x0, y0 + hh)]), true)
	var k: float = r * KAPPA
	return {"closed": true, "pts": [
		[x0 + r, y0, -k, 0.0, 0.0, 0.0], [x0 + ww - r, y0, 0.0, 0.0, k, 0.0],
		[x0 + ww, y0 + r, 0.0, -k, 0.0, 0.0], [x0 + ww, y0 + hh - r, 0.0, 0.0, 0.0, k],
		[x0 + ww - r, y0 + hh, k, 0.0, 0.0, 0.0], [x0 + r, y0 + hh, 0.0, 0.0, -k, 0.0],
		[x0, y0 + hh - r, 0.0, k, 0.0, 0.0], [x0, y0 + r, 0.0, 0.0, 0.0, -k],
	]}


static func sub_ellipse(cx: float, cy: float, rx: float, ry: float) -> Dictionary:
	rx = absf(rx)
	ry = absf(ry)
	var kx: float = rx * KAPPA
	var ky: float = ry * KAPPA
	return {"closed": true, "pts": [
		[cx, cy - ry, -kx, 0.0, kx, 0.0],
		[cx + rx, cy, 0.0, -ky, 0.0, ky],
		[cx, cy + ry, kx, 0.0, -kx, 0.0],
		[cx - rx, cy, 0.0, ky, 0.0, -ky],
	]}


static func bez_pt(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t)


static func bez_split(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Array:
	var a: Vector2 = p0.lerp(p1, t)
	var b: Vector2 = p1.lerp(p2, t)
	var c: Vector2 = p2.lerp(p3, t)
	var d: Vector2 = a.lerp(b, t)
	var e: Vector2 = b.lerp(c, t)
	var f: Vector2 = d.lerp(e, t)
	return [[p0, a, d, f], [f, e, c, p3]]


static func seg_ctrl(a: Array, b: Array) -> Array:
	## [p0, c1, c2, p3] of the segment between two anchors.
	var p0 := Vector2(a[0], a[1])
	var p3 := Vector2(b[0], b[1])
	return [p0, p0 + Vector2(a[4], a[5]), p3 + Vector2(b[2], b[3]), p3]


static func flatten_sub(sub: Dictionary, quality: float = 1.0) -> PackedVector2Array:
	var pts: Array = sub.get("pts", [])
	var n: int = pts.size()
	var out := PackedVector2Array()
	if n == 0:
		return out
	var closed: bool = bool(sub.get("closed", false))
	var segs: int = n if closed else n - 1
	out.append(Vector2(pts[0][0], pts[0][1]))
	for i in segs:
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % n]
		var p3 := Vector2(b[0], b[1])
		if a[4] == 0.0 and a[5] == 0.0 and b[2] == 0.0 and b[3] == 0.0:
			out.append(p3)
			continue
		var c: Array = seg_ctrl(a, b)
		var est: float = (c[0] as Vector2).distance_to(c[1]) + (c[1] as Vector2).distance_to(c[2]) + (c[2] as Vector2).distance_to(c[3])
		var steps: int = clampi(int(est / (5.0 / quality)) + 3, 5, 80)
		for k in range(1, steps + 1):
			out.append(bez_pt(c[0], c[1], c[2], c[3], float(k) / float(steps)))
	if closed and out.size() > 1 and out[out.size() - 1].distance_to(out[0]) < 0.001:
		out.resize(out.size() - 1)
	return out


static func xform_sub(sub: Dictionary, xf: Transform2D) -> Dictionary:
	var pts: Array = []
	for a in sub.get("pts", []):
		var p: Vector2 = xf * Vector2(a[0], a[1])
		var hi: Vector2 = xf.basis_xform(Vector2(a[2], a[3]))
		var ho: Vector2 = xf.basis_xform(Vector2(a[4], a[5]))
		pts.append([p.x, p.y, hi.x, hi.y, ho.x, ho.y])
	return {"closed": bool(sub.get("closed", false)), "pts": pts}


static func reverse_sub(sub: Dictionary) -> Dictionary:
	var pts: Array = []
	var src: Array = sub.get("pts", [])
	for i in range(src.size() - 1, -1, -1):
		var a: Array = src[i]
		pts.append([a[0], a[1], a[4], a[5], a[2], a[3]])
	return {"closed": bool(sub.get("closed", false)), "pts": pts}


static func sub_has_handles(sub: Dictionary) -> bool:
	for a in sub.get("pts", []):
		if a[2] != 0.0 or a[3] != 0.0 or a[4] != 0.0 or a[5] != 0.0:
			return true
	return false


static func bounds_of(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


## Point on a segment between anchors a and b at t, with the split anchors (for Add Anchor Point).
static func split_segment(a: Array, b: Array, t: float) -> Array:
	var c: Array = seg_ctrl(a, b)
	var halves: Array = bez_split(c[0], c[1], c[2], c[3], t)
	var l: Array = halves[0]
	var r: Array = halves[1]
	var m: Vector2 = l[3]
	var na: Array = [a[0], a[1], a[2], a[3], (l[1] as Vector2).x - (l[0] as Vector2).x, (l[1] as Vector2).y - (l[0] as Vector2).y]
	var nm: Array = [m.x, m.y, (l[2] as Vector2).x - m.x, (l[2] as Vector2).y - m.y, (r[1] as Vector2).x - m.x, (r[1] as Vector2).y - m.y]
	var nb: Array = [b[0], b[1], (r[2] as Vector2).x - (r[3] as Vector2).x, (r[2] as Vector2).y - (r[3] as Vector2).y, b[4], b[5]]
	return [na, nm, nb]


## Closest point on a sub-path: {"d": distance, "seg": index of the starting anchor, "t": 0..1, "p": point}.
static func nearest_on_sub(sub: Dictionary, p: Vector2) -> Dictionary:
	var pts: Array = sub.get("pts", [])
	var n: int = pts.size()
	var best := {"d": INF, "seg": -1, "t": 0.0, "p": Vector2.ZERO}
	var segs: int = n if bool(sub.get("closed", false)) else n - 1
	for i in segs:
		var c: Array = seg_ctrl(pts[i], pts[(i + 1) % n])
		var steps := 24
		var prev: Vector2 = c[0]
		for k in range(1, steps + 1):
			var q: Vector2 = bez_pt(c[0], c[1], c[2], c[3], float(k) / steps)
			var cp: Vector2 = Geometry2D.get_closest_point_to_segment(p, prev, q)
			var d: float = p.distance_to(cp)
			if d < float(best["d"]):
				var seg_t: float = 0.0
				if prev.distance_squared_to(q) > 0.0:
					seg_t = (cp - prev).length() / prev.distance_to(q)
				best = {"d": d, "seg": i, "t": (float(k - 1) + seg_t) / steps, "p": cp}
			prev = q
	return best


# --- polylines -----------------------------------------------------------------------------------

static func poly_length(poly: PackedVector2Array, closed: bool) -> float:
	var total := 0.0
	for i in range(poly.size() - 1):
		total += poly[i].distance_to(poly[i + 1])
	if closed and poly.size() > 2:
		total += poly[poly.size() - 1].distance_to(poly[0])
	return total


static func signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	var n: int = poly.size()
	for i in n:
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


static func resample(poly: PackedVector2Array, closed: bool, count: int) -> PackedVector2Array:
	## `count` points spread evenly along the arc length.
	var out := PackedVector2Array()
	var pts := PackedVector2Array(poly)
	if pts.size() < 2:
		return out
	if closed:
		pts.append(pts[0])
	var total: float = poly_length(pts, false)
	if total < 0.0001:
		for i in count:
			out.append(pts[0])
		return out
	var denom: int = count if closed else maxi(1, count - 1)
	var seg := 0
	var acc := 0.0
	for i in count:
		var target: float = total * float(i) / float(denom)
		while seg < pts.size() - 2 and acc + pts[seg].distance_to(pts[seg + 1]) < target:
			acc += pts[seg].distance_to(pts[seg + 1])
			seg += 1
		var l: float = pts[seg].distance_to(pts[seg + 1])
		var t: float = 0.0 if l < 0.00001 else clampf((target - acc) / l, 0.0, 1.0)
		out.append(pts[seg].lerp(pts[seg + 1], t))
	return out


static func densify(poly: PackedVector2Array, closed: bool, max_len: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = poly.size()
	if n < 2:
		return PackedVector2Array(poly)
	var segs: int = n if closed else n - 1
	for i in segs:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		out.append(a)
		var l: float = a.distance_to(b)
		var k: int = int(l / max_len)
		for j in range(1, k + 1):
			out.append(a.lerp(b, float(j) / float(k + 1)))
	if not closed:
		out.append(poly[n - 1])
	return out


static func dist_to_poly(p: Vector2, poly: PackedVector2Array, closed: bool) -> float:
	var best := INF
	var n: int = poly.size()
	if n == 1:
		return p.distance_to(poly[0])
	var segs: int = n if closed else n - 1
	for i in segs:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % n])
		best = minf(best, p.distance_to(q))
	return best


static func dash_split(poly: PackedVector2Array, closed: bool, dash: Array, offset: float) -> Array:
	var pts := PackedVector2Array(poly)
	if closed and pts.size() > 1:
		pts.append(pts[0])
	var pattern: Array = []
	for d in dash:
		pattern.append(maxf(0.01, float(d)))
	if pattern.is_empty():
		return [pts]
	if pattern.size() % 2 == 1:
		pattern = pattern + pattern
	var total := 0.0
	for d in pattern:
		total += float(d)
	var idx := 0
	var off: float = fposmod(offset, total)
	while off >= float(pattern[idx]):
		off -= float(pattern[idx])
		idx = (idx + 1) % pattern.size()
	var remain: float = float(pattern[idx]) - off
	var on: bool = idx % 2 == 0
	var out: Array = []
	var cur := PackedVector2Array()
	if on and pts.size() > 0:
		cur.append(pts[0])
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg_len: float = a.distance_to(b)
		var pos := 0.0
		while seg_len - pos > remain:
			pos += remain
			var q: Vector2 = a.lerp(b, pos / seg_len)
			if on:
				cur.append(q)
				out.append(cur)
				cur = PackedVector2Array()
			else:
				cur = PackedVector2Array([q])
			on = not on
			idx = (idx + 1) % pattern.size()
			remain = float(pattern[idx])
		remain -= (seg_len - pos)
		if on:
			cur.append(b)
	if on and cur.size() > 1:
		out.append(cur)
	return out


# --- strokes ----------------------------------------------------------------------------------

static func stroke_polys(poly: PackedVector2Array, closed: bool, w: float, cap: String = "butt", join: String = "miter", dash: Array = [], dash_off: float = 0.0) -> Array:
	## The outline of a stroked polyline as a region (even-odd).
	var half: float = maxf(w, 0.01) * 0.5
	var jt: int = Geometry2D.JOIN_MITER
	if join == "round":
		jt = Geometry2D.JOIN_ROUND
	elif join == "bevel":
		jt = Geometry2D.JOIN_SQUARE
	var et: int = Geometry2D.END_BUTT
	if cap == "round":
		et = Geometry2D.END_ROUND
	elif cap == "square":
		et = Geometry2D.END_SQUARE
	var out: Array = []
	if poly.size() < 2:
		return out
	if not dash.is_empty() and w > 0.0:
		for piece in dash_split(poly, closed, dash, dash_off):
			var pp: PackedVector2Array = piece
			if pp.size() >= 2:
				out.append_array(Geometry2D.offset_polyline(pp, half, jt, et))
		return out
	if closed and poly.size() >= 3:
		return Geometry2D.offset_polyline(poly, half, jt, Geometry2D.END_JOINED)
	return Geometry2D.offset_polyline(poly, half, jt, et)


# --- regions (polygon sets, even-odd) ----------------------------------------------------------------

## Joins several loops into one path with zero-width bridges, so single-path polygon operations
## (Geometry2D) can take compound shapes with holes. The bridges cancel out under even-odd.
static func bridge(polys: Array) -> PackedVector2Array:
	var clean: Array = []
	for p in polys:
		var pp: PackedVector2Array = p
		if pp.size() >= 3:
			clean.append(pp)
	if clean.is_empty():
		return PackedVector2Array()
	var base: PackedVector2Array = clean[0]
	if clean.size() == 1:
		return base
	var out := PackedVector2Array()
	var s: Vector2 = base[0]
	out.append(s)
	for k in range(1, clean.size()):
		var q: PackedVector2Array = clean[k]
		for v in q:
			out.append(v)
		out.append(q[0])
		out.append(s)
	for i in range(1, base.size()):
		out.append(base[i])
	return out


## Resolves overlaps and self-crossings: outer loops come back counter-clockwise and holes clockwise.
static func normalize(polys: Array) -> Array:
	var b: PackedVector2Array = bridge(polys)
	if b.size() < 3:
		return []
	var res: Array = Geometry2D.merge_polygons(b, PackedVector2Array())
	if res.is_empty():
		return [b]
	return res


static func region_op(op: String, a: Array, b: Array) -> Array:
	var sa: PackedVector2Array = bridge(a)
	var sb: PackedVector2Array = bridge(b)
	match op:
		"union":
			if sa.size() < 3:
				return normalize(b)
			if sb.size() < 3:
				return normalize(a)
			return Geometry2D.merge_polygons(sa, sb)
		"intersect":
			if sa.size() < 3 or sb.size() < 3:
				return []
			return Geometry2D.intersect_polygons(sa, sb)
		"minus":
			if sa.size() < 3:
				return []
			if sb.size() < 3:
				return normalize(a)
			return Geometry2D.clip_polygons(sa, sb)
		"xor":
			if sa.size() < 3:
				return normalize(b)
			if sb.size() < 3:
				return normalize(a)
			return Geometry2D.exclude_polygons(sa, sb)
	return []


static func region_area(polys: Array) -> float:
	var total := 0.0
	for p in polys:
		var pp: PackedVector2Array = p
		if pp.size() < 3:
			continue
		var a: float = absf(signed_area(pp))
		total += -a if Geometry2D.is_polygon_clockwise(pp) else a
	return total


static func in_region(p: Vector2, polys: Array) -> bool:
	var inside := false
	for poly in polys:
		var pp: PackedVector2Array = poly
		if pp.size() >= 3 and Geometry2D.is_point_in_polygon(p, pp):
			inside = not inside
	return inside


static func region_bounds(polys: Array) -> Rect2:
	var have := false
	var r := Rect2()
	for p in polys:
		var pp: PackedVector2Array = p
		if pp.is_empty():
			continue
		var b: Rect2 = bounds_of(pp)
		r = b if not have else r.merge(b)
		have = true
	return r


static func region_offset(polys: Array, delta: float, join: String = "round") -> Array:
	var jt: int = Geometry2D.JOIN_ROUND
	if join == "miter":
		jt = Geometry2D.JOIN_MITER
	elif join == "bevel":
		return Geometry2D.offset_polygon(bridge(polys), delta, Geometry2D.JOIN_SQUARE)
	return Geometry2D.offset_polygon(bridge(polys), delta, jt)


# --- triangulation (with holes) -------------------------------------------------------------------

static func _segs_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	if a.is_equal_approx(c) or a.is_equal_approx(d) or b.is_equal_approx(c) or b.is_equal_approx(d):
		return false
	return Geometry2D.segment_intersects_segment(a, b, c, d) != null


static func _visible(m: Vector2, v: Vector2, outer: PackedVector2Array, hole: PackedVector2Array) -> bool:
	for loop in [outer, hole]:
		var lp: PackedVector2Array = loop
		var n: int = lp.size()
		for i in n:
			if _segs_cross(m, v, lp[i], lp[(i + 1) % n]):
				return false
	var mid: Vector2 = (m + v) * 0.5
	return Geometry2D.is_point_in_polygon(mid, outer) and not Geometry2D.is_point_in_polygon(mid, hole)


static func _merge_hole(outer: PackedVector2Array, hole_in: PackedVector2Array) -> PackedVector2Array:
	var hole := PackedVector2Array(hole_in)
	if (signed_area(hole) > 0.0) == (signed_area(outer) > 0.0):
		hole.reverse()
	var hi := 0
	for i in hole.size():
		if hole[i].x > hole[hi].x:
			hi = i
	var m: Vector2 = hole[hi]
	var order: Array = range(outer.size())
	order.sort_custom(func(a: int, b: int) -> bool: return outer[a].distance_squared_to(m) < outer[b].distance_squared_to(m))
	var pick: int = int(order[0])
	for oi in order:
		if _visible(m, outer[int(oi)], outer, hole):
			pick = int(oi)
			break
	var out := PackedVector2Array()
	for i in range(pick + 1):
		out.append(outer[i])
	var hn: int = hole.size()
	for k in range(hn + 1):
		out.append(hole[(hi + k) % hn])
	out.append(outer[pick])
	for i in range(pick + 1, outer.size()):
		out.append(outer[i])
	return out


static func _ear_clip(poly: PackedVector2Array) -> PackedInt32Array:
	## Slow fallback for the rare polygon Geometry2D refuses.
	var n: int = poly.size()
	var idx: Array = range(n)
	var ccw: bool = signed_area(poly) > 0.0
	var out := PackedInt32Array()
	var guard := 0
	while idx.size() > 3 and guard < n * n:
		guard += 1
		var clipped := false
		for k in idx.size():
			var ia: int = int(idx[(k + idx.size() - 1) % idx.size()])
			var ib: int = int(idx[k])
			var ic: int = int(idx[(k + 1) % idx.size()])
			var a: Vector2 = poly[ia]
			var b: Vector2 = poly[ib]
			var c: Vector2 = poly[ic]
			var cr: float = (b - a).cross(c - b)
			if (cr > 0.0) != ccw or absf(cr) < 0.000001:
				continue
			var ok := true
			for j in idx:
				var ij: int = int(j)
				if ij == ia or ij == ib or ij == ic:
					continue
				var q: Vector2 = poly[ij]
				if q.is_equal_approx(a) or q.is_equal_approx(b) or q.is_equal_approx(c):
					continue
				if _in_tri(q, a, b, c):
					ok = false
					break
			if ok:
				out.append_array(PackedInt32Array([ia, ib, ic]))
				idx.remove_at(k)
				clipped = true
				break
		if not clipped:
			out.append_array(PackedInt32Array([int(idx[0]), int(idx[1]), int(idx[2])]))
			idx.remove_at(1)
	if idx.size() == 3:
		out.append_array(PackedInt32Array([int(idx[0]), int(idx[1]), int(idx[2])]))
	return out


static func _in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1: float = (p - b).cross(a - b)
	var d2: float = (p - c).cross(b - c)
	var d3: float = (p - a).cross(c - a)
	var neg: bool = d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var pos: bool = d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (neg and pos)


## Triangles for a region. Returns {"pts": PackedVector2Array, "idx": PackedInt32Array}.
static func triangulate(polys: Array, clean: bool = true) -> Dictionary:
	var pts := PackedVector2Array()
	var idx := PackedInt32Array()
	var region: Array = normalize(polys) if clean else polys
	var outers: Array = []
	var holes: Array = []
	for p in region:
		var pp: PackedVector2Array = p
		if pp.size() < 3 or absf(signed_area(pp)) < 0.0001:
			continue
		if Geometry2D.is_polygon_clockwise(pp):
			holes.append(pp)
		else:
			outers.append(pp)
	var assigned: Array = []
	for i in outers.size():
		assigned.append([])
	for h in holes:
		var hp: PackedVector2Array = h
		var best := -1
		var best_area := INF
		for i in outers.size():
			var op: PackedVector2Array = outers[i]
			if Geometry2D.is_point_in_polygon(hp[0], op):
				var ar: float = absf(signed_area(op))
				if ar < best_area:
					best_area = ar
					best = i
		if best >= 0:
			(assigned[best] as Array).append(hp)
	for i in outers.size():
		var poly: PackedVector2Array = outers[i]
		var hs: Array = assigned[i]
		hs.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return bounds_of(a).end.x > bounds_of(b).end.x)
		for h in hs:
			poly = _merge_hole(poly, h)
		var tri: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
		if tri.is_empty():
			tri = _ear_clip(poly)
		var base: int = pts.size()
		pts.append_array(poly)
		for t in tri:
			idx.append(base + t)
	return {"pts": pts, "idx": idx}


# --- curve fitting (Schneider) --------------------------------------------------------------------------

static func fit_curve(points: PackedVector2Array, max_err: float) -> Array:
	## Fits cubic Beziers through a polyline. Returns anchors.
	var pts := PackedVector2Array()
	for p in points:
		if pts.is_empty() or pts[pts.size() - 1].distance_to(p) > 0.05:
			pts.append(p)
	var n: int = pts.size()
	if n < 2:
		return []
	var out: Array = []
	if n == 2:
		return [[pts[0].x, pts[0].y, 0.0, 0.0, 0.0, 0.0], [pts[1].x, pts[1].y, 0.0, 0.0, 0.0, 0.0]]
	var beziers: Array = []
	var t1: Vector2 = (pts[1] - pts[0]).normalized()
	var t2: Vector2 = (pts[n - 2] - pts[n - 1]).normalized()
	_fit_cubic(pts, 0, n - 1, t1, t2, max_err, beziers)
	for i in beziers.size():
		var b: Array = beziers[i]
		var p0: Vector2 = b[0]
		var c1: Vector2 = b[1]
		var c2: Vector2 = b[2]
		var p3: Vector2 = b[3]
		if i == 0:
			out.append([p0.x, p0.y, 0.0, 0.0, 0.0, 0.0])
		var last: Array = out[out.size() - 1]
		last[4] = c1.x - p0.x
		last[5] = c1.y - p0.y
		out.append([p3.x, p3.y, c2.x - p3.x, c2.y - p3.y, 0.0, 0.0])
	return out


static func _fit_cubic(d: PackedVector2Array, first: int, last: int, t1: Vector2, t2: Vector2, err: float, out: Array) -> void:
	var npts: int = last - first + 1
	if npts == 2:
		var dist: float = d[first].distance_to(d[last]) / 3.0
		out.append([d[first], d[first] + t1 * dist, d[last] + t2 * dist, d[last]])
		return
	var u: PackedFloat32Array = _chord_params(d, first, last)
	var bez: Array = _gen_bezier(d, first, last, u, t1, t2)
	var res: Array = _max_error(d, first, last, bez, u)
	var max_e: float = res[0]
	var split: int = res[1]
	if max_e < err:
		out.append(bez)
		return
	if max_e < err * 4.0:
		for _i in 4:
			var up: PackedFloat32Array = _reparam(d, first, last, u, bez)
			bez = _gen_bezier(d, first, last, up, t1, t2)
			res = _max_error(d, first, last, bez, up)
			max_e = res[0]
			split = res[1]
			if max_e < err:
				out.append(bez)
				return
			u = up
	split = clampi(split, first + 1, last - 1)
	var tc: Vector2 = (d[split - 1] - d[split + 1]).normalized()
	_fit_cubic(d, first, split, t1, tc, err, out)
	_fit_cubic(d, split, last, -tc, t2, err, out)


static func _chord_params(d: PackedVector2Array, first: int, last: int) -> PackedFloat32Array:
	var u := PackedFloat32Array()
	u.resize(last - first + 1)
	u[0] = 0.0
	for i in range(first + 1, last + 1):
		u[i - first] = u[i - first - 1] + d[i].distance_to(d[i - 1])
	var total: float = u[last - first]
	for i in range(1, last - first + 1):
		u[i] = u[i] / total if total > 0.0 else float(i) / float(last - first)
	return u


static func _gen_bezier(d: PackedVector2Array, first: int, last: int, u: PackedFloat32Array, t1: Vector2, t2: Vector2) -> Array:
	var n: int = last - first + 1
	var c00 := 0.0
	var c01 := 0.0
	var c11 := 0.0
	var x0 := 0.0
	var x1 := 0.0
	var p0: Vector2 = d[first]
	var p3: Vector2 = d[last]
	for i in n:
		var t: float = u[i]
		var s: float = 1.0 - t
		var b0: float = s * s * s
		var b1: float = 3.0 * t * s * s
		var b2: float = 3.0 * t * t * s
		var b3: float = t * t * t
		var a1: Vector2 = t1 * b1
		var a2: Vector2 = t2 * b2
		c00 += a1.dot(a1)
		c01 += a1.dot(a2)
		c11 += a2.dot(a2)
		var tmp: Vector2 = d[first + i] - (p0 * (b0 + b1) + p3 * (b2 + b3))
		x0 += a1.dot(tmp)
		x1 += a2.dot(tmp)
	var det: float = c00 * c11 - c01 * c01
	var al := 0.0
	var ar := 0.0
	if absf(det) > 1e-12:
		al = (x0 * c11 - x1 * c01) / det
		ar = (c00 * x1 - c01 * x0) / det
	var seg: float = p0.distance_to(p3)
	var eps: float = 1e-6 * seg
	if absf(det) <= 1e-12 or al < eps or ar < eps:
		al = seg / 3.0
		ar = seg / 3.0
	return [p0, p0 + t1 * al, p3 + t2 * ar, p3]


static func _max_error(d: PackedVector2Array, first: int, last: int, bez: Array, u: PackedFloat32Array) -> Array:
	var split: int = (last - first + 1) / 2 + first
	var worst := 0.0
	for i in range(first + 1, last):
		var p: Vector2 = bez_pt(bez[0], bez[1], bez[2], bez[3], u[i - first])
		var dist: float = p.distance_squared_to(d[i])
		if dist >= worst:
			worst = dist
			split = i
	return [sqrt(worst), split]


static func _reparam(d: PackedVector2Array, first: int, last: int, u: PackedFloat32Array, bez: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(u.size())
	for i in u.size():
		out[i] = _newton(bez, d[first + i], u[i])
	return out


static func _newton(bez: Array, p: Vector2, u: float) -> float:
	var q: Vector2 = bez_pt(bez[0], bez[1], bez[2], bez[3], u)
	var q1: Array = [(bez[1] - bez[0]) * 3.0, (bez[2] - bez[1]) * 3.0, (bez[3] - bez[2]) * 3.0]
	var q2: Array = [((q1[1] as Vector2) - (q1[0] as Vector2)) * 2.0, ((q1[2] as Vector2) - (q1[1] as Vector2)) * 2.0]
	var s: float = 1.0 - u
	var d1: Vector2 = (q1[0] as Vector2) * (s * s) + (q1[1] as Vector2) * (2.0 * s * u) + (q1[2] as Vector2) * (u * u)
	var d2: Vector2 = (q2[0] as Vector2) * s + (q2[1] as Vector2) * u
	var num: float = (q - p).dot(d1)
	var den: float = d1.dot(d1) + (q - p).dot(d2)
	if absf(den) < 1e-9:
		return u
	return clampf(u - num / den, 0.0, 1.0)


## Turns a polyline into smooth anchors, keeping sharp corners (used by Pencil, Paintbrush, Simplify).
static func smooth_polyline(poly: PackedVector2Array, closed: bool, tolerance: float, corner_deg: float = 55.0) -> Dictionary:
	var pts := PackedVector2Array(poly)
	var n: int = pts.size()
	if n < 3:
		return sub_from_poly(pts, closed)
	if closed:
		pts.append(pts[0])
		n += 1
	var cuts: Array = [0]
	var look: int = 2
	for i in range(1, n - 1):
		var a: Vector2 = pts[maxi(0, i - look)]
		var b: Vector2 = pts[i]
		var c: Vector2 = pts[mini(n - 1, i + look)]
		var v1: Vector2 = b - a
		var v2: Vector2 = c - b
		if v1.length() > 0.001 and v2.length() > 0.001 and rad_to_deg(absf(v1.angle_to(v2))) > corner_deg:
			if i - int(cuts[cuts.size() - 1]) > look:
				cuts.append(i)
	cuts.append(n - 1)
	var anchors: Array = []
	for k in range(cuts.size() - 1):
		var piece := PackedVector2Array()
		for i in range(int(cuts[k]), int(cuts[k + 1]) + 1):
			piece.append(pts[i])
		var fit: Array = fit_curve(piece, tolerance)
		if fit.is_empty():
			continue
		if not anchors.is_empty():
			var prev: Array = anchors[anchors.size() - 1]
			prev[4] = (fit[0] as Array)[4]
			prev[5] = (fit[0] as Array)[5]
			fit.remove_at(0)
		anchors.append_array(fit)
	var sub := {"closed": closed, "pts": anchors}
	if closed and anchors.size() > 2:
		var first: Array = anchors[0]
		var lastp: Array = anchors[anchors.size() - 1]
		if Vector2(first[0], first[1]).distance_to(Vector2(lastp[0], lastp[1])) < 0.5:
			first[2] = lastp[2]
			first[3] = lastp[3]
			anchors.remove_at(anchors.size() - 1)
	return sub


# --- projective maps -------------------------------------------------------------------------------------

## Map from the unit square to a quad (TL, TR, BR, BL). Returns [a,b,c,d,e,f,g,h].
static func proj_from_quad(q: Array) -> Array:
	var p0: Vector2 = q[0]
	var p1: Vector2 = q[1]
	var p2: Vector2 = q[2]
	var p3: Vector2 = q[3]
	var dx1: float = p1.x - p2.x
	var dx2: float = p3.x - p2.x
	var dx3: float = p0.x - p1.x + p2.x - p3.x
	var dy1: float = p1.y - p2.y
	var dy2: float = p3.y - p2.y
	var dy3: float = p0.y - p1.y + p2.y - p3.y
	var g := 0.0
	var h := 0.0
	if absf(dx3) > 1e-9 or absf(dy3) > 1e-9:
		var den: float = dx1 * dy2 - dy1 * dx2
		if absf(den) > 1e-12:
			g = (dx3 * dy2 - dy3 * dx2) / den
			h = (dx1 * dy3 - dy1 * dx3) / den
	return [p1.x - p0.x + g * p1.x, p3.x - p0.x + h * p3.x, p0.x, p1.y - p0.y + g * p1.y, p3.y - p0.y + h * p3.y, p0.y, g, h]


static func proj_apply(m: Array, u: float, v: float) -> Vector2:
	var w: float = float(m[6]) * u + float(m[7]) * v + 1.0
	if absf(w) < 1e-9:
		w = 1e-9
	return Vector2((float(m[0]) * u + float(m[1]) * v + float(m[2])) / w, (float(m[3]) * u + float(m[4]) * v + float(m[5])) / w)


static func proj_invert(m: Array) -> Basis:
	var b := Basis(Vector3(m[0], m[3], m[6]), Vector3(m[1], m[4], m[7]), Vector3(m[2], m[5], 1.0))
	return b.inverse()


static func proj_apply_inv(inv: Basis, p: Vector2) -> Vector2:
	var r: Vector3 = inv * Vector3(p.x, p.y, 1.0)
	if absf(r.z) < 1e-9:
		return Vector2.ZERO
	return Vector2(r.x / r.z, r.y / r.z)


static func line_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	## Intersection of the infinite lines a-b and c-d (a parallel pair returns a).
	var r: Vector2 = b - a
	var s: Vector2 = d - c
	var den: float = r.cross(s)
	if absf(den) < 1e-9:
		return a
	var t: float = (c - a).cross(s) / den
	return a + r * t


# --- warps (envelope distort) ---------------------------------------------------------------------------------

const WARP_STYLES: Array[String] = ["arc", "arc_lower", "arc_upper", "bulge", "flag", "wave", "rise", "fisheye", "squeeze", "twist"]
const WARP_NAMES := {
	"arc": "Arc", "arc_lower": "Arc Lower", "arc_upper": "Arc Upper", "bulge": "Bulge", "flag": "Flag",
	"wave": "Wave", "rise": "Rise", "fisheye": "Fisheye", "squeeze": "Squeeze", "twist": "Twist",
}


## x and y are -1..1 across the object's box. Returns the displaced point in the same space.
static func warp_point(style: String, bend: float, hd: float, vd: float, x: float, y: float) -> Vector2:
	var b: float = bend / 100.0
	var nx: float = x
	var ny: float = y
	match style:
		"arc":
			ny = y - b * (1.0 - x * x) * 0.9
		"arc_lower":
			ny = y - b * (1.0 - x * x) * 0.9 * (y + 1.0) * 0.5
		"arc_upper":
			ny = y - b * (1.0 - x * x) * 0.9 * (1.0 - y) * 0.5
		"bulge":
			nx = x * (1.0 + b * 0.55 * (1.0 - y * y))
			ny = y * (1.0 + b * 0.55 * (1.0 - x * x))
		"flag":
			ny = y + b * 0.45 * sin(x * PI)
		"wave":
			ny = y + b * 0.4 * sin(x * TAU * 0.75)
		"rise":
			ny = y - b * 0.45 * (x + 1.0) * 0.5
		"fisheye":
			var r: float = sqrt(x * x + y * y)
			var s: float = 1.0 + b * 0.7 * maxf(0.0, 1.0 - r * r * 0.5)
			nx = x * s
			ny = y * s
		"squeeze":
			nx = x * (1.0 - b * 0.6 * (1.0 - y * y))
			ny = y * (1.0 + b * 0.25 * (1.0 - x * x))
		"twist":
			var rr: float = clampf(sqrt(x * x + y * y), 0.0, 1.5)
			var ang: float = b * 1.4 * (1.0 - rr * 0.66)
			nx = x * cos(ang) - y * sin(ang)
			ny = x * sin(ang) + y * cos(ang)
	nx += hd / 100.0 * 0.5 * y
	ny += vd / 100.0 * 0.5 * x
	return Vector2(nx, ny)


static func catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## Smooth surface through a rows x cols grid of displacement vectors. u and v are 0..1.
static func grid_displace(disp: Array, rows: int, cols: int, u: float, v: float) -> Vector2:
	var fu: float = clampf(u, 0.0, 1.0) * float(cols - 1)
	var fv: float = clampf(v, 0.0, 1.0) * float(rows - 1)
	var ci: int = mini(int(fu), cols - 2)
	var ri: int = mini(int(fv), rows - 2)
	var tu: float = fu - float(ci)
	var tv: float = fv - float(ri)
	var rowv: Array = []
	for rr in range(ri - 1, ri + 3):
		var r: int = clampi(rr, 0, rows - 1)
		var pts: Array = []
		for cc in range(ci - 1, ci + 3):
			var c: int = clampi(cc, 0, cols - 1)
			pts.append(disp[r * cols + c])
		rowv.append(catmull(pts[0], pts[1], pts[2], pts[3], tu))
	return catmull(rowv[0], rowv[1], rowv[2], rowv[3], tv)


# --- colour ramps ----------------------------------------------------------------------------------------------

static func ramp_color(stops: Array, t: float) -> Color:
	## stops: [[offset, "#rrggbbaa"], ...] sorted by offset.
	if stops.is_empty():
		return Color.BLACK
	if t <= float(stops[0][0]):
		return col(stops[0][1])
	for i in range(1, stops.size()):
		var o0: float = float(stops[i - 1][0])
		var o1: float = float(stops[i][0])
		if t <= o1:
			var f: float = 0.0 if o1 - o0 < 0.00001 else (t - o0) / (o1 - o0)
			return col(stops[i - 1][1]).lerp(col(stops[i][1]), f)
	return col(stops[stops.size() - 1][1])
