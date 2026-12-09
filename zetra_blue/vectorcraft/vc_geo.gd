@tool
extends RefCounted
## VectorCraft geometry pipeline. Turns a node into "leaves": flat, drawable pieces with their final
## outlines, after groups, repeats, blends and geometric effects (warp, envelope, zig zag, round
## corners, perspective) have been applied. The renderer, hit tests, bounds, Pathfinder and the SVG
## export all read leaves, so they always agree with what is on screen.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")

static var font_main: Font = null
static var font_code: Font = null
static var _cache := {}
static var _glyph_cache := {}

const GEOM_FX: Array[String] = ["warp", "envmesh", "zigzag", "roundc", "persp"]


# --- fonts and text ------------------------------------------------------------------------------------

static func _font_for(node: Dictionary) -> Font:
	var base: Font = null
	if String(node.get("font", "default")) == "mono" and font_code != null:
		base = font_code
	elif font_main != null:
		base = font_main
	else:
		base = ThemeDB.fallback_font
	var bold: bool = bool(node.get("bold", false))
	var italic: bool = bool(node.get("italic", false))
	if not bold and not italic:
		return base
	var fv := FontVariation.new()
	fv.base_font = base
	if bold:
		fv.variation_embolden = 0.6
	if italic:
		fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.22, 1), Vector2.ZERO)
	return fv


static func _contours_to_subs(points: PackedVector3Array, ends: PackedInt32Array, offset: Vector2, scale: float) -> Array:
	var subs: Array = []
	var start := 0
	for e in ends:
		var seq: Array = []
		for i in range(start, int(e) + 1):
			var p: Vector3 = points[i]
			seq.append([Vector2(p.x * scale, p.y * scale) + offset, int(p.z)])
		start = int(e) + 1
		if seq.size() < 2:
			continue
		# rotate so the first point is on-curve (or make one)
		var first_on := -1
		for i in seq.size():
			if int(seq[i][1]) == 0:
				first_on = i
				break
		if first_on < 0:
			var mid: Vector2 = ((seq[0][0] as Vector2) + (seq[seq.size() - 1][0] as Vector2)) * 0.5
			seq.push_front([mid, 0])
			first_on = 0
		seq = seq.slice(first_on) + seq.slice(0, first_on)
		var anchors: Array = []
		var cur: Vector2 = seq[0][0]
		anchors.append([cur.x, cur.y, 0.0, 0.0, 0.0, 0.0])
		var offs: Array = []
		var n: int = seq.size()
		for i in range(1, n + 1):
			var pt: Array = seq[i % n]
			if int(pt[1]) == 0:
				var closing: bool = i == n
				_emit_segment(anchors, offs, cur, pt[0], closing)
				offs = []
				cur = pt[0]
			else:
				offs.append(pt)
		subs.append({"closed": true, "pts": anchors})
	return subs


static func _emit_segment(anchors: Array, offs: Array, p0: Vector2, p3: Vector2, closing: bool) -> void:
	var segs: Array = []   # each [p0, c1, c2, p3]
	if offs.is_empty():
		segs.append([p0, p0, p3, p3])
	elif int((offs[0] as Array)[1]) == 2 and offs.size() >= 2:
		segs.append([p0, offs[0][0], offs[1][0], p3])
	else:
		var cur: Vector2 = p0
		for j in offs.size():
			var q: Vector2 = (offs[j] as Array)[0]
			var end: Vector2 = p3 if j == offs.size() - 1 else (q + (offs[j + 1] as Array)[0]) * 0.5
			segs.append([cur, cur + (q - cur) * (2.0 / 3.0), end + (q - end) * (2.0 / 3.0), end])
			cur = end
	for si in segs.size():
		var s: Array = segs[si]
		var a0: Vector2 = s[0]
		var c1: Vector2 = s[1]
		var c2: Vector2 = s[2]
		var a3: Vector2 = s[3]
		var last: Array = anchors[anchors.size() - 1]
		var straight: bool = c1 == a0 and c2 == a3
		if not straight:
			last[4] = c1.x - a0.x
			last[5] = c1.y - a0.y
		var is_end: bool = closing and si == segs.size() - 1
		if is_end:
			if not straight:
				var first: Array = anchors[0]
				first[2] = c2.x - a3.x
				first[3] = c2.y - a3.y
		else:
			anchors.append([a3.x, a3.y, 0.0 if straight else c2.x - a3.x, 0.0 if straight else c2.y - a3.y, 0.0, 0.0])


## Outline paths for a text node (anchored at its baseline origin).
static func text_subs(node: Dictionary) -> Array:
	var text: String = String(node.get("text", ""))
	var size: float = maxf(1.0, float(node.get("size", 24.0)))
	var key: int = hash([text, size, node.get("font", ""), node.get("bold", false), node.get("italic", false), node.get("align", "left"), node.get("ang", 0.0)])
	if _glyph_cache.has(key):
		var cached: Array = _glyph_cache[key]
		return _place_text(cached, node)
	var font: Font = _font_for(node)
	var ts: TextServer = TextServerManager.get_primary_interface()
	var subs: Array = []
	if font == null or ts == null:
		return subs
	var lines: PackedStringArray = text.split("\n")
	var lh: float = font.get_height(int(size)) * 1.05
	var render_size: int = int(maxf(8.0, size * 2.0))   # shape at 2x for crisper curves, scaled back
	var k: float = size / float(render_size)
	for li in lines.size():
		var line: String = lines[li]
		if line.strip_edges() == "":
			continue
		var sh: RID = ts.create_shaped_text()
		ts.shaped_text_add_string(sh, line, font.get_rids(), render_size, {}, "")
		ts.shaped_text_shape(sh)
		var width: float = ts.shaped_text_get_width(sh) * k
		var x0 := 0.0
		match String(node.get("align", "left")):
			"center":
				x0 = -width * 0.5
			"right":
				x0 = -width
		var pen := Vector2(x0, lh * li)
		for g in ts.shaped_text_get_glyphs(sh):
			var gd: Dictionary = g
			var reps: int = maxi(1, int(gd.get("repeat", 1)))
			var frid: RID = gd.get("font_rid", RID())
			var gi: int = int(gd.get("index", 0))
			for r in reps:
				if frid.is_valid() and gi != 0:
					var cont: Dictionary = ts.font_get_glyph_contours(frid, int(gd.get("font_size", render_size)), gi)
					var pts: PackedVector3Array = cont.get("points", PackedVector3Array())
					var ends: PackedInt32Array = cont.get("contours", PackedInt32Array())
					if not pts.is_empty():
						var goff: Vector2 = pen + Vector2(float(gd.get("x_off", 0.0)) * k, float(gd.get("y_off", 0.0)) * k)
						subs.append_array(_contours_to_subs(pts, ends, goff, k))
				pen.x += float(gd.get("advance", 0.0)) * k
		ts.free_rid(sh)
	_glyph_cache[key] = subs
	if _glyph_cache.size() > 400:
		_glyph_cache.clear()
	return _place_text(subs, node)


