@tool
extends RefCounted
## SVG export and import for VectorCraft.
## Export keeps paths, groups, clip groups, gradients and strokes native; live effects (blends, repeats,
## warps, meshes, revolves) are written out as their flattened result. Import reads the common
## elements: g, rect, circle, ellipse, line, polyline, polygon, path, text, image, gradients,
## clip paths, transforms and style attributes.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")
const R := preload("res://addons/zetra_blue/vectorcraft/vc_render.gd")


# --- export ----------------------------------------------------------------------------------------------

static func _n(v: float) -> String:
	return String.num(snappedf(v, 0.001), 3)


static func _esc(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")


static func sub_to_d(sub: Dictionary) -> String:
	var pts: Array = sub.get("pts", [])
	if pts.is_empty():
		return ""
	var parts: PackedStringArray = []
	parts.append("M%s %s" % [_n(pts[0][0]), _n(pts[0][1])])
	var n: int = pts.size()
	var closed: bool = bool(sub.get("closed", false))
	var segs: int = n if closed else n - 1
	for i in segs:
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % n]
		if a[4] == 0.0 and a[5] == 0.0 and b[2] == 0.0 and b[3] == 0.0:
			parts.append("L%s %s" % [_n(b[0]), _n(b[1])])
		else:
			parts.append("C%s %s %s %s %s %s" % [_n(float(a[0]) + float(a[4])), _n(float(a[1]) + float(a[5])), _n(float(b[0]) + float(b[2])), _n(float(b[1]) + float(b[3])), _n(b[0]), _n(b[1])])
	if closed:
		parts.append("Z")
	return " ".join(parts)


class Ctx:
	var defs: PackedStringArray = []
	var next := 1
	var doc: Dictionary
	var dctx: Dictionary
	var fx_note := false


static func _grad_id(c: Ctx, fill: Dictionary) -> String:
	var id := "g%d" % c.next
	c.next += 1
	var stops := PackedStringArray()
	for s in fill.get("stops", []):
		var col: Color = M.col(s[1])
		stops.append('<stop offset="%s" stop-color="#%s" stop-opacity="%s"/>' % [_n(float(s[0])), col.to_html(false), _n(col.a)])
	var g: Array = fill.get("g", [0.0, 0.5, 1.0, 0.5])
	if String(fill.get("k", "lin")) == "rad":
		var r: float = Vector2(float(g[2]) - float(g[0]), float(g[3]) - float(g[1])).length()
		c.defs.append('<radialGradient id="%s" cx="%s" cy="%s" r="%s">%s</radialGradient>' % [id, _n(g[0]), _n(g[1]), _n(r), "".join(stops)])
	else:
		c.defs.append('<linearGradient id="%s" x1="%s" y1="%s" x2="%s" y2="%s">%s</linearGradient>' % [id, _n(g[0]), _n(g[1]), _n(g[2]), _n(g[3]), "".join(stops)])
	return id


static func _style_attrs(c: Ctx, fill: Dictionary, stroke: Dictionary, alpha: float) -> String:
	var a := PackedStringArray()
	var fk: String = String(fill.get("k", "none"))
	if fk == "solid":
		var col: Color = M.col(fill.get("c", "#000000"))
		a.append('fill="#%s"' % col.to_html(false))
		if col.a < 0.999:
			a.append('fill-opacity="%s"' % _n(col.a))
	elif fk == "lin" or fk == "rad":
		a.append('fill="url(#%s)"' % _grad_id(c, fill))
	else:
		a.append('fill="none"')
	a.append('fill-rule="evenodd"')
	if String(stroke.get("k", "none")) != "none":
		var sc: Color = M.col(stroke.get("c", "#000000"))
		a.append('stroke="#%s"' % sc.to_html(false))
		if sc.a < 0.999:
			a.append('stroke-opacity="%s"' % _n(sc.a))
		a.append('stroke-width="%s"' % _n(float(stroke.get("w", 1.0))))
		if String(stroke.get("cap", "butt")) != "butt":
			a.append('stroke-linecap="%s"' % String(stroke["cap"]))
		if String(stroke.get("join", "miter")) != "miter":
			a.append('stroke-linejoin="%s"' % String(stroke["join"]))
		var dash: Array = stroke.get("dash", [])
		if not dash.is_empty():
			var ds := PackedStringArray()
			for d in dash:
				ds.append(_n(float(d)))
			a.append('stroke-dasharray="%s"' % ",".join(ds))
	if alpha < 0.999:
		a.append('opacity="%s"' % _n(alpha))
	return " ".join(a)


static func _is_plain(node: Dictionary) -> bool:
	var t: String = String(node.get("type", ""))
	if not (node.get("fx", []) as Array).is_empty():
		return false
	match t:
		"path", "rect", "ellipse":
			return true
		"group":
			if not (node.get("rep", {}) as Dictionary).is_empty():
				return false
			for k in node.get("kids", []):
				if not _is_plain(k):
					return false
			return true
	return false


