@tool
extends Control
## The FilmCraft timeline: ruler, track headers, clips, playhead, markers and the editing tools.
## It draws everything itself and edits the sequence through the editor (`ed`), which owns the data,
## the undo history and the playhead.
##
## Tools (the editor sets ed.tool):
##   select   click / shift-click, drag to move, drag a clip edge to trim, Alt ignores the link
##   trackfwd click selects the clip and everything after it on the track (Shift: all tracks)
##   ripple   drag a clip edge: trims and pulls the following clips along
##   razor    click splits a clip (Shift: every track)
##   slip     drag changes which part of the source shows, the clip stays where it is
##   pen      click adds a marker
##   hand     drag scrolls the timeline
##   type     click on a video track adds a title there

const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")
const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")

const HEAD_W := 132.0
const RULER_H := 28.0
const TRACK_H := 42.0
const EDGE := 7.0
const SNAP_PX := 8.0
const MIN_PPS := 2.0
const MAX_PPS := 2400.0

var ed                                  # the editor (set by it)
var pps := 60.0                         # pixels per second
var scroll_t := 0.0                     # time at the left edge of the clip area
var scroll_y := 0.0
var _hbar: HScrollBar
var _demo_btn: Button
var _drag: Dictionary = {}
var _hover := Vector2(-1, -1)
var _snap_line := -1.0
var _ghost: Dictionary = {}
var _fx_hover := -1                     # id of the clip an effect is being dragged over
var _menu: PopupMenu
var _busy_bar := false


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	custom_minimum_size = Vector2(240, 160)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_ARROW


func _ready() -> void:
	_hbar = HScrollBar.new()
	_hbar.custom_minimum_size.y = 12
	_hbar.value_changed.connect(func(v: float) -> void:
		if not _busy_bar:
			scroll_t = v
			queue_redraw())
	add_child(_hbar)
	_demo_btn = Button.new()
	_demo_btn.theme_type_variation = "Accent"
	_demo_btn.text = "Open Demo Project"
	_demo_btn.focus_mode = Control.FOCUS_NONE
	_demo_btn.pressed.connect(func() -> void: ed.open_demo())
	add_child(_demo_btn)
	_menu = PopupMenu.new()
	_menu.id_pressed.connect(func(id: int) -> void: ed.do_action(String(_menu.get_item_metadata(_menu.get_item_index(id)))))
	add_child(_menu)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if _hbar == null:
		return
	_hbar.position = Vector2(HEAD_W, size.y - 12)
	_hbar.size = Vector2(maxf(10.0, size.x - HEAD_W), 12)
	_update_bar()
	var bs := _demo_btn.get_combined_minimum_size()
	_demo_btn.position = Vector2((size.x - bs.x) * 0.5, size.y * 0.5 + 8)
	_demo_btn.size = bs


# --- geometry ------------------------------------------------------------------------------------------------------------------------------------------------

func seq() -> Dictionary:
	return ed.seq if ed != null else {}


func rows() -> Array:
	var s := seq()
	return Doc.track_names(s) if not s.is_empty() else []


func t_to_x(t: float) -> float:
	return HEAD_W + (t - scroll_t) * pps


func x_to_t(x: float) -> float:
	return (x - HEAD_W) / pps + scroll_t


func row_y(i: int) -> float:
	return RULER_H + i * TRACK_H - scroll_y


func row_at(y: float) -> int:
	if y < RULER_H:
		return -1
	var i := int(floorf((y - RULER_H + scroll_y) / TRACK_H))
	return i if i >= 0 and i < rows().size() else -1


func _view_secs() -> float:
	return maxf(0.1, (size.x - HEAD_W) / pps)


func content_secs() -> float:
	var s := seq()
	var d: float = ed.doc.seq_duration(s) if not s.is_empty() else 0.0
	return maxf(30.0, d + 15.0)


func _update_bar() -> void:
	if _hbar == null:
		return
	_busy_bar = true
	_hbar.min_value = 0.0
	_hbar.max_value = maxf(content_secs(), scroll_t + _view_secs())
	_hbar.page = _view_secs()
	_hbar.step = 0.1
	_hbar.value = scroll_t
	_busy_bar = false


func _max_scroll_y() -> float:
	return maxf(0.0, rows().size() * TRACK_H - (size.y - RULER_H - 12.0))


func clip_rect(c: Dictionary) -> Rect2:
	var i := rows().find(String(c["track"]))
	if i < 0:
		return Rect2()
	var x0 := t_to_x(float(c["start"]))
	var x1 := t_to_x(Doc.clip_end(c))
	return Rect2(x0, row_y(i) + 2.0, maxf(1.0, x1 - x0), TRACK_H - 4.0)


func clip_at_point(p: Vector2) -> Dictionary:
	var s := seq()
	if s.is_empty() or p.x < HEAD_W:
		return {}
	var r := row_at(p.y)
	if r < 0:
		return {}
	var track := String(rows()[r])
	var best: Dictionary = {}
	for c in s["clips"]:
		var d: Dictionary = c
		if String(d["track"]) == track and clip_rect(d).grow_individual(2, 0, 2, 0).has_point(p):
			best = d
	return best


# --- view control ----------------------------------------------------------------------------------------------------------------------------------------

func zoom_by(f: float, anchor_x: float = -1.0) -> void:
	if anchor_x < HEAD_W:
		anchor_x = HEAD_W + (size.x - HEAD_W) * 0.5
	var at := x_to_t(anchor_x)
	pps = clampf(pps * f, MIN_PPS, MAX_PPS)
	scroll_t = maxf(0.0, at - (anchor_x - HEAD_W) / pps)
	_update_bar()
	queue_redraw()


func zoom_fit() -> void:
	var s := seq()
	var d: float = ed.doc.seq_duration(s) if not s.is_empty() else 0.0
	pps = clampf((size.x - HEAD_W - 30.0) / maxf(d, 1.0), MIN_PPS, MAX_PPS)
	scroll_t = 0.0
	_update_bar()
	queue_redraw()


