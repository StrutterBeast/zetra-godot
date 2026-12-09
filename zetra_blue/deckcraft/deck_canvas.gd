@tool
extends Control
## DeckCraft canvas: draws a slide and, depending on `mode`, edits it ("edit"), shows a thumbnail ("thumb") or plays the
## slide show ("show") with slide transitions and object animations.

const Themes := preload("res://addons/zetra_blue/deckcraft/deck_themes.gd")

signal selection_changed
signal about_to_change
signal changed
signal edit_requested(index: int)
signal clicked
signal finished

var deck: Dictionary = {}
var index := 0
var selected := -1
var mode := "edit"
var highlight := false
var show_grid := false
var solo := -1                    # -1 normal; >= 0 draws only that item to fill the control; -2 draws only the pen drawing
var ink_tool: Dictionary = {}     # {} = select; else {"color": "#000000", "width": 3.0, "alpha": 1.0, "eraser": false}
var use_timings := false
var rehearse := false

var _k := 1.0
var _off := Vector2.ZERO
var _drag := ""
var _drag_handle := 0
var _grab := Vector2.ZERO
var _orig := Rect2()
var _tex: Dictionary = {}
var _fonts: Dictionary = {}
# slide show state
var _prev_index := -1
var _trans_t := 1.0
var _trans: Dictionary = {}
var _steps: Array = []
var _step_pos := 0
var _delays: Dictionary = {}
var _anim_start: Dictionary = {}
var _slide_started := 0
var _auto_done := false
var _media_nodes: Array = []
var _stroke: Dictionary = {}


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	if mode == "show":
		set_process(true)


func _slide_size() -> Vector2:
	var s: Array = deck.get("size", [1280, 720])
	return Vector2(float(s[0]), float(s[1]))


func _slides() -> Array:
	return deck.get("slides", [])


func _items() -> Array:
	var sl := _slides()
	if index < 0 or index >= sl.size():
		return []
	return (sl[index] as Dictionary)["items"]


func refresh() -> void:
	queue_redraw()


func to_slide(p: Vector2) -> Vector2:
	return (p - _off) / _k


func slide_rect_to_canvas(r: Rect2) -> Rect2:
	return Rect2(_off + r.position * _k, r.size * _k)


# --- fonts ------------------------------------------------------------------------------------------

func _font(bold: bool, italic: bool) -> Font:
	var key := "%s%s" % [bold, italic]
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 0.8 if bold else 0.0
		if italic:
			f.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
		_fonts[key] = f
	return _fonts[key]


func _texture(it: Dictionary) -> Texture2D:
	var uid := int(it.get("uid", 0))
	var src := String(it.get("image", ""))
	var key := "%d:%d" % [uid, src.hash()]
	if _tex.has(key):
		return _tex[key]
	var img := Image.new()
	var ok := false
	if src.begins_with("data:"):
		var bytes := Marshalls.base64_to_raw(src.get_slice(",", 1))
		var kind := src.get_slice(";", 0).trim_prefix("data:")
		if kind.ends_with("png"):
			ok = img.load_png_from_buffer(bytes) == OK
		elif kind.ends_with("webp"):
			ok = img.load_webp_from_buffer(bytes) == OK
		else:
			ok = img.load_jpg_from_buffer(bytes) == OK
	var t: Texture2D = null
	if ok:
		t = ImageTexture.create_from_image(img)
	_tex[key] = t
	return t


# --- drawing ----------------------------------------------------------------------------------------