static func _node_svg(c: Ctx, node: Dictionary, out: PackedStringArray, indent: String) -> void:
	if not bool(node.get("vis", true)):
		return
	var t: String = String(node.get("type", ""))
	var name_attr: String = ' id="%s"' % _esc(String(node.get("name", "")).replace(" ", "_")) if String(node.get("name", "")) != "" else ""
	if _is_plain(node):
		var alpha: float = float(node.get("op", 1.0))
		match t:
			"group":
				var kids: Array = node.get("kids", [])
				var clip_attr := ""
				var draw: Array = kids
				if bool(node.get("clip", false)) and kids.size() >= 2:
					var cid := "c%d" % c.next
					c.next += 1
					var mask: Dictionary = kids[kids.size() - 1]
					var mp := PackedStringArray()
					for s in G.node_subs(mask):
						mp.append(sub_to_d(s))
					c.defs.append('<clipPath id="%s"><path d="%s" clip-rule="evenodd"/></clipPath>' % [cid, " ".join(mp)])
					clip_attr = ' clip-path="url(#%s)"' % cid
					draw = kids.slice(0, kids.size() - 1)
				out.append('%s<g%s%s%s>' % [indent, name_attr, clip_attr, (' opacity="%s"' % _n(alpha)) if alpha < 0.999 else ""])
				for k in draw:
					_node_svg(c, k, out, indent + "  ")
				out.append("%s</g>" % indent)
			"rect":
				var st: String = _style_attrs(c, node["fill"], node["stroke"], alpha)
				if float(node.get("r", 0.0)) > 0.0:
					out.append('%s<rect%s x="%s" y="%s" width="%s" height="%s" rx="%s" %s/>' % [indent, name_attr, _n(node["x"]), _n(node["y"]), _n(node["w"]), _n(node["h"]), _n(node["r"]), st])
				else:
					out.append('%s<rect%s x="%s" y="%s" width="%s" height="%s" %s/>' % [indent, name_attr, _n(node["x"]), _n(node["y"]), _n(node["w"]), _n(node["h"]), st])
			"ellipse":
				out.append('%s<ellipse%s cx="%s" cy="%s" rx="%s" ry="%s" %s/>' % [indent, name_attr, _n(node["cx"]), _n(node["cy"]), _n(node["rx"]), _n(node["ry"]), _style_attrs(c, node["fill"], node["stroke"], alpha)])
			"path":
				var ds := PackedStringArray()
				for s in node["subs"]:
					ds.append(sub_to_d(s))
				out.append('%s<path%s d="%s" %s/>' % [indent, name_attr, " ".join(ds), _style_attrs(c, node["fill"], node["stroke"], alpha)])
		return
	# live content: write the flattened result
	var leaves: Array = G.leaves_of(node, c.dctx)
	out.append('%s<g%s>' % [indent, name_attr])
	for leaf in leaves:
		var kind: String = String(leaf["kind"])
		var alpha2: float = float(leaf.get("alpha", 1.0))
		if kind == "shape":
			var ds2 := PackedStringArray()
			for o in leaf["outs"]:
				var sub: Dictionary = M.sub_from_poly(o["poly"], bool(o["closed"]))
				ds2.append(sub_to_d(sub))
			if not ds2.is_empty():
				out.append('%s  <path d="%s" %s/>' % [indent, " ".join(ds2), _style_attrs(c, leaf["fill"], leaf["stroke"], alpha2)])
		elif kind == "mesh" or kind == "revolve":
			if not leaf.has("plan"):
				leaf["plan"] = R.mesh_plan(leaf) if kind == "mesh" else R.revolve_plan(leaf)
			for it in leaf["plan"]:
				var pts: PackedVector2Array = it["pts"]
				var idx: PackedInt32Array = it["idx"]
				var cols: PackedColorArray = it["cols"]
				for i in range(0, idx.size(), 3):
					var a: Vector2 = pts[idx[i]]
					var b: Vector2 = pts[idx[i + 1]]
					var d: Vector2 = pts[idx[i + 2]]
					var col: Color = (cols[idx[i]] + cols[idx[i + 1]] + cols[idx[i + 2]]) / 3.0
					out.append('%s  <polygon points="%s,%s %s,%s %s,%s" fill="#%s" stroke="#%s" stroke-width="0.4"/>' % [indent, _n(a.x), _n(a.y), _n(b.x), _n(b.y), _n(d.x), _n(d.y), col.to_html(false), col.to_html(false)])
		elif kind == "dim":
			var nd: Dictionary = leaf["node"]
			var lay: Dictionary = G.dim_layout(nd, c.dctx)
			var colr: String = String(nd.get("c", "#e04a2f"))
			for l in lay["lines"]:
				out.append('%s  <line x1="%s" y1="%s" x2="%s" y2="%s" stroke="%s" stroke-width="%s"/>' % [indent, _n(l[0].x), _n(l[0].y), _n(l[1].x), _n(l[1].y), colr, _n(float(nd.get("w", 1.0)))])
			var at: Vector2 = lay["text_at"]
			out.append('%s  <text x="%s" y="%s" font-size="%s" text-anchor="middle" fill="%s" transform="rotate(%s %s %s)">%s</text>' % [indent, _n(at.x), _n(at.y - 4.0), _n(float(nd.get("fsize", 12.0))), String(nd.get("tc", "#1b2a52")), _n(rad_to_deg(float(lay["text_ang"]))), _n(at.x), _n(at.y), _esc(String(lay["text"]))])
		elif kind == "image":
			var nd2: Dictionary = leaf["node"]
			var data: String = String((c.doc.get("images", {}) as Dictionary).get(String(nd2.get("img", "")), ""))
			if data != "":
				out.append('%s  <image x="%s" y="%s" width="%s" height="%s" href="data:image/png;base64,%s"/>' % [indent, _n(nd2["x"]), _n(nd2["y"]), _n(nd2["w"]), _n(nd2["h"]), data])
	out.append("%s</g>" % indent)