static func _place_text(subs: Array, node: Dictionary) -> Array:
	var xf := Transform2D(deg_to_rad(float(node.get("ang", 0.0))), Vector2(float(node.get("x", 0.0)), float(node.get("y", 0.0))))
	var out: Array = []
	for s in subs:
		out.append(M.xform_sub(s, xf))
	return out


# --- raw outlines ------------------------------------------------------------------------------------

## The sub-paths of a leaf node (anchors) before any effect.
static func node_subs(node: Dictionary) -> Array:
	match String(node.get("type", "")):
		"path":
			return node.get("subs", [])
		"rect":
			return [M.sub_rect(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"]), float(node.get("r", 0.0)))]
		"ellipse":
			return [M.sub_ellipse(float(node["cx"]), float(node["cy"]), float(node["rx"]), float(node["ry"]))]
		"text":
			return text_subs(node)
		"image":
			return [M.sub_rect(float(node["x"]), float(node["y"]), float(node["w"]), float(node["h"]))]
	return []


static func raw_outlines(node: Dictionary) -> Array:
	var outs: Array = []
	for s in node_subs(node):
		var poly: PackedVector2Array = M.flatten_sub(s)
		if poly.size() >= 2:
			outs.append({"poly": poly, "closed": bool(s.get("closed", false))})
	return outs


# --- effect chain ----------------------------------------------------------------------------------------

static func persp_planes(p: Dictionary) -> Dictionary:
	if p.is_empty():
		return {}
	var cx: float = float(p.get("cx", 400.0))
	var gy: float = float(p.get("gy", 520.0))
	var hy: float = float(p.get("hy", 280.0))
	var vpl := Vector2(float(p.get("vpl", 40.0)), hy)
	var vpr := Vector2(float(p.get("vpr", 760.0)), hy)
	var h: float = float(p.get("h", 300.0))
	var g := Vector2(cx, gy)
	var t := Vector2(cx, gy - h)
	var fl: Vector2 = g + (vpl - g) * float(p.get("sl", 0.55))
	var fr: Vector2 = g + (vpr - g) * float(p.get("sr", 0.55))
	var tl: Vector2 = M.line_intersect(t, vpl, fl, fl + Vector2(0, -1))
	var tr: Vector2 = M.line_intersect(t, vpr, fr, fr + Vector2(0, -1))
	var back: Vector2 = M.line_intersect(fl, vpr, fr, vpl)
	var kl: float = float(p.get("kl", 1.2))
	var kr: float = float(p.get("kr", 1.2))
	var planes := {}
	var ql: Array = [tl, t, g, fl]
	var qr: Array = [t, tr, fr, g]
	var qf: Array = [back, fr, g, fl]
	planes["left"] = {"quad": ql, "m": M.proj_from_quad(ql), "w": h * kl, "h": h}
	planes["right"] = {"quad": qr, "m": M.proj_from_quad(qr), "w": h * kr, "h": h}
	planes["floor"] = {"quad": qf, "m": M.proj_from_quad(qf), "w": h * kr, "h": h * kl}
	return planes


static func _entry_for(fx: Dictionary, raw_box: Rect2, dctx: Dictionary) -> Dictionary:
	var t: String = String(fx.get("type", ""))
	match t:
		"warp", "zigzag", "roundc":
			return {"t": t, "fx": fx, "box": raw_box}
		"envmesh":
			var b: Array = fx.get("box", [0, 0, 1, 1])
			return {"t": t, "fx": fx, "box": Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))}
		"persp":
			var planes: Dictionary = persp_planes(dctx.get("persp", {}))
			var pl: Dictionary = planes.get(String(fx.get("plane", "left")), {})
			if pl.is_empty():
				return {}
			return {"t": "persp", "m": pl["m"], "w": float(pl["w"]), "h": float(pl["h"])}
	return {}


static func fx_entries(node: Dictionary, raw_box: Rect2, dctx: Dictionary) -> Array:
	## outermost first
	var res: Array = []
	var list: Array = node.get("fx", [])
	for i in range(list.size() - 1, -1, -1):
		var f: Dictionary = list[i]
		if String(f.get("type", "")) in GEOM_FX:
			var e: Dictionary = _entry_for(f, raw_box, dctx)
			if not e.is_empty():
				res.append(e)
	return res


static func apply_chain(outs: Array, chain: Array) -> Array:
	var cur: Array = outs
	for i in range(chain.size() - 1, -1, -1):
		var e: Dictionary = chain[i]
		var next: Array = []
		for o in cur:
			var poly: PackedVector2Array = o["poly"]
			var closed: bool = bool(o["closed"])
			next.append({"poly": _apply_entry(e, poly, closed), "closed": closed})
		cur = next
	return cur


static func map_points(poly: PackedVector2Array, chain: Array) -> PackedVector2Array:
	var cur := PackedVector2Array(poly)
	for i in range(chain.size() - 1, -1, -1):
		cur = _apply_entry(chain[i], cur, false)
	return cur


