@tool
extends Control
## DotCraft grid: draws the visible cells and handles selection, typing, in-cell editing, copy / paste, scrolling,
## frozen panes, merged cells, borders, wrapped text, conditional formats, notes, ink, filter buttons, the fill handle,
## drag-resizing, trace arrows and the page-break overlays. Original code.

const Model := preload("res://addons/zetra_blue/dotcraft/dc_model.gd")
const Ops := preload("res://addons/zetra_blue/dotcraft/dc_ops.gd")
const L := preload("res://addons/zetra_blue/dotcraft/dc_lib.gd")

signal selection_changed
signal changed                 # the sheet content or style changed
signal before_change           # about to change: take an undo snapshot now
signal zoom_wanted(value: float)
signal filter_requested(col: int, rect: Rect2)
signal dropdown_requested(col: int, row: int, rect: Rect2)
signal context_requested(at: Vector2)
signal blocked(message: String)
signal invalid_entry(message: String)
signal painter_done
signal tool_finished
signal cell_entered(c: int, r: int, text: String)
signal object_selected

const SB := 14                 # scrollbar thickness
const RULER := 16
const STYLE_KEYS: Array[String] = ["b", "i", "u", "s", "fill", "fg", "al", "va", "fmt", "dec", "fmtx", "font", "size", "wrap", "ind", "bt", "bb", "bl", "br", "ul"]
const PEN_COLORS: Dictionary = {"blue": "#1f4fd8", "black": "#16161a", "red": "#d92b2b", "hl": "#ffe600"}

var book
var zoom := 1.0
var show_grid := true
var show_heads := true
var ruler_on := false
var smooth := false
var accent := Color("ff5a5a")
var colors: Dictionary = {"bg": Color.WHITE, "grid": Color(0.86, 0.86, 0.86), "head_bg": Color(0.95, 0.95, 0.96), "head_fg": Color(0.30, 0.30, 0.33), "ink": Color(0.10, 0.10, 0.12), "line": Color(0.78, 0.78, 0.8)}
var view_mode := "normal"      # "normal" | "pagebreak" | "layout"
var tool := ""                 # "" | "pen_blue" | "pen_black" | "pen_red" | "hl" | "eraser" | "objects"
var painter: Dictionary = {}   # format painter style waiting to be applied
var traces: Array = []         # [[Vector2i from, Vector2i to], ...]
var ink_sel := -1
var chart_sel := -1
var show_all_notes := false
var circles: Array = []        # cells circled by Circle Invalid Data
var anchor := Vector2i(0, 0)   # active cell
var sel_end := Vector2i(0, 0)  # other corner of the selection
var first_col := 0
var first_row := 0

var _edit: LineEdit
var _editing := false
var _h: HScrollBar
var _v: VScrollBar
var _drag := ""                # "" | "cells" | "col" | "row" | "colsize" | "rowsize" | "fill" | "ink" | "erase" | "obj"
var _drag_idx := 0
var _drag_start := Vector2.ZERO
var _drag_orig := 0.0
var _fill_dst: Array = []
var _font: Font
var _fcache: Dictionary = {}
var _clip: Array = []          # [[cell dict]] rows of copied cells
var _clip_vals: Array = []
var _clip_text := ""
var _clip_origin := Vector2i.ZERO
var _clip_cut := false
var _gc: Dictionary = {}
var _tween: Tween


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(300, 200)


func setup(model) -> void:
	book = model
	_font = get_theme_default_font()
	_edit = LineEdit.new()
	_edit.visible = false
	_edit.text_submitted.connect(_on_edit_submitted)
	_edit.gui_input.connect(_on_edit_gui_input)
	_edit.text_changed.connect(_on_edit_text_changed)
	add_child(_edit)
	_h = HScrollBar.new()
	_h.max_value = Model.MAX_COLS
	_h.step = 1
	_h.value_changed.connect(_on_hscroll)
	add_child(_h)
	_v = VScrollBar.new()
	_v.max_value = Model.MAX_ROWS
	_v.step = 1
	_v.value_changed.connect(_on_vscroll)
	add_child(_v)
	resized.connect(_layout)
	_layout()


## Drop cached geometry and redraw (call after changing the book from outside).
func refresh() -> void:
	_gc.clear()
	_layout()


func _variant(bold: bool, italic: bool) -> Font:
	var fv := FontVariation.new()
	fv.base_font = _font
	if bold:
		fv.variation_embolden = 0.55
	if italic:
		fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.22, 1), Vector2.ZERO)
	return fv


func _font_for(cd: Dictionary) -> Font:
	var fname := String(cd.get("font", ""))
	var b := bool(cd.get("b", false))
	var i := bool(cd.get("i", false))
	var key := "%s|%s|%s" % [fname, b, i]
	if _fcache.has(key):
		return _fcache[key]
	var f: Font
	if fname == "" or fname == "Default":
		f = _font if not (b or i) else _variant(b, i)
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([fname])
		sf.font_weight = 700 if b else 400
		sf.font_italic = i
		var fb: Array[Font] = [_font]
		sf.fallbacks = fb
		f = sf
	_fcache[key] = f
	return f


func _px(cd: Dictionary) -> int:
	return maxi(6, int(round(float(cd.get("size", 11)) * 1.18 * zoom)))


# --- Metrics ---------------------------------------------------------------------------------

func hdr_w() -> int:
	return int(round(46.0 * zoom)) if show_heads else 0


func hdr_h() -> int:
	return (maxi(14, int(round(22.0 * zoom))) if show_heads else 0) + (RULER if ruler_on else 0)


func head_row_h() -> int:
	return maxi(14, int(round(22.0 * zoom))) if show_heads else 0


func col_px(c: int) -> int:
	if Ops.col_hidden(book, c):
		return 0
	return maxi(8, int(round(float(book.col_width(c)) * zoom)))


func row_px(r: int) -> int:
	if Ops.row_hidden(book, r):
		return 0
	var d: Dictionary = book.sheet().get("heights", {})
	if d.has(str(r)):
		return maxi(3, int(round(float(d[str(r)]) * zoom)))
	var auto: Dictionary = _gc.get("auto", {})
	return maxi(14, int(round(float(auto.get(r, Ops.DEFAULT_ROW_H)) * zoom)))


func font_size() -> int:
	return maxi(8, int(round(13.0 * zoom)))


func _frz() -> Array:
	var f: Variant = book.sheet().get("freeze", [0, 0])
	return [int((f as Array)[0]), int((f as Array)[1])]


## Natural row height at zoom 1: grows for large fonts and wrapped text.
func _natural_h(r: int, used_cols: int) -> float:
	var h := float(Ops.DEFAULT_ROW_H)
	for c in used_cols:
		var cd: Dictionary = book.cell(c, r)
		if cd.is_empty():
			continue
		var sz := float(cd.get("size", 11))
		h = maxf(h, sz * 1.18 * 1.65)
		if bool(cd.get("wrap", false)):
			var f := _font_for(cd)
			var fs := int(round(sz * 1.18))
			var text: String = book.display(c, r)
			var w := float(book.col_width(c)) - 8.0
			var rect: Array = Ops.merge_at(book, c, r)
			if not rect.is_empty():
				w = 0.0
				for k in range(int(rect[0]), int(rect[2]) + 1):
					w += float(book.col_width(k))
				w -= 8.0
			var sz2 := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, maxf(20.0, w), fs)
			h = maxf(h, sz2.y + 8.0)
	return h


## Visible columns and rows with their pixel positions: {"cols": [[c, x, w]], "rows": [[r, y, h]]} (frozen first).
func _geom() -> Dictionary:
	var fz := _frz()
	var key := "%d|%d|%d|%d|%d|%.3f|%s|%s|%d|%d|%d" % [book.rev, first_col, first_row, int(size.x), int(size.y), zoom, show_heads, ruler_on, book.active, fz[0], fz[1]]
	if _gc.get("key", "") == key:
		return _gc
	var auto := {}
	var used: Vector2i = book.used_size()
	var cols: Array = []
	var rows: Array = []
	var x := float(hdr_w())
	var c := 0
	while c < Model.MAX_COLS and x < size.x:
		if c == int(fz[0]):
			c = maxi(first_col, c)
		var w := col_px(c)
		if w > 0:
			cols.append([c, x, w])
			x += w
		c += 1
		if c == int(fz[0]) and first_col > c:
			c = first_col
	var y := float(hdr_h())
	var r := 0
	_gc["auto"] = auto
	while r < Model.MAX_ROWS and y < size.y:
		if r == int(fz[1]):
			r = maxi(first_row, r)
		if not Ops.row_hidden(book, r):
			if not (book.sheet().get("heights", {}) as Dictionary).has(str(r)):
				auto[r] = _natural_h(r, used.x)
			var hh := row_px(r)
			rows.append([r, y, hh])
			y += hh
		r += 1
		if r == int(fz[1]) and first_row > r:
			r = first_row
	_gc = {"key": key, "cols": cols, "rows": rows, "auto": auto, "used": used}
	return _gc


func _vis_rows() -> int:
	var g := _geom()
	var fz := _frz()
	return maxi(1, (g["rows"] as Array).size() - int(fz[1]) - 1)


func _vis_cols() -> int:
	var g := _geom()
	var fz := _frz()
	return maxi(1, (g["cols"] as Array).size() - int(fz[0]) - 1)


func _layout() -> void:
	if _v == null:
		return
	var fz := _frz()
	_v.min_value = fz[1]
	_h.min_value = fz[0]
	first_row = maxi(first_row, int(fz[1]))
	first_col = maxi(first_col, int(fz[0]))
	_v.position = Vector2(size.x - SB, 0)
	_v.size = Vector2(SB, maxf(0.0, size.y - SB))
	_h.position = Vector2(0, size.y - SB)
	_h.size = Vector2(maxf(0.0, size.x - SB), SB)
	_gc.clear()
	_v.page = _vis_rows()
	_h.page = _vis_cols()
	_place_edit()
	queue_redraw()


func _on_vscroll(v: float) -> void:
	first_row = clampi(int(v), 0, Model.MAX_ROWS - 1)
	_place_edit()
	queue_redraw()


func _on_hscroll(v: float) -> void:
	first_col = clampi(int(v), 0, Model.MAX_COLS - 1)
	_h.page = _vis_cols()
	_place_edit()
	queue_redraw()


func col_x(c: int) -> float:
	var g := _geom()
	var cols: Array = g["cols"]
	for e in cols:
		if int(e[0]) == c:
			return float(e[1])
	if cols.is_empty():
		return float(hdr_w())
	var fz := _frz()
	if c < first_col and c >= int(fz[0]):
		var x0 := float(hdr_w())
		var at := first_col
		for e in cols:
			if int(e[0]) >= maxi(first_col, int(fz[0])):
				x0 = float(e[1])
				at = int(e[0])
				break
		for k in range(c, at):
			x0 -= col_px(k)
		return x0
	var last: Array = cols[cols.size() - 1]
	var x := float(last[1]) + float(last[2])
	for k in range(int(last[0]) + 1, c):
		x += col_px(k)
	return x


func row_y(r: int) -> float:
	var g := _geom()
	var rows: Array = g["rows"]
	for e in rows:
		if int(e[0]) == r:
			return float(e[1])
	if rows.is_empty():
		return float(hdr_h())
	var fz := _frz()
	if r < first_row and r >= int(fz[1]):
		var y0 := float(hdr_h())
		var at := first_row
		for e in rows:
			if int(e[0]) >= maxi(first_row, int(fz[1])):
				y0 = float(e[1])
				at = int(e[0])
				break
		for k in range(r, at):
			y0 -= row_px(k)
		return y0
	var last: Array = rows[rows.size() - 1]
	var y := float(last[1]) + float(last[2])
	for k in range(int(last[0]) + 1, r):
		y += row_px(k)
	return y


func cell_rect(c: int, r: int) -> Rect2:
	return Rect2(col_x(c), row_y(r), col_px(c), row_px(r))


## Rectangle of the cell, or of the whole merged block it belongs to.
func block_rect(c: int, r: int) -> Rect2:
	var m: Array = Ops.merge_at(book, c, r)
	if m.is_empty():
		return cell_rect(c, r)
	var a := cell_rect(int(m[0]), int(m[1]))
	var b := cell_rect(int(m[2]), int(m[3]))
	return Rect2(a.position, b.end - a.position)


