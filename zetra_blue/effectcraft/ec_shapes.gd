@tool
extends RefCounted
## Shape layers: geometry (rectangle, ellipse, polygon, star, line, radial ticks, free path), trim paths,
## dashes, and drawing. Shapes are centred on the layer origin.


static func _arc(out: PackedVector2Array, c: Vector2, r: float, a0: float, a1: float, steps: int) -> void:
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / float(steps))
		out.append(c + Vector2(cos(a), sin(a)) * r)


## Outline points of a shape and whether it is closed. Not used for ticks (see tick_segments).
static func outline(sh: Dictionary, ev: Dictionary) -> Dictionary:
	var kind := String(sh["kind"])
	var size: Vector2 = ev.get("size", Vector2(200, 200))
	var pts := PackedVector2Array()
	var closed := true
	match kind:
		"rect":
			var hw := size.x * 0.5
			var hh := size.y * 0.5
			var r := clampf(float(ev.get("roundness", 0.0)), 0.0, minf(hw, hh))
			if r < 0.5:
				pts = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
			else:
				var st := 8
				_arc(pts, Vector2(hw - r, -hh + r), r, -PI * 0.5, 0.0, st)
				_arc(pts, Vector2(hw - r, hh - r), r, 0.0, PI * 0.5, st)
				_arc(pts, Vector2(-hw + r, hh - r), r, PI * 0.5, PI, st)
				_arc(pts, Vector2(-hw + r, -hh + r), r, PI, PI * 1.5, st)
		"ellipse":
			var rx := size.x * 0.5
			var ry := size.y * 0.5
			var steps := clampi(int(maxf(rx, ry) * 0.5), 32, 160)
			for i in steps:
				var a := TAU * float(i) / float(steps)
				pts.append(Vector2(cos(a) * rx, sin(a) * ry))
		"polygon":
			var n := clampi(int(round(float(ev.get("points", 5.0)))), 3, 100)
			for i in n:
				var a := -PI * 0.5 + TAU * float(i) / float(n)
				pts.append(Vector2(cos(a) * size.x * 0.5, sin(a) * size.y * 0.5))
		"star":
			var n2 := clampi(int(round(float(ev.get("points", 5.0)))), 3, 100)
			var ratio := clampf(float(ev.get("inner", 50.0)) / 100.0, 0.0, 1.0)
			for i in n2 * 2:
				var a2 := -PI * 0.5 + PI * float(i) / float(n2)
				var k := 1.0 if i % 2 == 0 else ratio
				pts.append(Vector2(cos(a2) * size.x * 0.5 * k, sin(a2) * size.y * 0.5 * k))
		"line":
			pts = PackedVector2Array([Vector2(-size.x * 0.5, 0), Vector2(size.x * 0.5, 0)])
			closed = false
		"path":
			for p in sh.get("pts", []):
				pts.append(p)
			closed = bool(sh.get("closed", true))
	return {"pts": pts, "closed": closed}


static func tick_segments(ev: Dictionary) -> Array:
	var size: Vector2 = ev.get("size", Vector2(400, 400))
	var n := clampi(int(round(float(ev.get("points", 60.0)))), 1, 720)
	var inner := clampf(float(ev.get("inner", 90.0)) / 100.0, 0.0, 1.0)
	var out: Array = []
	for i in n:
		var a := -PI * 0.5 + TAU * float(i) / float(n)
		var d := Vector2(cos(a), sin(a))
		out.append([d * Vector2(size.x, size.y) * 0.5 * inner, d * Vector2(size.x, size.y) * 0.5])
	return out


static func bounds(sh: Dictionary, ev: Dictionary) -> Rect2:
	var kind := String(sh["kind"])
	if kind == "path":
		var pts: Array = sh.get("pts", [])
		if pts.is_empty():
			return Rect2(-20, -20, 40, 40)
		var r := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		return r.grow(maxf(2.0, float(ev.get("stroke_w", 0.0)) * 0.5))
	var size: Vector2 = ev.get("size", Vector2(200, 200))
	var pad := float(ev.get("stroke_w", 0.0)) * 0.5 if (bool(sh["stroke_on"]) or kind == "line" or kind == "ticks") else 0.0
	var rr := Rect2(-size * 0.5, size).grow(pad)
	if kind == "line":
		rr = Rect2(-size.x * 0.5, -maxf(pad, 4.0), size.x, maxf(pad, 4.0) * 2.0)
	return rr


