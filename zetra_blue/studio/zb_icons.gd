@tool
extends RefCounted
## Small generated tool icons (drawn in code, no image files), in the same style as PhotoCraft's tool icons.
## PaintCraft and BleCraft ask for these by the editor-icon names they already use (Edit, Eraser, ToolMove ...),
## so their buttons show a picture instead of the letter that appears when Godot has no icon of that name.
## Original code.

const COL := Color(0.88, 0.9, 0.95)
const SS := 4   # drawn at 4x and scaled down, which smooths the edges

static var _cache: Dictionary = {}


## Names this file can draw.
const NAMES := ["Edit", "Eraser", "Bucket", "ColorPick", "UndoRedo", "Redo", "Add", "Duplicate", "MoveUp",
	"MoveDown", "Clear", "Remove", "ToolSelect", "ToolMove", "ToolRotate", "ToolScale", "Node", "Folder",
	"MeshInstance3D", "Camera3D", "OmniLight3D"]


static func make(icon_name: String) -> Texture2D:
	if not NAMES.has(icon_name):
		return null
	var scale := 1.0
	if Engine.is_editor_hint():
		scale = maxf(1.0, EditorInterface.get_editor_scale())
	var key := "%s@%s" % [icon_name, scale]
	if _cache.has(key):
		return _cache[key]
	var s := int(16.0 * scale)
	var big := s * SS
	var img := Image.create(big, big, false, Image.FORMAT_RGBA8)
	var u := float(big) / 16.0
	_draw(img, icon_name, u)
	img.resize(s, s, Image.INTERPOLATE_LANCZOS)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _v(u: float, x: float, y: float) -> Vector2:
	return Vector2(x, y) * u


static func _put(img: Image, x: int, y: int) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, COL)


static func _line(img: Image, a: Vector2, b: Vector2, t: float) -> void:
	var r := t * 0.5
	var lo := Vector2(minf(a.x, b.x) - r - 1, minf(a.y, b.y) - r - 1)
	var hi := Vector2(maxf(a.x, b.x) + r + 1, maxf(a.y, b.y) + r + 1)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var k := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			if p.distance_to(a + ab * k) <= r:
				_put(img, x, y)


static func _poly(img: Image, pts: Array, t: float, closed: bool = true) -> void:
	for i in range(pts.size() - 1):
		_line(img, pts[i], pts[i + 1], t)
	if closed and pts.size() > 2:
		_line(img, pts[pts.size() - 1], pts[0], t)


static func _fill(img: Image, pts: Array) -> void:
	var packed := PackedVector2Array()
	for p in pts:
		packed.append(p)
	var tri := Geometry2D.triangulate_polygon(packed)
	for i in range(0, tri.size(), 3):
		var a := packed[tri[i]]
		var b := packed[tri[i + 1]]
		var c := packed[tri[i + 2]]
		var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
		var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
		for y in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				if Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), a, b, c):
					_put(img, x, y)


static func _disc(img: Image, c: Vector2, r: float, t: float = 0.0) -> void:
	for y in range(int(c.y - r - t) - 1, int(c.y + r + t) + 2):
		for x in range(int(c.x - r - t) - 1, int(c.x + r + t) + 2):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if (t <= 0.0 and d <= r) or (t > 0.0 and absf(d - r) <= t * 0.5):
				_put(img, x, y)


static func _arc(u: float, cx: float, cy: float, r: float, from_deg: float, to_deg: float, steps: int = 18) -> Array:
	var pts: Array = []
	for i in range(steps + 1):
		var a := deg_to_rad(lerpf(from_deg, to_deg, float(i) / float(steps)))
		pts.append(_v(u, cx + r * cos(a), cy + r * sin(a)))
	return pts