func cell_at(p: Vector2) -> Vector2i:
	var g := _geom()
	var cols: Array = g["cols"]
	var rows: Array = g["rows"]
	var c := int((cols[cols.size() - 1] as Array)[0]) if not cols.is_empty() else 0
	for e in cols:
		if p.x < float(e[1]) + float(e[2]):
			c = int(e[0])
			break
	var r := int((rows[rows.size() - 1] as Array)[0]) if not rows.is_empty() else 0
	for e in rows:
		if p.y < float(e[1]) + float(e[2]):
			r = int(e[0])
			break
	return Vector2i(c, r)


func _is_visible_row(r: int, full: bool) -> bool:
	for e in (_geom()["rows"] as Array):
		if int(e[0]) == r:
			return (not full) or float(e[1]) + float(e[2]) <= size.y - SB + 1.0
	return false


func _is_visible_col(c: int, full: bool) -> bool:
	for e in (_geom()["cols"] as Array):
		if int(e[0]) == c:
			return (not full) or float(e[1]) + float(e[2]) <= size.x - SB + 1.0
	return false


func ensure_visible(c: int, r: int) -> void:
	var fz := _frz()
	if r >= int(fz[1]):
		if r < first_row:
			_v.value = r
		elif not _is_visible_row(r, true):
			var guard := 0
			_v.value = maxi(first_row, r - _vis_rows() + 1)
			while not _is_visible_row(r, true) and first_row < r and guard < 2000:
				_v.value = first_row + 1
				guard += 1
	if c >= int(fz[0]):
		if c < first_col:
			_h.value = c
		else:
			var guard2 := 0
			while not _is_visible_col(c, true) and first_col < c and guard2 < 200:
				_h.value = first_col + 1
				guard2 += 1
	queue_redraw()


# --- Selection -------------------------------------------------------------------------------

func sel_rect() -> Array:
	return [mini(anchor.x, sel_end.x), mini(anchor.y, sel_end.y), maxi(anchor.x, sel_end.x), maxi(anchor.y, sel_end.y)]


func _snap_merges() -> void:
	var merges: Array = book.sheet().get("merges", [])
	if merges.is_empty():
		return
	var rect := sel_rect()
	var grew := true
	var guard := 0
	while grew and guard < 20:
		grew = false
		guard += 1
		for m in merges:
			if Ops.intersects(m, rect):
				var nr := [mini(int(rect[0]), int(m[0])), mini(int(rect[1]), int(m[1])), maxi(int(rect[2]), int(m[2])), maxi(int(rect[3]), int(m[3]))]
				if nr != rect:
					rect = nr
					grew = true
	anchor = Vector2i(int(rect[0]), int(rect[1]))
	sel_end = Vector2i(int(rect[2]), int(rect[3]))


func select(a: Vector2i, b: Vector2i = Vector2i(-1, -1)) -> void:
	anchor = Vector2i(clampi(a.x, 0, Model.MAX_COLS - 1), clampi(a.y, 0, Model.MAX_ROWS - 1))
	sel_end = anchor if b.x < 0 else Vector2i(clampi(b.x, 0, Model.MAX_COLS - 1), clampi(b.y, 0, Model.MAX_ROWS - 1))
	_snap_merges()
	ensure_visible(sel_end.x, sel_end.y)
	selection_changed.emit()
	queue_redraw()


func _step(c: int, r: int, dc: int, dr: int) -> Vector2i:
	var m: Array = Ops.merge_at(book, c, r)
	var nc := c
	var nr := r
	if not m.is_empty():
		if dc > 0:
			nc = int(m[2])
		elif dc < 0:
			nc = int(m[0])
		if dr > 0:
			nr = int(m[3])
		elif dr < 0:
			nr = int(m[1])
	nc = clampi(nc + dc, 0, Model.MAX_COLS - 1)
	nr = clampi(nr + dr, 0, Model.MAX_ROWS - 1)
	var guard := 0
	while guard < 1100 and ((dr != 0 and Ops.row_hidden(book, nr) and nr > 0 and nr < Model.MAX_ROWS - 1) or (dc != 0 and Ops.col_hidden(book, nc) and nc > 0 and nc < Model.MAX_COLS - 1)):
		nc = clampi(nc + dc, 0, Model.MAX_COLS - 1)
		nr = clampi(nr + dr, 0, Model.MAX_ROWS - 1)
		guard += 1
	return Vector2i(nc, nr)


func move(dc: int, dr: int, extend: bool) -> void:
	if extend:
		var t := _step(sel_end.x, sel_end.y, dc, dr)
		sel_end = t
		_snap_merges_extend()
		ensure_visible(sel_end.x, sel_end.y)
		selection_changed.emit()
		queue_redraw()
	else:
		select(_step(anchor.x, anchor.y, dc, dr))


func _snap_merges_extend() -> void:
	var merges: Array = book.sheet().get("merges", [])
	if merges.is_empty():
		return
	var a := anchor
	var e := sel_end
	_snap_merges()
	if a != anchor:
		anchor = a
	sel_end = e


## Ctrl+arrow: jump to the edge of the current block of data.
func jump(dc: int, dr: int, extend: bool) -> void:
	var p := sel_end if extend else anchor
	var used: Vector2i = book.used_size()
	var filled := func(c: int, r: int) -> bool: return book.raw(c, r) != ""
	var nxt := Vector2i(p.x + dc, p.y + dr)
	if nxt.x < 0 or nxt.y < 0 or nxt.x >= Model.MAX_COLS or nxt.y >= Model.MAX_ROWS:
		return
	var steps := 0
	if filled.call(p.x, p.y) and filled.call(nxt.x, nxt.y):
		while true:
			var n2 := Vector2i(p.x + dc, p.y + dr)
			if n2.x < 0 or n2.y < 0 or n2.x >= Model.MAX_COLS or n2.y >= Model.MAX_ROWS or not filled.call(n2.x, n2.y):
				break
			p = n2
			steps += 1
	else:
		p = nxt
		while true:
			if filled.call(p.x, p.y):
				break
			var n3 := Vector2i(p.x + dc, p.y + dr)
			if n3.x < 0 or n3.y < 0 or n3.x >= Model.MAX_COLS or n3.y >= Model.MAX_ROWS or p.x > used.x + 1 + (Model.MAX_COLS if dc != 0 else 0) and false:
				break
			p = n3
			steps += 1
			if steps > 2000:
				break
	if extend:
		sel_end = p
		ensure_visible(p.x, p.y)
		selection_changed.emit()
		queue_redraw()
	else:
		select(p)


func selection_stats() -> Dictionary:
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	var count := 0
	var total := 0.0
	var nums := 0
	var mn := INF
	var mx := -INF
	for rr in range(int(r[1]), mini(int(r[3]), used.y - 1) + 1):
		if Ops.row_hidden(book, rr):
			continue
		for cc in range(int(r[0]), mini(int(r[2]), used.x - 1) + 1):
			if book.raw(cc, rr) == "":
				continue
			count += 1
			if book.is_number_cell(cc, rr):
				var v := float(book.value(cc, rr))
				total += v
				nums += 1
				mn = minf(mn, v)
				mx = maxf(mx, v)
	return {"count": count, "nums": nums, "sum": total, "avg": total / float(nums) if nums > 0 else 0.0, "min": mn if nums > 0 else 0.0, "max": mx if nums > 0 else 0.0}


func can_edit(c: int, r: int) -> bool:
	if not bool(book.sheet().get("protect", false)):
		return true
	if bool(book.cell(c, r).get("ul", false)):
		return true
	for rect in book.sheet().get("allow", []):
		if Ops.contains(rect, c, r):
			return true
	return false


func _selection_editable() -> bool:
	if not bool(book.sheet().get("protect", false)):
		return true
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	for rr in range(int(r[1]), mini(int(r[3]), maxi(used.y, int(r[1]) + 1) - 1) + 1):
		for cc in range(int(r[0]), mini(int(r[2]), maxi(used.x, int(r[0]) + 1) - 1) + 1):
			if not can_edit(cc, rr):
				blocked.emit("The cell you're trying to change is on a protected sheet. To make a change, unprotect the sheet (Review > Protect Sheet).")
				return false
	return true


# --- Drawing ---------------------------------------------------------------------------------