## abi: artboard index, or -1 for the bounds of all artboards.
static func to_svg(doc: Dictionary, abi: int = 0) -> String:
	var c := Ctx.new()
	c.doc = doc
	c.dctx = {"units": doc.get("units", "pt"), "persp": doc.get("persp", {})}
	var abs_: Array = doc["artboards"]
	var box := Rect2(0, 0, 800, 600)
	if abi >= 0 and abi < abs_.size():
		var a: Dictionary = abs_[abi]
		box = Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	else:
		var have := false
		for a2 in abs_:
			var r := Rect2(float(a2["x"]), float(a2["y"]), float(a2["w"]), float(a2["h"]))
			box = r if not have else box.merge(r)
			have = true
	var body := PackedStringArray()
	for layer in doc["layers"]:
		if not bool(layer.get("vis", true)):
			continue
		body.append('  <g id="%s">' % _esc(String(layer["name"]).replace(" ", "_")))
		for n in layer["items"]:
			_node_svg(c, n, body, "    ")
		body.append("  </g>")
	var head := '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%s" height="%s" viewBox="%s %s %s %s">' % [_n(box.size.x), _n(box.size.y), _n(box.position.x), _n(box.position.y), _n(box.size.x), _n(box.size.y)]
	var lines := PackedStringArray([head])
	if not c.defs.is_empty():
		lines.append("  <defs>")
		for d in c.defs:
			lines.append("    " + d)
		lines.append("  </defs>")
	lines.append_array(body)
	lines.append("</svg>")
	return "\n".join(lines) + "\n"


# --- import --------------------------------------------------------------------------------------------------

static func _tokens(d: String) -> Array:
	var out: Array = []
	var i := 0
	var n: int = d.length()
	while i < n:
		var ch: String = d[i]
		if ch in "MmLlHhVvCcSsQqTtAaZz":
			out.append(ch)
			i += 1
		elif ch == "-" or ch == "+" or ch == "." or (ch >= "0" and ch <= "9"):
			var j: int = i + 1
			var seen_dot: bool = ch == "."
			while j < n:
				var c2: String = d[j]
				if c2 >= "0" and c2 <= "9":
					j += 1
				elif c2 == "." and not seen_dot:
					seen_dot = true
					j += 1
				elif (c2 == "e" or c2 == "E") and j + 1 < n:
					j += 1
					if d[j] == "-" or d[j] == "+":
						j += 1
				else:
					break
			out.append(d.substr(i, j - i).to_float())
			i = j
		else:
			i += 1
	return out


static func _add_cubic(sub: Dictionary, c1: Vector2, c2: Vector2, p: Vector2) -> void:
	var pts: Array = sub["pts"]
	var last: Array = pts[pts.size() - 1]
	var lp := Vector2(last[0], last[1])
	last[4] = c1.x - lp.x
	last[5] = c1.y - lp.y
	pts.append([p.x, p.y, c2.x - p.x, c2.y - p.y, 0.0, 0.0])