func _draw() -> void:
	if deck.is_empty() or _slides().is_empty():
		return
	var s := _slide_size()
	if solo != -1:
		if solo == -2:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(size.x / s.x, size.y / s.y))
			_draw_ink(index)
		elif solo < _items().size():
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_draw_item(_items()[solo], Themes.get_theme(String(deck.get("theme", "deckcraft"))), 1.0, Vector2.ZERO, 1.0, false, Rect2(Vector2.ZERO, size))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	_update_layout()
	if mode == "show":
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.93, 0.94) if mode == "edit" else Color(0.96, 0.96, 0.97))
	if mode == "show" and _trans_t < 1.0 and _prev_index >= 0 and _prev_index < _slides().size():
		var t := _trans_t
		match String(_trans.get("type", "none")):
			"fade":
				_draw_slide(_prev_index, s, 1.0, Vector2.ZERO, 1.0)
				_draw_slide(index, s, t, Vector2.ZERO, 1.0)
			"push":
				_draw_slide(_prev_index, s, 1.0, Vector2(-s.x * t, 0.0), 1.0)
				_draw_slide(index, s, 1.0, Vector2(s.x * (1.0 - t), 0.0), 1.0)
			"cover":
				_draw_slide(_prev_index, s, 1.0, Vector2.ZERO, 1.0)
				_draw_slide(index, s, 1.0, Vector2(s.x * (1.0 - t), 0.0), 1.0)
			"zoom":
				_draw_slide(_prev_index, s, 1.0, Vector2.ZERO, 1.0)
				_draw_slide(index, s, t, Vector2.ZERO, 0.75 + 0.25 * t)
			_:
				_draw_slide(index, s, 1.0, Vector2.ZERO, 1.0)
	else:
		_draw_slide(index, s, 1.0, Vector2.ZERO, 1.0)
	draw_set_transform(_off, 0.0, Vector2(_k, _k))
	if mode == "edit":
		if show_grid:
			var step := 80.0
			var x := step
			while x < s.x:
				draw_line(Vector2(x, 0), Vector2(x, s.y), Color(0, 0, 0, 0.12), 1.0 / _k)
				x += step
			var y := step
			while y < s.y:
				draw_line(Vector2(0, y), Vector2(s.x, y), Color(0, 0, 0, 0.12), 1.0 / _k)
				y += step
		var items := _items()
		if selected >= 0 and selected < items.size():
			var r := _rect(items[selected])
			draw_rect(r, Color("e0591a"), false, 2.0 / _k)
			for c in _corners(r):
				var hs := 9.0 / _k
				draw_rect(Rect2(c - Vector2(hs, hs) * 0.5, Vector2(hs, hs)), Color.WHITE)
				draw_rect(Rect2(c - Vector2(hs, hs) * 0.5, Vector2(hs, hs)), Color("e0591a"), false, 1.5 / _k)
	if highlight:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(Vector2.ZERO, size), Color("e0591a"), false, 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _update_layout() -> void:
	var s := _slide_size()
	_k = minf(size.x / s.x, size.y / s.y)
	_off = (size - s * _k) * 0.5


func _rect(it: Dictionary) -> Rect2:
	return Rect2(float(it["x"]), float(it["y"]), float(it["w"]), float(it["h"]))


func _corners(r: Rect2) -> Array:
	return [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]


func _draw_slide(i: int, s: Vector2, alpha: float, shift: Vector2, sc: float) -> void:
	var slide: Dictionary = _slides()[i]
	var th := Themes.get_theme(String(deck.get("theme", "deckcraft")))
	var c := s * 0.5
	draw_set_transform(_off + (shift + c - c * sc) * _k, 0.0, Vector2(_k * sc, _k * sc))
	var bg_src := String(slide.get("bg", ""))
	var bg := Color.from_string(bg_src if bg_src != "" else String(th["bg"]), Color.WHITE)
	bg.a *= alpha
	draw_rect(Rect2(Vector2.ZERO, s), bg)
	for n in (slide["items"] as Array).size():
		var it: Dictionary = (slide["items"] as Array)[n]
		var st := {"visible": true, "alpha": 1.0, "shift": Vector2.ZERO, "scale": 1.0}
		if mode == "show" and i == index:
			st = _anim_state(it, s)
		if not bool(st["visible"]):
			continue
		_draw_item(it, th, alpha * float(st["alpha"]), st["shift"], float(st["scale"]), i == index and mode == "edit")
	_draw_ink(i)