func _fit(text: String, f: Font, fs: int, width: float) -> String:
	if width <= 2.0:
		return ""
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var lo := 0
	var hi := text.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if f.get_string_size(text.left(mid), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
			lo = mid
		else:
			hi = mid - 1
	return text.left(lo)


func _color_of(cd: Dictionary, key: String, fallback: Color) -> Color:
	var s := String(cd.get(key, ""))
	if s == "":
		return fallback
	return Color.html(s)


func _draw_cell_fill(c: int, r: int, rect: Rect2, cf: Dictionary) -> void:
	var cd: Dictionary = book.cell(c, r)
	var fill := String(cf.get("fill", cd.get("fill", "")))
	if fill != "":
		draw_rect(rect, Color.html(fill))
	if cf.has("bar"):
		var bw := (rect.size.x - 4.0) * float(cf["bar"])
		draw_rect(Rect2(rect.position.x + 2, rect.position.y + 3, bw, rect.size.y - 6), Color.html(String(cf.get("bar_color", "#638ec6"))))


func _draw_borders(rect: Rect2, cd: Dictionary) -> void:
	for k in ["bt", "bb", "bl", "br"]:
		var spec := String(cd.get(k, ""))
		if spec == "":
			continue
		var parts := spec.split(":")
		var col := Color.html(parts[0])
		var w := float(parts[1]) if parts.size() > 1 else 1.0
		match k:
			"bt": draw_line(rect.position, Vector2(rect.end.x, rect.position.y), col, w)
			"bb": draw_line(Vector2(rect.position.x, rect.end.y), rect.end, col, w)
			"bl": draw_line(rect.position, Vector2(rect.position.x, rect.end.y), col, w)
			"br": draw_line(Vector2(rect.end.x, rect.position.y), rect.end, col, w)


func _empty_to_right(c: int, r: int, cols: Array) -> float:
	var extra := 0.0
	for e in cols:
		if int(e[0]) > c:
			if book.raw(int(e[0]), r) != "" or not Ops.merge_at(book, int(e[0]), r).is_empty():
				break
			extra += float(e[2])
	return extra


func _empty_to_left(c: int, r: int, cols: Array) -> float:
	var extra := 0.0
	for k in range(cols.size() - 1, -1, -1):
		var e: Array = cols[k]
		if int(e[0]) < c:
			if book.raw(int(e[0]), r) != "" or not Ops.merge_at(book, int(e[0]), r).is_empty():
				break
			extra += float(e[2])
	return extra


func _draw_cell_text(c: int, r: int, rect: Rect2, cf: Dictionary, cols: Array) -> void:
	var cd: Dictionary = book.cell(c, r)
	var text: String = book.display(c, r)
	if text == "" and not cf.has("icon"):
		return
	var f := _font_for(cd)
	var fs := _px(cd)
	var fg: Color = _color_of(cd, "fg", colors["ink"])
	if cf.has("fg"):
		fg = Color.html(String(cf["fg"]))
	var val: Variant = book.value(c, r)
	var is_err: bool = Model.is_error(val) and not book.show_formulas
	if is_err:
		fg = Color("c0392b")
	var is_num: bool = typeof(val) == TYPE_FLOAT and not book.show_formulas
	var al := String(cd.get("al", ""))
	if al == "" or al == "general":
		if is_num:
			al = "right"
		elif is_err or typeof(val) == TYPE_BOOL:
			al = "center"
		else:
			al = "left"
	var indent := float(cd.get("ind", 0)) * 9.0 * zoom
	var pad := 4.0
	var icon_w := 0.0
	if cf.has("icon"):
		icon_w = 14.0 * zoom
		var ic: int = int(cf["icon"])
		var icol: Color = [Color("e5534b"), Color("f2b01e"), Color("3fa34d")][ic]
		draw_circle(Vector2(rect.position.x + 9.0 * zoom, rect.position.y + rect.size.y * 0.5), 5.0 * zoom, icol)
	var wrap: bool = bool(cd.get("wrap", false)) and not book.show_formulas
	var va := String(cd.get("va", "bottom"))
	var strike := bool(cd.get("s", false))
	var under := bool(cd.get("u", false))
	if wrap:
		var w := maxf(8.0, rect.size.x - pad * 2.0 - indent - icon_w)
		var line_h := f.get_height(fs)
		var total := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
		var max_lines := maxi(1, int(floor((rect.size.y - 2.0) / line_h)))
		var top := rect.position.y + 2.0
		if va == "bottom":
			top = rect.end.y - minf(total, rect.size.y - 2.0) - 2.0
		elif va == "middle":
			top = rect.position.y + (rect.size.y - minf(total, rect.size.y - 2.0)) * 0.5
		var h_al := HORIZONTAL_ALIGNMENT_LEFT
		if al == "center":
			h_al = HORIZONTAL_ALIGNMENT_CENTER
		elif al == "right":
			h_al = HORIZONTAL_ALIGNMENT_RIGHT
		draw_multiline_string(f, Vector2(rect.position.x + pad + indent + icon_w, top + f.get_ascent(fs)), text, h_al, w, fs, max_lines, fg)
		return
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var avail := maxf(4.0, rect.size.x - pad * 2.0 - indent - icon_w)
	if is_num and tw > avail:
		var hw := maxf(1.0, f.get_string_size("#", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		text = "#".repeat(maxi(1, int(avail / hw)))
		tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tx := rect.position.x + pad + indent + icon_w
	var span_l := 0.0
	var span_r := 0.0
	if not is_num and tw > avail and Ops.merge_at(book, c, r).is_empty():
		if al == "left":
			span_r = _empty_to_right(c, r, cols)
		elif al == "right":
			span_l = _empty_to_left(c, r, cols)
		else:
			span_r = _empty_to_right(c, r, cols) * 0.5
			span_l = _empty_to_left(c, r, cols) * 0.5
	var room := avail + span_l + span_r
	var shown := _fit(text, f, fs, room)
	var sw := f.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if al == "right":
		tx = rect.end.x - pad - minf(sw, room)
	elif al == "center":
		tx = rect.position.x + pad + indent + icon_w - span_l + (room - minf(sw, room)) * 0.5
	else:
		tx = rect.position.x + pad + indent + icon_w
	var asc := f.get_ascent(fs)
	var hgt := f.get_height(fs)
	var base := rect.position.y + rect.size.y * 0.5 - hgt * 0.5 + asc
	if va == "top":
		base = rect.position.y + 2.0 + asc
	elif va == "bottom":
		base = rect.end.y - 3.0 - hgt + asc
	draw_string(f, Vector2(tx, base), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
	if under:
		draw_line(Vector2(tx, base + 2), Vector2(tx + sw, base + 2), fg, 1.0)
	if strike:
		draw_line(Vector2(tx, base - asc * 0.35), Vector2(tx + sw, base - asc * 0.35), fg, 1.0)


func _ink_pos(pt: Array) -> Vector2:
	var cf := float(pt[0])
	var rf := float(pt[1])
	var ci := clampi(int(floor(cf)), 0, Model.MAX_COLS - 1)
	var ri := clampi(int(floor(rf)), 0, Model.MAX_ROWS - 1)
	return Vector2(col_x(ci) + (cf - float(ci)) * float(col_px(ci) if col_px(ci) > 0 else int(book.col_width(ci) * zoom)), row_y(ri) + (rf - float(ri)) * float(row_px(ri) if row_px(ri) > 0 else 22))


func _ink_at(p: Vector2) -> Array:
	var cc := cell_at(p)
	var cr := cell_rect(cc.x, cc.y)
	var fx := (p.x - cr.position.x) / maxf(1.0, cr.size.x)
	var fy := (p.y - cr.position.y) / maxf(1.0, cr.size.y)
	return [float(cc.x) + clampf(fx, 0.0, 0.999), float(cc.y) + clampf(fy, 0.0, 0.999)]


func _draw() -> void:
	if book == null:
		return
	var g := _geom()
	var cols: Array = g["cols"]
	var rows: Array = g["rows"]
	var hw := hdr_w()
	var hh := hdr_h()
	var hr := head_row_h()
	var gcol: Color = colors["grid"]
	var bg: Color = colors["bg"]
	var area := Rect2(hw, hh, size.x - hw, size.y - hh)
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	if cols.is_empty() or rows.is_empty():
		return
	var right_edge := float((cols[cols.size() - 1] as Array)[1]) + float((cols[cols.size() - 1] as Array)[2])
	var bottom_edge := float((rows[rows.size() - 1] as Array)[1]) + float((rows[rows.size() - 1] as Array)[2])
	var sheet: Dictionary = book.sheet()
	var merges: Array = sheet.get("merges", [])
	var has_cf: bool = not (sheet.get("cf", []) as Array).is_empty()
	var skip := {}
	for m in merges:
		for ce in cols:
			var cc: int = ce[0]
			if cc < int(m[0]) or cc > int(m[2]):
				continue
			for re in rows:
				var rr: int = re[0]
				if rr >= int(m[1]) and rr <= int(m[3]):
					skip["%d,%d" % [cc, rr]] = true
	var cfs := {}
	if has_cf:
		for ce in cols:
			for re in rows:
				var s: Dictionary = Ops.cf_style(book, int(ce[0]), int(re[0]))
				if not s.is_empty():
					cfs["%d,%d" % [ce[0], re[0]]] = s

	# 1. fills
	for ce in cols:
		for re in rows:
			var k := "%d,%d" % [ce[0], re[0]]
			if skip.has(k):
				continue
			var rect := Rect2(float(ce[1]), float(re[1]), float(ce[2]), float(re[2]))
			_draw_cell_fill(int(ce[0]), int(re[0]), rect, cfs.get(k, {}))

	# 2. selection tint (the active cell stays clear)
	var r := sel_rect()
	var a0 := cell_rect(int(r[0]), int(r[1]))
	var a1 := cell_rect(int(r[2]), int(r[3]))
	var sel := Rect2(a0.position, a1.end - a0.position)
	draw_rect(sel.intersection(area), Color(accent.r, accent.g, accent.b, 0.10))
	var act := block_rect(anchor.x, anchor.y)
	if sel.size.x > act.size.x + 1 or sel.size.y > act.size.y + 1:
		draw_rect(act, bg)
		var acf: Dictionary = cfs.get("%d,%d" % [anchor.x, anchor.y], Ops.cf_style(book, anchor.x, anchor.y) if has_cf else {})
		var afill := String(acf.get("fill", book.cell(anchor.x, anchor.y).get("fill", "")))
		if afill != "":
			draw_rect(act, Color.html(afill))

	# 3. grid lines
	if show_grid:
		for ce in cols:
			var lx := float(ce[1]) + float(ce[2])
			draw_line(Vector2(lx, hh), Vector2(lx, bottom_edge), gcol)
		for re in rows:
			var ly := float(re[1]) + float(re[2])
			draw_line(Vector2(hw, ly), Vector2(right_edge, ly), gcol)

	# 4. merged blocks (cover the grid lines inside them)
	for m in merges:
		var mr := Rect2(col_x(int(m[0])), row_y(int(m[1])), 0, 0)
		var me := cell_rect(int(m[2]), int(m[3]))
		mr.size = me.end - mr.position
		if not mr.intersects(area):
			continue
		draw_rect(mr, bg)
		var mk := "%d,%d" % [m[0], m[1]]
		var mcf: Dictionary = cfs.get(mk, {})
		_draw_cell_fill(int(m[0]), int(m[1]), mr, mcf)
		if show_grid:
			draw_rect(mr, gcol, false, 1.0)

	# 5. text
	for ce in cols:
		for re in rows:
			var k2 := "%d,%d" % [ce[0], re[0]]
			if skip.has(k2):
				continue
			var rect2 := Rect2(float(ce[1]), float(re[1]), float(ce[2]), float(re[2]))
			_draw_cell_text(int(ce[0]), int(re[0]), rect2, cfs.get(k2, {}), cols)
	for m in merges:
		var mr2 := block_rect(int(m[0]), int(m[1]))
		if mr2.intersects(area):
			_draw_cell_text(int(m[0]), int(m[1]), mr2, cfs.get("%d,%d" % [m[0], m[1]], {}), cols)

	# 6. borders and note corners
	for ce in cols:
		for re in rows:
			var k3 := "%d,%d" % [ce[0], re[0]]
			if skip.has(k3):
				continue
			var cd: Dictionary = book.cell(int(ce[0]), int(re[0]))
			if cd.is_empty():
				continue
			var rect3 := Rect2(float(ce[1]), float(re[1]), float(ce[2]), float(re[2]))
			_draw_borders(rect3, cd)
			if String(cd.get("note", "")) != "":
				draw_colored_polygon(PackedVector2Array([Vector2(rect3.end.x - 7, rect3.position.y), Vector2(rect3.end.x, rect3.position.y), Vector2(rect3.end.x, rect3.position.y + 7)]), Color("d93025"))
			elif (cd.get("cmt", []) as Array).size() > 0:
				draw_colored_polygon(PackedVector2Array([Vector2(rect3.end.x - 7, rect3.position.y), Vector2(rect3.end.x, rect3.position.y), Vector2(rect3.end.x, rect3.position.y + 7)]), Color("7e57c2"))
			if show_all_notes and (String(cd.get("note", "")) != "" or (cd.get("cmt", []) as Array).size() > 0):
				_draw_note_box(rect3, cd)
	for m in merges:
		var mr3 := block_rect(int(m[0]), int(m[1]))
		var mcd: Dictionary = book.cell(int(m[0]), int(m[1]))
		if mr3.intersects(area) and not mcd.is_empty():
			_draw_borders(mr3, mcd)

	# 7. page-break and print-area overlays
	if view_mode != "normal":
		_draw_pages(area, cols, rows)

	# 7b. charts
	var charts: Array = sheet.get("charts", [])
	for ci in charts.size():
		_draw_chart(charts[ci], ci == chart_sel)
	for cir in circles:
		var cr2 := block_rect((cir as Vector2i).x, (cir as Vector2i).y)
		var cen := cr2.get_center()
		var pts2 := PackedVector2Array()
		for k in 33:
			var a := TAU * float(k) / 32.0
			pts2.append(cen + Vector2(cos(a) * (cr2.size.x * 0.58), sin(a) * (cr2.size.y * 0.7)))
		draw_polyline(pts2, Color("e53935"), 2.0)

	# 8. ink
	var ink: Array = sheet.get("ink", [])
	for si in ink.size():
		var st: Dictionary = ink[si]
		var pts := PackedVector2Array()
		for pt in st["pts"]:
			pts.append(_ink_pos(pt))
		if pts.size() < 2:
			if pts.size() == 1:
				draw_circle(pts[0], 1.5, Color.html(String(PEN_COLORS.get(st.get("pen", "blue"), "#1f4fd8"))))
			continue
		var pen := String(st.get("pen", "blue"))
		var col := Color.html(String(PEN_COLORS.get(pen, "#1f4fd8")))
		var w := 2.0
		if pen == "hl":
			col.a = 0.4
			w = 14.0 * zoom
		draw_polyline(pts, col, w, true)
		if si == ink_sel:
			var bb := Rect2(pts[0], Vector2.ZERO)
			for p in pts:
				bb = bb.expand(p)
			draw_rect(bb.grow(5), Color(accent.r, accent.g, accent.b, 0.9), false, 1.0)

	# 9. filter buttons, validation arrow
	var fl: Dictionary = sheet.get("filter", {})
	if not fl.is_empty():
		var frect: Array = fl["rng"]
		var crit: Dictionary = fl.get("crit", {})
		for ce in cols:
			var fc: int = ce[0]
			if fc < int(frect[0]) or fc > int(frect[2]):
				continue
			var cr := cell_rect(fc, int(frect[1]))
			if cr.size.y <= 0.0:
				continue
			var br := Rect2(cr.end.x - 18.0 * zoom, cr.position.y + (cr.size.y - 16.0 * zoom) * 0.5, 16.0 * zoom, 16.0 * zoom)
			var on := crit.has(str(fc))
			draw_rect(br, Color(accent.r, accent.g, accent.b, 0.9) if on else Color(0.93, 0.93, 0.95))
			draw_rect(br, Color(0.6, 0.6, 0.65), false, 1.0)
			var cx := br.position.x + br.size.x * 0.5
			var cy := br.position.y + br.size.y * 0.5
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 4, cy - 2), Vector2(cx + 4, cy - 2), Vector2(cx, cy + 3)]), Color.WHITE if on else Color(0.3, 0.3, 0.35))
	if not Ops.dv_for(book, anchor.x, anchor.y).is_empty() and String(Ops.dv_for(book, anchor.x, anchor.y).get("type", "")) == "list" and not _editing:
		var ar := _dv_button_rect()
		draw_rect(ar, Color(0.95, 0.95, 0.97))
		draw_rect(ar, Color(0.6, 0.6, 0.65), false, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(ar.position.x + ar.size.x * 0.5 - 4, ar.position.y + ar.size.y * 0.5 - 2), Vector2(ar.position.x + ar.size.x * 0.5 + 4, ar.position.y + ar.size.y * 0.5 - 2), Vector2(ar.position.x + ar.size.x * 0.5, ar.position.y + ar.size.y * 0.5 + 3)]), Color(0.3, 0.3, 0.35))

	# 10. selection outline, fill handle, fill preview
	draw_rect(sel, accent, false, 2.0)
	draw_rect(Rect2(sel.end.x - 3, sel.end.y - 3, 6, 6), accent)
	if _drag == "fill" and _fill_dst.size() == 4:
		var f0 := cell_rect(int(_fill_dst[0]), int(_fill_dst[1]))
		var f1 := cell_rect(int(_fill_dst[2]), int(_fill_dst[3]))
		draw_rect(Rect2(f0.position, f1.end - f0.position), Color(0.2, 0.2, 0.2), false, 1.0)

	# 11. trace arrows
	for t in traces:
		var from_r := block_rect((t[0] as Vector2i).x, (t[0] as Vector2i).y)
		var to_r := block_rect((t[1] as Vector2i).x, (t[1] as Vector2i).y)
		var pa := from_r.get_center()
		var pb := to_r.get_center()
		draw_line(pa, pb, Color("2f6fe0"), 1.5)
		draw_circle(pa, 3.0, Color("2f6fe0"))
		var dir := (pb - pa).normalized()
		var perp := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([pb, pb - dir * 9.0 + perp * 4.0, pb - dir * 9.0 - perp * 4.0]), Color("2f6fe0"))

	# 12. headers (drawn last so scrolled cells never show through)
	if show_heads or ruler_on:
		_draw_headers(cols, rows, r)

	# marching outline for a copied range
	if not _clip.is_empty():
		var o0 := cell_rect(_clip_origin.x, _clip_origin.y).position
		var o1 := cell_rect(_clip_origin.x + (_clip[0] as Array).size() - 1, _clip_origin.y + _clip.size() - 1).end
		draw_rect(Rect2(o0, o1 - o0), Color(accent.r, accent.g, accent.b, 0.9), false, 1.0)
	# frozen-pane separators
	var fz := _frz()
	if int(fz[0]) > 0:
		var fx := col_x(int(fz[0]))
		draw_line(Vector2(fx, hh), Vector2(fx, size.y), colors["line"], 2.0)
	if int(fz[1]) > 0:
		var fy := row_y(int(fz[1]))
		draw_line(Vector2(hw, fy), Vector2(size.x, fy), colors["line"], 2.0)
	var _unused := hr