static func _arc(sub: Dictionary, p0: Vector2, rx: float, ry: float, phi_deg: float, large: bool, sweep: bool, p1: Vector2) -> void:
	if rx == 0.0 or ry == 0.0 or p0 == p1:
		sub["pts"].append([p1.x, p1.y, 0.0, 0.0, 0.0, 0.0])
		return
	rx = absf(rx)
	ry = absf(ry)
	var phi: float = deg_to_rad(phi_deg)
	var cp: float = cos(phi)
	var sp: float = sin(phi)
	var dx: float = (p0.x - p1.x) * 0.5
	var dy: float = (p0.y - p1.y) * 0.5
	var x1: float = cp * dx + sp * dy
	var y1: float = -sp * dx + cp * dy
	var lam: float = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
	if lam > 1.0:
		rx *= sqrt(lam)
		ry *= sqrt(lam)
	var num: float = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
	var den: float = rx * rx * y1 * y1 + ry * ry * x1 * x1
	var co: float = sqrt(maxf(0.0, num / maxf(den, 1e-12)))
	if large == sweep:
		co = -co
	var cxp: float = co * rx * y1 / ry
	var cyp: float = -co * ry * x1 / rx
	var cx: float = cp * cxp - sp * cyp + (p0.x + p1.x) * 0.5
	var cy: float = sp * cxp + cp * cyp + (p0.y + p1.y) * 0.5
	var th1: float = atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
	var th2: float = atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx)
	var dth: float = th2 - th1
	if sweep and dth < 0.0:
		dth += TAU
	elif not sweep and dth > 0.0:
		dth -= TAU
	var segs: int = maxi(1, int(ceil(absf(dth) / (PI * 0.5))))
	var delta: float = dth / float(segs)
	var t: float = 4.0 / 3.0 * tan(delta * 0.25)
	var a: float = th1
	for i in segs:
		var ca: float = cos(a)
		var sa: float = sin(a)
		var cb: float = cos(a + delta)
		var sb: float = sin(a + delta)
		var e1 := Vector2(ca - t * sa, sa + t * ca)
		var e2 := Vector2(cb + t * sb, sb - t * cb)
		var e3 := Vector2(cb, sb)
		var m := func(v: Vector2) -> Vector2:
			return Vector2(cp * rx * v.x - sp * ry * v.y + cx, sp * rx * v.x + cp * ry * v.y + cy)
		_add_cubic(sub, m.call(e1), m.call(e2), m.call(e3))
		a += delta


