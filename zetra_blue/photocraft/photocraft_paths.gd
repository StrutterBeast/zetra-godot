@tool
extends RefCounted
## Paths for PhotoCraft: anchor points joined by straight lines or by a smooth Catmull-Rom curve,
## flattened to a polyline that can be stroked, filled or turned into a selection.

const SEGMENTS := 12


static func flatten(pts: Array, closed: bool, smooth: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	if n == 0:
		return out
	if n < 3 or not smooth:
		for p in pts:
			out.append(p)
		if closed and n >= 2:
			out.append(pts[0])
		return out
	var last := n if closed else n - 1
	for i in last:
		var p0: Vector2 = pts[(i - 1 + n) % n] if (closed or i > 0) else pts[0]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var p3: Vector2 = pts[(i + 2) % n] if (closed or i + 2 < n) else pts[n - 1]
		for s in SEGMENTS:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(s) / float(SEGMENTS)))
	out.append(pts[0] if closed else pts[n - 1])
	return out