func _dv_button_rect() -> Rect2:
	var br := block_rect(anchor.x, anchor.y)
	return Rect2(br.end.x - 18.0 * zoom, br.position.y, 18.0 * zoom, br.size.y)


func _draw_headers(cols: Array, rows: Array, r: Array) -> void:
	var hw := hdr_w()
	var hh := hdr_h()
	var hr := head_row_h()
	var rt := hh - hr
	var fs := font_size()
	var head_bg: Color = colors["head_bg"]
	var head_fg: Color = colors["head_fg"]
	var gcol: Color = colors["grid"]
	var line: Color = colors["line"]
	draw_rect(Rect2(0, 0, size.x, hh), head_bg)
	draw_rect(Rect2(0, 0, hw, size.y), head_bg)
	if ruler_on:
		var pad := float(hw)
		draw_rect(Rect2(0, 0, size.x, RULER), Color(0.88, 0.89, 0.92))
		var inch := 96.0 * zoom
		var x0 := col_x(0)
		var k := 0
		while x0 + float(k) * inch / 4.0 < size.x:
			var tx := x0 + float(k) * inch / 4.0
			if tx > pad:
				var tall := RULER * (0.6 if k % 4 == 0 else (0.35 if k % 2 == 0 else 0.2))
				draw_line(Vector2(tx, RULER), Vector2(tx, RULER - tall), Color(0.4, 0.4, 0.45))
				if k % 4 == 0 and k > 0:
					draw_string(_font, Vector2(tx + 2, RULER - 4), str(k / 4), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.35, 0.35, 0.4))
			k += 1
	if not show_heads:
		return
	for ce in cols:
		var cc: int = ce[0]
		var hx: float = ce[1]
		var hwid: float = ce[2]
		var inside := cc >= int(r[0]) and cc <= int(r[2])
		if inside:
			draw_rect(Rect2(hx, rt, hwid, hr), Color(accent.r, accent.g, accent.b, 0.22))
		var label: String = Model.col_name(cc)
		var lw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font_for({"b": inside}), Vector2(hx + (hwid - lw) * 0.5, rt + hr * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, head_fg)
		draw_line(Vector2(hx + hwid, rt), Vector2(hx + hwid, hh), gcol)
		var lv := Ops.outline_level(book, 0, cc)
		if lv > 0:
			draw_line(Vector2(hx, rt + 2), Vector2(hx + hwid, rt + 2), Color(0.4, 0.55, 0.9), 2.0)
	for re in rows:
		var rr: int = re[0]
		var hy: float = re[1]
		var hrh: float = re[2]
		var inside_r := rr >= int(r[1]) and rr <= int(r[3])
		if inside_r:
			draw_rect(Rect2(0, hy, hw, hrh), Color(accent.r, accent.g, accent.b, 0.22))
		var rl := str(rr + 1)
		var rw := _font.get_string_size(rl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font_for({"b": inside_r}), Vector2((hw - rw) * 0.5, hy + hrh * 0.5 + fs * 0.36), rl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, head_fg)
		draw_line(Vector2(0, hy + hrh), Vector2(hw, hy + hrh), gcol)
		var lvr := Ops.outline_level(book, 1, rr)
		for k2 in lvr:
			draw_rect(Rect2(2 + k2 * 4, hy + 1, 2, hrh - 2), Color(0.4, 0.55, 0.9))
	draw_line(Vector2(0, hh), Vector2(size.x, hh), line)
	draw_line(Vector2(hw, 0), Vector2(hw, size.y), line)
	if _filtered_rows_present():
		pass


func _filtered_rows_present() -> bool:
	return not (book.sheet().get("frows", {}) as Dictionary).is_empty()


func _draw_pages(area: Rect2, cols: Array, rows: Array) -> void:
	var pg: Dictionary = Ops.paginate(book)
	var pa: Array = Ops.print_area(book)
	var tl := Vector2(col_x(int(pa[0])), row_y(int(pa[1])))
	var br_cell := cell_rect(int(pa[2]), int(pa[3]))
	var br := br_cell.end
	var shade := Color(0.5, 0.5, 0.55, 0.35 if view_mode == "pagebreak" else 0.5)
	# grey out everything outside the print area
	draw_rect(Rect2(area.position, Vector2(maxf(0.0, tl.x - area.position.x), area.size.y)), shade)
	draw_rect(Rect2(Vector2(br.x, area.position.y), Vector2(maxf(0.0, size.x - br.x), area.size.y)), shade)
	draw_rect(Rect2(Vector2(tl.x, area.position.y), Vector2(maxf(0.0, br.x - tl.x), maxf(0.0, tl.y - area.position.y))), shade)
	draw_rect(Rect2(Vector2(tl.x, br.y), Vector2(maxf(0.0, br.x - tl.x), maxf(0.0, size.y - br.y))), shade)
	var blue := Color("2f6fe0")
	draw_rect(Rect2(tl, br - tl), blue, false, 2.0)
	var n := 0
	for ri in (pg["rows"] as Array).size():
		for ci in (pg["cols"] as Array).size():
			n += 1
			var pr: Array = pg["rows"][ri]
			var pc: Array = pg["cols"][ci]
			var a := cell_rect(int(pc[0]), int(pr[0])).position
			var b := cell_rect(int(pc[1]), int(pr[1])).end
			if ci > 0:
				_dash(Vector2(a.x, a.y), Vector2(a.x, b.y), blue)
			if ri > 0:
				_dash(Vector2(a.x, a.y), Vector2(b.x, a.y), blue)
			if view_mode == "pagebreak":
				var mid := (a + b) * 0.5
				var label := "Page %d" % n
				var fs := int(34.0 * zoom)
				var lw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(_font, Vector2(mid.x - lw * 0.5, mid.y + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.35, 0.4, 0.6, 0.28))


func _dash(a: Vector2, b: Vector2, col: Color) -> void:
	var dist := a.distance_to(b)
	var dir := (b - a).normalized()
	var t := 0.0
	while t < dist:
		draw_line(a + dir * t, a + dir * minf(t + 6.0, dist), col, 1.5)
		t += 11.0


func _get_tooltip(at_position: Vector2) -> String:
	if book == null or _drag != "":
		return ""
	var h := _hit(at_position)
	if String(h["kind"]) == "cell":
		var cc := cell_at(at_position)
		var note := String(book.cell(cc.x, cc.y).get("note", ""))
		if note != "":
			return note
		var thread: Array = book.cell(cc.x, cc.y).get("cmt", [])
		if not thread.is_empty():
			var lines := PackedStringArray()
			for cm in thread:
				lines.append("%s: %s" % [String(cm.get("by", "You")), String(cm.get("text", ""))])
			return "\n".join(lines)
		var rule: Dictionary = Ops.dv_for(book, cc.x, cc.y)
		if not rule.is_empty() and String(rule.get("prompt", "")) != "":
			return String(rule["prompt"])
	return ""


# --- Mouse -----------------------------------------------------------------------------------

func _hit(p: Vector2) -> Dictionary:
	var hw := hdr_w()
	var hh := hdr_h()
	var hr := head_row_h()
	var rt := hh - hr
	var g := _geom()
	var fl: Dictionary = book.sheet().get("filter", {})
	if not fl.is_empty() and p.x >= hw and p.y >= hh:
		var frect: Array = fl["rng"]
		for ce in (g["cols"] as Array):
			var fc: int = ce[0]
			if fc < int(frect[0]) or fc > int(frect[2]):
				continue
			var cr := cell_rect(fc, int(frect[1]))
			var br := Rect2(cr.end.x - 18.0 * zoom, cr.position.y + (cr.size.y - 16.0 * zoom) * 0.5, 16.0 * zoom, 16.0 * zoom)
			if br.has_point(p):
				return {"kind": "filter", "col": fc, "rect": br}
	if p.x >= hw and p.y >= hh and not _editing:
		var rule: Dictionary = Ops.dv_for(book, anchor.x, anchor.y)
		if not rule.is_empty() and String(rule.get("type", "")) == "list" and _dv_button_rect().has_point(p):
			return {"kind": "dvbtn"}
		var selr := sel_rect()
		var corner := cell_rect(int(selr[2]), int(selr[3])).end
		if absf(p.x - corner.x) <= 5.0 and absf(p.y - corner.y) <= 5.0:
			return {"kind": "handle"}
	if show_heads:
		if p.y >= rt and p.y < hh and p.x >= hw:
			for ce in (g["cols"] as Array):
				var edge := float(ce[1]) + float(ce[2])
				if absf(p.x - edge) <= 4.0:
					return {"kind": "colborder", "col": int(ce[0])}
			return {"kind": "colhdr"}
		if p.x < hw and p.y >= hh:
			for re in (g["rows"] as Array):
				var edge2 := float(re[1]) + float(re[2])
				if absf(p.y - edge2) <= 4.0:
					return {"kind": "rowborder", "row": int(re[0])}
			return {"kind": "rowhdr"}
		if p.x < hw and p.y >= rt and p.y < hh:
			return {"kind": "corner"}
	if p.y < hh or p.x < hw:
		return {"kind": "none"}
	return {"kind": "cell"}


func _scroll_by(rows_d: int, cols_d: int) -> void:
	if smooth and rows_d != 0:
		if _tween != null and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_v, "value", clampf(_v.value + rows_d, _v.min_value, _v.max_value), 0.12)
	else:
		if rows_d != 0:
			_v.value = clampf(_v.value + rows_d, _v.min_value, _v.max_value)
	if cols_d != 0:
		_h.value = clampf(_h.value + cols_d, _h.min_value, _h.max_value)