static func _apply_entry(e: Dictionary, poly: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	match String(e["t"]):
		"xf":
			var xf: Transform2D = e["xf"]
			for p in poly:
				out.append(xf * p)
		"warp":
			var box: Rect2 = e["box"]
			var fx: Dictionary = e["fx"]
			if box.size.x < 0.001 or box.size.y < 0.001:
				return poly
			var dens: PackedVector2Array = M.densify(poly, closed, clampf(minf(box.size.x, box.size.y) / 18.0, 3.0, 12.0))
			var vert: bool = bool(fx.get("vertical", false))
			var style: String = String(fx.get("style", "arc"))
			var bend: float = float(fx.get("bend", 50.0))
			var hd: float = float(fx.get("hd", 0.0))
			var vd: float = float(fx.get("vd", 0.0))
			var c: Vector2 = box.get_center()
			var half: Vector2 = box.size * 0.5
			for p in dens:
				var nx: float = (p.x - c.x) / half.x
				var ny: float = (p.y - c.y) / half.y
				var r: Vector2
				if vert:
					var q: Vector2 = M.warp_point(style, bend, vd, hd, ny, nx)
					r = Vector2(q.y, q.x)
				else:
					r = M.warp_point(style, bend, hd, vd, nx, ny)
				out.append(c + r * half)
		"envmesh":
			var box2: Rect2 = e["box"]
			var fx2: Dictionary = e["fx"]
			if box2.size.x < 0.001 or box2.size.y < 0.001:
				return poly
			var rows: int = int(fx2.get("rows", 3))
			var cols: int = int(fx2.get("cols", 3))
			var disp: Array = []
			for d in fx2.get("disp", []):
				disp.append(Vector2(float(d[0]), float(d[1])))
			if disp.size() != rows * cols:
				return poly
			var dens2: PackedVector2Array = M.densify(poly, closed, clampf(minf(box2.size.x, box2.size.y) / 20.0, 3.0, 10.0))
			for p in dens2:
				var u: float = (p.x - box2.position.x) / box2.size.x
				var v: float = (p.y - box2.position.y) / box2.size.y
				out.append(p + M.grid_displace(disp, rows, cols, u, v))
		"zigzag":
			return _zigzag(poly, closed, e["fx"])
		"roundc":
			return _round_corners(poly, closed, float((e["fx"] as Dictionary).get("r", 10.0)))
		"persp":
			var m: Array = e["m"]
			var w: float = maxf(0.001, float(e["w"]))
			var h: float = maxf(0.001, float(e["h"]))
			for p in poly:
				out.append(M.proj_apply(m, p.x / w, p.y / h))
		_:
			return poly
	return out


static func _zigzag(poly: PackedVector2Array, closed: bool, fx: Dictionary) -> PackedVector2Array:
	var amp: float = float(fx.get("size", 6.0))
	var ridges: int = maxi(1, int(fx.get("ridges", 6)))
	var smooth: bool = bool(fx.get("smooth", false))
	var total: float = M.poly_length(poly, closed)
	if total < 0.5 or poly.size() < 2:
		return poly
	var wave: float = float(fx.get("len", 0.0))
	if wave <= 0.0:
		wave = total / float(maxi(1, ridges * 2) * 1.0) * 2.0 / 2.0
	var step: float = wave * (0.1 if smooth else 0.5)
	var dens: PackedVector2Array = M.densify(poly, closed, maxf(1.0, step))
	var out := PackedVector2Array()
	var acc := 0.0
	var n: int = dens.size()
	for i in n:
		var p: Vector2 = dens[i]
		var prev: Vector2 = dens[maxi(0, i - 1)] if (i > 0 or not closed) else dens[n - 1]
		var nxt: Vector2 = dens[mini(n - 1, i + 1)] if (i < n - 1 or not closed) else dens[0]
		var tan: Vector2 = (nxt - prev).normalized()
		var nor := Vector2(-tan.y, tan.x)
		if i > 0:
			acc += dens[i - 1].distance_to(p)
		var ph: float = acc / wave
		var s: float
		if smooth:
			s = sin(ph * TAU)
		else:
			s = 1.0 - 4.0 * absf(fposmod(ph + 0.25, 1.0) - 0.5) + 0.0
			s = clampf(s, -1.0, 1.0)
		out.append(p + nor * s * amp)
	return out


static func _round_corners(poly: PackedVector2Array, closed: bool, r: float) -> PackedVector2Array:
	var n: int = poly.size()
	if n < 3 or r <= 0.01:
		return poly
	var out := PackedVector2Array()
	for i in n:
		if not closed and (i == 0 or i == n - 1):
			out.append(poly[i])
			continue
		var p: Vector2 = poly[i]
		var a: Vector2 = poly[(i + n - 1) % n]
		var b: Vector2 = poly[(i + 1) % n]
		var va: Vector2 = a - p
		var vb: Vector2 = b - p
		var la: float = va.length()
		var lb: float = vb.length()
		if la < 0.001 or lb < 0.001:
			out.append(p)
			continue
		var ang: float = va.angle_to(vb)
		var turn: float = PI - absf(ang)
		if turn < deg_to_rad(12.0):
			out.append(p)
			continue
		var half: float = absf(ang) * 0.5
		var tl: float = minf(r / tan(half), minf(la, lb) * 0.5)
		var p1: Vector2 = p + va / la * tl
		var p2: Vector2 = p + vb / lb * tl
		for k in range(0, 7):
			var t: float = float(k) / 6.0
			out.append(p1 * ((1.0 - t) * (1.0 - t)) + p * (2.0 * t * (1.0 - t)) + p2 * (t * t))
	return out


# --- repeat and group helpers -----------------------------------------------------------------------

static func rep_instances(node: Dictionary) -> Array:
	var rep: Dictionary = node.get("rep", {})
	if rep.is_empty():
		return [Transform2D.IDENTITY]
	var out: Array = []
	var c := Vector2(float(rep.get("cx", 0.0)), float(rep.get("cy", 0.0)))
	match String(rep.get("mode", "radial")):
		"radial":
			var n: int = maxi(1, int(rep.get("n", 8)))
			var o := Vector2(float(rep.get("ox", c.x)), float(rep.get("oy", c.y)))
			for k in n:
				var a: float = TAU * float(k) / float(n)
				var rot := Transform2D(a, Vector2.ZERO)
				if bool(rep.get("rot", true)):
					out.append(Transform2D(0.0, c) * rot * Transform2D(0.0, -c))
				else:
					var moved: Vector2 = c + rot.basis_xform(o - c)
					out.append(Transform2D(0.0, moved - o))
		"grid":
			var cols: int = maxi(1, int(rep.get("cols", 3)))
			var rows: int = maxi(1, int(rep.get("rows", 3)))
			var d := Vector2(float(rep.get("dx", 40.0)), float(rep.get("dy", 40.0)))
			for j in rows:
				for i in cols:
					out.append(Transform2D(0.0, Vector2(d.x * i, d.y * j)))
		"mirror":
			out.append(Transform2D.IDENTITY)
			out.append(Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * c.x, 0.0)))
			if bool(rep.get("both", false)):
				out.append(Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2(0.0, 2.0 * c.y)))
				out.append(Transform2D(Vector2(-1, 0), Vector2(0, -1), Vector2(2.0 * c.x, 2.0 * c.y)))
		_:
			out.append(Transform2D.IDENTITY)
	return out