static func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


## The part of a polyline between distances d0 and d1 along it.
static func _slice(pts: PackedVector2Array, d0: float, d1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if d1 <= d0 or pts.size() < 2:
		return out
	var acc := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var s0 := acc
		var s1 := acc + seg
		if s1 > d0 and s0 < d1 and seg > 0.0:
			var ta := clampf((d0 - s0) / seg, 0.0, 1.0)
			var tb := clampf((d1 - s0) / seg, 0.0, 1.0)
			var pa := a.lerp(b, ta)
			var pb := a.lerp(b, tb)
			if out.is_empty() or out[out.size() - 1].distance_to(pa) > 0.01:
				out.append(pa)
			out.append(pb)
		acc = s1
	return out


## Trim paths, then dashes. Returns an Array of PackedVector2Array pieces to stroke.
static func stroke_pieces(pts_in: PackedVector2Array, closed: bool, ev: Dictionary) -> Array:
	var pts := pts_in
	if closed and pts.size() > 0:
		pts = pts.duplicate()
		pts.append(pts[0])
	var total := _length(pts)
	if total <= 0.0:
		return []
	var ts := clampf(float(ev.get("trim_start", 0.0)), 0.0, 100.0) / 100.0
	var te := clampf(float(ev.get("trim_end", 100.0)), 0.0, 100.0) / 100.0
	var off := float(ev.get("trim_offset", 0.0)) / 360.0
	var pieces: Array = []
	var lo := minf(ts, te)
	var hi := maxf(ts, te)
	if hi - lo <= 0.0:
		return []
	if lo <= 0.0 and hi >= 1.0 and absf(off) < 0.0001:
		pieces.append(pts)
	else:
		var a := lo + off
		var b := hi + off
		if closed:
			a = fposmod(a, 1.0)
			b = a + (hi - lo)
			if b > 1.0:
				pieces.append(_slice(pts, a * total, total))
				pieces.append(_slice(pts, 0.0, (b - 1.0) * total))
			else:
				pieces.append(_slice(pts, a * total, b * total))
		else:
			pieces.append(_slice(pts, clampf(a, 0.0, 1.0) * total, clampf(b, 0.0, 1.0) * total))
	var dash := float(ev.get("dash", 0.0))
	if dash <= 0.0:
		return pieces
	var gap := maxf(0.0, float(ev.get("gap", 0.0)))
	var dashed: Array = []
	for pc in pieces:
		var l := _length(pc)
		var d := 0.0
		var guard := 0
		while d < l and guard < 4000:
			var seg := _slice(pc, d, minf(d + dash, l))
			if seg.size() >= 2:
				dashed.append(seg)
			d += dash + gap
			guard += 1
			if dash + gap <= 0.01:
				break
	return dashed


static func draw(ci: CanvasItem, layer: Dictionary, ev: Dictionary) -> void:
	var sh: Dictionary = layer["shape"]
	var kind := String(sh["kind"])
	var sw := float(ev.get("stroke_w", 0.0))
	var scol: Color = ev.get("stroke", Color.WHITE)
	if kind == "ticks":
		var segs := tick_segments(ev)
		var ts := clampf(float(ev.get("trim_start", 0.0)), 0.0, 100.0) / 100.0
		var te := clampf(float(ev.get("trim_end", 100.0)), 0.0, 100.0) / 100.0
		var n := segs.size()
		for i in n:
			var f := float(i) / float(n)
			if f < ts or f >= te - 0.000001:
				continue
			ci.draw_line(segs[i][0], segs[i][1], scol, maxf(sw, 0.5), true)
		return
	var o := outline(sh, ev)
	var pts: PackedVector2Array = o["pts"]
	var closed: bool = o["closed"]
	if pts.size() < 2:
		return
	if bool(sh["fill_on"]) and closed and pts.size() >= 3:
		var fcol: Color = ev.get("fill", Color.WHITE)
		if not Geometry2D.triangulate_polygon(pts).is_empty():
			ci.draw_colored_polygon(pts, fcol)
	if (bool(sh["stroke_on"]) or kind == "line") and sw > 0.0:
		for pc in stroke_pieces(pts, closed, ev):
			var pcs: PackedVector2Array = pc
			if pcs.size() >= 2:
				ci.draw_polyline(pcs, scol, sw, true)