## Keeps the playhead in view while playing (pages the view when it runs off the right edge).
func follow(t: float) -> void:
	var x := t_to_x(t)
	if x > size.x - 20.0 or x < HEAD_W:
		scroll_t = maxf(0.0, t - 1.0)
		_update_bar()


func refresh() -> void:
	if _demo_btn != null:
		_demo_btn.visible = ed != null and ed.doc.seqs.is_empty()
	_update_bar()
	queue_redraw()


# --- drawing -----------------------------------------------------------------------------------------------------------------------------------------------------

func _fit_text(font: Font, text: String, fs: int, maxw: float) -> String:
	if maxw <= 8.0:
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= maxw:
		return text
	var n := text.length()
	while n > 1 and font.get_string_size(text.substr(0, n) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > maxw:
		n -= 1
	return text.substr(0, n) + "…" if n > 1 else ""


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#1b1b1b"))
	var s := seq()
	if s.is_empty():
		var msg := "Drop media here to create sequence."
		var sz := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(font, Vector2((size.x - sz.x) * 0.5, size.y * 0.5 - 8), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a8a8a8"))
		if not _ghost.is_empty():
			draw_rect(Rect2(Vector2.ZERO, size).grow(-3), Color(UI.ACCENT, 0.18))
			draw_rect(Rect2(Vector2.ZERO, size).grow(-3), UI.ACCENT, false, 2.0)
		return
	var fps := float(s["fps"])
	var names := rows()
	var area_h := size.y - 12.0
	if names.is_empty():
		var emsg := "Drag media here: it makes the first track. Drag onto the top or bottom edge of the tracks to add another."
		var esz := font.get_string_size(emsg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_string(font, Vector2(maxf(HEAD_W, (size.x - esz.x) * 0.5), RULER_H + 60.0), emsg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a8a8a8"))
	# track rows
	for i in names.size():
		var y := row_y(i)
		if y + TRACK_H < RULER_H or y > area_h:
			continue
		var is_v := Doc.is_video_track(String(names[i]))
		draw_rect(Rect2(HEAD_W, y, size.x - HEAD_W, TRACK_H), Color("#222222") if (i % 2 == 0) else Color("#1f1f1f"))
		draw_line(Vector2(HEAD_W, y + TRACK_H), Vector2(size.x, y + TRACK_H), Color("#2e2e2e"), 1.0)
		if i == int(s["vtracks"]):
			draw_line(Vector2(HEAD_W, y), Vector2(size.x, y), Color("#555555"), 2.0)
		var st := Doc.track_state(s, String(names[i]))
		if bool(st["lock"]):
			for hx in range(int(HEAD_W), int(size.x), 14):
				draw_line(Vector2(hx, y + TRACK_H), Vector2(hx + 10, y), Color(1, 1, 1, 0.04), 1.0)
		if is_v and bool(st["hidden"]) or not is_v and bool(st["mute"]):
			draw_rect(Rect2(HEAD_W, y, size.x - HEAD_W, TRACK_H), Color(0, 0, 0, 0.25))
	# work area
	var mi := float(s.get("mark_in", -1.0))
	var mo := float(s.get("mark_out", -1.0))
	if mi >= 0.0 or mo >= 0.0:
		var xa := t_to_x(maxf(mi, 0.0))
		var xb := t_to_x(mo if mo >= 0.0 else ed.doc.seq_duration(s))
		draw_rect(Rect2(xa, 0, maxf(2.0, xb - xa), RULER_H), Color(UI.ACCENT, 0.30))
		draw_rect(Rect2(xa, RULER_H, maxf(2.0, xb - xa), area_h - RULER_H), Color(UI.ACCENT, 0.06))
		draw_line(Vector2(xa, 0), Vector2(xa, RULER_H), UI.ACCENT_TEXT, 1.5)
		draw_line(Vector2(xb, 0), Vector2(xb, RULER_H), UI.ACCENT_TEXT, 1.5)
	_draw_ruler(font, fps)
	# clips
	for c in s["clips"]:
		_draw_clip(font, c as Dictionary, s)
	# markers
	for m in s["markers"]:
		var mx := t_to_x(float((m as Dictionary)["t"]))
		if mx >= HEAD_W - 4:
			draw_colored_polygon(PackedVector2Array([Vector2(mx - 5, RULER_H - 12), Vector2(mx + 5, RULER_H - 12), Vector2(mx + 5, RULER_H - 4), Vector2(mx, RULER_H), Vector2(mx - 5, RULER_H - 4)]), Color("#4fc08d"))
			draw_line(Vector2(mx, RULER_H), Vector2(mx, area_h), Color("#4fc08d", 0.35), 1.0)
	# ghost of a drop: on an existing track, or on a NEW track at the top / bottom edge (shown with an insertion line)
	if not _ghost.is_empty():
		var gtr := String(_ghost.get("track", ""))
		var gw := float(_ghost["dur"]) * pps
		var gx := t_to_x(float(_ghost["start"]))
		if gtr.begins_with("+"):
			var gv := bool(_ghost.get("video", true))
			var vc := int(s["vtracks"])
			var ly := row_y(0)
			if gtr == "+top":
				ly = row_y(0) if gv else row_y(vc)
			else:
				ly = row_y(vc) if gv else row_y(names.size())
			var up := gv and gtr == "+top"
			var gy := ly - TRACK_H + 2.0 if up else ly + 2.0
			gy = maxf(gy, RULER_H + 1.0)
			draw_rect(Rect2(HEAD_W, gy - 2.0, size.x - HEAD_W, TRACK_H), Color(UI.ACCENT, 0.08))
			draw_line(Vector2(HEAD_W, ly), Vector2(size.x, ly), UI.ACCENT_TEXT, 3.0)
			var nr := Rect2(gx, gy, maxf(gw, 4.0), TRACK_H - 4.0)
			draw_rect(nr, Color(UI.ACCENT, 0.3))
			draw_rect(nr, UI.ACCENT_TEXT, false, 1.5)
			draw_string(font, Vector2(HEAD_W + 8.0, gy + TRACK_H * 0.5 + 3.0), "New %s track" % ("video" if gv else "audio"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.ACCENT_TEXT)
		else:
			var gi := names.find(gtr)
			if gi >= 0:
				var gr := Rect2(gx, row_y(gi) + 2.0, gw, TRACK_H - 4.0)
				draw_rect(gr, Color(UI.ACCENT, 0.3))
				draw_rect(gr, UI.ACCENT_TEXT, false, 1.5)
	# the clip an effect is being dragged over
	if _fx_hover >= 0:
		var hc: Dictionary = ed.doc.find_clip(s, _fx_hover)
		if not hc.is_empty():
			var hr := clip_rect(hc)
			draw_rect(hr, Color(UI.ACCENT, 0.35))
			draw_rect(hr, UI.ACCENT_TEXT, false, 2.0)
	# snap line
	if _snap_line >= 0.0:
		var sx := t_to_x(_snap_line)
		draw_line(Vector2(sx, RULER_H), Vector2(sx, area_h), Color("#ffd24a"), 1.5)
	# razor guide
	if String(ed.tool) == "razor" and _hover.x > HEAD_W and _hover.y > RULER_H:
		draw_line(Vector2(_hover.x, RULER_H), Vector2(_hover.x, area_h), Color(1, 1, 1, 0.7), 1.0)
	# headers (drawn over the clips so a scrolled clip never shows under them)
	draw_rect(Rect2(0, 0, HEAD_W, size.y), Color("#202020"))
	for i in names.size():
		var y2 := row_y(i)
		if y2 + TRACK_H < RULER_H or y2 > area_h:
			continue
		_draw_header(font, String(names[i]), y2, s)
	draw_rect(Rect2(0, 0, HEAD_W, RULER_H), Color("#262626"))
	draw_line(Vector2(HEAD_W, 0), Vector2(HEAD_W, size.y), Color("#0a0a0a"), 2.0)
	draw_line(Vector2(0, RULER_H), Vector2(size.x, RULER_H), Color("#0a0a0a"), 1.0)
	var tc := Doc.timecode(ed.time, fps)
	draw_string(font, Vector2(10, 19), tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.ACCENT_TEXT)
	_draw_playhead(area_h)


func _draw_ruler(font: Font, fps: float) -> void:
	draw_rect(Rect2(HEAD_W, 0, size.x - HEAD_W, RULER_H), Color("#262626"))
	var steps := [1.0 / fps, 2.0 / fps, 5.0 / fps, 10.0 / fps, 0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0, 300.0, 600.0, 1800.0, 3600.0]
	var major := 3600.0
	for st in steps:
		if float(st) * pps >= 90.0:
			major = float(st)
			break
	var minor := major / 5.0 if major >= 1.0 else major / 2.0
	var t0 := floorf(scroll_t / minor) * minor
	var t := t0
	var tend := scroll_t + _view_secs() + minor
	var guard := 0
	while t <= tend and guard < 4000:
		guard += 1
		var x := t_to_x(t)
		var is_major := absf(fmod(t + 0.0000001, major)) < minor * 0.5 or absf(fmod(t + 0.0000001, major) - major) < minor * 0.01
		if x >= HEAD_W:
			if is_major:
				draw_line(Vector2(x, RULER_H - 12), Vector2(x, RULER_H), Color("#8a8a8a"), 1.0)
				draw_string(font, Vector2(x + 4, 12), Doc.timecode(t, fps), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#a0a0a0"))
			else:
				draw_line(Vector2(x, RULER_H - 6), Vector2(x, RULER_H), Color("#5a5a5a"), 1.0)
		t += minor


func _draw_playhead(area_h: float) -> void:
	var x := t_to_x(ed.time)
	if x < HEAD_W - 1.0 or x > size.x:
		return
	draw_line(Vector2(x, RULER_H - 2), Vector2(x, area_h), UI.PLAYHEAD, 1.5)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 6, 2), Vector2(x + 6, 2), Vector2(x + 6, 12), Vector2(x, 20), Vector2(x - 6, 12)]), UI.PLAYHEAD)


func _draw_header(font: Font, track: String, y: float, s: Dictionary) -> void:
	var st := Doc.track_state(s, track)
	var is_v := Doc.is_video_track(track)
	draw_rect(Rect2(0, y, HEAD_W, TRACK_H - 1), Color("#242424"))
	draw_line(Vector2(0, y + TRACK_H), Vector2(HEAD_W, y + TRACK_H), Color("#101010"), 1.0)
	draw_string(font, Vector2(10, y + TRACK_H * 0.5 + 5), track, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.ACCENT_TEXT if is_v else Color("#6fd0a2"))
	var cy := y + TRACK_H * 0.5
	var on := Color("#5b9bff")
	var off := Color("#b4b4b4")
	UI.draw_icon(self, "lock", Rect2(38, cy - 9, 18, 18), on if bool(st["lock"]) else Color("#6d6d6d"))
	if is_v:
		UI.draw_icon(self, "eye", Rect2(62, cy - 9, 18, 18), Color("#555555") if bool(st["hidden"]) else off)
	else:
		UI.draw_icon(self, "mute", Rect2(62, cy - 9, 18, 18), Color(UI.RED) if bool(st["mute"]) else off)
		var sr := Rect2(88, cy - 8, 17, 16)
		draw_rect(sr, Color("#e0b030") if bool(st["solo"]) else Color("#333333"), true)
		draw_string(font, Vector2(sr.position.x + 4, sr.position.y + 12), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK if bool(st["solo"]) else Color("#bdbdbd"))


func clip_color(c: Dictionary) -> Color:
	match String(c["kind"]):
		"video":
			return UI.VIDEO
		"audio":
			return UI.AUDIO
		"title":
			return UI.TITLE
		"matte":
			return UI.MATTE
		"image":
			return UI.IMAGE
	return UI.VIDEO


func _draw_clip(font: Font, c: Dictionary, s: Dictionary) -> void:
	var r := clip_rect(c)
	if r.size.x <= 0.0 or r.end.x < HEAD_W or r.position.x > size.x:
		return
	if r.end.y < RULER_H or r.position.y > size.y - 12.0:
		return
	var sel: bool = (ed.sel as Array).has(int(c["id"]))
	var base := clip_color(c)
	if not bool(c["enabled"]):
		base = base.darkened(0.55)
	var body := base.darkened(0.30) if String(c["kind"]) != "audio" else base.darkened(0.55)
	draw_rect(r, body)
	# visible part only (the header column is drawn over later)
	var m: Dictionary = ed.doc.find_media(int(c["media"]))
	var vis_x0 := maxf(r.position.x, HEAD_W)
	var vis_x1 := minf(r.end.x, size.x)
	var name_x := r.position.x + 5.0
	if String(c["kind"]) == "video" or String(c["kind"]) == "image":
		if not m.is_empty():
			var tex: Texture2D = ed.media.thumbnail(m)
			if tex != null:
				var th := r.size.y - 4.0
				var tw := minf(th * tex.get_size().x / maxf(1.0, tex.get_size().y), r.size.x - 2.0)
				draw_texture_rect(tex, Rect2(r.position + Vector2(1, 2), Vector2(tw, th)), false, Color(1, 1, 1, 0.9 if bool(c["enabled"]) else 0.35))
				name_x = r.position.x + tw + 6.0
	elif String(c["kind"]) == "audio" and not m.is_empty():
		_draw_wave(c, r, base)
	var label := String(c["name"])
	if absf(float(c["speed"]) - 1.0) > 0.001:
		label += "  (%d%%)" % int(roundf(float(c["speed"]) * 100.0))
	if String(c["kind"]) == "title":
		label = "T  " + String(c["text"]).split("\n")[0]
	var lx := maxf(name_x, vis_x0 + 4.0)
	var txt := _fit_text(font, label, 11, vis_x1 - lx - 4.0)
	if txt != "":
		draw_string(font, Vector2(lx + 1, r.position.y + 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(lx, r.position.y + 13), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE if bool(c["enabled"]) else Color("#8a8a8a"))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), base)
	# fades
	var fi := float(c["fade_in"]) * pps
	var fo := float(c["fade_out"]) * pps
	if fi > 2.0:
		draw_colored_polygon(PackedVector2Array([r.position + Vector2(0, 3), r.position + Vector2(fi, 3), r.position + Vector2(0, r.size.y)]), Color(0, 0, 0, 0.35))
	if fo > 2.0:
		draw_colored_polygon(PackedVector2Array([Vector2(r.end.x, r.position.y + 3), Vector2(r.end.x - fo, r.position.y + 3), Vector2(r.end.x, r.end.y)]), Color(0, 0, 0, 0.35))
	if int(c["link"]) != 0:
		draw_line(Vector2(r.position.x + 3, r.end.y - 3), Vector2(minf(r.end.x - 3, r.position.x + 30), r.end.y - 3), Color(1, 1, 1, 0.55), 1.0)
	draw_rect(r, Color("#ffffff") if sel else Color(0, 0, 0, 0.55), false, 2.0 if sel else 1.0)


func _draw_wave(c: Dictionary, r: Rect2, col: Color) -> void:
	var pk: Dictionary = ed.media.peaks(int(c["media"]))
	var mid := r.position.y + r.size.y * 0.5 + 4.0
	var half := (r.size.y - 12.0) * 0.5
	if pk.is_empty():
		draw_line(Vector2(r.position.x, mid), Vector2(r.end.x, mid), Color(col, 0.6), 1.0)
		return
	var l: PackedFloat32Array = pk["l"]
	var rr: PackedFloat32Array = pk["r"]
	var pts := PackedVector2Array()
	var x0 := maxf(r.position.x, HEAD_W)
	var x1 := minf(r.end.x, size.x)
	var speed := float(c["speed"])
	var step := 2.0
	var x := x0
	var gain := float(c["volume"])
	while x < x1:
		var t_in := (x - r.position.x) / pps
		var sa := float(c["in"]) + t_in * speed
		var sb_ := float(c["in"]) + (t_in + step / pps) * speed
		var i0 := clampi(int(sa * Media_PEAK_RATE), 0, l.size() - 1)
		var i1 := clampi(int(sb_ * Media_PEAK_RATE), i0, l.size() - 1)
		var pmax := 0.0
		var stride := maxi(1, (i1 - i0) / 6)
		var i := i0
		while i <= i1:
			pmax = maxf(pmax, maxf(l[i], rr[i]))
			i += stride
		var h := minf(half, pmax * gain * half)
		pts.append(Vector2(x, mid - h))
		pts.append(Vector2(x, mid + h))
		x += step
	if pts.size() >= 2:
		draw_multiline(pts, Color(col.lightened(0.45), 0.95), 1.4)


const Media_PEAK_RATE := 100.0


# --- input -----------------------------------------------------------------------------------------------------------------------------------------------------------

func _gui_input(ev: InputEvent) -> void:
	if seq().is_empty():
		return
	var mb := ev as InputEventMouseButton
	if mb != null:
		_on_button(mb)
		return
	var mm := ev as InputEventMouseMotion
	if mm != null:
		_hover = mm.position
		if not _drag.is_empty():
			_on_drag(mm)
		elif String(ed.tool) == "razor":
			queue_redraw()
		_update_cursor(mm.position)
		return
	var pg := ev as InputEventPanGesture
	if pg != null:
		scroll_t = maxf(0.0, scroll_t + pg.delta.x * 0.1)
		_update_bar()
		queue_redraw()


func _update_cursor(p: Vector2) -> void:
	var cur := Control.CURSOR_ARROW
	if String(ed.tool) in ["select", "ripple"] and _drag.is_empty():
		var c := clip_at_point(p)
		if not c.is_empty() and _edge_of(c, p) != "":
			cur = Control.CURSOR_HSIZE
	elif String(ed.tool) == "hand":
		cur = Control.CURSOR_DRAG
	elif String(ed.tool) in ["razor", "pen", "type"]:
		cur = Control.CURSOR_CROSS
	mouse_default_cursor_shape = cur


func _edge_of(c: Dictionary, p: Vector2) -> String:
	var r := clip_rect(c)
	if r.size.x < 18.0:
		return ""
	if absf(p.x - r.position.x) <= EDGE:
		return "L"
	if absf(p.x - r.end.x) <= EDGE:
		return "R"
	return ""


func _on_button(mb: InputEventMouseButton) -> void:
	var p := mb.position
	if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		var dir := 1.0 if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else -1.0
		if mb.alt_pressed or mb.ctrl_pressed:
			zoom_by(1.15 if dir > 0 else 1.0 / 1.15, p.x)
		elif mb.shift_pressed or mb.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			scroll_t = maxf(0.0, scroll_t - dir * _view_secs() * 0.1)
			_update_bar()
		elif _max_scroll_y() > 0.0:
			scroll_y = clampf(scroll_y - dir * TRACK_H, 0.0, _max_scroll_y())
		else:
			scroll_t = maxf(0.0, scroll_t - dir * _view_secs() * 0.1)
			_update_bar()
		queue_redraw()
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE:
		if mb.pressed:
			_drag = {"kind": "pan", "x": p.x, "y": p.y, "t0": scroll_t, "y0": scroll_y}
		else:
			_drag = {}
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_context(p, mb.global_position)
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		_end_drag()
		return
	grab_focus()
	# header column
	if p.x < HEAD_W:
		if p.y > RULER_H:
			_header_click(p)
		return
	# ruler: scrub
	if p.y < RULER_H:
		_drag = {"kind": "scrub"}
		ed.set_time(_snapped_time(x_to_t(p.x), false))
		return
	var tool := String(ed.tool)
	var c := clip_at_point(p)
	var t := x_to_t(p.x)
	match tool:
		"hand":
			_drag = {"kind": "pan", "x": p.x, "y": p.y, "t0": scroll_t, "y0": scroll_y}
		"pen":
			ed.add_marker(Doc.snap_time(maxf(0.0, t), float(seq()["fps"])))
		"type":
			var r := row_at(p.y)
			if r >= 0 and Doc.is_video_track(String(rows()[r])):
				ed.add_title_at(String(rows()[r]), Doc.snap_time(maxf(0.0, t), float(seq()["fps"])))
		"razor":
			if not c.is_empty():
				ed.razor_at(Doc.snap_time(t, float(seq()["fps"])), int(c["id"]), mb.shift_pressed)
			elif mb.shift_pressed:
				ed.razor_at(Doc.snap_time(t, float(seq()["fps"])), 0, true)
		"trackfwd":
			if not c.is_empty():
				ed.select_forward(c, mb.shift_pressed)
			else:
				ed.select_ids([], false)
		_:
			_press_select(c, mb, p, tool)


func _press_select(c: Dictionary, mb: InputEventMouseButton, p: Vector2, tool: String) -> void:
	if c.is_empty():
		if not mb.shift_pressed:
			ed.select_ids([], false)
		ed.set_time(_snapped_time(x_to_t(p.x), false))
		_drag = {"kind": "scrub"}
		return
	if bool(Doc.track_state(seq(), String(c["track"]))["lock"]):
		return
	var edge := _edge_of(c, p)
	if edge != "" and tool in ["select", "ripple"]:
		if not (ed.sel as Array).has(int(c["id"])):
			ed.select_clip(c, false, not mb.alt_pressed)
		_drag = {"kind": "trim", "edge": edge, "id": int(c["id"]), "ripple": tool == "ripple", "linked": not mb.alt_pressed, "armed": false, "x": p.x}
		return
	if mb.shift_pressed:
		ed.select_clip(c, true, not mb.alt_pressed)
		if not (ed.sel as Array).has(int(c["id"])):
			return
	elif not (ed.sel as Array).has(int(c["id"])):
		ed.select_clip(c, false, not mb.alt_pressed)
	if tool == "slip":
		_drag = {"kind": "slip", "id": int(c["id"]), "x": p.x, "in0": float(c["in"]), "armed": false}
		return
	var orig: Dictionary = {}
	var names := rows()
	for id in ed.sel:
		var oc: Dictionary = ed.doc.find_clip(seq(), int(id))
		if not oc.is_empty() and not bool(Doc.track_state(seq(), String(oc["track"]))["lock"]):
			orig[int(id)] = {"start": float(oc["start"]), "track": String(oc["track"]), "row": names.find(String(oc["track"]))}
	_drag = {"kind": "move", "id": int(c["id"]), "orig": orig, "x": p.x, "t_press": x_to_t(p.x), "row0": row_at(p.y), "armed": false}


func _header_click(p: Vector2) -> void:
	var r := row_at(p.y)
	if r < 0:
		return
	var track := String(rows()[r])
	var st := Doc.track_state(seq(), track)
	var is_v := Doc.is_video_track(track)
	var key := ""
	if p.x >= 36 and p.x < 58:
		key = "lock"
	elif p.x >= 60 and p.x < 84:
		key = "hidden" if is_v else "mute"
	elif not is_v and p.x >= 86 and p.x < 110:
		key = "solo"
	if key == "":
		return
	ed.begin_edit()
	st[key] = not bool(st[key])
	if key == "solo" and bool(st[key]):
		pass
	ed.changed("tracks")


func _snap_points(exclude: Array) -> Array:
	var pts: Array = [0.0, ed.time]
	var s := seq()
	for c in s["clips"]:
		var d: Dictionary = c
		if exclude.has(int(d["id"])):
			continue
		pts.append(float(d["start"]))
		pts.append(Doc.clip_end(d))
	for m in s["markers"]:
		pts.append(float((m as Dictionary)["t"]))
	if float(s["mark_in"]) >= 0.0:
		pts.append(float(s["mark_in"]))
	if float(s["mark_out"]) >= 0.0:
		pts.append(float(s["mark_out"]))
	return pts


## Snaps `t` to frames and, when snapping is on, to the nearest edit / playhead / marker within a few pixels.
func _snapped_time(t: float, use_snap: bool, exclude: Array = []) -> float:
	var fps := float(seq()["fps"])
	var r := Doc.snap_time(maxf(0.0, t), fps)
	_snap_line = -1.0
	if use_snap and ed.snap_on:
		var best := SNAP_PX / pps
		for p in _snap_points(exclude):
			var d := absf(float(p) - t)
			if d < best:
				best = d
				r = float(p)
				_snap_line = r
	return r


func _on_drag(mm: InputEventMouseMotion) -> void:
	var p := mm.position
	var s := seq()
	var fps := float(s["fps"])
	match String(_drag["kind"]):
		"scrub":
			ed.set_time(_snapped_time(x_to_t(p.x), false))
		"pan":
			scroll_t = maxf(0.0, float(_drag["t0"]) - (p.x - float(_drag["x"])) / pps)
			scroll_y = clampf(float(_drag["y0"]) - (p.y - float(_drag["y"])), 0.0, _max_scroll_y())
			_update_bar()
			queue_redraw()
		"move":
			if not bool(_drag["armed"]):
				if absf(p.x - float(_drag["x"])) < 3.0 and row_at(p.y) == int(_drag["row0"]):
					return
				_drag["armed"] = true
				ed.begin_edit()
			_do_move(p, fps)
		"trim":
			if not bool(_drag["armed"]):
				if absf(p.x - float(_drag["x"])) < 2.0:
					return
				_drag["armed"] = true
				ed.begin_edit()
				_drag["snapshot"] = ed.doc.to_dict().duplicate(true) if bool(_drag["ripple"]) else {}
			_do_trim(p, fps)
		"slip":
			if not bool(_drag["armed"]):
				if absf(p.x - float(_drag["x"])) < 2.0:
					return
				_drag["armed"] = true
				ed.begin_edit()
			var c: Dictionary = ed.doc.find_clip(s, int(_drag["id"]))
			if not c.is_empty():
				var m: Dictionary = ed.doc.find_media(int(c["media"]))
				var d := (p.x - float(_drag["x"])) / pps * float(c["speed"])
				var lim := float(m.get("dur", 1e9)) - float(c["dur"]) * float(c["speed"]) if (not m.is_empty() and String(c["kind"]) in ["video", "audio"]) else 1e9
				c["in"] = clampf(Doc.snap_time(float(_drag["in0"]) - d, fps), 0.0, maxf(0.0, lim))
				ed.changed("clips")


func _do_move(p: Vector2, fps: float) -> void:
	var s := seq()
	var orig: Dictionary = _drag["orig"]
	if orig.is_empty():
		return
	var lead: Dictionary = orig.get(int(_drag["id"]), {})
	if lead.is_empty():
		lead = orig[orig.keys()[0]]
	var dt := x_to_t(p.x) - float(_drag["t_press"])
	var new_lead := float(lead["start"]) + dt
	var ids: Array = orig.keys()
	# snap the lead clip's start or end
	var lead_clip: Dictionary = ed.doc.find_clip(s, int(_drag["id"]))
	var dur := float(lead_clip["dur"]) if not lead_clip.is_empty() else 0.0
	var snapped_a := _snapped_time(new_lead, true, ids)
	if _snap_line < 0.0:
		var snapped_b := _snapped_time(new_lead + dur, true, ids)
		if _snap_line >= 0.0:
			snapped_a = snapped_b - dur
	dt = snapped_a - float(lead["start"])
	var earliest := 1e9
	for id in ids:
		earliest = minf(earliest, float((orig[id] as Dictionary)["start"]))
	dt = maxf(dt, -earliest)
	dt = roundf(dt * fps) / fps
	# dragging clips onto the top edge (video) or the bottom edge (audio) of the tracks makes a new track there
	var vc0 := int(s["vtracks"])
	var all_v := true
	var all_a := true
	var min_row := 9999
	var max_row := -1
	for id0 in ids:
		var r1 := int((orig[id0] as Dictionary)["row"])
		min_row = mini(min_row, r1)
		max_row = maxi(max_row, r1)
		if r1 < vc0:
			all_a = false
		else:
			all_v = false
	if all_v and min_row == 0 and not bool(_drag.get("grew_top", false)) and p.y >= RULER_H and p.y < row_y(0) + TRACK_H * 0.2:
		ed.doc.insert_track(s, true, true)
		for id1 in ids:
			(orig[id1] as Dictionary)["row"] = int((orig[id1] as Dictionary)["row"]) + 1
		_drag["row0"] = int(_drag["row0"]) + 1
		_drag["grew_top"] = true
		ed.changed("tracks")
	elif all_a and max_row == rows().size() - 1 and not bool(_drag.get("grew_bottom", false)) and p.y > row_y(rows().size()) - TRACK_H * 0.2:
		ed.doc.insert_track(s, false, false)
		_drag["grew_bottom"] = true
		ed.changed("tracks")
	var names := rows()
	var drow := row_at(p.y) - int(_drag["row0"]) if row_at(p.y) >= 0 else 0
	var vcount := int(s["vtracks"])
	for id in ids:
		var c: Dictionary = ed.doc.find_clip(s, int(id))
		if c.is_empty():
			continue
		var o: Dictionary = orig[id]
		c["start"] = float(o["start"]) + dt
		var r0 := int(o["row"])
		var is_v := r0 < vcount
		var lo := 0 if is_v else vcount
		var hi := vcount - 1 if is_v else names.size() - 1
		c["track"] = String(names[clampi(r0 + drow, lo, hi)])
	ed.changed("clips")


func _do_trim(p: Vector2, fps: float) -> void:
	var s := seq()
	var c: Dictionary = ed.doc.find_clip(s, int(_drag["id"]))
	if c.is_empty():
		return
	var targets: Array = [c]
	if bool(_drag["linked"]) and int(c["link"]) != 0:
		var o: Dictionary = ed.doc.find_clip(s, int(c["link"]))
		if not o.is_empty():
			targets.append(o)
	if bool(_drag["ripple"]) and not (_drag.get("base", {}) as Dictionary).is_empty():
		pass
	if not _drag.has("base"):
		var base: Dictionary = {}
		for tc in targets:
			var d: Dictionary = tc
			base[int(d["id"])] = {"start": float(d["start"]), "in": float(d["in"]), "dur": float(d["dur"])}
		_drag["base"] = base
		if bool(_drag["ripple"]):
			var after: Dictionary = {}
			for o2 in s["clips"]:
				var od: Dictionary = o2
				if targets.has(od):
					continue
				for tc2 in targets:
					var td: Dictionary = tc2
					if String(od["track"]) == String(td["track"]) and float(od["start"]) >= Doc.clip_end(td) - 0.000001:
						after[int(od["id"])] = float(od["start"])
			_drag["after"] = after
	var base2: Dictionary = _drag["base"]
	var lead_base: Dictionary = base2[int(c["id"])]
	var t := x_to_t(p.x)
	var edge := String(_drag["edge"])
	var exclude: Array = []
	for tc3 in targets:
		exclude.append(int((tc3 as Dictionary)["id"]))
	t = _snapped_time(t, true, exclude)
	var m: Dictionary = ed.doc.find_media(int(c["media"]))
	var limited := not m.is_empty() and String(c["kind"]) in ["video", "audio"]
	var one := 1.0 / fps
	for tc4 in targets:
		var d2: Dictionary = tc4
		var b: Dictionary = base2[int(d2["id"])]
		var sp := float(d2["speed"])
		if edge == "L":
			var end := float(b["start"]) + float(b["dur"])
			var ns := clampf(t, 0.0, end - one)
			if limited:
				ns = maxf(ns, float(b["start"]) - float(b["in"]) / sp)   # cannot pull the in point below 0
			d2["start"] = ns
			d2["in"] = float(b["in"]) + (ns - float(b["start"])) * sp
			d2["dur"] = end - ns
		else:
			var ne := maxf(t, float(b["start"]) + one)
			if limited:
				var m2: Dictionary = ed.doc.find_media(int(d2["media"]))
				if not m2.is_empty():
					ne = minf(ne, float(b["start"]) + (float(m2["dur"]) - float(b["in"])) / sp)
			d2["dur"] = ne - float(b["start"])
	if bool(_drag["ripple"]):
		var delta := Doc.clip_end(c) - (float(lead_base["start"]) + float(lead_base["dur"]))
		if edge == "L":
			delta = 0.0
			# a left ripple trim moves the clip back to where it started and pulls the rest earlier by what was cut
			var cut := float(c["start"]) - float(lead_base["start"])
			c["start"] = float(lead_base["start"])
			for tc5 in targets:
				(tc5 as Dictionary)["start"] = float(lead_base["start"])
			delta = -cut
		var after2: Dictionary = _drag.get("after", {})
		for id in after2.keys():
			var oc: Dictionary = ed.doc.find_clip(s, int(id))
			if not oc.is_empty():
				oc["start"] = maxf(0.0, float(after2[id]) + delta)
	ed.changed("clips")


func _end_drag() -> void:
	var kind := String(_drag.get("kind", ""))
	var armed := bool(_drag.get("armed", false))
	_snap_line = -1.0
	if kind == "move" and armed:
		var s := seq()
		var moved: Array = []
		for id in (_drag["orig"] as Dictionary).keys():
			var c: Dictionary = ed.doc.find_clip(s, int(id))
			if not c.is_empty():
				moved.append(c)
		for c2 in moved:
			ed.doc.overwrite(s, c2)
		ed.changed("clips")
	elif kind == "trim" and armed:
		var c3: Dictionary = ed.doc.find_clip(seq(), int(_drag["id"]))
		if not c3.is_empty() and not bool(_drag["ripple"]):
			ed.doc.overwrite(seq(), c3)
			var lk: Dictionary = ed.doc.find_clip(seq(), int(c3["link"]))
			if not lk.is_empty():
				ed.doc.overwrite(seq(), lk)
		ed.changed("clips")
	_drag = {}
	queue_redraw()


func _context(p: Vector2, gp: Vector2) -> void:
	var c := clip_at_point(p)
	_menu.clear()
	if c.is_empty():
		if p.y < RULER_H or p.x < HEAD_W:
			return
		_add_item("Paste", "paste")
		_add_item("Add Marker at Playhead", "marker")
	else:
		if not (ed.sel as Array).has(int(c["id"])):
			ed.select_clip(c, false, true)
		_add_item("Cut", "cut")
		_add_item("Copy", "copy")
		_add_item("Paste", "paste")
		_menu.add_separator()
		_add_item("Delete", "delete")
		_add_item("Ripple Delete", "ripple_delete")
		_menu.add_separator()
		_add_item("Add Edit at Playhead", "split")
		_add_item("Link / Unlink", "link")
		_add_item("Enable / Disable", "enable")
		_menu.add_separator()
		_add_item("Speed 50%", "speed_50")
		_add_item("Speed 100%", "speed_100")
		_add_item("Speed 200%", "speed_200")
		_add_item("Fade In 1s", "fade_in")
		_add_item("Fade Out 1s", "fade_out")
	_menu.position = Vector2i(gp)
	_menu.popup()


func _add_item(text: String, action: String) -> void:
	_menu.add_item(text, _menu.item_count)
	_menu.set_item_metadata(_menu.item_count - 1, action)


# --- drag and drop from the Project panel ------------------------------------------------------------------------------------------------

## An effect dragged from the Effects tab: only a clip that can take effects accepts it, and it lights up.
func _fx_can_drop(at: Vector2) -> bool:
	_ghost = {}
	var c := clip_at_point(at)
	var ok := not c.is_empty() and Fx.kind_supported(String(c["kind"]))
	var id := int(c["id"]) if ok else -1
	if id != _fx_hover:
		_fx_hover = id
		queue_redraw()
	return ok


## Which track a dropped item lands on. Returns the track name, or "+top" / "+bottom": the pointer is on the top or
## bottom edge of its group (or past it), so a NEW track is made there. `video` says which group the item belongs to
## (audio files go to audio tracks, everything else to video tracks). An empty timeline always makes the first track.
func track_for_drop(at: Vector2, video: bool) -> String:
	var s := seq()
	var names := rows()
	var vcount := int(s["vtracks"]) if not s.is_empty() else 0
	var acount := names.size() - vcount
	if (video and vcount == 0) or (not video and acount == 0):
		return "+top" if video else "+bottom"
	var edge := TRACK_H * 0.28
	var y_end := row_y(names.size())
	var r := row_at(at.y)
	if video:
		var y_top := row_y(0)
		var y_vend := row_y(vcount)
		if at.y < y_top + edge:
			return "+top"
		if at.y > y_end or (at.y >= y_vend - edge and at.y <= y_vend + edge * 0.4):
			return "+bottom"
		if r >= 0 and r < vcount:
			return String(names[r])
		return String(names[vcount - 1])
	var y_a := row_y(vcount)
	if at.y > y_end - edge:
		return "+bottom"
	if at.y >= y_a and at.y < y_a + edge:
		return "+top"
	if r >= vcount:
		return String(names[r])
	return String(names[vcount])


## Where an item dropped at `at` would land: {"track", "start"}.
func target_at(at: Vector2, video: bool = true) -> Dictionary:
	return {"track": track_for_drop(at, video), "start": _snapped_time(maxf(0.0, x_to_t(at.x)), true)}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if typeof(data) == TYPE_DICTIONARY and ((data as Dictionary).has("fc_intro") or (data as Dictionary).has("fc_opening") or (data as Dictionary).has("fc_preset")):
		var tg := target_at(at)
		_fx_hover = -1
		_ghost = {"track": String(tg["track"]), "start": float(tg["start"]), "dur": 5.0, "video": true}
		queue_redraw()
		return true
	if typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has("fc_fx"):
		return _fx_can_drop(at)
	if typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has("fc_basic"):
		_ghost = {}
		var bc := clip_at_point(at)
		var bid := int(bc["id"]) if not bc.is_empty() else -1
		if bid != _fx_hover:
			_fx_hover = bid
			queue_redraw()
		return not bc.is_empty()
	if typeof(data) != TYPE_DICTIONARY or not (data as Dictionary).has("fc_media"):
		_ghost = {}
		return false
	var d: Dictionary = data
	var s := seq()
	var ids: Array = d["fc_media"]
	var m: Dictionary = ed.doc.find_media(int(ids[0]))
	if m.is_empty():
		return false
	var want_video := String(m["kind"]) != "audio"
	var mdur := float(m["dur"]) if String(m["kind"]) != "image" else Doc.STILL_LENGTH
	if s.is_empty():
		_ghost = {"track": "+top" if want_video else "+bottom", "start": 0.0, "dur": mdur, "video": want_video}
		queue_redraw()
		return true
	if at.x < HEAD_W:
		_ghost = {}
		queue_redraw()
		return false
	var tg := target_at(at, want_video)
	_ghost = {"track": String(tg["track"]), "start": float(tg["start"]), "dur": mdur, "video": want_video}
	queue_redraw()
	return true


func _drop_data(at: Vector2, data: Variant) -> void:
	if typeof(data) == TYPE_DICTIONARY and ((data as Dictionary).has("fc_intro") or (data as Dictionary).has("fc_opening") or (data as Dictionary).has("fc_preset")):
		var dd := data as Dictionary
		var tg := target_at(at)
		_ghost = {}
		_snap_line = -1.0
		var gk := "preset"
		if dd.has("fc_intro"):
			gk = "text"
		elif dd.has("fc_opening"):
			gk = "opening"
		ed.drop_generated(gk, String(dd.get("fc_intro", dd.get("fc_opening", dd.get("fc_preset", "")))), String(tg["track"]), float(tg["start"]))
		queue_redraw()
		return
	if typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has("fc_basic"):
		var bc := clip_at_point(at)
		_fx_hover = -1
		if not bc.is_empty():
			ed.drop_basic_effect(String((data as Dictionary)["fc_basic"]), int(bc["id"]))
		queue_redraw()
		return
	if typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has("fc_fx"):
		var c := clip_at_point(at)
		_fx_hover = -1
		if not c.is_empty():
			ed.drop_effect(String((data as Dictionary)["fc_fx"]), int(c["id"]))
		queue_redraw()
		return
	var g := _ghost
	_ghost = {}
	_snap_line = -1.0
	var d: Dictionary = data
	if seq().is_empty():
		var fm: Dictionary = ed.doc.find_media(int((d["fc_media"] as Array)[0]))
		ed.drop_media(d["fc_media"], "+bottom" if (not fm.is_empty() and String(fm["kind"]) == "audio") else "+top", 0.0)
	elif not g.is_empty():
		ed.drop_media(d["fc_media"], String(g["track"]), float(g["start"]))
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_fx_hover = -1
		_ghost = {}
		_snap_line = -1.0
		queue_redraw()