static func _draw(img: Image, n: String, u: float) -> void:
	var t := 1.5 * u
	match n:
		"Edit":   # brush
			_line(img, _v(u, 6.5, 9.5), _v(u, 13, 3), 2.4 * u)
			_poly(img, [_v(u, 5.2, 8.2), _v(u, 7.8, 10.8)], 2.8 * u, false)
			_disc(img, _v(u, 4.2, 11.8), 2.3 * u)
		"Eraser":
			_poly(img, [_v(u, 2.5, 10), _v(u, 9, 3.5), _v(u, 14, 8.5), _v(u, 8, 14), _v(u, 5.5, 13.5)], t * 0.9)
			_line(img, _v(u, 5.5, 7), _v(u, 11, 12.5), t * 0.9)
		"Bucket":
			_poly(img, [_v(u, 3, 8), _v(u, 8, 3), _v(u, 12.5, 7.5), _v(u, 7.5, 12.5)], t * 0.9)
			_line(img, _v(u, 4.5, 6.5), _v(u, 9.5, 11.5), t * 0.8)
			_disc(img, _v(u, 13.5, 11.5), 1.7 * u)
		"ColorPick":
			_line(img, _v(u, 3.5, 12.5), _v(u, 10, 6), t * 1.5)
			_disc(img, _v(u, 12, 4), 2.3 * u)
			_line(img, _v(u, 3.5, 12.5), _v(u, 2.5, 14), t)
		"UndoRedo", "Redo":
			var flip := n == "Redo"
			var pts: Array = [_v(u, 12, 12), _v(u, 12.4, 8.4), _v(u, 10.2, 5.8), _v(u, 6.6, 5.6)]
			var head: Array = [_v(u, 6.8, 2.8), _v(u, 3.4, 5.6), _v(u, 6.8, 8.4)]
			if flip:
				for i in pts.size():
					pts[i] = Vector2(16.0 * u - pts[i].x, pts[i].y)
				for i in head.size():
					head[i] = Vector2(16.0 * u - head[i].x, head[i].y)
			_poly(img, pts, t, false)
			_fill(img, head)
		"Add":
			_line(img, _v(u, 8, 3), _v(u, 8, 13), 1.9 * u)
			_line(img, _v(u, 3, 8), _v(u, 13, 8), 1.9 * u)
		"Duplicate":
			_poly(img, [_v(u, 2.5, 6), _v(u, 9, 6), _v(u, 9, 13), _v(u, 2.5, 13)], t * 0.9)
			_poly(img, [_v(u, 6, 3), _v(u, 13.5, 3), _v(u, 13.5, 10)], t * 0.9, false)
		"MoveUp", "MoveDown":
			var d := -1.0 if n == "MoveUp" else 1.0
			var cy := 8.0
			_line(img, _v(u, 8, cy - d * 5), _v(u, 8, cy + d * 5), 1.8 * u)
			_fill(img, [_v(u, 3.8, cy + d * 0.5 - d * 0), _v(u, 8, cy + d * 5.5), _v(u, 12.2, cy + d * 0.5)])
		"Clear":
			_disc(img, _v(u, 8, 8), 5.5 * u, 1.5 * u)
			_line(img, _v(u, 4.3, 11.7), _v(u, 11.7, 4.3), 1.5 * u)
		"Remove":
			_line(img, _v(u, 4, 4), _v(u, 12, 12), 1.9 * u)
			_line(img, _v(u, 12, 4), _v(u, 4, 12), 1.9 * u)
		"ToolSelect":
			_fill(img, [_v(u, 4, 2), _v(u, 4, 13.2), _v(u, 6.8, 10.4), _v(u, 9.3, 14.6), _v(u, 11.3, 13.6), _v(u, 8.9, 9.4), _v(u, 12.8, 9.2)])
		"ToolMove":
			_line(img, _v(u, 8, 2.5), _v(u, 8, 13.5), t)
			_line(img, _v(u, 2.5, 8), _v(u, 13.5, 8), t)
			_poly(img, [_v(u, 6, 4.4), _v(u, 8, 2), _v(u, 10, 4.4)], t, false)
			_poly(img, [_v(u, 6, 11.6), _v(u, 8, 14), _v(u, 10, 11.6)], t, false)
			_poly(img, [_v(u, 4.4, 6), _v(u, 2, 8), _v(u, 4.4, 10)], t, false)
			_poly(img, [_v(u, 11.6, 6), _v(u, 14, 8), _v(u, 11.6, 10)], t, false)
		"ToolRotate":
			_poly(img, _arc(u, 8, 8, 5.2, 30, 320), t, false)
			_fill(img, [_v(u, 8.4 + 4.5, 2.2), _v(u, 14.4, 6.2), _v(u, 9.6, 6.8)])
		"ToolScale":
			_poly(img, [_v(u, 2.5, 6.5), _v(u, 9.5, 6.5), _v(u, 9.5, 13.5), _v(u, 2.5, 13.5)], t * 0.9)
			_line(img, _v(u, 7, 9), _v(u, 13, 3), t * 0.9)
			_fill(img, [_v(u, 9, 2.5), _v(u, 13.8, 2.2), _v(u, 13.5, 7)])
		"Node":
			_disc(img, _v(u, 8, 8), 4.6 * u, 1.6 * u)
		"Folder":
			_poly(img, [_v(u, 2, 4.5), _v(u, 6.2, 4.5), _v(u, 7.6, 6.2), _v(u, 14, 6.2), _v(u, 14, 13), _v(u, 2, 13)], t * 0.9)
		"MeshInstance3D":
			var hex := _arc(u, 8, 8, 6.2, -90, 270, 6)
			hex.pop_back()
			_poly(img, hex, t * 0.8)
			_line(img, _v(u, 8, 8), hex[0], t * 0.8)
			_line(img, _v(u, 8, 8), hex[2], t * 0.8)
			_line(img, _v(u, 8, 8), hex[4], t * 0.8)
		"Camera3D":
			_poly(img, [_v(u, 2, 5), _v(u, 10, 5), _v(u, 10, 12), _v(u, 2, 12)], t * 0.9)
			_fill(img, [_v(u, 10.8, 8.5), _v(u, 14.5, 5.5), _v(u, 14.5, 11.5)])
		"OmniLight3D":
			_disc(img, _v(u, 8, 8), 2.8 * u)
			for i in 8:
				var a := TAU * float(i) / 8.0
				_line(img, _v(u, 8 + 4.6 * cos(a), 8 + 4.6 * sin(a)), _v(u, 8 + 6.6 * cos(a), 8 + 6.6 * sin(a)), t * 0.8)