# --- leaves ---------------------------------------------------------------------------------------------------

static func leaves_of(node: Dictionary, dctx: Dictionary) -> Array:
	## Cached by the node's content. dctx: {"units": String, "persp": Dictionary}.
	var key: int = D.nid(node)
	var h: int = hash([node.hash(), dctx.get("units", "pt"), (dctx.get("persp", {}) as Dictionary).hash()])
	var c: Variant = _cache.get(key)
	if c != null and int((c as Dictionary)["h"]) == h:
		return (c as Dictionary)["leaves"]
	var leaves: Array = []
	_visit(node, [], {"alpha": 1.0, "clip": null, "raw": false, "shadows": []}, [], leaves, dctx)
	_cache[key] = {"h": h, "leaves": leaves}
	return leaves


static func leaves_raw(node: Dictionary, dctx: Dictionary) -> Array:
	var leaves: Array = []
	_visit(node, [], {"alpha": 1.0, "clip": null, "raw": true, "shadows": []}, [], leaves, dctx)
	return leaves


static func prune_cache(live: Dictionary) -> void:
	for k in _cache.keys():
		if not live.has(k):
			_cache.erase(k)


static func clear_cache() -> void:
	_cache.clear()


static func raw_bounds(node: Dictionary, dctx: Dictionary) -> Rect2:
	var have := false
	var r := Rect2()
	for leaf in leaves_raw(node, dctx):
		var b: Rect2 = leaf_bounds(leaf, false)
		if b.size == Vector2.ZERO and b.position == Vector2.ZERO:
			continue
		r = b if not have else r.merge(b)
		have = true
	return r


static func leaf_bounds(leaf: Dictionary, with_stroke: bool) -> Rect2:
	var kind: String = String(leaf["kind"])
	if kind != "shape":
		return leaf.get("bounds", Rect2())
	var have := false
	var r := Rect2()
	for o in leaf["outs"]:
		var b: Rect2 = M.bounds_of(o["poly"])
		r = b if not have else r.merge(b)
		have = true
	if with_stroke and have and String((leaf["stroke"] as Dictionary).get("k", "none")) != "none":
		r = r.grow(float((leaf["stroke"] as Dictionary).get("w", 1.0)) * 0.5)
	return r


static func node_bounds(node: Dictionary, dctx: Dictionary, with_stroke: bool = false) -> Rect2:
	var have := false
	var r := Rect2()
	for leaf in leaves_of(node, dctx):
		if bool(leaf.get("shadow", false)):
			continue
		var b: Rect2 = leaf_bounds(leaf, with_stroke)
		r = b if not have else r.merge(b)
		have = true
	return r


static func _style_leaf(node: Dictionary, outs: Array, ctx: Dictionary, path: Array) -> Dictionary:
	return {"kind": "shape", "node": node, "outs": outs, "fill": node.get("fill", D.no_fill()), "stroke": node.get("stroke", D.stroke_def(null)),
		"alpha": float(ctx["alpha"]), "clip": ctx["clip"], "path": path, "id": D.nid(node)}


static func _visit(node: Dictionary, chain: Array, ctx: Dictionary, path: Array, out: Array, dctx: Dictionary) -> void:
	if not bool(node.get("vis", true)):
		return
	var t: String = String(node.get("type", ""))
	var alpha: float = float(ctx["alpha"]) * float(node.get("op", 1.0))
	var cx: Dictionary = ctx.duplicate()
	cx["alpha"] = alpha
	var path2: Array = path + [D.nid(node)]
	var raw: bool = bool(ctx.get("raw", false))
	match t:
		"group":
			var kids: Array = node.get("kids", [])
			var gchain: Array = chain
			if not raw:
				var rb: Rect2 = raw_bounds_cached(node, dctx)
				gchain = chain + fx_entries(node, rb, dctx)
				var shadow: Dictionary = D.fx_of(node, "shadow")
				if not shadow.is_empty():
					var sh: Array = (ctx["shadows"] as Array).duplicate()
					sh.append(shadow)
					cx["shadows"] = sh
			var draw_kids: Array = kids
			if bool(node.get("clip", false)) and kids.size() >= 2:
				draw_kids = kids.slice(0, kids.size() - 1)
				var mask: Dictionary = kids[kids.size() - 1]
				var temp: Array = []
				var mctx: Dictionary = {"alpha": 1.0, "clip": null, "raw": raw, "shadows": []}
				_visit(mask, gchain, mctx, path2, temp, dctx)
				var polys: Array = []
				for lf in temp:
					if String(lf["kind"]) == "shape":
						for o in lf["outs"]:
							if bool(o["closed"]):
								polys.append(o["poly"])
				var region: Array = M.normalize(polys)
				if ctx["clip"] != null:
					region = M.region_op("intersect", ctx["clip"], region)
				cx["clip"] = region
			var insts: Array = [Transform2D.IDENTITY] if raw else rep_instances(node)
			for xf in insts:
				var ichain: Array = gchain
				if xf != Transform2D.IDENTITY:
					ichain = gchain + [{"t": "xf", "xf": xf}]
				for k in draw_kids:
					_visit(k, ichain, cx, path2, out, dctx)
		"blend":
			_visit_blend(node, chain, cx, path2, out, dctx)
		"path", "rect", "ellipse", "text":
			var outs: Array = raw_outlines(node)
			var local: Array = []
			if not raw:
				local = fx_entries(node, outs_bounds(outs), dctx)
			var final_outs: Array = apply_chain(outs, chain + local)
			if raw:
				final_outs = outs
			var leaf: Dictionary = _style_leaf(node, final_outs, cx, path2)
			if not raw:
				for sh2 in ctx["shadows"]:
					out.append(_shadow_leaf(final_outs, sh2, cx, path2))
				var own_sh: Dictionary = D.fx_of(node, "shadow")
				if not own_sh.is_empty():
					out.append(_shadow_leaf(final_outs, own_sh, cx, path2))
				var rev: Dictionary = D.fx_of(node, "revolve")
				if not rev.is_empty():
					leaf["kind"] = "revolve"
					leaf["rev"] = rev
					leaf["bounds"] = M.region_bounds(_polys_of(final_outs))
			out.append(leaf)
		"mesh":
			var pts := PackedVector2Array()
			for q in node.get("pts", []):
				pts.append(Vector2(float(q[0]), float(q[1])))
			var mapped: PackedVector2Array = pts if raw else map_points(pts, chain)
			var outline: Array = []
			for poly in node.get("outline", []):
				var pp := PackedVector2Array()
				for q2 in poly:
					pp.append(Vector2(float(q2[0]), float(q2[1])))
				outline.append(pp if raw else map_points(pp, chain))
			out.append({"kind": "mesh", "node": node, "mpts": mapped, "outline": outline, "alpha": alpha, "clip": ctx["clip"], "path": path2,
				"id": D.nid(node), "bounds": M.bounds_of(mapped).grow(1.0)})
		"image":
			var outs2: Array = raw_outlines(node)
			var fo: Array = outs2 if raw else apply_chain(outs2, chain)
			out.append({"kind": "image", "node": node, "outs": fo, "alpha": alpha, "path": path2, "id": D.nid(node),
				"bounds": M.region_bounds(_polys_of(fo))})
		"dim":
			var b: Rect2 = dim_bounds(node, dctx)
			out.append({"kind": "dim", "node": node, "alpha": alpha, "path": path2, "id": D.nid(node), "bounds": b})