func _draw_item(it: Dictionary, th: Dictionary, alpha: float, shift: Vector2, sc: float, editing: bool, rect_override: Rect2 = Rect2()) -> void:
	var r := rect_override if rect_override.size != Vector2.ZERO else _rect(it)
	r.position += shift
	if sc != 1.0:
		r = Rect2(r.get_center() - r.size * sc * 0.5, r.size * sc)
	var accent := Color.from_string(Themes.accent(String(deck.get("theme", "deckcraft"))), Color.BLUE)
	match String(it["type"]):
		"shape":
			var fill_src := String(it.get("fill", ""))
			var fill := Color.from_string(fill_src if fill_src != "" else Themes.accent(String(deck.get("theme", "deckcraft"))), accent)
			fill.a *= alpha
			match String(it.get("shape", "rect")):
				"ellipse":
					var pts := PackedVector2Array()
					for q in 48:
						var a := TAU * q / 48.0
						pts.append(r.get_center() + Vector2(cos(a) * r.size.x * 0.5, sin(a) * r.size.y * 0.5))
					draw_colored_polygon(pts, fill)
				"triangle":
					draw_colored_polygon(PackedVector2Array([Vector2(r.get_center().x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), fill)
				"rounded":
					var sb := StyleBoxFlat.new()
					sb.bg_color = fill
					sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.18))
					draw_style_box(sb, r)
				_:
					draw_rect(r, fill)
		"table":
			_draw_table(it, r, th, alpha)
		"chart":
			_draw_chart(it, r, th, alpha)
		"media":
			_draw_media(it, r, alpha)
		"image":
			var t := _texture(it)
			if t != null:
				draw_texture_rect(t, r, false, Color(1, 1, 1, alpha))
			else:
				draw_rect(r, Color(0.7, 0.7, 0.75, alpha), false, 2.0)
	if String(it["type"]) in ["table", "chart", "media"]:
		return
	var text := String(it.get("text", ""))
	if text == "":
		if editing and String(it.get("placeholder", "")) != "":
			draw_rect(r, Color(0.5, 0.5, 0.55, 0.7), false, 1.0 / _k)
			var prompt := {"title": "Click to add title", "subtitle": "Click to add subtitle", "body": "Click to add text"}.get(String(it["placeholder"]), "")
			_draw_text(String(prompt), it, r, Color(0.35, 0.35, 0.38, 0.6), true)
		return
	var col_src := String(it.get("color", ""))
	var col := Color.from_string(col_src if col_src != "" else String(th["text"]), Color.BLACK)
	col.a *= alpha
	_draw_text(text, it, r, col, false)


func _draw_text(text: String, it: Dictionary, r: Rect2, col: Color, prompt: bool) -> void:
	var font := _font(bool(it.get("bold", false)), bool(it.get("italic", false)))
	var fs := int(float(it.get("size", 28)) * (r.size.x / maxf(float(it["w"]), 1.0) if r.size.x != float(it["w"]) else 1.0))
	var pad := 10.0
	var width := maxf(r.size.x - pad * 2.0, 10.0)
	var align: HorizontalAlignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][clampi(int(it.get("align", 0)), 0, 2)]
	var h := font.get_multiline_string_size(text, align, width, fs).y
	var y := r.position.y + font.get_ascent(fs)
	if String(it.get("placeholder", "")) in ["title", "subtitle"] or String(it["type"]) == "shape":
		y += maxf((r.size.y - h) * 0.5, 0.0)
	else:
		y += pad * 0.5
	draw_multiline_string(font, Vector2(r.position.x + pad, y), text, align, width, fs, -1, col)
	if bool(it.get("underline", false)) and not prompt and not text.contains("\n"):
		var w := minf(font.get_string_size(text, align, width, fs).x, width)
		var x0 := r.position.x + pad
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			x0 += (width - w) * 0.5
		elif align == HORIZONTAL_ALIGNMENT_RIGHT:
			x0 += width - w
		draw_line(Vector2(x0, y + 4.0), Vector2(x0 + w, y + 4.0), col, maxf(fs * 0.06, 1.0))


# --- tables, charts, media, pen drawing -------------------------------------------------------------

func _csv(text: String) -> Array:
	var rows: Array = []
	for l in text.split("\n"):
		if l.strip_edges() == "":
			continue
		var cells: Array = []
		for c in l.split(","):
			cells.append(c.strip_edges())
		rows.append(cells)
	return rows


func _text_color(it: Dictionary, th: Dictionary, alpha: float) -> Color:
	var src := String(it.get("color", ""))
	var c := Color.from_string(src if src != "" else String(th["text"]), Color.BLACK)
	c.a *= alpha
	return c


func _accent_color(i: int, alpha: float) -> Color:
	var c := Color.from_string(Themes.accent(String(deck.get("theme", "deckcraft")), i), Color.BLUE)
	c.a *= alpha
	return c