func _gui_input(event: InputEvent) -> void:
	if book == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir := -1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if mb.ctrl_pressed or mb.meta_pressed:
				zoom_wanted.emit(clampf(zoom + (0.1 if dir < 0 else -0.1), 0.25, 4.0))
			elif mb.shift_pressed:
				_scroll_by(0, dir)
			else:
				_scroll_by(dir * 3, 0)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			grab_focus()
			var c0 := cell_at(mb.position)
			var rr := sel_rect()
			if not Ops.contains(rr, c0.x, c0.y) and mb.position.x > hdr_w() and mb.position.y > hdr_h():
				select(c0)
			context_requested.emit(get_global_mouse_position())
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				grab_focus()
				if _editing:
					commit_edit(0, 0)
				_press(mb)
			else:
				_release(mb)
			accept_event()
	elif event is InputEventMouseMotion:
		_motion(event as InputEventMouseMotion)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		if _handle_key(event as InputEventKey):
			accept_event()


func _press(mb: InputEventMouseButton) -> void:
	var p := mb.position
	if tool != "":
		_press_tool(p)
		return
	var charts: Array = book.sheet().get("charts", [])
	for ci in range(charts.size() - 1, -1, -1):
		var cr := _chart_rect(charts[ci])
		if cr.grow(4).has_point(p) and p.x >= hdr_w() and p.y >= hdr_h():
			chart_sel = ci
			ink_sel = -1
			before_change.emit()
			_drag_start = p
			_drag = "chartsize" if Rect2(cr.end.x - 12, cr.end.y - 12, 16, 16).has_point(p) else "chartmove"
			object_selected.emit()
			queue_redraw()
			return
	if chart_sel >= 0:
		chart_sel = -1
		object_selected.emit()
		queue_redraw()
	var h := _hit(p)
	match String(h["kind"]):
		"filter":
			filter_requested.emit(int(h["col"]), Rect2(get_global_position() + (h["rect"] as Rect2).position, (h["rect"] as Rect2).size))
			return
		"dvbtn":
			var br := _dv_button_rect()
			dropdown_requested.emit(anchor.x, anchor.y, Rect2(get_global_position() + block_rect(anchor.x, anchor.y).position, Vector2(block_rect(anchor.x, anchor.y).size.x + br.size.x, br.size.y)))
			return
		"handle":
			if not _selection_editable():
				return
			_drag = "fill"
			_fill_dst = sel_rect()
			before_change.emit()
			return
		"colborder":
			var cidx: int = int(h["col"])
			if mb.double_click:
				autofit_col(cidx)
				return
			_drag = "colsize"
			_drag_idx = cidx
			_drag_start = p
			_drag_orig = float(book.col_width(cidx))
			before_change.emit()
			return
		"rowborder":
			var ridx: int = int(h["row"])
			if mb.double_click:
				autofit_row(ridx)
				return
			_drag = "rowsize"
			_drag_idx = ridx
			_drag_start = p
			_drag_orig = float(row_px(ridx)) / zoom
			before_change.emit()
			return
		"colhdr":
			var c := cell_at(Vector2(p.x, hdr_h() + 1)).x
			var start := anchor if mb.shift_pressed else Vector2i(c, 0)
			select(Vector2i(start.x, 0), Vector2i(c, Model.MAX_ROWS - 1))
			_drag = "col"
			return
		"rowhdr":
			var r := cell_at(Vector2(hdr_w() + 1, p.y)).y
			var start2 := anchor if mb.shift_pressed else Vector2i(0, r)
			select(Vector2i(0, start2.y), Vector2i(Model.MAX_COLS - 1, r))
			_drag = "row"
			return
		"corner":
			select(Vector2i(0, 0), Vector2i(Model.MAX_COLS - 1, Model.MAX_ROWS - 1))
			return
		"none":
			return
	var cell := cell_at(p)
	if mb.double_click:
		select(cell)
		if can_edit(cell.x, cell.y):
			begin_edit(book.raw(cell.x, cell.y), false)
		else:
			_selection_editable()
		return
	if mb.shift_pressed:
		sel_end = cell
		_snap_merges_extend()
		selection_changed.emit()
		queue_redraw()
	else:
		anchor = cell
		sel_end = cell
		_snap_merges()
		selection_changed.emit()
		queue_redraw()
	_drag = "cells"


func _motion(mm: InputEventMouseMotion) -> void:
	var p := mm.position
	match _drag:
		"":
			if tool != "":
				mouse_default_cursor_shape = Control.CURSOR_CROSS if tool != "objects" else Control.CURSOR_ARROW
				return
			var h := _hit(p)
			match String(h["kind"]):
				"colborder": mouse_default_cursor_shape = Control.CURSOR_HSPLIT
				"rowborder": mouse_default_cursor_shape = Control.CURSOR_VSPLIT
				"handle": mouse_default_cursor_shape = Control.CURSOR_CROSS
				"filter", "dvbtn": mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				_: mouse_default_cursor_shape = Control.CURSOR_ARROW
		"cells":
			var c := cell_at(p)
			if p.y > size.y - SB - 2:
				_scroll_by(1, 0)
			elif p.y < hdr_h() and first_row > 0:
				_scroll_by(-1, 0)
			if p.x > size.x - SB - 2:
				_scroll_by(0, 1)
			elif p.x < hdr_w() and first_col > 0:
				_scroll_by(0, -1)
			if c != sel_end:
				sel_end = c
				_snap_merges_extend()
				ensure_visible(c.x, c.y)
				selection_changed.emit()
				queue_redraw()
		"col":
			var cc := cell_at(Vector2(p.x, hdr_h() + 1)).x
			sel_end = Vector2i(cc, Model.MAX_ROWS - 1)
			selection_changed.emit()
			queue_redraw()
		"row":
			var rr := cell_at(Vector2(hdr_w() + 1, p.y)).y
			sel_end = Vector2i(Model.MAX_COLS - 1, rr)
			selection_changed.emit()
			queue_redraw()
		"colsize":
			var nw := int(round(_drag_orig + (p.x - _drag_start.x) / zoom))
			var sr := sel_rect()
			if int(sr[1]) == 0 and int(sr[3]) == Model.MAX_ROWS - 1 and _drag_idx >= int(sr[0]) and _drag_idx <= int(sr[2]):
				for k in range(int(sr[0]), int(sr[2]) + 1):
					book.set_col_width(k, nw)
			else:
				book.set_col_width(_drag_idx, nw)
			queue_redraw()
			changed.emit()
		"rowsize":
			var nh := int(round(_drag_orig + (p.y - _drag_start.y) / zoom))
			var sr2 := sel_rect()
			if int(sr2[0]) == 0 and int(sr2[2]) == Model.MAX_COLS - 1 and _drag_idx >= int(sr2[1]) and _drag_idx <= int(sr2[3]):
				for k in range(int(sr2[1]), int(sr2[3]) + 1):
					Ops.set_row_height(book, k, nh)
			else:
				Ops.set_row_height(book, _drag_idx, nh)
			queue_redraw()
			changed.emit()
		"fill":
			var c2 := cell_at(p)
			var src := sel_rect()
			var dst := src.duplicate()
			var dx := 0
			var dy := 0
			if c2.y > int(src[3]):
				dy = c2.y - int(src[3])
			elif c2.y < int(src[1]):
				dy = c2.y - int(src[1])
			if c2.x > int(src[2]):
				dx = c2.x - int(src[2])
			elif c2.x < int(src[0]):
				dx = c2.x - int(src[0])
			if absi(dy) >= absi(dx) and dy != 0:
				if dy > 0:
					dst[3] = int(src[3]) + dy
				else:
					dst[1] = int(src[1]) + dy
			elif dx != 0:
				if dx > 0:
					dst[2] = int(src[2]) + dx
				else:
					dst[0] = int(src[0]) + dx
			_fill_dst = dst
			queue_redraw()
		"ink":
			var ink: Array = book.sheet().get("ink", [])
			if not ink.is_empty():
				var pts: Array = ink[ink.size() - 1]["pts"]
				var pos := _ink_at(p)
				var last: Array = pts[pts.size() - 1]
				if _ink_pos(last).distance_to(p) >= 2.5:
					pts.append(pos)
					queue_redraw()
		"erase":
			_erase_at(p)
		"chartmove", "chartsize":
			var chs: Array = book.sheet().get("charts", [])
			if chart_sel >= 0 and chart_sel < chs.size():
				var ch: Dictionary = chs[chart_sel]
				var dlt := (p - _drag_start) / zoom
				if _drag == "chartmove":
					ch["dx"] = float(ch.get("dx", 0.0)) + dlt.x
					ch["dy"] = float(ch.get("dy", 0.0)) + dlt.y
				else:
					ch["w"] = maxf(120.0, float(ch.get("w", 420)) + dlt.x)
					ch["h"] = maxf(90.0, float(ch.get("h", 260)) + dlt.y)
				_drag_start = p
				queue_redraw()
		"obj":
			var ink2: Array = book.sheet().get("ink", [])
			if ink_sel >= 0 and ink_sel < ink2.size():
				var now := _ink_at(p)
				var before := _ink_at(_drag_start)
				var dcx: float = float(now[0]) - float(before[0])
				var dcy: float = float(now[1]) - float(before[1])
				for pt in ink2[ink_sel]["pts"]:
					pt[0] = clampf(float(pt[0]) + dcx, 0.0, float(Model.MAX_COLS) - 0.01)
					pt[1] = clampf(float(pt[1]) + dcy, 0.0, float(Model.MAX_ROWS) - 0.01)
				_drag_start = p
				queue_redraw()


func _release(_mb: InputEventMouseButton) -> void:
	var was := _drag
	_drag = ""
	match was:
		"cells", "col", "row":
			if not painter.is_empty():
				paste_style(sel_rect(), painter)
				painter = {}
				painter_done.emit()
		"fill":
			if _fill_dst.size() == 4 and _fill_dst != sel_rect():
				Ops.fill(book, sel_rect(), _fill_dst)
				var dst := _fill_dst.duplicate()
				_fill_dst = []
				anchor = Vector2i(int(dst[0]), int(dst[1]))
				sel_end = Vector2i(int(dst[2]), int(dst[3]))
				changed.emit()
				selection_changed.emit()
			_fill_dst = []
			queue_redraw()
		"chartmove", "chartsize":
			changed.emit()
			queue_redraw()
		"colsize", "rowsize", "ink", "erase", "obj":
			_gc.clear()
			changed.emit()
			queue_redraw()
			if was == "ink" and tool != "objects":
				tool_finished.emit()


# --- Ink -------------------------------------------------------------------------------------

func _press_tool(p: Vector2) -> void:
	if p.x < hdr_w() or p.y < hdr_h():
		return
	var ink: Array = book.extra("ink", [])
	match tool:
		"pen_blue", "pen_black", "pen_red", "hl":
			before_change.emit()
			var pen := tool.trim_prefix("pen_")
			ink.append({"pen": pen, "pts": [_ink_at(p)]})
			ink_sel = -1
			_drag = "ink"
			queue_redraw()
		"eraser":
			before_change.emit()
			_drag = "erase"
			_erase_at(p)
		"objects":
			var best := -1
			var best_d := 9.0
			for i in ink.size():
				var d := _ink_dist(ink[i], p)
				if d < best_d:
					best_d = d
					best = i
			ink_sel = best
			if best >= 0:
				before_change.emit()
				_drag = "obj"
				_drag_start = p
			queue_redraw()


func _ink_dist(st: Dictionary, p: Vector2) -> float:
	var pts: Array = st["pts"]
	var best := 1e9
	for i in pts.size():
		var a := _ink_pos(pts[i])
		if i + 1 < pts.size():
			var b := _ink_pos(pts[i + 1])
			var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
			best = minf(best, cp.distance_to(p))
		else:
			best = minf(best, a.distance_to(p))
	return best


func _erase_at(p: Vector2) -> void:
	var ink: Array = book.sheet().get("ink", [])
	var hit := false
	for i in range(ink.size() - 1, -1, -1):
		if _ink_dist(ink[i], p) <= 8.0:
			ink.remove_at(i)
			hit = true
	if hit:
		ink_sel = -1
		queue_redraw()