static func parse_path(d: String) -> Array:
	var tk: Array = _tokens(d)
	var subs: Array = []
	var sub: Dictionary = {}
	var cur := Vector2.ZERO
	var start := Vector2.ZERO
	var last_c := Vector2.ZERO
	var last_cmd := ""
	var i := 0
	var cmd := ""
	while i < tk.size():
		if tk[i] is String:
			cmd = tk[i]
			i += 1
			if cmd == "Z" or cmd == "z":
				if not sub.is_empty():
					sub["closed"] = true
					subs.append(sub)
					sub = {}
				cur = start
				last_cmd = "z"
				continue
		var rel: bool = cmd == cmd.to_lower()
		var uc: String = cmd.to_upper()
		var need: int = {"M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "S": 4, "Q": 4, "T": 2, "A": 7}.get(uc, 0)
		if need == 0 or i + need > tk.size():
			break
		var a: Array = tk.slice(i, i + need)
		i += need
		for v in a:
			if v is String:
				return subs
		var base: Vector2 = cur if rel else Vector2.ZERO
		match uc:
			"M":
				if not sub.is_empty():
					subs.append(sub)
				cur = base + Vector2(a[0], a[1])
				start = cur
				sub = {"closed": false, "pts": [[cur.x, cur.y, 0.0, 0.0, 0.0, 0.0]]}
				cmd = "l" if rel else "L"
			"L":
				if sub.is_empty():
					sub = {"closed": false, "pts": [[cur.x, cur.y, 0.0, 0.0, 0.0, 0.0]]}
				cur = base + Vector2(a[0], a[1])
				sub["pts"].append([cur.x, cur.y, 0.0, 0.0, 0.0, 0.0])
			"H":
				cur = Vector2(base.x + a[0], cur.y)
				sub["pts"].append([cur.x, cur.y, 0.0, 0.0, 0.0, 0.0])
			"V":
				cur = Vector2(cur.x, base.y + a[0])
				sub["pts"].append([cur.x, cur.y, 0.0, 0.0, 0.0, 0.0])
			"C":
				var c1: Vector2 = base + Vector2(a[0], a[1])
				var c2: Vector2 = base + Vector2(a[2], a[3])
				var p: Vector2 = base + Vector2(a[4], a[5])
				_add_cubic(sub, c1, c2, p)
				last_c = c2
				cur = p
			"S":
				var r1: Vector2 = cur if not (last_cmd in ["C", "S"]) else cur * 2.0 - last_c
				var s2: Vector2 = base + Vector2(a[0], a[1])
				var sp2: Vector2 = base + Vector2(a[2], a[3])
				_add_cubic(sub, r1, s2, sp2)
				last_c = s2
				cur = sp2
			"Q":
				var q: Vector2 = base + Vector2(a[0], a[1])
				var qp: Vector2 = base + Vector2(a[2], a[3])
				_add_cubic(sub, cur + (q - cur) * (2.0 / 3.0), qp + (q - qp) * (2.0 / 3.0), qp)
				last_c = q
				cur = qp
			"T":
				var q2: Vector2 = cur if not (last_cmd in ["Q", "T"]) else cur * 2.0 - last_c
				var tp: Vector2 = base + Vector2(a[0], a[1])
				_add_cubic(sub, cur + (q2 - cur) * (2.0 / 3.0), tp + (q2 - tp) * (2.0 / 3.0), tp)
				last_c = q2
				cur = tp
			"A":
				var ep: Vector2 = base + Vector2(a[5], a[6])
				_arc(sub, cur, a[0], a[1], a[2], a[3] != 0.0, a[4] != 0.0, ep)
				cur = ep
		last_cmd = uc
	if not sub.is_empty():
		subs.append(sub)
	# drop a duplicated closing point
	for s in subs:
		var pts: Array = s["pts"]
		if bool(s["closed"]) and pts.size() > 2:
			var f: Array = pts[0]
			var l: Array = pts[pts.size() - 1]
			if Vector2(f[0], f[1]).distance_to(Vector2(l[0], l[1])) < 0.001:
				f[2] = l[2]
				f[3] = l[3]
				pts.remove_at(pts.size() - 1)
	return subs


static func _parse_transform(s: String) -> Transform2D:
	var xf := Transform2D.IDENTITY
	var rx := RegEx.new()
	rx.compile("(\\w+)\\s*\\(([^)]*)\\)")
	for m in rx.search_all(s):
		var name: String = m.get_string(1)
		var args: PackedFloat64Array = []
		for p in m.get_string(2).replace(",", " ").split(" ", false):
			args.append(p.to_float())
		var t := Transform2D.IDENTITY
		match name:
			"matrix":
				if args.size() >= 6:
					t = Transform2D(Vector2(args[0], args[1]), Vector2(args[2], args[3]), Vector2(args[4], args[5]))
			"translate":
				t = Transform2D(0.0, Vector2(args[0], args[1] if args.size() > 1 else 0.0))
			"scale":
				t = Transform2D(Vector2(args[0], 0), Vector2(0, args[1] if args.size() > 1 else args[0]), Vector2.ZERO)
			"rotate":
				t = Transform2D(deg_to_rad(args[0]), Vector2.ZERO)
				if args.size() >= 3:
					var c := Vector2(args[1], args[2])
					t = Transform2D(0.0, c) * t * Transform2D(0.0, -c)
			"skewX":
				t = Transform2D(Vector2(1, 0), Vector2(tan(deg_to_rad(args[0])), 1), Vector2.ZERO)
			"skewY":
				t = Transform2D(Vector2(1, tan(deg_to_rad(args[0]))), Vector2(0, 1), Vector2.ZERO)
		xf = xf * t
	return xf


static func _len(v: String, ref: float = 0.0) -> float:
	var s: String = v.strip_edges()
	if s.ends_with("%"):
		return s.trim_suffix("%").to_float() / 100.0 * ref
	for u in ["px", "pt"]:
		if s.ends_with(u):
			return s.trim_suffix(u).to_float()
	if s.ends_with("mm"):
		return s.trim_suffix("mm").to_float() * 2.834645669
	if s.ends_with("cm"):
		return s.trim_suffix("cm").to_float() * 28.34645669
	if s.ends_with("in"):
		return s.trim_suffix("in").to_float() * 72.0
	return s.to_float()


class Imp:
	var doc: Dictionary
	var grads := {}
	var clips := {}
	var nodes_out: Array = []
	var size := Vector2(800, 600)


static func _attrs(parser: XMLParser) -> Dictionary:
	var a := {}
	for i in parser.get_attribute_count():
		a[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
	var style: String = String(a.get("style", ""))
	if style != "":
		for kv in style.split(";", false):
			var p: PackedStringArray = kv.split(":", true, 1)
			if p.size() == 2:
				a[p[0].strip_edges()] = p[1].strip_edges()
	return a


static func _inherit(parent: Dictionary, a: Dictionary) -> Dictionary:
	var st: Dictionary = parent.duplicate()
	for k in ["fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-dasharray", "fill-opacity", "stroke-opacity", "font-size", "font-weight", "font-style", "font-family", "text-anchor"]:
		if a.has(k):
			st[k] = a[k]
	if a.has("opacity"):
		st["opacity"] = float(st.get("opacity", 1.0)) * String(a["opacity"]).to_float()
	return st


static func _color_from(s: String, op: float) -> String:
	var t: String = s.strip_edges()
	if t == "none" or t == "":
		return ""
	var col: Color = Color(0, 0, 0)
	if t.begins_with("rgb"):
		var nums: PackedStringArray = t.substr(t.find("(") + 1, t.find(")") - t.find("(") - 1).split(",", false)
		if nums.size() >= 3:
			col = Color(nums[0].to_float() / 255.0, nums[1].to_float() / 255.0, nums[2].to_float() / 255.0)
	elif Color.html_is_valid(t):
		col = Color.html(t)
	else:
		col = Color.from_string(t, Color(0, 0, 0))
	col.a *= op
	return M.hexs(col)


static func _fill_of(imp: Imp, st: Dictionary, bbox_known: bool) -> Dictionary:
	var f: String = String(st.get("fill", "#000000"))
	if f.begins_with("url("):
		var id: String = f.substr(f.find("#") + 1, f.find(")") - f.find("#") - 1)
		if imp.grads.has(id):
			return (imp.grads[id] as Dictionary).duplicate(true)
		return D.no_fill()
	var c: String = _color_from(f, float(st.get("fill-opacity", "1")))
	return D.no_fill() if c == "" else D.solid(c)


static func _stroke_of(st: Dictionary) -> Dictionary:
	var c: String = _color_from(String(st.get("stroke", "none")), float(st.get("stroke-opacity", "1")))
	if c == "":
		return D.stroke_def(null, float(st.get("stroke-width", "1")))
	var s: Dictionary = D.stroke_def(c, float(st.get("stroke-width", "1")))
	s["cap"] = String(st.get("stroke-linecap", "butt"))
	s["join"] = String(st.get("stroke-linejoin", "miter"))
	var da: String = String(st.get("stroke-dasharray", "none"))
	if da != "none" and da != "":
		var arr: Array = []
		for p in da.replace(",", " ").split(" ", false):
			arr.append(p.to_float())
		s["dash"] = arr
	return s


static func _parse_gradient(parser: XMLParser, imp: Imp, tag: String, grads_raw: Dictionary) -> void:
	var a: Dictionary = _attrs(parser)
	var id: String = String(a.get("id", ""))
	var stops: Array = []
	var empty: bool = parser.is_empty()
	var info: Dictionary = {"tag": tag, "a": a, "stops": stops}
	if not empty:
		while parser.read() == OK:
			var nt: int = parser.get_node_type()
			if nt == XMLParser.NODE_ELEMENT and parser.get_node_name() == "stop":
				var sa: Dictionary = _attrs(parser)
				var off: float = _len(String(sa.get("offset", "0")), 1.0)
				var sc: String = _color_from(String(sa.get("stop-color", "#000000")), float(sa.get("stop-opacity", "1")))
				stops.append([clampf(off, 0.0, 1.0), sc if sc != "" else "#000000"])
			elif nt == XMLParser.NODE_ELEMENT_END and parser.get_node_name() == tag:
				break
	grads_raw[id] = info


static func _resolve_gradient(info: Dictionary, raw: Dictionary) -> Dictionary:
	var a: Dictionary = info["a"]
	var stops: Array = info["stops"]
	if stops.is_empty() and a.has("xlink:href") or (stops.is_empty() and a.has("href")):
		var ref: String = String(a.get("xlink:href", a.get("href", ""))).trim_prefix("#")
		if raw.has(ref):
			stops = (raw[ref] as Dictionary)["stops"]
	if stops.is_empty():
		return D.no_fill()
	var kind: String = "rad" if String(info["tag"]) == "radialGradient" else "lin"
	var g := {"k": kind, "stops": stops}
	if kind == "lin":
		g["g"] = [_len(String(a.get("x1", "0%")), 1.0), _len(String(a.get("y1", "0%")), 1.0), _len(String(a.get("x2", "100%")), 1.0), _len(String(a.get("y2", "0%")), 1.0)]
		g["ang"] = rad_to_deg(Vector2(g["g"][2] - g["g"][0], g["g"][3] - g["g"][1]).angle())
	else:
		var cx: float = _len(String(a.get("cx", "50%")), 1.0)
		var cy: float = _len(String(a.get("cy", "50%")), 1.0)
		var r: float = _len(String(a.get("r", "50%")), 1.0)
		g["g"] = [cx, cy, cx + r, cy]
	return g


## Returns {"nodes": Array, "w": float, "h": float}. New nodes get fresh ids from doc.
static func import_svg(doc: Dictionary, text: String) -> Dictionary:
	var parser := XMLParser.new()
	if parser.open_buffer(text.to_utf8_buffer()) != OK:
		return {"nodes": [], "w": 800.0, "h": 600.0}
	var imp := Imp.new()
	imp.doc = doc
	var grads_raw := {}
	var pre := XMLParser.new()
	pre.open_buffer(text.to_utf8_buffer())
	while pre.read() == OK:
		if pre.get_node_type() == XMLParser.NODE_ELEMENT and pre.get_node_name() in ["linearGradient", "radialGradient"]:
			_parse_gradient(pre, imp, pre.get_node_name(), grads_raw)
	for gid0 in grads_raw:
		imp.grads[gid0] = _resolve_gradient(grads_raw[gid0], grads_raw)
	var stack: Array = []   # {xf, st, group: Array}
	var root_nodes: Array = []
	var root_xf := Transform2D.IDENTITY
	var root_state := {"fill": "#000000", "stroke": "none"}
	stack.append({"xf": root_xf, "st": root_state, "list": root_nodes, "tag": "root", "clip": ""})
	var in_defs := 0
	var clip_id := ""
	var clip_shapes: Dictionary = {}
	var text_state: Dictionary = {}
	while parser.read() == OK:
		var nt: int = parser.get_node_type()
		if nt == XMLParser.NODE_ELEMENT_END:
			var en: String = parser.get_node_name()
			if en == "defs":
				in_defs -= 1
			elif en == "clipPath":
				clip_id = ""
			elif en == "g" or en == "svg" or en == "a":
				if stack.size() > 1:
					var top: Dictionary = stack.pop_back()
					var grp_list: Array = top["list"]
					if en == "g" and not grp_list.is_empty():
						var g: Dictionary = D.make_group(doc, grp_list, String(top.get("name", "Group")))
						var oc: Dictionary = (top["st"] as Dictionary)
						g["op"] = float(oc.get("opacity", 1.0)) / maxf(0.0001, float((stack[stack.size() - 1]["st"] as Dictionary).get("opacity", 1.0)))
						var clip_ref: String = String(top.get("clip", ""))
						if clip_ref != "" and clip_shapes.has(clip_ref):
							var mask: Dictionary = (clip_shapes[clip_ref] as Dictionary).duplicate(true)
							D.fresh_ids(doc, mask)
							mask["fill"] = D.solid("#000000")
							grp_list.append(mask)
							g["clip"] = true
						(stack[stack.size() - 1]["list"] as Array).append(g)
					elif en == "svg" or en == "a":
						(stack[stack.size() - 1]["list"] as Array).append_array(grp_list)
			elif en == "text" and not text_state.is_empty():
				var tn: Dictionary = D.make_text(doc, text_state["x"], text_state["y"], String(text_state["text"]), text_state["size"], text_state["fill"])
				tn["bold"] = text_state["bold"]
				tn["italic"] = text_state["italic"]
				if text_state["anchor"] == "middle":
					tn["align"] = "center"
				elif text_state["anchor"] == "end":
					tn["align"] = "right"
				D.apply_xf(tn, text_state["xf"], true)
				(stack[stack.size() - 1]["list"] as Array).append(tn)
				text_state = {}
			continue
		if nt == XMLParser.NODE_TEXT:
			if not text_state.is_empty():
				var piece: String = parser.get_node_data().strip_edges()
				if piece != "":
					text_state["text"] = piece if String(text_state["text"]) == "" else String(text_state["text"]) + " " + piece
			continue
		if nt != XMLParser.NODE_ELEMENT:
			continue
		var tag: String = parser.get_node_name()
		var empty: bool = parser.is_empty()
		if tag == "defs":
			if not empty:
				in_defs += 1
			continue
		if tag == "linearGradient" or tag == "radialGradient":
			var gid: String = String(_attrs(parser).get("id", ""))
			_parse_gradient(parser, imp, tag, grads_raw)
			if grads_raw.has(gid):
				imp.grads[gid] = _resolve_gradient(grads_raw[gid], grads_raw)
			continue
		if tag == "clipPath":
			clip_id = String(_attrs(parser).get("id", ""))
			continue
		var a: Dictionary = _attrs(parser)
		var top2: Dictionary = stack[stack.size() - 1]
		var st: Dictionary = _inherit(top2["st"], a)
		var xf: Transform2D = (top2["xf"] as Transform2D) * (_parse_transform(String(a["transform"])) if a.has("transform") else Transform2D.IDENTITY)
		if tag == "svg":
			var vb: PackedStringArray = String(a.get("viewBox", "")).replace(",", " ").split(" ", false)
			var w: float = _len(String(a.get("width", "0")))
			var h: float = _len(String(a.get("height", "0")))
			if vb.size() == 4:
				var vw: float = vb[2].to_float()
				var vh: float = vb[3].to_float()
				if w <= 0.0:
					w = vw
				if h <= 0.0:
					h = vh
				var sx: float = w / maxf(vw, 0.0001)
				var sy: float = h / maxf(vh, 0.0001)
				xf = Transform2D(Vector2(sx, 0), Vector2(0, sy), Vector2(-vb[0].to_float() * sx, -vb[1].to_float() * sy))
			if w > 0.0:
				imp.size = Vector2(w, h)
			if stack.size() == 1 and root_nodes.is_empty() and top2["tag"] == "root":
				stack.append({"xf": xf, "st": st, "list": [], "tag": "svg", "clip": ""})
			else:
				stack.append({"xf": xf, "st": st, "list": [], "tag": "svg", "clip": ""})
			continue
		if tag == "g" or tag == "a":
			if not empty:
				stack.append({"xf": xf, "st": st, "list": [], "tag": tag, "clip": _clip_ref(a), "name": String(a.get("id", "Group"))})
			continue
		var node: Dictionary = {}
		var fill: Dictionary = _fill_of(imp, st, false)
		var stroke: Dictionary = _stroke_of(st)
		match tag:
			"rect":
				var rx: float = _len(String(a.get("rx", a.get("ry", "0"))))
				node = D.make_rect(doc, _len(String(a.get("x", "0"))), _len(String(a.get("y", "0"))), _len(String(a.get("width", "0"))), _len(String(a.get("height", "0"))), fill, stroke, rx)
			"circle":
				var r: float = _len(String(a.get("r", "0")))
				node = D.make_ellipse(doc, _len(String(a.get("cx", "0"))), _len(String(a.get("cy", "0"))), r, r, fill, stroke)
			"ellipse":
				node = D.make_ellipse(doc, _len(String(a.get("cx", "0"))), _len(String(a.get("cy", "0"))), _len(String(a.get("rx", "0"))), _len(String(a.get("ry", "0"))), fill, stroke)
			"line":
				var lp := PackedVector2Array([Vector2(_len(String(a.get("x1", "0"))), _len(String(a.get("y1", "0")))), Vector2(_len(String(a.get("x2", "0"))), _len(String(a.get("y2", "0"))))])
				node = D.make_path(doc, [M.sub_from_poly(lp, false)], D.no_fill(), stroke, "Line")
			"polyline", "polygon":
				var pp := PackedVector2Array()
				var nums: PackedStringArray = String(a.get("points", "")).replace(",", " ").split(" ", false)
				for i in range(0, nums.size() - 1, 2):
					pp.append(Vector2(nums[i].to_float(), nums[i + 1].to_float()))
				node = D.make_path(doc, [M.sub_from_poly(pp, tag == "polygon")], fill, stroke, "Polygon" if tag == "polygon" else "Polyline")
			"path":
				var subs: Array = parse_path(String(a.get("d", "")))
				if not subs.is_empty():
					node = D.make_path(doc, subs, fill, stroke, String(a.get("id", "Path")))
			"image":
				var href: String = String(a.get("href", a.get("xlink:href", "")))
				if href.begins_with("data:image") and href.find("base64,") >= 0:
					var b64: String = href.substr(href.find("base64,") + 7)
					var key: String = "img%d" % D.new_id(doc)
					if not doc.has("images"):
						doc["images"] = {}
					doc["images"][key] = b64
					var im: Dictionary = D.base_node(doc, "image", "Image")
					im["x"] = _len(String(a.get("x", "0")))
					im["y"] = _len(String(a.get("y", "0")))
					im["w"] = _len(String(a.get("width", "100")))
					im["h"] = _len(String(a.get("height", "100")))
					im["img"] = key
					node = im
			"text":
				if not empty:
					var fs: float = _len(String(st.get("font-size", "16")))
					text_state = {"x": _len(String(a.get("x", "0"))), "y": _len(String(a.get("y", "0"))), "text": "", "size": fs, "fill": fill,
						"bold": String(st.get("font-weight", "")) in ["bold", "700", "800", "900"], "italic": String(st.get("font-style", "")) == "italic",
						"anchor": String(st.get("text-anchor", "start")), "xf": xf}
				continue
		if node.is_empty():
			continue
		if st.has("opacity"):
			node["op"] = float(st["opacity"]) / maxf(0.0001, float((top2["st"] as Dictionary).get("opacity", 1.0)))
		D.apply_xf(node, xf, true)
		# gradient units: userSpaceOnUse is not tracked; objectBoundingBox values are used as they are
		if clip_id != "":
			clip_shapes[clip_id] = node
			continue
		if in_defs > 0:
			continue
		var own_clip: String = _clip_ref(a)
		if own_clip != "" and clip_shapes.has(own_clip):
			var mask2: Dictionary = (clip_shapes[own_clip] as Dictionary).duplicate(true)
			D.fresh_ids(doc, mask2)
			mask2["fill"] = D.solid("#000000")
			var cg: Dictionary = D.make_group(doc, [node, mask2], "Clip Group")
			cg["clip"] = true
			node = cg
		(top2["list"] as Array).append(node)
	while stack.size() > 1:
		var t2: Dictionary = stack.pop_back()
		(stack[stack.size() - 1]["list"] as Array).append_array(t2["list"])
	return {"nodes": stack[0]["list"], "w": imp.size.x, "h": imp.size.y}


static func _clip_ref(a: Dictionary) -> String:
	var c: String = String(a.get("clip-path", ""))
	if c.begins_with("url(#"):
		return c.substr(5, c.find(")") - 5)
	return ""