func _draw_table(it: Dictionary, r: Rect2, th: Dictionary, alpha: float) -> void:
	var rows := _csv(String(it.get("text", "")))
	if rows.is_empty():
		draw_rect(r, Color(0.6, 0.6, 0.65, alpha), false, 2.0)
		return
	var ncols := 1
	for row in rows:
		ncols = maxi(ncols, (row as Array).size())
	var cw := r.size.x / ncols
	var rh := r.size.y / rows.size()
	var fs := int(float(it.get("size", 20)) * r.size.x / maxf(float(it["w"]), 1.0))
	var line := Color(0.5, 0.5, 0.55, alpha)
	for ri in rows.size():
		var font := _font(ri == 0, false)
		for ci in ncols:
			var cell := Rect2(r.position + Vector2(ci * cw, ri * rh), Vector2(cw, rh))
			if ri == 0:
				draw_rect(cell, _accent_color(0, alpha))
			draw_rect(cell, line, false, 1.0)
			var txt := String((rows[ri] as Array)[ci]) if ci < (rows[ri] as Array).size() else ""
			var col := Color(1, 1, 1, alpha) if ri == 0 else _text_color(it, th, alpha)
			draw_string(font, Vector2(cell.position.x + 8.0, cell.position.y + (rh + font.get_ascent(fs) - font.get_descent(fs)) * 0.5), txt, HORIZONTAL_ALIGNMENT_LEFT, maxf(cw - 16.0, 8.0), fs, col)


## Chart data text: an optional first line "# Title", then lines "label, value".
func _chart_data(text: String) -> Dictionary:
	var title := ""
	var labels: Array = []
	var values: Array = []
	for l in text.split("\n"):
		var line := l.strip_edges()
		if line == "":
			continue
		if line.begins_with("#"):
			title = line.trim_prefix("#").strip_edges()
			continue
		var at := line.rfind(",")
		if at < 0:
			continue
		labels.append(line.substr(0, at).strip_edges())
		values.append(maxf(float(line.substr(at + 1).strip_edges()), 0.0))
	return {"title": title, "labels": labels, "values": values}