func ink_to_shape() -> bool:
	var ink: Array = book.sheet().get("ink", [])
	if ink.is_empty():
		return false
	var idx := ink_sel if ink_sel >= 0 and ink_sel < ink.size() else ink.size() - 1
	var st: Dictionary = ink[idx]
	var pts: Array = st["pts"]
	if pts.size() < 3:
		return false
	before_change.emit()
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for pt in pts:
		mn.x = minf(mn.x, float(pt[0]))
		mn.y = minf(mn.y, float(pt[1]))
		mx.x = maxf(mx.x, float(pt[0]))
		mx.y = maxf(mx.y, float(pt[1]))
	var first := Vector2(pts[0][0], pts[0][1])
	var last := Vector2(pts[pts.size() - 1][0], pts[pts.size() - 1][1])
	var size_v := mx - mn
	var diag := maxf(0.01, size_v.length())
	var new_pts: Array = []
	var closed := first.distance_to(last) < diag * 0.3
	if not closed:
		var dmax := 0.0
		for pt in pts:
			var cp := Geometry2D.get_closest_point_to_segment(Vector2(pt[0], pt[1]), first, last)
			dmax = maxf(dmax, cp.distance_to(Vector2(pt[0], pt[1])))
		if dmax < diag * 0.12:
			new_pts = [[first.x, first.y], [last.x, last.y]]
		else:
			return true
	else:
		# Compare against the bounding rectangle and its inscribed ellipse by average distance.
		var center := (mn + mx) * 0.5
		var rad := size_v * 0.5
		var err_rect := 0.0
		var err_ell := 0.0
		for pt in pts:
			var v := Vector2(pt[0], pt[1])
			var dx := minf(absf(v.x - mn.x), absf(v.x - mx.x)) / maxf(0.01, size_v.x)
			var dy := minf(absf(v.y - mn.y), absf(v.y - mx.y)) / maxf(0.01, size_v.y)
			err_rect += minf(dx, dy)
			var u := (v - center) / Vector2(maxf(0.01, rad.x), maxf(0.01, rad.y))
			err_ell += absf(u.length() - 1.0)
		if err_rect < err_ell:
			new_pts = [[mn.x, mn.y], [mx.x, mn.y], [mx.x, mx.y], [mn.x, mx.y], [mn.x, mn.y]]
		else:
			for k in 49:
				var a := TAU * float(k) / 48.0
				new_pts.append([center.x + cos(a) * rad.x, center.y + sin(a) * rad.y])
	st["pts"] = new_pts
	changed.emit()
	queue_redraw()
	return true


func delete_selected_ink() -> bool:
	var ink: Array = book.sheet().get("ink", [])
	if ink_sel >= 0 and ink_sel < ink.size():
		before_change.emit()
		ink.remove_at(ink_sel)
		ink_sel = -1
		changed.emit()
		queue_redraw()
		return true
	return false


# --- Resizing helpers ------------------------------------------------------------------------

func autofit_col(c: int) -> void:
	before_change.emit()
	var best := 0.0
	var used: Vector2i = book.used_size()
	for r in used.y:
		var cd: Dictionary = book.cell(c, r)
		if cd.is_empty() or bool(cd.get("wrap", false)):
			continue
		var text: String = book.display(c, r)
		if text == "":
			continue
		var fs := int(round(float(cd.get("size", 11)) * 1.18))
		best = maxf(best, _font_for(cd).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0)
	book.set_col_width(c, int(maxf(best, 40.0)))
	_gc.clear()
	changed.emit()
	queue_redraw()


func autofit_row(r: int) -> void:
	before_change.emit()
	var d: Dictionary = book.extra("heights", {})
	d.erase(str(r))
	book.invalidate()
	_gc.clear()
	changed.emit()
	queue_redraw()


# --- Keyboard --------------------------------------------------------------------------------