static func raw_bounds_cached(node: Dictionary, dctx: Dictionary) -> Rect2:
	return raw_bounds(node, dctx)


static func outs_bounds(outs: Array) -> Rect2:
	return M.region_bounds(_polys_of(outs))


static func _polys_of(outs: Array) -> Array:
	var polys: Array = []
	for o in outs:
		polys.append(o["poly"])
	return polys


static func _shadow_leaf(outs: Array, sh: Dictionary, ctx: Dictionary, path: Array) -> Dictionary:
	var off := Vector2(float(sh.get("dx", 4.0)), float(sh.get("dy", 4.0)))
	var so: Array = []
	for o in outs:
		var poly := PackedVector2Array()
		for p in (o["poly"] as PackedVector2Array):
			poly.append(p + off)
		so.append({"poly": poly, "closed": o["closed"]})
	var col: String = String(sh.get("c", "#000000"))
	return {"kind": "shape", "node": {}, "outs": so, "fill": D.solid(col), "stroke": D.stroke_def(null), "alpha": float(ctx["alpha"]) * float(sh.get("op", 0.5)),
		"clip": ctx["clip"], "path": path, "id": -1, "shadow": true, "blur": float(sh.get("blur", 0.0)), "stroke_as_fill": true}


# --- blends --------------------------------------------------------------------------------------------------------

static func _visit_blend(node: Dictionary, chain: Array, ctx: Dictionary, path: Array, out: Array, dctx: Dictionary) -> void:
	var kids: Array = node.get("kids", [])
	if kids.size() < 2:
		for k in kids:
			_visit(k, chain, ctx, path, out, dctx)
		return
	var la: Array = []
	var lb: Array = []
	var cx: Dictionary = ctx.duplicate()
	_visit(kids[0], chain, cx, path, la, dctx)
	_visit(kids[kids.size() - 1], chain, cx, path, lb, dctx)
	var shapes_a: Array = []
	var shapes_b: Array = []
	for l in la:
		if String(l["kind"]) == "shape" and not bool(l.get("shadow", false)):
			shapes_a.append(l)
	for l in lb:
		if String(l["kind"]) == "shape" and not bool(l.get("shadow", false)):
			shapes_b.append(l)
	out.append_array(la)
	var steps: int = int(node.get("steps", 10))
	if bool(node.get("smooth", false)):
		steps = int(node.get("steps", 64))
	steps = clampi(steps, 0, 400)
	var spine: PackedVector2Array = PackedVector2Array()
	if node.get("spine") is Dictionary:
		var temp: Array = []
		_visit(node["spine"] as Dictionary, chain, {"alpha": 1.0, "clip": null, "raw": false, "shadows": []}, path, temp, dctx)
		for lf in temp:
			if String(lf["kind"]) == "shape" and not (lf["outs"] as Array).is_empty():
				spine = (lf["outs"][0]["poly"] as PackedVector2Array)
				break
	var pairs: int = mini(shapes_a.size(), shapes_b.size())
	for s in range(1, steps + 1):
		var t: float = float(s) / float(steps + 1)
		for pi in pairs:
			var a: Dictionary = shapes_a[pi]
			var b: Dictionary = shapes_b[pi]
			var oa: Array = a["outs"]
			var ob: Array = b["outs"]
			var outs: Array = []
			for oi in mini(oa.size(), ob.size()):
				var closed: bool = bool(oa[oi]["closed"]) and bool(ob[oi]["closed"])
				var n: int = 96 if closed else 72
				var pa: PackedVector2Array = M.resample(oa[oi]["poly"], closed, n)
				var pb: PackedVector2Array = _align(pa, M.resample(ob[oi]["poly"], closed, n), closed)
				var poly := PackedVector2Array()
				for i in n:
					poly.append(pa[i].lerp(pb[i], t))
				if spine.size() >= 2:
					var target: Vector2 = M.resample(spine, false, 200)[int(t * 199.0)]
					var ctr: Vector2 = M.bounds_of(poly).get_center()
					for i in n:
						poly[i] += target - ctr
				outs.append({"poly": poly, "closed": closed})
			var fa: Dictionary = a["fill"]
			var fb: Dictionary = b["fill"]
			var sa: Dictionary = a["stroke"]
			var sb: Dictionary = b["stroke"]
			var fill: Dictionary = D.no_fill()
			if String(fa.get("k", "none")) != "none" and String(fb.get("k", "none")) != "none":
				fill = D.solid(D.fill_color(fa).lerp(D.fill_color(fb), t))
			elif String(fa.get("k", "none")) != "none":
				fill = fa
			var stroke: Dictionary = sa.duplicate()
			if String(sa.get("k", "none")) != "none" and String(sb.get("k", "none")) != "none":
				stroke["c"] = M.hexs(M.col(sa.get("c", "#000000")).lerp(M.col(sb.get("c", "#000000")), t))
				stroke["w"] = lerpf(float(sa.get("w", 1.0)), float(sb.get("w", 1.0)), t)
			var leaf: Dictionary = {"kind": "shape", "node": {}, "outs": outs, "fill": fill, "stroke": stroke,
				"alpha": lerpf(float(a["alpha"]), float(b["alpha"]), t), "clip": ctx["clip"], "path": path, "id": D.nid(node), "synthetic": true}
			out.append(leaf)
	out.append_array(lb)