func _draw_chart(it: Dictionary, r: Rect2, th: Dictionary, alpha: float) -> void:
	var d := _chart_data(String(it.get("text", "")))
	var labels: Array = d["labels"]
	var values: Array = d["values"]
	var tcol := _text_color(it, th, alpha)
	var font := _font(false, false)
	var fs := maxi(int(float(it.get("size", 18)) * r.size.x / maxf(float(it["w"]), 1.0)), 8)
	var top := 0.0
	if String(d["title"]) != "":
		draw_string(_font(true, false), r.position + Vector2(0.0, fs), String(d["title"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fs + 4, tcol)
		top = fs * 1.8
	var area := Rect2(r.position + Vector2(0.0, top), r.size - Vector2(0.0, top))
	if values.is_empty():
		draw_rect(r, Color(0.6, 0.6, 0.65, alpha), false, 2.0)
		return
	var vmax := 0.0
	var total := 0.0
	for v in values:
		vmax = maxf(vmax, float(v))
		total += float(v)
	vmax = maxf(vmax, 0.0001)
	total = maxf(total, 0.0001)
	var n := values.size()
	var kind := String(it.get("shape", "bar"))
	if kind == "pie":
		var pie := Rect2(area.position, Vector2(area.size.x * 0.6, area.size.y))
		var c := pie.get_center()
		var rad := minf(pie.size.x, pie.size.y) * 0.45
		var a0 := -PI * 0.5
		for i in n:
			var sweep := TAU * float(values[i]) / total
			var pts := PackedVector2Array([c])
			var steps := maxi(int(sweep / TAU * 64.0), 2)
			for q in steps + 1:
				var a := a0 + sweep * q / steps
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			draw_colored_polygon(pts, _accent_color(i, alpha))
			a0 += sweep
		for i in n:
			var ly := area.position.y + 10.0 + i * fs * 1.6
			draw_rect(Rect2(area.position.x + area.size.x * 0.64, ly, fs, fs), _accent_color(i, alpha))
			draw_string(font, Vector2(area.position.x + area.size.x * 0.64 + fs * 1.4, ly + fs * 0.9), "%s (%s)" % [labels[i], str(values[i])], HORIZONTAL_ALIGNMENT_LEFT, area.size.x * 0.34, fs, tcol)
		return
	var plot := Rect2(area.position + Vector2(fs * 0.5, fs * 1.2), area.size - Vector2(fs, fs * 3.4))
	draw_line(plot.position + Vector2(0, plot.size.y), plot.end, tcol, 2.0)
	draw_line(plot.position, plot.position + Vector2(0, plot.size.y), tcol, 2.0)
	if kind == "line":
		var pts2 := PackedVector2Array()
		for i in n:
			var x := plot.position.x + (plot.size.x * (i + 0.5) / n)
			pts2.append(Vector2(x, plot.end.y - plot.size.y * float(values[i]) / vmax))
		if pts2.size() > 1:
			draw_polyline(pts2, _accent_color(0, alpha), 3.0, true)
		for i in n:
			draw_circle(pts2[i], 5.0, _accent_color(1, alpha))
			draw_string(font, Vector2(pts2[i].x - plot.size.x / n * 0.5, pts2[i].y - 6.0), str(values[i]), HORIZONTAL_ALIGNMENT_CENTER, plot.size.x / n, fs, tcol)
			draw_string(font, Vector2(pts2[i].x - plot.size.x / n * 0.5, plot.end.y + fs * 1.3), String(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, plot.size.x / n, fs, tcol)
		return
	var slot := plot.size.x / n
	for i in n:
		var bh := plot.size.y * float(values[i]) / vmax
		var bar := Rect2(plot.position.x + slot * i + slot * 0.2, plot.end.y - bh, slot * 0.6, bh)
		draw_rect(bar, _accent_color(i, alpha))
		draw_string(font, Vector2(plot.position.x + slot * i, bar.position.y - 6.0), str(values[i]), HORIZONTAL_ALIGNMENT_CENTER, slot, fs, tcol)
		draw_string(font, Vector2(plot.position.x + slot * i, plot.end.y + fs * 1.3), String(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, slot, fs, tcol)


func _draw_media(it: Dictionary, r: Rect2, alpha: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.18, alpha)
	sb.set_corner_radius_all(10)
	draw_style_box(sb, r)
	var kind := String(it.get("shape", "audio"))
	var c := r.get_center()
	var tri := PackedVector2Array([c + Vector2(-14, -18), c + Vector2(-14, 18), c + Vector2(20, 0)])
	draw_colored_polygon(tri, Color(1, 1, 1, alpha * 0.9))
	var label := "%s: %s" % [kind.to_upper(), String(it.get("image", "")).get_file()]
	draw_string(_font(false, false), Vector2(r.position.x + 8.0, r.end.y - 8.0), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 14, Color(1, 1, 1, alpha * 0.8))


func _draw_ink(i: int) -> void:
	if i < 0 or i >= _slides().size():
		return
	for st in ((_slides()[i] as Dictionary).get("ink", []) as Array):
		var arr: Array = st["pts"]
		var pts := PackedVector2Array()
		for k in range(0, arr.size() - 1, 2):
			pts.append(Vector2(float(arr[k]), float(arr[k + 1])))
		if pts.size() == 1:
			pts.append(pts[0] + Vector2(0.1, 0.0))
		if pts.size() >= 2:
			var col := Color.from_string(String(st.get("color", "#000000")), Color.BLACK)
			col.a = float(st.get("alpha", 1.0))
			draw_polyline(pts, col, float(st.get("width", 3.0)), true)


func _ink_input(event: InputEvent) -> void:
	var sl: Dictionary = _slides()[index]
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if (event as InputEventMouseButton).pressed:
			grab_focus()
			var p := to_slide((event as InputEventMouseButton).position)
			about_to_change.emit()
			if not sl.has("ink"):
				sl["ink"] = []
			if bool(ink_tool.get("eraser", false)):
				_stroke = {"eraser": true}
				_erase(p, sl)
			else:
				_stroke = {"color": String(ink_tool.get("color", "#000000")), "width": float(ink_tool.get("width", 3.0)), "alpha": float(ink_tool.get("alpha", 1.0)), "pts": [p.x, p.y]}
				(sl["ink"] as Array).append(_stroke)
			queue_redraw()
		elif not _stroke.is_empty():
			_stroke = {}
			changed.emit()
	elif event is InputEventMouseMotion and not _stroke.is_empty():
		var p2 := to_slide((event as InputEventMouseMotion).position)
		if _stroke.has("eraser"):
			_erase(p2, sl)
		else:
			var pts: Array = _stroke["pts"]
			var last := Vector2(float(pts[pts.size() - 2]), float(pts[pts.size() - 1]))
			if last.distance_to(p2) > 2.5:
				pts.append(p2.x)
				pts.append(p2.y)
		queue_redraw()


func _erase(p: Vector2, sl: Dictionary) -> void:
	var keep: Array = []
	for st in (sl.get("ink", []) as Array):
		var hit := false
		var arr: Array = st["pts"]
		for k in range(0, arr.size() - 1, 2):
			if Vector2(float(arr[k]), float(arr[k + 1])).distance_to(p) < 16.0:
				hit = true
				break
		if not hit:
			keep.append(st)
	sl["ink"] = keep


# --- slide show -------------------------------------------------------------------------------------

func show_begin(start_index: int) -> void:
	mode = "show"
	index = clampi(start_index, 0, _slides().size() - 1)
	_prev_index = -1
	_trans_t = 1.0
	_begin_slide()
	set_process(true)
	grab_focus()
	queue_redraw()


func _begin_slide() -> void:
	_slide_started = Time.get_ticks_msec()
	_auto_done = false
	for n in _media_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_media_nodes = []
	_steps = []
	_delays = {}
	_anim_start = {}
	_step_pos = 0
	var prev_end := 0.0
	var cur: Array = []
	for it in _items():
		var a: Dictionary = it.get("anim", {})
		if String(a.get("type", "none")) == "none":
			continue
		var start := String(a.get("start", "click"))
		var uid := int(it["uid"])
		if start == "click" or _steps.is_empty() and cur.is_empty():
			if not cur.is_empty():
				_steps.append(cur)
			cur = []
			prev_end = 0.0
		var delay := float(a.get("delay", 0.0))
		if start == "after":
			delay += prev_end
		_delays[uid] = delay
		prev_end = delay + float(a.get("duration", 0.5))
		cur.append(uid)
	if not cur.is_empty():
		_steps.append(cur)
	if mode == "show":
		_update_layout()
		for it in _items():
			if String(it["type"]) == "media":
				_spawn_media(it)


func _spawn_media(it: Dictionary) -> void:
	var path := String(it.get("image", ""))
	if String(it.get("shape", "audio")) == "audio":
		var stream := _load_audio(path)
		if stream == null:
			return
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		player.play()
		_media_nodes.append(player)
	else:
		if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
			return
		var vs := VideoStreamTheora.new()
		vs.file = path
		var vp := VideoStreamPlayer.new()
		vp.stream = vs
		vp.expand = true
		vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r := slide_rect_to_canvas(_rect(it))
		vp.position = r.position
		vp.size = r.size
		add_child(vp)
		vp.play()
		_media_nodes.append(vp)


func _load_audio(path: String) -> AudioStream:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path):
		return null
	var ext := path.get_extension().to_lower()
	if ext == "ogg":
		return AudioStreamOggVorbis.load_from_file(path)
	if ext == "mp3":
		var s := AudioStreamMP3.new()
		s.data = FileAccess.get_file_as_bytes(path)
		return s
	return null


func _record_timing() -> void:
	if rehearse and index < _slides().size():
		(_slides()[index] as Dictionary)["timing"] = snappedf(float(Time.get_ticks_msec() - _slide_started) / 1000.0, 0.1)


func show_next() -> void:
	if _step_pos < _steps.size():
		var now := Time.get_ticks_msec()
		for uid in (_steps[_step_pos] as Array):
			_anim_start[uid] = now + int(float(_delays.get(uid, 0.0)) * 1000.0)
		_step_pos += 1
		return
	_record_timing()
	if index < _slides().size() - 1:
		_prev_index = index
		index += 1
		_trans = (_slides()[index] as Dictionary).get("transition", {})
		_trans_t = 0.0 if String(_trans.get("type", "none")) != "none" else 1.0
		_begin_slide()
	else:
		finished.emit()


func show_prev() -> void:
	if index > 0:
		index -= 1
		_prev_index = -1
		_trans_t = 1.0
		_begin_slide()
		for uid in _delays:
			_anim_start[uid] = 0
		_step_pos = _steps.size()


func _anim_state(it: Dictionary, s: Vector2) -> Dictionary:
	var out := {"visible": true, "alpha": 1.0, "shift": Vector2.ZERO, "scale": 1.0}
	var a: Dictionary = it.get("anim", {})
	var type := String(a.get("type", "none"))
	if type == "none":
		return out
	var uid := int(it["uid"])
	if not _anim_start.has(uid) or Time.get_ticks_msec() < int(_anim_start[uid]):
		out["visible"] = false
		return out
	var dur := maxf(float(a.get("duration", 0.5)), 0.01)
	var p := clampf(float(Time.get_ticks_msec() - int(_anim_start[uid])) / (dur * 1000.0), 0.0, 1.0)
	match type:
		"fade":
			out["alpha"] = p
		"fly_in":
			out["alpha"] = p
			out["shift"] = Vector2(-(1.0 - p) * s.x * 0.25, 0.0)
		"zoom":
			out["alpha"] = p
			out["scale"] = 0.3 + 0.7 * p
	return out


func _process(delta: float) -> void:
	if mode != "show":
		return
	if _trans_t < 1.0:
		var dur := maxf(float(_trans.get("duration", 0.6)), 0.05)
		_trans_t = minf(_trans_t + delta / dur, 1.0)
	elif use_timings and not rehearse and not _auto_done and index < _slides().size():
		var tm := float((_slides()[index] as Dictionary).get("timing", 0.0))
		if tm > 0.0 and float(Time.get_ticks_msec() - _slide_started) / 1000.0 >= tm:
			_auto_done = true
			while _step_pos < _steps.size():
				show_next()
			show_next()
	queue_redraw()


# --- editing ----------------------------------------------------------------------------------------

func _item_at(p: Vector2) -> int:
	var items := _items()
	for i in range(items.size() - 1, -1, -1):
		if _rect(items[i]).has_point(p):
			return i
	return -1


func _handle_at(p: Vector2) -> int:
	var items := _items()
	if selected < 0 or selected >= items.size():
		return -1
	var cs := _corners(_rect(items[selected]))
	for i in 4:
		if (cs[i] as Vector2).distance_to(p) <= 12.0 / _k:
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if mode == "thumb":
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			clicked.emit()
		return
	if mode == "show":
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				show_next()
			elif (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				show_prev()
		elif event is InputEventKey and (event as InputEventKey).pressed:
			match (event as InputEventKey).keycode:
				KEY_SPACE, KEY_ENTER, KEY_RIGHT, KEY_DOWN, KEY_PAGEDOWN:
					show_next()
				KEY_BACKSPACE, KEY_LEFT, KEY_UP, KEY_PAGEUP:
					show_prev()
				KEY_ESCAPE:
					finished.emit()
		return
	if not ink_tool.is_empty():
		_ink_input(event)
		return
	var items := _items()
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			grab_focus()
			var p := to_slide(mb.position)
			var h := _handle_at(p)
			if h >= 0:
				about_to_change.emit()
				_drag = "resize"
				_drag_handle = h
				_orig = _rect(items[selected])
				queue_redraw()
				return
			var hit := _item_at(p)
			if mb.double_click and hit >= 0:
				edit_requested.emit(hit)
				return
			if hit != selected:
				selected = hit
				selection_changed.emit()
			if hit >= 0:
				about_to_change.emit()
				_drag = "move"
				_grab = p - _rect(items[hit]).position
			queue_redraw()
		elif _drag != "":
			_drag = ""
			changed.emit()
	elif event is InputEventMouseMotion and _drag != "" and selected >= 0 and selected < items.size():
		var p2 := to_slide((event as InputEventMouseMotion).position)
		var it: Dictionary = items[selected]
		if _drag == "move":
			it["x"] = roundf(p2.x - _grab.x)
			it["y"] = roundf(p2.y - _grab.y)
		else:
			var r := _orig
			var tl := r.position
			var br := r.end
			match _drag_handle:
				0:
					tl = p2
				1:
					tl.y = p2.y
					br.x = p2.x
				2:
					tl.x = p2.x
					br.y = p2.y
				3:
					br = p2
			var nr := Rect2(tl, br - tl).abs()
			nr.size = nr.size.max(Vector2(24, 24))
			it["x"] = roundf(nr.position.x)
			it["y"] = roundf(nr.position.y)
			it["w"] = roundf(nr.size.x)
			it["h"] = roundf(nr.size.y)
		selection_changed.emit()
		queue_redraw()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_DELETE:
		if selected >= 0 and selected < items.size():
			about_to_change.emit()
			items.remove_at(selected)
			selected = -1
			changed.emit()
			selection_changed.emit()
			queue_redraw()