## Editor shortcuts (Ctrl+Z and friends) arrive here first, so spreadsheet shortcuts are taken here.
func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not is_visible_in_tree():
		return
	var k := event as InputEventKey
	if not k.pressed or not (k.ctrl_pressed or k.meta_pressed):
		return
	if _editing or not has_focus():
		return
	var handled := true
	match k.keycode:
		KEY_C: copy(false)
		KEY_X:
			if _selection_editable():
				copy(true)
		KEY_V:
			if _selection_editable():
				paste()
		KEY_B: toggle_style("b")
		KEY_I: toggle_style("i")
		KEY_U: toggle_style("u")
		KEY_5: toggle_style("s")
		KEY_A: select(Vector2i(0, 0), Vector2i(Model.MAX_COLS - 1, Model.MAX_ROWS - 1))
		KEY_D: fill_selection(true)
		KEY_R: fill_selection(false)
		KEY_SPACE:
			if k.shift_pressed:
				select(Vector2i(0, anchor.y), Vector2i(Model.MAX_COLS - 1, sel_end.y))
			else:
				select(Vector2i(anchor.x, 0), Vector2i(sel_end.x, Model.MAX_ROWS - 1))
		KEY_UP: jump(0, -1, k.shift_pressed)
		KEY_DOWN: jump(0, 1, k.shift_pressed)
		KEY_LEFT: jump(-1, 0, k.shift_pressed)
		KEY_RIGHT: jump(1, 0, k.shift_pressed)
		KEY_HOME: select(Vector2i(0, 0))
		KEY_END:
			var used: Vector2i = book.used_size()
			select(Vector2i(maxi(0, used.x - 1), maxi(0, used.y - 1)))
		KEY_SEMICOLON:
			if _selection_editable():
				var today := "%d" % int(L.today_serial())
				before_change.emit()
				book.set_raw(anchor.x, anchor.y, today)
				book.set_style(anchor.x, anchor.y, "fmt", "date")
				changed.emit()
				queue_redraw()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _handle_key(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.meta_pressed:
		return false
	var shift := k.shift_pressed
	if k.alt_pressed and k.keycode == KEY_DOWN:
		var rule: Dictionary = Ops.dv_for(book, anchor.x, anchor.y)
		if not rule.is_empty() and String(rule.get("type", "")) == "list":
			var rr := block_rect(anchor.x, anchor.y)
			dropdown_requested.emit(anchor.x, anchor.y, Rect2(get_global_position() + rr.position, rr.size))
			return true
	match k.keycode:
		KEY_UP: move(0, -1, shift)
		KEY_DOWN: move(0, 1, shift)
		KEY_LEFT: move(-1, 0, shift)
		KEY_RIGHT: move(1, 0, shift)
		KEY_TAB: move(-1 if shift else 1, 0, false)
		KEY_ENTER, KEY_KP_ENTER: move(0, -1 if shift else 1, false)
		KEY_PAGEUP: move(0, -_vis_rows(), shift)
		KEY_PAGEDOWN: move(0, _vis_rows(), shift)
		KEY_HOME: select(Vector2i(0, anchor.y))
		KEY_F2:
			if can_edit(anchor.x, anchor.y):
				begin_edit(book.raw(anchor.x, anchor.y), false)
			else:
				_selection_editable()
		KEY_DELETE, KEY_BACKSPACE:
			if chart_sel >= 0:
				delete_selected_chart()
			elif ink_sel >= 0:
				delete_selected_ink()
			else:
				clear_selection()
		KEY_ESCAPE:
			if not _clip.is_empty():
				_clip.clear()
				queue_redraw()
			if tool != "":
				tool = ""
				tool_finished.emit()
			if not painter.is_empty():
				painter = {}
				painter_done.emit()
			ink_sel = -1
		_:
			if k.unicode > 31 and not k.alt_pressed:
				if can_edit(anchor.x, anchor.y):
					begin_edit(String.chr(k.unicode), true)
				else:
					_selection_editable()
				return true
			return false
	return true


# --- Editing ---------------------------------------------------------------------------------

func is_editing() -> bool:
	return _editing


func begin_edit(text: String, replace: bool) -> void:
	if not can_edit(anchor.x, anchor.y):
		_selection_editable()
		return
	_editing = true
	_edit.text = text
	_edit.visible = true
	_place_edit()
	_edit.grab_focus()
	_edit.caret_column = text.length()
	if not replace:
		_edit.select_all()
		_edit.deselect()
		_edit.caret_column = text.length()
	selection_changed.emit()
	_edit_mirror()


func _place_edit() -> void:
	if _edit == null or not _editing:
		return
	var rect := block_rect(anchor.x, anchor.y)
	rect.size.x = maxf(rect.size.x, 120.0)
	rect.size.y = maxf(rect.size.y, float(maxi(14, int(22.0 * zoom))))
	_edit.position = rect.position
	_edit.size = rect.size
	_edit.add_theme_font_size_override("font_size", _px(book.cell(anchor.x, anchor.y)))


func _edit_mirror() -> void:
	selection_changed.emit()


func edit_text() -> String:
	return _edit.text if _editing else book.raw(anchor.x, anchor.y)


func set_edit_text(text: String) -> void:
	if not _editing:
		begin_edit(text, false)
	else:
		_edit.text = text
		_edit.caret_column = text.length()


func _on_edit_text_changed(_t: String) -> void:
	selection_changed.emit()


func _on_edit_submitted(_t: String) -> void:
	commit_edit(0, 1)


func _on_edit_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	var k := event as InputEventKey
	match k.keycode:
		KEY_TAB:
			commit_edit(-1 if k.shift_pressed else 1, 0)
			_edit.accept_event()
		KEY_ESCAPE:
			cancel_edit()
			_edit.accept_event()
		KEY_UP:
			commit_edit(0, -1)
			_edit.accept_event()
		KEY_DOWN:
			commit_edit(0, 1)
			_edit.accept_event()


func cancel_edit() -> void:
	_editing = false
	_edit.visible = false
	grab_focus()
	selection_changed.emit()
	queue_redraw()


## Writes the typed text into the active cell, then moves the selection by (dc, dr).
func commit_edit(dc: int, dr: int) -> void:
	if not _editing:
		return
	var text := _edit.text
	_editing = false
	_edit.visible = false
	set_cell_text(anchor.x, anchor.y, text)
	grab_focus()
	if dc != 0 or dr != 0:
		select(_step(anchor.x, anchor.y, dc, dr))
	else:
		selection_changed.emit()
	queue_redraw()


## Sets one cell the way typing does: "12%" becomes 0.12 formatted as percent, "$5" as currency, dates as dates.
func set_cell_text(c: int, r: int, text: String) -> bool:
	if text == book.raw(c, r):
		return true
	if not can_edit(c, r):
		blocked.emit("The cell you're trying to change is on a protected sheet. To make a change, unprotect the sheet (Review > Protect Sheet).")
		return false
	var t := text.strip_edges()
	if not t.begins_with("="):
		var msg: String = Ops.dv_check(book, c, r, t)
		if msg != "":
			invalid_entry.emit(msg)
			return false
	before_change.emit()
	var fmt := ""
	if not t.begins_with("=") and String(book.cell(c, r).get("fmt", "")) != "text":
		var pct := RegEx.create_from_string("^-?\\d+(\\.\\d+)?%$")
		var cur := RegEx.create_from_string("^-?\\$-?[\\d,]+(\\.\\d+)?$")
		var grp := RegEx.create_from_string("^-?\\d{1,3}(,\\d{3})+(\\.\\d+)?$")
		var tm := RegEx.create_from_string("^\\d{1,2}:\\d{2}(:\\d{2})?( ?[AaPp][Mm])?$")
		if pct.search(t) != null:
			t = String.num(t.trim_suffix("%").to_float() / 100.0, 10)
			fmt = "percent"
		elif cur.search(t) != null:
			t = t.replace("$", "").replace(",", "")
			fmt = "currency"
		elif grp.search(t) != null:
			t = t.replace(",", "")
			fmt = "number"
		elif (t.contains("-") or t.contains("/")) and L.parse_date(t) != null:
			t = str(int(L.parse_date(t)))
			fmt = "date"
		elif tm.search(t) != null:
			var up := t.to_upper()
			var pm := up.contains("PM")
			var core := up.replace("AM", "").replace("PM", "").strip_edges()
			var parts := core.split(":")
			var hh := int(parts[0]) % 12 + (12 if pm else 0) if (up.contains("AM") or pm) else int(parts[0])
			var secs := int(parts[2]) if parts.size() > 2 else 0
			t = String.num((float(hh) * 3600.0 + float(int(parts[1])) * 60.0 + float(secs)) / 86400.0, 12)
			fmt = "time"
	book.set_raw(c, r, t if t != "" else text)
	if fmt != "" and String(book.cell(c, r).get("fmt", "")) == "":
		book.set_style(c, r, "fmt", fmt)
	_gc.clear()
	cell_entered.emit(c, r, text)
	changed.emit()
	queue_redraw()
	return true


# --- Range operations ------------------------------------------------------------------------

func clear_selection() -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	before_change.emit()
	for rr in range(int(r[1]), mini(int(r[3]), used.y - 1) + 1):
		for cc in range(int(r[0]), mini(int(r[2]), used.x - 1) + 1):
			book.clear_values(cc, rr)
	_gc.clear()
	changed.emit()
	queue_redraw()


func clear_all_in_selection() -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	before_change.emit()
	for rr in range(int(r[1]), mini(int(r[3]), used.y - 1) + 1):
		for cc in range(int(r[0]), mini(int(r[2]), used.x - 1) + 1):
			book.clear_cell(cc, rr)
	_gc.clear()
	changed.emit()
	queue_redraw()


## Clears only some parts: "formats" (keeps value and note), "contents" (values), "notes".
func clear_part(part: String) -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	before_change.emit()
	for rr in range(int(r[1]), mini(int(r[3]), used.y - 1) + 1):
		for cc in range(int(r[0]), mini(int(r[2]), used.x - 1) + 1):
			var cd: Dictionary = book.cell(cc, rr)
			if cd.is_empty():
				continue
			match part:
				"formats":
					var keep := {}
					for k in ["v", "note"]:
						if cd.has(k):
							keep[k] = cd[k]
					if keep.is_empty():
						book.clear_cell(cc, rr)
					else:
						book.cells()[Model.key(cc, rr)] = keep
				"notes":
					book.set_style(cc, rr, "note", "")
				"contents":
					book.clear_values(cc, rr)
	book.invalidate()
	_gc.clear()
	changed.emit()
	queue_redraw()


func apply_style(name: String, value) -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	var used: Vector2i = book.used_size()
	before_change.emit()
	# Whole-column / whole-row selections only style cells that exist, so this stays fast.
	var whole_cols: bool = int(r[1]) == 0 and int(r[3]) >= Model.MAX_ROWS - 1
	var whole_rows: bool = int(r[0]) == 0 and int(r[2]) >= Model.MAX_COLS - 1
	var r1 := int(r[3])
	var c1 := int(r[2])
	if whole_cols:
		r1 = maxi(used.y + 20, 60) - 1
	if whole_rows:
		c1 = maxi(used.x + 5, 26) - 1
	for rr in range(int(r[1]), r1 + 1):
		for cc in range(int(r[0]), c1 + 1):
			book.set_style(cc, rr, name, value)
	book.invalidate()
	_gc.clear()
	changed.emit()
	queue_redraw()


func toggle_style(name: String) -> void:
	var cur := bool(book.cell(anchor.x, anchor.y).get(name, false))
	apply_style(name, not cur)


## Sets or clears the same border on every edge that borders the selection ("all", "outside", "top", "bottom", "left",
## "right", "inside", "none", "thick_outside", "bottom_double" is shown as a thick bottom).
func apply_border(kind: String, color: String = "#202124") -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	before_change.emit()
	var thin := color
	var thick := color + ":2"
	for rr in range(int(r[1]), int(r[3]) + 1):
		for cc in range(int(r[0]), int(r[2]) + 1):
			var top := rr == int(r[1])
			var bot := rr == int(r[3])
			var lef := cc == int(r[0])
			var rig := cc == int(r[2])
			match kind:
				"none":
					for k in ["bt", "bb", "bl", "br"]:
						book.set_style(cc, rr, k, "")
				"all":
					for k in ["bt", "bb", "bl", "br"]:
						book.set_style(cc, rr, k, thin)
				"outside", "thick_outside":
					var v := thick if kind == "thick_outside" else thin
					if top: book.set_style(cc, rr, "bt", v)
					if bot: book.set_style(cc, rr, "bb", v)
					if lef: book.set_style(cc, rr, "bl", v)
					if rig: book.set_style(cc, rr, "br", v)
				"inside":
					if not top: book.set_style(cc, rr, "bt", thin)
					if not bot: book.set_style(cc, rr, "bb", thin)
					if not lef: book.set_style(cc, rr, "bl", thin)
					if not rig: book.set_style(cc, rr, "br", thin)
				"top":
					if top: book.set_style(cc, rr, "bt", thin)
				"bottom":
					if bot: book.set_style(cc, rr, "bb", thin)
				"left":
					if lef: book.set_style(cc, rr, "bl", thin)
				"right":
					if rig: book.set_style(cc, rr, "br", thin)
				"bottom_thick":
					if bot: book.set_style(cc, rr, "bb", thick)
				"top_bottom":
					if top: book.set_style(cc, rr, "bt", thin)
					if bot: book.set_style(cc, rr, "bb", thin)
	book.invalidate()
	changed.emit()
	queue_redraw()


func get_style(c: int, r: int) -> Dictionary:
	var out := {}
	var cd: Dictionary = book.cell(c, r)
	for k in STYLE_KEYS:
		if cd.has(k):
			out[k] = cd[k]
	return out


func paste_style(rect: Array, style: Dictionary) -> void:
	if not _selection_editable():
		return
	before_change.emit()
	for rr in range(int(rect[1]), int(rect[3]) + 1):
		for cc in range(int(rect[0]), int(rect[2]) + 1):
			for k in STYLE_KEYS:
				book.set_style(cc, rr, k, style.get(k, null))
	book.invalidate()
	_gc.clear()
	changed.emit()
	queue_redraw()


func fill_selection(down: bool) -> void:
	if not _selection_editable():
		return
	var r := sel_rect()
	before_change.emit()
	if down:
		if int(r[3]) == int(r[1]):
			if int(r[1]) == 0:
				return
			Ops.fill(book, [int(r[0]), int(r[1]) - 1, int(r[2]), int(r[1]) - 1], [int(r[0]), int(r[1]) - 1, int(r[2]), int(r[1])])
		else:
			Ops.fill(book, [int(r[0]), int(r[1]), int(r[2]), int(r[1])], [int(r[0]), int(r[1]), int(r[2]), int(r[3])])
			_fill_copy_only(int(r[0]), int(r[1]), int(r[2]), int(r[1]), int(r[3]), true)
	else:
		if int(r[2]) == int(r[0]):
			if int(r[0]) == 0:
				return
			Ops.fill(book, [int(r[0]) - 1, int(r[1]), int(r[0]) - 1, int(r[3])], [int(r[0]) - 1, int(r[1]), int(r[0]), int(r[3])])
		else:
			Ops.fill(book, [int(r[0]), int(r[1]), int(r[0]), int(r[3])], [int(r[0]), int(r[1]), int(r[2]), int(r[3])])
			_fill_copy_only(int(r[0]), int(r[1]), int(r[0]), int(r[3]), int(r[2]), false)
	changed.emit()
	queue_redraw()


## Ctrl+D / Ctrl+R copy the first line (no series), so a numeric start is repeated, not counted up.
func _fill_copy_only(c0: int, r0: int, c1: int, r1: int, last: int, down: bool) -> void:
	if down:
		for cc in range(c0, c1 + 1):
			var src: Dictionary = book.cell(cc, r0)
			for rr in range(r0 + 1, last + 1):
				var cd: Dictionary = src.duplicate(true)
				if cd.has("v"):
					cd["v"] = Model.shift_formula(String(cd["v"]), 0, rr - r0)
				if cd.is_empty():
					book.clear_cell(cc, rr)
				else:
					book.cells()[Model.key(cc, rr)] = cd
	else:
		for rr in range(r0, r1 + 1):
			var src2: Dictionary = book.cell(c0, rr)
			for cc in range(c0 + 1, last + 1):
				var cd2: Dictionary = src2.duplicate(true)
				if cd2.has("v"):
					cd2["v"] = Model.shift_formula(String(cd2["v"]), cc - c0, 0)
				if cd2.is_empty():
					book.clear_cell(cc, rr)
				else:
					book.cells()[Model.key(cc, rr)] = cd2
	book.invalidate()


func copy(cut: bool) -> void:
	var r := sel_rect()
	_clip.clear()
	_clip_vals.clear()
	var lines := PackedStringArray()
	var used: Vector2i = book.used_size()
	var last_c := mini(int(r[2]), maxi(used.x - 1, int(r[0])))
	var last_r := mini(int(r[3]), maxi(used.y - 1, int(r[1])))
	for rr in range(int(r[1]), last_r + 1):
		var row: Array = []
		var vrow: Array = []
		var parts := PackedStringArray()
		for cc in range(int(r[0]), last_c + 1):
			row.append((book.cell(cc, rr) as Dictionary).duplicate(true))
			var v: Variant = book.value(cc, rr)
			vrow.append(String(v) if typeof(v) == TYPE_STRING_NAME else (L.format_text(v, "General") if typeof(v) == TYPE_FLOAT else str(v)) if book.raw(cc, rr) != "" else "")
			parts.append(book.display(cc, rr))
		_clip.append(row)
		_clip_vals.append(vrow)
		lines.append("\t".join(parts))
	_clip_text = "\n".join(lines)
	_clip_origin = Vector2i(int(r[0]), int(r[1]))
	_clip_cut = cut
	DisplayServer.clipboard_set(_clip_text)
	queue_redraw()


## mode: "all", "values", "formats", "transpose".
func paste(mode: String = "all") -> void:
	var sys := DisplayServer.clipboard_get()
	before_change.emit()
	if not _clip.is_empty() and sys == _clip_text:
		var dc := anchor.x - _clip_origin.x
		var dr := anchor.y - _clip_origin.y
		if _clip_cut and mode == "all":
			for i in _clip.size():
				for j in (_clip[i] as Array).size():
					book.clear_cell(_clip_origin.x + j, _clip_origin.y + i)
		var rows_n := _clip.size()
		var cols_n := (_clip[0] as Array).size()
		for i in rows_n:
			for j in cols_n:
				var ti := j if mode == "transpose" else i
				var tj := i if mode == "transpose" else j
				var tc := anchor.x + tj
				var tr := anchor.y + ti
				if tc >= Model.MAX_COLS or tr >= Model.MAX_ROWS:
					continue
				var src: Dictionary = (_clip[i][j] as Dictionary).duplicate(true)
				match mode:
					"values":
						var raw_v := String(_clip_vals[i][j])
						book.set_raw(tc, tr, raw_v)
						continue
					"formats":
						for k in STYLE_KEYS:
							book.set_style(tc, tr, k, src.get(k, null))
						continue
				var cd := src
				if cd.has("v") and mode != "transpose":
					cd["v"] = Model.shift_formula(String(cd["v"]), 0 if _clip_cut else dc, 0 if _clip_cut else dr)
				if cd.is_empty():
					book.clear_cell(tc, tr)
				else:
					book.cells()[Model.key(tc, tr)] = cd
		if _clip_cut and mode == "all":
			_clip.clear()
			_clip_text = ""
		book.invalidate()
		if not _clip.is_empty():
			var n_c := cols_n if mode != "transpose" else rows_n
			var n_r := rows_n if mode != "transpose" else cols_n
			select(anchor, Vector2i(anchor.x + n_c - 1, anchor.y + n_r - 1))
	elif sys != "":
		var rows := sys.replace("\r\n", "\n").split("\n")
		if rows.size() > 1 and rows[rows.size() - 1] == "":
			rows.remove_at(rows.size() - 1)
		for i in rows.size():
			var parts2 := rows[i].split("\t")
			for j in parts2.size():
				if anchor.x + j < Model.MAX_COLS and anchor.y + i < Model.MAX_ROWS:
					book.set_raw(anchor.x + j, anchor.y + i, parts2[j])
		book.invalidate()
	_gc.clear()
	changed.emit()
	queue_redraw()


## Zoom so that the selection fills the window.
func zoom_to_selection() -> float:
	var r := sel_rect()
	var w := 0.0
	var h := 0.0
	for c in range(int(r[0]), int(r[2]) + 1):
		w += float(book.col_width(c))
	for rr in range(int(r[1]), int(r[3]) + 1):
		h += float((book.sheet().get("heights", {}) as Dictionary).get(str(rr), Ops.DEFAULT_ROW_H))
	var avail := size - Vector2(float(hdr_w() + SB + 8), float(hdr_h() + SB + 8))
	return clampf(minf(avail.x / maxf(w, 1.0), avail.y / maxf(h, 1.0)), 0.25, 4.0)


# --- Charts and note boxes -------------------------------------------------------------------

func delete_selected_chart() -> bool:
	var chs: Array = book.sheet().get("charts", [])
	if chart_sel >= 0 and chart_sel < chs.size():
		before_change.emit()
		chs.remove_at(chart_sel)
		chart_sel = -1
		changed.emit()
		queue_redraw()
		return true
	return false


func _chart_rect(ch: Dictionary) -> Rect2:
	var ac := clampi(int(ch.get("ac", 0)), 0, Model.MAX_COLS - 1)
	var ar := clampi(int(ch.get("ar", 0)), 0, Model.MAX_ROWS - 1)
	var base := Vector2(col_x(ac), row_y(ar))
	return Rect2(base + Vector2(float(ch.get("dx", 0.0)), float(ch.get("dy", 0.0))) * zoom, Vector2(float(ch.get("w", 420)), float(ch.get("h", 260))) * zoom)


func _draw_note_box(cell_rect_v: Rect2, cd: Dictionary) -> void:
	var text := String(cd.get("note", ""))
	if text == "":
		var lines := PackedStringArray()
		for cm in cd.get("cmt", []):
			lines.append("%s: %s" % [String(cm.get("by", "You")), String(cm.get("text", ""))])
		text = "\n".join(lines)
	var fs := maxi(8, int(10.0 * zoom))
	var w := 150.0 * zoom
	var h := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w - 10.0, fs).y + 10.0
	var box := Rect2(cell_rect_v.end.x + 6, cell_rect_v.position.y - 4, w, h)
	draw_rect(box, Color(1.0, 0.98, 0.78))
	draw_rect(box, Color(0.7, 0.65, 0.3), false, 1.0)
	draw_multiline_string(_font, box.position + Vector2(5, 3 + _font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, w - 10.0, fs, -1, Color(0.15, 0.15, 0.1))


## The data of a chart as {"cats": [String], "series": [{"name", "vals": [float]}]}.
func chart_data(ch: Dictionary) -> Dictionary:
	var rect: Array = ch.get("rng", [0, 0, 0, 0])
	var c0 := int(rect[0])
	var r0 := int(rect[1])
	var c1 := int(rect[2])
	var r1 := int(rect[3])
	var has_cat := false
	for r in range(r0, r1 + 1):
		var v: Variant = book.value(c0, r)
		if typeof(v) == TYPE_STRING and String(v) != "":
			has_cat = true
	if c1 == c0:
		has_cat = false
	var has_hdr := false
	for c in range(c0 + (1 if has_cat else 0), c1 + 1):
		var hv: Variant = book.value(c, r0)
		if typeof(hv) == TYPE_STRING and String(hv) != "":
			has_hdr = true
	var first_row := r0 + (1 if has_hdr else 0)
	var cats: Array = []
	for r in range(first_row, r1 + 1):
		cats.append(book.display(c0, r) if has_cat else str(r - first_row + 1))
	var series: Array = []
	for c in range(c0 + (1 if has_cat else 0), c1 + 1):
		var vals: Array = []
		for r in range(first_row, r1 + 1):
			var v2: Variant = book.value(c, r)
			vals.append(float(v2) if typeof(v2) == TYPE_FLOAT else 0.0)
		series.append({"name": book.display(c, r0) if has_hdr else "Series %d" % (series.size() + 1), "vals": vals})
	return {"cats": cats, "series": series}


static func _nice_ticks(lo: float, hi: float, count: int = 5) -> Array:
	if hi <= lo:
		hi = lo + 1.0
	var raw := (hi - lo) / float(count)
	var mag := pow(10.0, floorf(log(raw) / log(10.0)))
	var norm := raw / mag
	var step := mag * (1.0 if norm <= 1.0 else (2.0 if norm <= 2.0 else (5.0 if norm <= 5.0 else 10.0)))
	var start := floorf(lo / step) * step
	var out: Array = []
	var v := start
	while v < hi + step * 0.999:
		out.append(v)
		v += step
	return out


func _theme_colors() -> Array:
	var name := String(book.theme_name)
	return (Ops.THEMES.get(name, Ops.THEMES["Office"]) as Dictionary)["colors"]


func _draw_chart(ch: Dictionary, selected: bool) -> void:
	var r := _chart_rect(ch)
	if r.end.x < hdr_w() or r.end.y < hdr_h() or r.position.x > size.x or r.position.y > size.y:
		return
	draw_rect(r, Color.WHITE)
	draw_rect(r, Color(accent.r, accent.g, accent.b, 1.0) if selected else Color(0.75, 0.75, 0.78), false, 2.0 if selected else 1.0)
	var data := chart_data(ch)
	var series: Array = data["series"]
	var cats: Array = data["cats"]
	var fs := maxi(8, int(11.0 * zoom))
	var dark := Color(0.25, 0.25, 0.28)
	var title := String(ch.get("title", ""))
	var top := r.position.y + 6.0 * zoom
	if title != "":
		var tw := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 3).x
		draw_string(_font_for({"b": true}), Vector2(r.position.x + (r.size.x - tw) * 0.5, top + fs + 2), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 3, dark)
		top += fs + 12.0 * zoom
	if series.is_empty() or cats.is_empty():
		draw_string(_font, r.position + Vector2(12, r.size.y * 0.5), "Select data with numbers", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		return
	var colors_list := _theme_colors()
	var typ := String(ch.get("type", "column"))
	# legend
	var legend_h := 0.0
	if series.size() > 1 or typ == "pie":
		legend_h = fs + 10.0 * zoom
		var lx := r.position.x + 10.0
		var names: Array = []
		if typ == "pie":
			for cn in cats:
				names.append(cn)
		else:
			for s in series:
				names.append(s["name"])
		for i in names.size():
			var nm := String(names[i])
			var sw := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if lx + sw + 24.0 > r.end.x:
				break
			draw_rect(Rect2(lx, r.end.y - legend_h + 3, 9, 9), Color.html(String(colors_list[i % colors_list.size()])))
			draw_string(_font, Vector2(lx + 13, r.end.y - legend_h + 12), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
			lx += sw + 28.0
	if typ == "pie":
		var vals: Array = (series[0] as Dictionary)["vals"]
		var total := 0.0
		for v in vals:
			total += maxf(0.0, float(v))
		var area := Rect2(r.position.x + 10, top, r.size.x - 20, r.end.y - top - legend_h - 6)
		var radius := minf(area.size.x, area.size.y) * 0.5 - 6.0
		var center := area.get_center()
		if total <= 0.0 or radius < 8.0:
			return
		var ang := -PI * 0.5
		for i in vals.size():
			var frac := maxf(0.0, float(vals[i])) / total
			var sweep := frac * TAU
			var pts := PackedVector2Array([center])
			var steps := maxi(2, int(sweep / 0.08))
			for k in steps + 1:
				var a := ang + sweep * float(k) / float(steps)
				pts.append(center + Vector2(cos(a), sin(a)) * radius)
			draw_colored_polygon(pts, Color.html(String(colors_list[i % colors_list.size()])))
			if frac > 0.04:
				var mid := ang + sweep * 0.5
				var lp := center + Vector2(cos(mid), sin(mid)) * radius * 0.62
				var lab := "%d%%" % int(round(frac * 100.0))
				draw_string(_font, lp - Vector2(_font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, -fs * 0.35), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
			ang += sweep
		return
	var lo := INF
	var hi := -INF
	for s in series:
		for v in s["vals"]:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
	if typ in ["column", "bar", "area"]:
		lo = minf(lo, 0.0)
	var ticks := _nice_ticks(lo, hi)
	lo = float(ticks[0])
	hi = float(ticks[ticks.size() - 1])
	var label_w := 0.0
	for tk in ticks:
		label_w = maxf(label_w, _font.get_string_size(Model.format_number(float(tk), "general"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var horizontal := typ == "bar"
	var plot := Rect2(r.position.x + label_w + 18.0, top + 4.0, r.size.x - label_w - 30.0, r.end.y - top - legend_h - fs - 18.0)
	if horizontal:
		var max_cat := 0.0
		for cn in cats:
			max_cat = maxf(max_cat, _font.get_string_size(String(cn), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		plot = Rect2(r.position.x + max_cat + 16.0, top + 4.0, r.size.x - max_cat - 30.0, r.end.y - top - legend_h - fs - 14.0)
	if plot.size.x < 20 or plot.size.y < 20:
		return
	var vy := func(v: float) -> float: return plot.end.y - (v - lo) / (hi - lo) * plot.size.y
	var vx := func(v: float) -> float: return plot.position.x + (v - lo) / (hi - lo) * plot.size.x
	for tk in ticks:
		var tv := float(tk)
		var lab := Model.format_number(tv, "general")
		if horizontal:
			var gx: float = vx.call(tv)
			draw_line(Vector2(gx, plot.position.y), Vector2(gx, plot.end.y), Color(0.9, 0.9, 0.92))
			draw_string(_font, Vector2(gx - _font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, plot.end.y + fs + 3), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		else:
			var gy: float = vy.call(tv)
			draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(0.9, 0.9, 0.92))
			draw_string(_font, Vector2(plot.position.x - 6 - _font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, gy + fs * 0.35), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
	var n := cats.size()
	var ns := series.size()
	if typ == "scatter":
		var xs: Array = []
		for cn in cats:
			xs.append(float(String(cn)) if String(cn).is_valid_float() else float(xs.size() + 1))
		var xlo := INF
		var xhi := -INF
		for xv in xs:
			xlo = minf(xlo, float(xv))
			xhi = maxf(xhi, float(xv))
		if xhi <= xlo:
			xhi = xlo + 1.0
		for si in ns:
			var col := Color.html(String(colors_list[si % colors_list.size()]))
			for i in n:
				var px := plot.position.x + (float(xs[i]) - xlo) / (xhi - xlo) * plot.size.x
				draw_circle(Vector2(px, vy.call(float(series[si]["vals"][i]))), 3.5 * zoom, col)
		draw_line(Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), dark)
		draw_line(Vector2(plot.position.x, plot.position.y), Vector2(plot.position.x, plot.end.y), dark)
		return
	var slot := (plot.size.y if horizontal else plot.size.x) / float(n)
	for i in n:
		var lab2 := String(cats[i])
		var tw2 := _font.get_string_size(lab2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if horizontal:
			var cy := plot.position.y + slot * (float(i) + 0.5)
			draw_string(_font, Vector2(plot.position.x - 6 - tw2, cy + fs * 0.35), lab2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
		elif tw2 < slot * 1.8 or i % maxi(1, int(ceil(tw2 / slot))) == 0:
			var cx := plot.position.x + slot * (float(i) + 0.5)
			draw_string(_font, Vector2(cx - tw2 * 0.5, plot.end.y + fs + 3), lab2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dark)
	for si in ns:
		var col2 := Color.html(String(colors_list[si % colors_list.size()]))
		var vals2: Array = series[si]["vals"]
		if typ == "column" or typ == "bar":
			var bw := slot * 0.72 / float(ns)
			for i in n:
				var v := float(vals2[i])
				if typ == "column":
					var bx := plot.position.x + slot * (float(i) + 0.14) + bw * float(si)
					var y0: float = vy.call(maxf(lo, minf(0.0, hi)) if lo <= 0.0 else lo)
					var y1: float = vy.call(v)
					draw_rect(Rect2(bx, minf(y0, y1), bw, absf(y1 - y0)), col2)
				else:
					var by := plot.position.y + slot * (float(i) + 0.14) + bw * float(si)
					var x0: float = vx.call(maxf(lo, minf(0.0, hi)) if lo <= 0.0 else lo)
					var x1: float = vx.call(v)
					draw_rect(Rect2(minf(x0, x1), by, absf(x1 - x0), bw), col2)
		else:
			var pts := PackedVector2Array()
			for i in n:
				pts.append(Vector2(plot.position.x + slot * (float(i) + 0.5), vy.call(float(vals2[i]))))
			if typ == "area" and pts.size() > 1:
				var poly := PackedVector2Array([Vector2(pts[0].x, plot.end.y)])
				poly.append_array(pts)
				poly.append(Vector2(pts[pts.size() - 1].x, plot.end.y))
				var fc := col2
				fc.a = 0.45
				draw_colored_polygon(poly, fc)
			if pts.size() > 1:
				draw_polyline(pts, col2, 2.0 * maxf(1.0, zoom), true)
			if typ == "line":
				for p in pts:
					draw_circle(p, 3.0 * zoom, col2)
	draw_line(Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), dark)
	draw_line(Vector2(plot.position.x, plot.position.y), Vector2(plot.position.x, plot.end.y), dark)
	if selected:
		draw_rect(Rect2(r.end.x - 8, r.end.y - 8, 8, 8), accent)