static func _align(pa: PackedVector2Array, pb: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var n: int = pa.size()
	var best := INF
	var best_shift := 0
	var best_rev := false
	for rev in [false, true]:
		var q: PackedVector2Array = pb
		if rev:
			q = PackedVector2Array(pb)
			q.reverse()
		var shifts: int = n if closed else 1
		var step: int = maxi(1, n / 32) if closed else 1
		var s := 0
		while s < shifts:
			var sum := 0.0
			var i := 0
			while i < n:
				sum += pa[i].distance_squared_to(q[(i + s) % n])
				i += 3
			if sum < best:
				best = sum
				best_shift = s
				best_rev = rev
			s += step
	var qq: PackedVector2Array = pb
	if best_rev:
		qq = PackedVector2Array(pb)
		qq.reverse()
	var out := PackedVector2Array()
	for i in n:
		out.append(qq[(i + best_shift) % n])
	return out


# --- dimensions -------------------------------------------------------------------------------------------------------------

static func dim_value(node: Dictionary, dctx: Dictionary) -> float:
	var kind: String = String(node.get("kind", "linear"))
	var a := _v(node, "a")
	var b := _v(node, "b")
	var unit: String = String(node.get("units", dctx.get("units", "pt")))
	var per: float = float(D.PT_PER.get(unit, 1.0))
	match kind:
		"angular":
			var c := _v(node, "o")
			return rad_to_deg(absf((a - c).angle_to(b - c)))
		"radial":
			var rr: float = a.distance_to(_v(node, "o"))
			return (rr * (2.0 if String(node.get("mode", "diameter")) == "diameter" else 1.0)) / per
		_:
			match String(node.get("orient", "aligned")):
				"h":
					return absf(b.x - a.x) / per
				"v":
					return absf(b.y - a.y) / per
			return a.distance_to(b) / per


static func dim_text(node: Dictionary, dctx: Dictionary) -> String:
	var prec: int = int(node.get("prec", 1))
	var v: float = dim_value(node, dctx)
	var kind: String = String(node.get("kind", "linear"))
	if kind == "angular":
		return "%s°" % String.num(v, prec)
	var unit: String = String(node.get("units", dctx.get("units", "pt")))
	var suffix: String = {"pt": "pt", "px": "px", "mm": "mm", "cm": "cm", "in": "in"}.get(unit, unit)
	var pre: String = ""
	if kind == "radial":
		pre = "Ø" if String(node.get("mode", "diameter")) == "diameter" else "R"
	return "%s%s %s" % [pre, String.num(v, prec), suffix]


static func _v(node: Dictionary, key: String) -> Vector2:
	var a: Array = node.get(key, [0.0, 0.0])
	return Vector2(float(a[0]), float(a[1]))


## Geometry of a dimension for drawing: lines, arrow tips (point + direction), and the text anchor.
static func dim_layout(node: Dictionary, dctx: Dictionary) -> Dictionary:
	var kind: String = String(node.get("kind", "linear"))
	var a := _v(node, "a")
	var b := _v(node, "b")
	var p := _v(node, "p")
	var lines: Array = []     # [from, to]
	var arrows: Array = []    # [tip, dir pointing outwards from the line]
	var text_at := Vector2.ZERO
	var text_ang := 0.0
	match kind:
		"linear":
			var orient: String = String(node.get("orient", "aligned"))
			var da := a
			var db := b
			if orient == "h":
				da = Vector2(a.x, p.y)
				db = Vector2(b.x, p.y)
			elif orient == "v":
				da = Vector2(p.x, a.y)
				db = Vector2(p.x, b.y)
			else:
				var dir: Vector2 = (b - a).normalized()
				if dir == Vector2.ZERO:
					dir = Vector2.RIGHT
				var nor := Vector2(-dir.y, dir.x)
				var off: float = (p - a).dot(nor)
				da = a + nor * off
				db = b + nor * off
			var ext: float = 3.0
			for pair in [[a, da], [b, db]]:
				var s: Vector2 = pair[0]
				var e: Vector2 = pair[1]
				var dd: Vector2 = (e - s).normalized()
				if s.distance_to(e) > 0.5:
					lines.append([s + dd * minf(2.0, s.distance_to(e)), e + dd * ext])
			lines.append([da, db])
			var d2: Vector2 = (db - da).normalized()
			arrows.append([da, -d2])
			arrows.append([db, d2])
			text_at = (da + db) * 0.5
			text_ang = d2.angle()
			if text_ang > PI * 0.5 or text_ang < -PI * 0.5:
				text_ang += PI
			if orient == "v":
				text_ang = -PI * 0.5
		"angular":
			var c := _v(node, "o")
			var ra: Vector2 = a - c
			var rb: Vector2 = b - c
			var r: float = maxf(8.0, (p - c).length())
			var a0: float = ra.angle()
			var sweep: float = ra.angle_to(rb)
			var steps := 32
			var prev: Vector2 = c + Vector2.from_angle(a0) * r
			for i in range(1, steps + 1):
				var q: Vector2 = c + Vector2.from_angle(a0 + sweep * float(i) / steps) * r
				lines.append([prev, q])
				prev = q
			lines.append([c, c + Vector2.from_angle(a0) * (r + 4.0)])
			lines.append([c, c + Vector2.from_angle(a0 + sweep) * (r + 4.0)])
			var t0: Vector2 = Vector2.from_angle(a0 + PI * 0.5 * signf(sweep))
			var t1: Vector2 = Vector2.from_angle(a0 + sweep - PI * 0.5 * signf(sweep))
			arrows.append([c + Vector2.from_angle(a0) * r, -t0])
			arrows.append([c + Vector2.from_angle(a0 + sweep) * r, -t1])
			text_at = c + Vector2.from_angle(a0 + sweep * 0.5) * (r + 14.0)
		"radial":
			var c2 := _v(node, "o")
			var dirv: Vector2 = (a - c2).normalized()
			if dirv == Vector2.ZERO:
				dirv = Vector2.RIGHT
			var rr: float = a.distance_to(c2)
			var diam: bool = String(node.get("mode", "diameter")) == "diameter"
			var far: Vector2 = c2 - dirv * rr if diam else c2
			lines.append([far, a])
			lines.append([c2 - Vector2(5, 0), c2 + Vector2(5, 0)])
			lines.append([c2 - Vector2(0, 5), c2 + Vector2(0, 5)])
			arrows.append([a, dirv])
			if diam:
				arrows.append([far, -dirv])
			text_at = c2 + dirv * rr * 0.2
			text_ang = 0.0
	return {"lines": lines, "arrows": arrows, "text_at": text_at, "text_ang": text_ang, "text": dim_text(node, dctx)}


static func dim_bounds(node: Dictionary, dctx: Dictionary) -> Rect2:
	var lay: Dictionary = dim_layout(node, dctx)
	var r := Rect2(_v(node, "a"), Vector2.ZERO)
	for l in lay["lines"]:
		r = r.expand(l[0]).expand(l[1])
	var fs: float = float(node.get("fsize", 12.0))
	var ta: Vector2 = lay["text_at"]
	r = r.expand(ta + Vector2(fs * 3.0, fs)).expand(ta - Vector2(fs * 3.0, fs))
	return r.grow(2.0)


# --- hit testing -------------------------------------------------------------------------------------------------------------

static func leaf_hit(leaf: Dictionary, p: Vector2, tol: float) -> bool:
	var kind: String = String(leaf["kind"])
	if bool(leaf.get("shadow", false)):
		return false
	if kind == "shape":
		var fill_k: String = String((leaf["fill"] as Dictionary).get("k", "none"))
		var st: Dictionary = leaf["stroke"]
		var stroke_on: bool = String(st.get("k", "none")) != "none"
		var closed_polys: Array = []
		for o in leaf["outs"]:
			if bool(o["closed"]):
				closed_polys.append(o["poly"])
		if fill_k != "none" and not closed_polys.is_empty():
			if M.in_region(p, closed_polys):
				return true
		var reach: float = (float(st.get("w", 1.0)) * 0.5 if stroke_on else 0.0) + tol
		if stroke_on or fill_k == "none":
			for o in leaf["outs"]:
				if M.dist_to_poly(p, o["poly"], bool(o["closed"])) <= reach:
					return true
		return false
	var b: Rect2 = leaf.get("bounds", Rect2())
	return b.grow(tol).has_point(p)


## Deepest-first hit: returns the id path of the leaf under p, or [] if none.
static func hit(node: Dictionary, p: Vector2, tol: float, dctx: Dictionary) -> Array:
	var leaves: Array = leaves_of(node, dctx)
	for i in range(leaves.size() - 1, -1, -1):
		var leaf: Dictionary = leaves[i]
		if leaf_hit(leaf, p, tol):
			return leaf["path"]
	return []


# --- regions, Pathfinder and path commands --------------------------------------------------------------------------------------

## The filled area of a node (union of its closed shapes).
static func node_region(node: Dictionary, dctx: Dictionary) -> Array:
	var region: Array = []
	for leaf in leaves_of(node, dctx):
		if String(leaf["kind"]) != "shape" or bool(leaf.get("shadow", false)):
			continue
		var polys: Array = []
		for o in leaf["outs"]:
			if bool(o["closed"]):
				polys.append(o["poly"])
		if polys.is_empty():
			continue
		var r: Array = M.normalize(polys)
		region = r if region.is_empty() else M.region_op("union", region, r)
	return region


static func top_style(node: Dictionary, dctx: Dictionary) -> Dictionary:
	## fill / stroke of the front-most shape under a node.
	var leaves: Array = leaves_of(node, dctx)
	for i in range(leaves.size() - 1, -1, -1):
		var l: Dictionary = leaves[i]
		if String(l["kind"]) == "shape" and not bool(l.get("shadow", false)):
			return {"fill": (l["fill"] as Dictionary).duplicate(true), "stroke": (l["stroke"] as Dictionary).duplicate(true)}
	return {"fill": D.no_fill(), "stroke": D.stroke_def(null)}


static func region_subs(region: Array) -> Array:
	var subs: Array = []
	for p in region:
		var pp: PackedVector2Array = p
		if pp.size() >= 3:
			subs.append(M.sub_from_poly(pp, true))
	return subs


## Pathfinder on nodes ordered back to front. Returns an Array of new path nodes (not yet inserted).
static func pathfinder(doc: Dictionary, op: String, nodes: Array, dctx: Dictionary) -> Array:
	var regions: Array = []
	var styles: Array = []
	for n in nodes:
		regions.append(node_region(n, dctx))
		styles.append(top_style(n, dctx))
	var out: Array = []
	var count: int = nodes.size()
	if count == 0:
		return out
	match op:
		"unite":
			var u: Array = regions[0]
			for i in range(1, count):
				u = M.region_op("union", u, regions[i])
			out.append(_pf_node(doc, u, styles[count - 1], "Unite"))
		"intersect":
			var r: Array = regions[0]
			for i in range(1, count):
				r = M.region_op("intersect", r, regions[i])
			out.append(_pf_node(doc, r, styles[count - 1], "Intersect"))
		"exclude":
			var x: Array = regions[0]
			for i in range(1, count):
				x = M.region_op("xor", x, regions[i])
			out.append(_pf_node(doc, x, styles[count - 1], "Exclude"))
		"minus_front":
			var m: Array = regions[0]
			for i in range(1, count):
				m = M.region_op("minus", m, regions[i])
			out.append(_pf_node(doc, m, styles[0], "Minus Front"))
		"minus_back":
			var mb: Array = regions[count - 1]
			for i in range(0, count - 1):
				mb = M.region_op("minus", mb, regions[i])
			out.append(_pf_node(doc, mb, styles[count - 1], "Minus Back"))
		"crop":
			var crop: Array = regions[count - 1]
			for i in range(0, count - 1):
				var c: Array = M.region_op("intersect", regions[i], crop)
				if not c.is_empty():
					out.append(_pf_node(doc, c, styles[i], "Crop"))
		"trim", "merge":
			var covered: Array = []
			var pieces: Array = []
			for i in range(count - 1, -1, -1):
				var vis: Array = regions[i] if covered.is_empty() else M.region_op("minus", regions[i], covered)
				if not vis.is_empty():
					var st: Dictionary = (styles[i] as Dictionary).duplicate(true)
					st["stroke"] = D.stroke_def(null)
					pieces.push_front({"region": vis, "style": st})
				covered = regions[i] if covered.is_empty() else M.region_op("union", covered, regions[i])
			if op == "merge":
				var merged: Array = []
				for pc in pieces:
					var done := false
					for mg in merged:
						if D.fill_color((mg["style"] as Dictionary)["fill"]).is_equal_approx(D.fill_color((pc["style"] as Dictionary)["fill"])):
							mg["region"] = M.region_op("union", mg["region"], pc["region"])
							done = true
							break
					if not done:
						merged.append(pc)
				pieces = merged
			for pc in pieces:
				out.append(_pf_node(doc, pc["region"], pc["style"], "Merge" if op == "merge" else "Trim"))
		"divide":
			var faces: Array = []   # {region, style}
			var union_all: Array = []
			for i in count:
				var s_region: Array = regions[i]
				var next_faces: Array = []
				for f in faces:
					var inside: Array = M.region_op("intersect", f["region"], s_region)
					var outside: Array = M.region_op("minus", f["region"], s_region)
					if not outside.is_empty() and M.region_area(outside) > 0.05:
						next_faces.append({"region": outside, "style": f["style"]})
					if not inside.is_empty() and M.region_area(inside) > 0.05:
						next_faces.append({"region": inside, "style": styles[i]})
				var fresh: Array = s_region if union_all.is_empty() else M.region_op("minus", s_region, union_all)
				if not fresh.is_empty() and M.region_area(fresh) > 0.05:
					next_faces.append({"region": fresh, "style": styles[i]})
				union_all = s_region if union_all.is_empty() else M.region_op("union", union_all, s_region)
				faces = next_faces
			for f in faces:
				var st2: Dictionary = (f["style"] as Dictionary).duplicate(true)
				out.append(_pf_node(doc, f["region"], st2, "Divide"))
		"outline":
			for i in count:
				var st3: Dictionary = styles[i]
				var col: String = String((st3["fill"] as Dictionary).get("c", "#000000"))
				var subs: Array = []
				for leaf in leaves_of(nodes[i], dctx):
					if String(leaf["kind"]) == "shape" and not bool(leaf.get("shadow", false)):
						for o in leaf["outs"]:
							subs.append(M.sub_from_poly(o["poly"], bool(o["closed"])))
				out.append(D.make_path(doc, subs, D.no_fill(), D.stroke_def(col, 1.0), "Outline"))
	return out


static func _pf_node(doc: Dictionary, region: Array, style: Dictionary, name: String) -> Dictionary:
	var n: Dictionary = D.make_path(doc, region_subs(region), (style["fill"] as Dictionary).duplicate(true), (style["stroke"] as Dictionary).duplicate(true), name)
	return n


## Offset Path: a new path node grown (or shrunk) by delta.
static func offset_path(doc: Dictionary, node: Dictionary, delta: float, join: String, dctx: Dictionary) -> Array:
	var out: Array = []
	var st: Dictionary = top_style(node, dctx)
	for leaf in leaves_of(node, dctx):
		if String(leaf["kind"]) != "shape" or bool(leaf.get("shadow", false)):
			continue
		var closed_polys: Array = []
		var subs: Array = []
		for o in leaf["outs"]:
			if bool(o["closed"]):
				closed_polys.append(o["poly"])
			else:
				var res: Array = M.stroke_polys(o["poly"], false, absf(delta) * 2.0, "round", join)
				subs.append_array(region_subs(res))
		if not closed_polys.is_empty():
			var reg: Array = M.region_offset(M.normalize(closed_polys), delta, join)
			subs.append_array(region_subs(reg))
		if not subs.is_empty():
			out.append(D.make_path(doc, subs, (st["fill"] as Dictionary).duplicate(true), (st["stroke"] as Dictionary).duplicate(true), "Offset Path"))
	return out


## Stroke turned into a filled outline.
static func outline_stroke(doc: Dictionary, node: Dictionary, dctx: Dictionary) -> Array:
	var out: Array = []
	for leaf in leaves_of(node, dctx):
		if String(leaf["kind"]) != "shape" or bool(leaf.get("shadow", false)):
			continue
		var st: Dictionary = leaf["stroke"]
		if String(st.get("k", "none")) == "none":
			continue
		var region: Array = []
		for o in leaf["outs"]:
			var pieces: Array = M.stroke_polys(o["poly"], bool(o["closed"]), float(st.get("w", 1.0)), String(st.get("cap", "butt")), String(st.get("join", "miter")), st.get("dash", []), float(st.get("doff", 0.0)))
			region = pieces if region.is_empty() else M.region_op("union", region, pieces)
		if region.is_empty():
			continue
		out.append(D.make_path(doc, region_subs(M.normalize(region)), D.solid(String(st.get("c", "#000000"))), D.stroke_def(null), "Outlined Stroke"))
	return out


## Fewer anchors: refits each sub-path with Beziers.
static func simplify_node(node: Dictionary, tol: float) -> void:
	if String(node.get("type", "")) != "path":
		D.to_path(node)
	if String(node.get("type", "")) != "path":
		return
	var subs: Array = []
	for s in node["subs"]:
		var poly: PackedVector2Array = M.flatten_sub(s, 2.0)
		subs.append(M.smooth_polyline(poly, bool(s.get("closed", false)), tol))
	node["subs"] = subs


## Live effects and parent containers replaced by plain paths: Array of path nodes (flattened).
static func expand(doc: Dictionary, node: Dictionary, dctx: Dictionary) -> Array:
	var out: Array = []
	for leaf in leaves_of(node, dctx):
		var kind: String = String(leaf["kind"])
		if kind == "shape":
			var subs: Array = []
			for o in leaf["outs"]:
				subs.append(M.sub_from_poly(o["poly"], bool(o["closed"])))
			if subs.is_empty():
				continue
			var pn: Dictionary = D.make_path(doc, subs, (leaf["fill"] as Dictionary).duplicate(true), (leaf["stroke"] as Dictionary).duplicate(true), "Path")
			pn["op"] = float(leaf["alpha"])
			if bool(leaf.get("shadow", false)):
				pn["name"] = "Shadow"
			out.append(pn)
	return out
