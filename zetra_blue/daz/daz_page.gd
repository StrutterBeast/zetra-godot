@tool
extends Control
## DazCraft page view: lays the document out on pages (word wrap, alignment, lists, pictures, tables, page breaks),
## draws it at any zoom, and handles the keyboard and mouse (caret, selection, typing, clipboard, undo / redo).
## Original code; fonts come from the system through Godot's SystemFont.

const Doc := preload("res://addons/zetra_blue/daz/daz_doc.gd")

signal changed
signal caret_changed
signal zoom_wheel(dir: int)
signal request(cmd: String)
signal block_activated(p: int)

const PT := 1.3333333
const GAP := 22.0
const PAD := 26.0
const ROW_H := 28.0
const SIZED := ["image", "shape", "textbox", "chart", "smartart"]

var doc: Doc
var zoom := 1.0
var view_mode := "print"      # print | read | web | outline | draft
var show_marks := false
var show_grid := false
var read_only := false
var hide_white := false
var side := false
var backdrop := Color(0, 0, 0, 0)
var ink_sel: Array = []
var dark := false
var caret := Vector2i(0, 0)    # x = block index, y = character offset
var anchor := Vector2i(0, 0)
var pending: Dictionary = {}
var lines: Array = []
var page_count := 1
var page_h_eff := 1056.0
var _ptext: Array = []
var _pfirst: PackedInt32Array = PackedInt32Array()
var _undo: Array = []
var _redo: Array = []
var _typing := false
var _fonts: Dictionary = {}
var _tex: Dictionary = {}
var _blink := true
var _drag := false
var _want_x := -1.0
var _clip: Array = []
var _clip_text := ""
var _found: Array = []
var track := false
var track_author := "Author"
var show_markup := true
var ink_tool := ""             # "" | pen | pencil | highlighter | eraser
var ink_color := "1f1f1f"
var ink_width := 2.0
var show_ink := true
var hl_fields := false
var spell := false
var user_words: Dictionary = {}
var _dict: Dictionary = {}
var _dict_loaded := false
var _bad: Dictionary = {}
var _stroke: Dictionary = {}
var replay := 1.0


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	clip_contents = true


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 0.53
	t.autostart = true
	t.timeout.connect(_on_blink)
	add_child(t)


func _on_blink() -> void:
	_blink = not _blink
	if has_focus() and caret == anchor:
		queue_redraw()


func set_doc(d: Doc) -> void:
	doc = d
	caret = Vector2i(0, 0)
	anchor = caret
	_undo.clear()
	_redo.clear()
	pending.clear()
	relayout()
	emit_signal("caret_changed")


# ================================================================= fonts and metrics
func _font(f: String, b: bool, i: bool) -> Font:
	var key := "%s|%d|%d" % [f, int(b), int(i)]
	if not _fonts.has(key):
		var sf := SystemFont.new()
		var names := PackedStringArray()
		if f != "":
			names.append(f)
		names.append("sans-serif")
		sf.font_names = names
		sf.font_weight = 700 if b else 400
		sf.font_italic = i
		_fonts[key] = sf
	return _fonts[key] as Font


func _info(st: Dictionary, r: Dictionary) -> Dictionary:
	var pt: float = float(r.get("sz", 0.0))
	if pt <= 0.0:
		pt = float(st.get("sz", 11.0))
	var small := bool(r.get("sup", false)) or bool(r.get("sub", false))
	var px := maxi(int(round(pt * PT * (0.65 if small else 1.0))), 4)
	var fname: String = String(r.get("f", ""))
	if fname == "":
		fname = doc.font
	var bold: bool = bool(r.get("b", false)) or bool(st.get("b", false))
	var ital: bool = bool(r.get("i", false)) or bool(st.get("i", false))
	var col_s: String = String(r.get("c", ""))
	if col_s == "":
		col_s = String(st.get("c", ""))
	var col := Color("202020") if not dark else Color("e8e8e8")
	if col_s != "":
		col = Color(col_s)
	if String(r.get("url", "")) != "":
		col = Color("0563c1")
	var hl: String = String(r.get("h", ""))
	var is_ins := show_markup and String(r.get("ins", "")) != ""
	var is_del := show_markup and String(r.get("del", "")) != ""
	if is_ins:
		col = Color("1565c0")
	if is_del:
		col = Color("c62828")
	return {"font": _font(fname, bold, ital), "px": px, "col": col, "sup": bool(r.get("sup", false)), "sub": bool(r.get("sub", false)),
		"u": bool(r.get("u", false)) or String(r.get("url", "")) != "" or is_ins, "s": bool(r.get("s", false)) or is_del, "h": hl, "fx": String(r.get("fx", st.get("fx", "")))}


func _runs_info(p: Dictionary, st: Dictionary) -> Array:
	var out: Array = []
	var pos := 0
	for r in p["runs"]:
		var n := String(r["t"]).length()
		var inf := _info(st, r)
		inf["s0"] = pos
		inf["e0"] = pos + n
		out.append(inf)
		pos += n
	return out


func _seg_w(ri: Array, text: String, a: int, b: int) -> float:
	var w := 0.0
	for inf in ri:
		var sa := maxi(a, int(inf["s0"]))
		var sb := mini(b, int(inf["e0"]))
		if sa < sb:
			w += (inf["font"] as Font).get_string_size(text.substr(sa, sb - sa), HORIZONTAL_ALIGNMENT_LEFT, -1, int(inf["px"])).x
	return w


func _tex_of(p: Dictionary) -> Texture2D:
	var key := String(p.get("data", "")).hash()
	if not _tex.has(key):
		var img := Image.new()
		var bytes := Marshalls.base64_to_raw(String(p.get("data", "")))
		if bytes.size() > 0 and img.load_png_from_buffer(bytes) != OK:
			if img.load_jpg_from_buffer(bytes) != OK:
				img = null
		else:
			if bytes.size() == 0:
				img = null
		_tex[key] = ImageTexture.create_from_image(img) if img != null else null
	return _tex[key] as Texture2D


# ================================================================= layout
func relayout() -> void:
	if doc == null:
		return
	lines.clear()
	_ptext.clear()
	_pfirst = PackedInt32Array()
	var s: Dictionary = doc.setup
	var pw: float = s["w"]
	var ph: float = s["h"]
	var ml: float = s["ml"]
	var mr: float = s["mr"]
	var mt: float = s["mt"]
	var mb: float = s["mb"]
	var cont := view_mode == "web" or view_mode == "draft" or view_mode == "outline"
	var cw := pw - ml - mr
	var limit := ph - mt - mb
	var cols := 1 if view_mode in ["web", "draft", "outline"] else clampi(int(s.get("cols", 1)), 1, 3)
	var cgap := float(s.get("gap", 36.0))
	var colw := (cw - cgap * float(cols - 1)) / float(cols)
	cw = colw
	var col := 0
	var cx := 0.0
	if cont:
		limit = 1.0e9
	var y := 0.0
	var pg := 0
	var counters: Array = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	for pi in doc.paras.size():
		var p: Dictionary = doc.paras[pi]
		var kind: String = String(p.get("kind", "text"))
		_pfirst.append(lines.size())
		_ptext.append(Doc.para_text(p))
		if kind == "text":
			if String(p.get("li", "")) != "n":
				counters = [0, 0, 0, 0, 0, 0, 0, 0, 0]
		else:
			counters = [0, 0, 0, 0, 0, 0, 0, 0, 0]
		if bool(p.get("pb", false)) and y > 0.0 and not cont:
			pg += 1
			col = 0
			cx = 0.0
			y = 0.0
		if kind == "pbreak":
			if y + 20.0 > limit and y > 0.0:
				if col + 1 < cols:
					col += 1
				else:
					pg += 1
					col = 0
				cx = float(col) * (colw + cgap)
				y = 0.0
			lines.append({"kind": "pbreak", "p": pi, "pg": pg, "y": y, "h": 20.0, "left": ml, "w": cw})
			if cont:
				y += 20.0
			else:
				pg += 1
				col = 0
				cx = 0.0
				y = 0.0
			continue
		if kind in SIZED:
			var iw := float(p.get("w", 320.0))
			var ih := float(p.get("h", 120.0))
			if kind == "image":
				var tx := _tex_of(p)
				ih = 120.0
				if tx != null:
					ih = iw * float(tx.get_height()) / maxf(float(tx.get_width()), 1.0)
			if iw > cw:
				ih *= cw / iw
				iw = cw
			if y + ih > limit and y > 0.0:
				if col + 1 < cols:
					col += 1
				else:
					pg += 1
					col = 0
				cx = float(col) * (colw + cgap)
				y = 0.0
			var ix := ml + cx
			var al := String(p.get("al", ""))
			if al == "c":
				ix = ml + cx + (cw - iw) / 2.0
			elif al == "r":
				ix = ml + cx + cw - iw
			lines.append({"kind": kind, "p": pi, "pg": pg, "col": col, "y": y, "h": ih, "left": ix, "w": iw})
			y += ih + 8.0
			continue
		if kind == "table":
			var rows: Array = p["cells"]
			for ri_i in rows.size():
				if y + ROW_H > limit and y > 0.0:
					if col + 1 < cols:
						col += 1
					else:
						pg += 1
						col = 0
					cx = float(col) * (colw + cgap)
					y = 0.0
				lines.append({"kind": "trow", "p": pi, "row": ri_i, "pg": pg, "col": col, "y": y, "h": ROW_H, "left": ml + cx, "w": cw})
				y += ROW_H
			y += 8.0
			continue
		# ---- text block
		var st: Dictionary = doc.style(String(p.get("st", "Normal")))
		var text: String = _ptext[pi]
		var ri: Array = _runs_info(p, st)
		var il: float = float(p.get("il", 0.0))
		var ir: float = float(p.get("ir", 0.0))
		var fi: float = float(p.get("fi", 0.0))
		var li: String = String(p.get("li", ""))
		var lv: int = clampi(int(p.get("lv", 0)), 0, 8)
		var bullet := ""
		if li != "":
			il += 36.0 * float(lv + 1)
			fi = 0.0
			if li == "b":
				bullet = ["•", "◦", "▪"][lv % 3]
			else:
				counters[lv] = int(counters[lv]) + 1
				for k in range(lv + 1, 9):
					counters[k] = 0
				var cnt: int = counters[lv]
				if bool(p.get("ml", false)):
					var parts: Array = []
					for q in lv + 1:
						parts.append(str(maxi(int(counters[q]), 1)))
					bullet = ".".join(PackedStringArray(parts))
				elif lv % 3 == 0:
					bullet = "%d." % cnt
				elif lv % 3 == 1:
					bullet = "%s." % String.chr(96 + ((cnt - 1) % 26) + 1)
				else:
					bullet = "%d)" % cnt
		var al: String = String(p.get("al", ""))
		if al == "":
			al = String(st.get("al", "l"))
		var ls: float = float(p.get("ls", -1.0))
		if ls <= 0.0:
			ls = float(st.get("ls", 1.15))
		var sb: float = float(p.get("sb", -1.0))
		if sb < 0.0:
			sb = float(st.get("sb", 0.0))
		var sa: float = float(p.get("sa", -1.0))
		if sa < 0.0:
			sa = float(st.get("sa", 8.0))
		sb *= PT
		sa *= PT
		# ---- break into lines
		var ranges: Array = []
		var n := text.length()
		var av_first := cw - il - ir - fi
		var av_rest := cw - il - ir
		var ls_start := 0
		var cur_w := 0.0
		var hy_set: Dictionary = {}
		var hyph := bool(s.get("hyph", false))
		var i := 0
		while i < n:
			var j := i
			while j < n and text[j] != " ":
				j += 1
			var jt := j
			while j < n and text[j] == " ":
				j += 1
			var av := av_first if ranges.is_empty() else av_rest
			var wt := _seg_w(ri, text, i, jt)
			if hyph and cur_w + wt > av and cur_w > 0.0 and jt - i >= 7:
				var hk := _hyph_point(ri, text, i, jt, av - cur_w)
				if hk > 0:
					ranges.append([ls_start, hk])
					hy_set[ranges.size() - 1] = true
					ls_start = hk
					cur_w = 0.0
					i = hk
					continue
			if cur_w + wt > av and cur_w > 0.0:
				ranges.append([ls_start, i])
				ls_start = i
				cur_w = 0.0
				av = av_rest
			if wt > av:
				var k := i
				var wacc := 0.0
				var kstart := i
				while k < jt:
					var w1 := _seg_w(ri, text, k, k + 1)
					if wacc + w1 > av and k > kstart:
						ranges.append([ls_start, k])
						ls_start = k
						wacc = 0.0
						kstart = k
						av = av_rest
					wacc += w1
					k += 1
				cur_w = wacc + _seg_w(ri, text, jt, j)
			else:
				cur_w += wt + _seg_w(ri, text, jt, j)
			i = j
		ranges.append([ls_start, n])
		# ---- build line records
		if y > 0.0 or pg > 0:
			y += sb
		for rix in ranges.size():
			var la: int = ranges[rix][0]
			var lb: int = ranges[rix][1]
			var first := rix == 0
			var last := rix == ranges.size() - 1
			var left := ml + cx + il + (fi if first else 0.0)
			var avl := cw - il - ir - (fi if first else 0.0)
			var te := lb
			while te > la and text[te - 1] == " ":
				te -= 1
			var lw := _seg_w(ri, text, la, te)
			var hyw := 0.0
			if hy_set.has(rix):
				hyw = _hy_w(ri, lb - 1)
				lw += hyw
			var off := 0.0
			var extra := 0.0
			var gaps := 0
			var justify := al == "j" and not last
			if al == "c":
				off = (avl - lw) / 2.0
			elif al == "r":
				off = avl - lw
			var pieces: Array = []
			var x := 0.0
			var wi := 0
			var asc := 0.0
			var desc := 0.0
			for inf in ri:
				var s0: int = inf["s0"]
				var e0: int = inf["e0"]
				var sa2 := maxi(la, s0)
				var sb2 := mini(lb, e0)
				var covers := (sa2 < sb2) or (la == lb and s0 <= la and la <= e0)
				if not covers:
					continue
				var fnt: Font = inf["font"]
				var px: int = inf["px"]
				asc = maxf(asc, fnt.get_ascent(px))
				desc = maxf(desc, fnt.get_descent(px))
				if sa2 >= sb2:
					continue
				var cuts: Array = []
				if justify:
					var q := sa2
					while q < sb2:
						var q2 := q
						while q2 < sb2 and text[q2] != " ":
							q2 += 1
						while q2 < sb2 and text[q2] == " ":
							q2 += 1
						cuts.append([q, q2])
						q = q2
				else:
					cuts.append([sa2, sb2])
				for cut in cuts:
					var ca: int = cut[0]
					var cb: int = cut[1]
					var ws := ca == la or text[ca - 1] == " "
					if justify and ws and ca > la:
						wi += 1
					var pwid := fnt.get_string_size(text.substr(ca, cb - ca), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
					pieces.append({"a": ca, "b": cb, "x": x, "w": pwid, "i": inf, "wi": wi})
					x += pwid
			if hy_set.has(rix) and not pieces.is_empty():
				(pieces[pieces.size() - 1] as Dictionary)["hy"] = true
				pieces[pieces.size() - 1]["w"] = float(pieces[pieces.size() - 1]["w"]) + hyw
			if justify:
				gaps = wi
				if gaps > 0:
					extra = maxf((avl - lw) / float(gaps), 0.0)
			for pc in pieces:
				pc["x"] = left + off + float(pc["x"]) + float(pc["wi"]) * extra
			if asc + desc <= 0.0:
				asc = 14.0
				desc = 4.0
			var h := (asc + desc) * ls
			if y + h > limit and y > 0.0:
				if col + 1 < cols:
					col += 1
				else:
					pg += 1
					col = 0
				cx = float(col) * (colw + cgap)
				y = 0.0
			lines.append({"kind": "text", "p": pi, "a": la, "b": lb, "te": te, "pg": pg, "col": col, "y": y, "h": h, "base": h - desc,
				"pieces": pieces, "first": first, "last": last, "left": left, "av": avl, "bullet": bullet if first else "",
				"bx": left - 26.0, "binf": ri[0] if not ri.is_empty() else {}})
			y += h
		y += sa
	if cont:
		page_count = 1
		page_h_eff = maxf(y + mt + mb, 240.0)
	else:
		page_count = pg + 1
		page_h_eff = ph
	_update_size()


func _is_vowel(c: String) -> bool:
	return c.to_lower() in ["a", "e", "i", "o", "u", "y"]


func _hy_w(ri: Array, pos: int) -> float:
	for inf in ri:
		if int(inf["s0"]) <= pos and pos < int(inf["e0"]):
			return (inf["font"] as Font).get_string_size("-", HORIZONTAL_ALIGNMENT_LEFT, -1, int(inf["px"])).x
	return 4.0


## Where a long word may be split with a hyphen so the first part fits in `room`; 0 when there is no good place.
func _hyph_point(ri: Array, text: String, a: int, b: int, room: float) -> int:
	var hw := _hy_w(ri, a)
	var fallback := 0
	for k in range(b - 3, a + 2, -1):
		if _seg_w(ri, text, a, k) + hw <= room:
			if _is_vowel(text[k - 1]) and not _is_vowel(text[k]):
				return k
			if fallback == 0:
				fallback = k
	return fallback


func _page_x() -> float:
	var pw: float = doc.setup["w"]
	return maxf(PAD, (size.x - pw * zoom) / 2.0)


func _px(k: int) -> float:
	if side:
		return PAD + float(k) * (float(doc.setup["w"]) * zoom + _gap())
	return _page_x()


func _update_size() -> void:
	var pw: float = doc.setup["w"]
	if side:
		custom_minimum_size = Vector2(PAD * 2.0 + float(page_count) * pw * zoom + float(page_count - 1) * _gap(), PAD * 2.0 + page_h_eff * zoom)
		return
	custom_minimum_size = Vector2(pw * zoom + PAD * 2.0, PAD * 2.0 + float(page_count) * page_h_eff * zoom + float(page_count - 1) * _gap())


func page_top(k: int) -> float:
	if side:
		return PAD
	return PAD + float(k) * (page_h_eff * zoom + _gap())


# ================================================================= caret geometry
func _line_idx(p: int, o: int) -> int:
	if p < 0 or p >= _pfirst.size():
		return maxi(lines.size() - 1, 0)
	var i := _pfirst[p]
	while i < lines.size():
		var l: Dictionary = lines[i]
		if int(l["p"]) != p:
			break
		if String(l["kind"]) != "text":
			return i
		if o < int(l["b"]) or bool(l["last"]):
			return i
		i += 1
	return maxi(mini(i - 1, lines.size() - 1), 0)


func _x_at(l: Dictionary, o: int) -> float:
	var x: float = l["left"]
	if String(l["kind"]) != "text":
		return x
	var text: String = _ptext[int(l["p"])]
	for pc in l["pieces"]:
		var pa: int = pc["a"]
		var pb: int = pc["b"]
		if o >= pb:
			x = float(pc["x"]) + float(pc["w"])
			continue
		if o <= pa:
			x = float(pc["x"])
			break
		var inf: Dictionary = pc["i"]
		x = float(pc["x"]) + (inf["font"] as Font).get_string_size(text.substr(pa, o - pa), HORIZONTAL_ALIGNMENT_LEFT, -1, int(inf["px"])).x
		break
	return x


func _off_at(l: Dictionary, x: float) -> int:
	if String(l["kind"]) != "text":
		return 0
	var text: String = _ptext[int(l["p"])]
	var pcs: Array = l["pieces"]
	for pc in pcs:
		if x < float(pc["x"]) + float(pc["w"]):
			var inf: Dictionary = pc["i"]
			var prev := 0.0
			for k in range(int(pc["a"]), int(pc["b"])):
				var wk := (inf["font"] as Font).get_string_size(text.substr(int(pc["a"]), k + 1 - int(pc["a"])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(inf["px"])).x
				if x < float(pc["x"]) + (prev + wk) / 2.0:
					return k
				prev = wk
			return int(pc["b"])
	return int(l["b"]) if bool(l["last"]) else int(l["te"])


func hit(pos: Vector2) -> Vector2i:
	var stride := page_h_eff * zoom + _gap()
	var k := clampi(int(floor((pos.y - PAD) / stride)), 0, page_count - 1)
	if side:
		k = clampi(int(floor((pos.x - PAD) / (float(doc.setup["w"]) * zoom + _gap()))), 0, page_count - 1)
	var mt: float = doc.setup["mt"]
	var ly := (pos.y - page_top(k)) / zoom - mt
	var lx := (pos.x - _px(k)) / zoom
	var cols := 1 if view_mode in ["web", "draft", "outline"] else clampi(int(doc.setup.get("cols", 1)), 1, 3)
	var target := 0
	if cols > 1:
		var ml: float = doc.setup["ml"]
		var cwid := (float(doc.setup["w"]) - ml - float(doc.setup["mr"]) - float(doc.setup.get("gap", 36.0)) * float(cols - 1)) / float(cols)
		target = clampi(int((lx - ml) / (cwid + float(doc.setup.get("gap", 36.0)))), 0, cols - 1)
	var best := -1
	var before := -1
	var first_on_page := -1
	for i in lines.size():
		var l: Dictionary = lines[i]
		if int(l["pg"]) < k:
			before = i
			continue
		if int(l["pg"]) > k:
			break
		if first_on_page < 0:
			first_on_page = i
		if int(l.get("col", 0)) != target:
			continue
		best = i
		if ly < float(l["y"]) + float(l["h"]):
			break
	if best < 0:
		best = first_on_page if first_on_page >= 0 else before
	if best < 0:
		return Vector2i(0, 0)
	var ln: Dictionary = lines[best]
	return Vector2i(int(ln["p"]), _off_at(ln, lx))


func caret_screen() -> Rect2:
	var li := _line_idx(caret.x, caret.y)
	if li >= lines.size():
		return Rect2()
	var l: Dictionary = lines[li]
	var mt: float = doc.setup["mt"]
	var cx := _px(int(l["pg"])) + _x_at(l, caret.y) * zoom
	var cy := page_top(int(l["pg"])) + (mt + float(l["y"])) * zoom
	return Rect2(cx, cy, 1.5, float(l["h"]) * zoom)


func current_page() -> int:
	var li := _line_idx(caret.x, caret.y)
	if li >= lines.size():
		return 1
	return int((lines[li] as Dictionary)["pg"]) + 1


func scroll_to_caret() -> void:
	var sc := get_parent() as ScrollContainer
	if sc == null:
		return
	var r := caret_screen()
	if r.position.y < float(sc.scroll_vertical) + 8.0:
		sc.scroll_vertical = int(r.position.y - 40.0)
	elif r.end.y > float(sc.scroll_vertical) + sc.size.y - 8.0:
		sc.scroll_vertical = int(r.end.y - sc.size.y + 40.0)


# ================================================================= drawing
func _draw() -> void:
	if doc == null:
		return
	var s: Dictionary = doc.setup
	var pw: float = s["w"]
	var mt: float = s["mt"]
	var ml: float = s["ml"]
	var mb: float = s["mb"]
	var vt := 0.0
	var vb := 1.0e9
	var sc := get_parent() as ScrollContainer
	if sc != null:
		vt = float(sc.scroll_vertical) - 40.0
		vb = float(sc.scroll_vertical) + sc.size.y + 40.0
	if backdrop.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), backdrop)
	var pcol := Color(doc.page_color) if not dark or doc.page_color != "ffffff" else Color("2b2b2f")
	var sel := _sel_range()
	for k in page_count:
		var ox := _px(k)
		var oy := page_top(k)
		var rect := Rect2(ox, oy, pw * zoom, page_h_eff * zoom)
		if rect.end.y < vt or rect.position.y > vb:
			continue
		draw_rect(rect.grow(1.0), Color(0, 0, 0, 0.35))
		draw_rect(rect, pcol)
		if doc.watermark != "":
			var wf := _font("", true, false)
			var wsz := int(maxf(60.0 * zoom, 8.0))
			var ws := wf.get_string_size(doc.watermark, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz)
			draw_set_transform(rect.get_center(), -0.62, Vector2.ONE)
			draw_string(wf, Vector2(-ws.x / 2.0, ws.y / 4.0), doc.watermark, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz, Color(0.5, 0.5, 0.5, 0.22))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if doc.page_border:
			draw_rect(Rect2(ox + 36.0 * zoom, oy + 36.0 * zoom, (pw - 72.0) * zoom, (page_h_eff - 72.0) * zoom), Color(0.2, 0.2, 0.2), false, 1.5)
		if not hide_white:
			_draw_hf(k, ox, oy, pw, mt, mb)
		if show_grid:
			var gy := oy + mt * zoom
			while gy < oy + (page_h_eff - mb) * zoom:
				draw_line(Vector2(ox + ml * zoom, gy), Vector2(ox + (pw - float(s["mr"])) * zoom, gy), Color(0.5, 0.5, 0.5, 0.25))
				gy += 20.0 * zoom
	var fnum := 0
	for i in lines.size():
		var l: Dictionary = lines[i]
		var k2: int = l["pg"]
		var oy2 := page_top(k2)
		var ox := _px(k2)
		if oy2 + page_h_eff * zoom < vt or oy2 > vb:
			continue
		var top := oy2 + (mt + float(l["y"])) * zoom
		match String(l["kind"]):
			"text":
				_draw_text_line(l, ox, top, sel)
				if doc.line_numbers and bool(l["first"]):
					fnum += 1
				if doc.line_numbers:
					var nf := _font("", false, false)
					draw_string(nf, Vector2(ox + (ml - 46.0) * zoom, top + float(l["base"]) * zoom), str(i + 1), HORIZONTAL_ALIGNMENT_RIGHT, 30.0 * zoom, int(9.0 * zoom + 1.0), Color(0.5, 0.5, 0.5))
			"image", "shape", "textbox", "chart", "smartart":
				_draw_block(l, ox, top)
			"trow":
				_draw_trow(l, ox, top)
			"pbreak":
				var f2 := _font("", false, false)
				var ty := top + 14.0 * zoom
				if show_marks:
					draw_string(f2, Vector2(ox + (ml + 120.0) * zoom, ty), "·········· Page Break ··········", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * zoom + 1.0), Color(0.45, 0.45, 0.45))
				if caret.x == int(l["p"]) and caret == anchor and _blink and has_focus():
					draw_rect(Rect2(ox + ml * zoom, top, 1.5, 18.0 * zoom), Color("2b79ff"))
	if show_ink:
		_draw_ink(0.0, vt, vb)
	if has_focus() and caret == anchor and _blink:
		var cr := caret_screen()
		var cp: Dictionary = doc.paras[caret.x]
		if Doc.is_text(cp):
			draw_rect(Rect2(cr.position.x, cr.position.y + 1.0, 1.5, maxf(cr.size.y - 2.0, 4.0)), Color("e0e0e0") if dark else Color("101010"))


func _hf_text(t: String, k: int) -> String:
	return t.replace("{page}", str(k + 1)).replace("{pages}", str(page_count)).replace("{title}", String(doc.props["title"])).replace("{author}", String(doc.props["author"]))


func _draw_hf(k: int, ox: float, oy: float, pw: float, mt: float, mb: float) -> void:
	var f := _font("", false, false)
	var px := int(9.0 * PT * zoom + 1.0)
	var ml: float = doc.setup["ml"]
	var mr: float = doc.setup["mr"]
	var col := Color(0.4, 0.4, 0.4) if not dark else Color(0.75, 0.75, 0.75)
	var hdr := doc.header
	var ftr := doc.footer
	if doc.page_numbers == "top":
		hdr = (hdr + "   " if hdr != "" else "") + "{page}"
	elif doc.page_numbers == "bottom":
		ftr = (ftr + "   " if ftr != "" else "") + "{page}"
	var al := HORIZONTAL_ALIGNMENT_CENTER
	if doc.page_num_align == "l":
		al = HORIZONTAL_ALIGNMENT_LEFT
	elif doc.page_num_align == "r":
		al = HORIZONTAL_ALIGNMENT_RIGHT
	var wid := (pw - ml - mr) * zoom
	if hdr != "":
		draw_string(f, Vector2(ox + ml * zoom, oy + (mt * 0.5) * zoom), _hf_text(hdr, k), al, wid, px, col)
	if ftr != "":
		draw_string(f, Vector2(ox + ml * zoom, oy + (page_h_eff - mb * 0.5) * zoom), _hf_text(ftr, k), al, wid, px, col)


func _draw_trow(l: Dictionary, ox: float, top: float) -> void:
	var p: Dictionary = doc.paras[int(l["p"])]
	var row: Array = (p["cells"] as Array)[int(l["row"])]
	var cols := maxi(row.size(), 1)
	var cwid := float(l["w"]) / float(cols)
	var hdr := bool(p.get("hdr", true)) and int(l["row"]) == 0
	var f := _font("", hdr, false)
	var px := int(11.0 * PT * zoom)
	var col := Color("202020") if not dark else Color("e8e8e8")
	for c in cols:
		var rc := Rect2(ox + (float(l["left"]) + cwid * float(c)) * zoom, top, cwid * zoom, float(l["h"]) * zoom)
		if hdr:
			draw_rect(rc, Color(0.5, 0.5, 0.55, 0.18))
		draw_rect(rc, Color(0.45, 0.45, 0.45), false, 1.0)
		draw_string(f, Vector2(rc.position.x + 6.0 * zoom, rc.position.y + rc.size.y * 0.68), String(row[c]), HORIZONTAL_ALIGNMENT_LEFT, rc.size.x - 10.0 * zoom, px, col)
	if caret.x == int(l["p"]):
		draw_rect(Rect2(ox + float(l["left"]) * zoom - 2.0, top, 2.0, float(l["h"]) * zoom), Color("2b79ff"))


func _draw_text_line(l: Dictionary, ox: float, top: float, sel: Array) -> void:
	var p: int = l["p"]
	var par: Dictionary = doc.paras[p]
	var base := top + float(l["base"]) * zoom
	var hh := float(l["h"]) * zoom
	var bg: String = String(par.get("bg", ""))
	if bg != "":
		draw_rect(Rect2(ox + (float(l["left"]) - 2.0) * zoom, top, (float(l["av"]) + 4.0) * zoom, hh), Color(bg))
	# selection
	var s0: Vector2i = sel[0]
	var s1: Vector2i = sel[1]
	if s0 != s1 and p >= s0.x and p <= s1.x:
		var a := s0.y if p == s0.x else 0
		var b := s1.y if p == s1.x else int(l["b"]) + 1
		var la: int = l["a"]
		var lb: int = l["b"]
		var sa := maxi(a, la)
		var sb := mini(b, lb)
		if sa < sb or (la == lb and a <= la and b >= la):
			var x0 := _x_at(l, sa)
			var x1 := _x_at(l, mini(sb, lb))
			if p < s1.x and bool(l["last"]):
				x1 += 6.0
			if la == lb and p < s1.x:
				x1 = x0 + 6.0
			draw_rect(Rect2(ox + x0 * zoom, top, maxf(x1 - x0, 0.0) * zoom, hh), Color(0.25, 0.5, 1.0, 0.38))
	for f in _found:
		var fv: Vector3i = f
		if fv.x == p:
			var fa := maxi(fv.y, int(l["a"]))
			var fb := mini(fv.z, int(l["b"]))
			if fa < fb:
				draw_rect(Rect2(ox + _x_at(l, fa) * zoom, top, (_x_at(l, fb) - _x_at(l, fa)) * zoom, hh), Color(1.0, 0.85, 0.2, 0.45))
	if bool(par.get("bd", false)):
		var bx0 := ox + (float(l["left"]) - 5.0) * zoom
		var bx1 := ox + (float(l["left"]) + float(l["av"]) + 5.0) * zoom
		var bc := Color(0.3, 0.3, 0.3)
		draw_line(Vector2(bx0, top), Vector2(bx0, top + hh), bc, 1.2)
		draw_line(Vector2(bx1, top), Vector2(bx1, top + hh), bc, 1.2)
		if bool(l["first"]):
			draw_line(Vector2(bx0, top), Vector2(bx1, top), bc, 1.2)
		if bool(l["last"]):
			draw_line(Vector2(bx0, top + hh), Vector2(bx1, top + hh), bc, 1.2)
	if hl_fields:
		var lt: String = _ptext[p]
		var q := lt.find("\u00ab", int(l["a"]))
		while q >= 0 and q < int(l["b"]):
			var q2 := lt.find("\u00bb", q)
			if q2 < 0:
				break
			draw_rect(Rect2(ox + _x_at(l, q) * zoom, top, (_x_at(l, mini(q2 + 1, int(l["b"]))) - _x_at(l, q)) * zoom, hh), Color(0.6, 0.6, 0.6, 0.35))
			q = lt.find("\u00ab", q2)
	if spell:
		for rg in _bad_ranges(String(_ptext[p])):
			var ba: int = rg[0]
			var bb: int = rg[1]
			if bb > int(l["a"]) and ba < int(l["b"]):
				var wx0 := ox + _x_at(l, maxi(ba, int(l["a"]))) * zoom
				var wx1 := ox + _x_at(l, mini(bb, int(l["b"]))) * zoom
				var wy := base + 3.0 * zoom
				var pts := PackedVector2Array()
				var wx := wx0
				var up := false
				while wx < wx1:
					pts.append(Vector2(wx, wy + (2.0 * zoom if up else 0.0)))
					wx += 2.5 * zoom
					up = not up
				pts.append(Vector2(wx1, wy))
				if pts.size() > 1:
					draw_polyline(pts, Color(0.9, 0.15, 0.15), 1.0)
	# bullet / number
	var bt: String = String(l["bullet"])
	if bt != "":
		var bi: Dictionary = l["binf"]
		if not bi.is_empty():
			draw_string(bi["font"] as Font, Vector2(ox + float(l["bx"]) * zoom, base), bt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(bi["px"]) * zoom), bi["col"] as Color)
	var text: String = _ptext[p]
	for pc in l["pieces"]:
		var inf: Dictionary = pc["i"]
		var fnt: Font = inf["font"]
		var px := int(maxf(round(float(inf["px"]) * zoom), 3.0))
		var x := ox + float(pc["x"]) * zoom
		var yy := base
		if bool(inf["sup"]):
			yy -= float(inf["px"]) * 0.55 * zoom
		elif bool(inf["sub"]):
			yy += float(inf["px"]) * 0.25 * zoom
		var t := text.substr(int(pc["a"]), int(pc["b"]) - int(pc["a"]))
		if bool(pc.get("hy", false)):
			t += "-"
		var w := float(pc["w"]) * zoom
		if String(inf["h"]) != "":
			draw_rect(Rect2(x, top, w, hh), Color(String(inf["h"])))
		var fxn := String(inf["fx"])
		if fxn == "shadow":
			draw_string(fnt, Vector2(x + 1.6 * zoom, yy + 1.6 * zoom), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.35))
		elif fxn == "outline":
			for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				draw_string(fnt, Vector2(x, yy) + (off as Vector2) * zoom, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.1, 0.1, 0.1))
			draw_string(fnt, Vector2(x, yy), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
		elif fxn == "glow":
			for off2 in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
				draw_string(fnt, Vector2(x, yy) + (off2 as Vector2) * zoom, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1.0, 0.8, 0.2, 0.5))
		if fxn != "outline":
			draw_string(fnt, Vector2(x, yy), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, inf["col"] as Color)
		if bool(inf["u"]):
			draw_line(Vector2(x, yy + 2.0 * zoom), Vector2(x + w, yy + 2.0 * zoom), inf["col"] as Color, maxf(zoom, 1.0))
		if bool(inf["s"]):
			draw_line(Vector2(x, yy - float(inf["px"]) * 0.3 * zoom), Vector2(x + w, yy - float(inf["px"]) * 0.3 * zoom), inf["col"] as Color, maxf(zoom, 1.0))
	if show_marks and bool(l["last"]):
		var mx := ox + (_x_at(l, int(l["b"])) + 3.0) * zoom
		draw_string(_font("", false, false), Vector2(mx, base), "¶", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * PT * zoom), Color(0.35, 0.5, 0.8))


# ================================================================= selection helpers
func _ro() -> bool:
	if read_only:
		return true
	var r := _sel_range()
	for i in range((r[0] as Vector2i).x, mini((r[1] as Vector2i).x, doc.paras.size() - 1) + 1):
		if bool((doc.paras[i] as Dictionary).get("lock", false)):
			return true
	return false


func _gap() -> float:
	return 4.0 if hide_white else GAP


func has_sel() -> bool:
	return caret != anchor


func _cmp(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y <= b.y)


func _sel_range() -> Array:
	if _cmp(anchor, caret):
		return [anchor, caret]
	return [caret, anchor]


func sel_range() -> Array:
	return _sel_range()


func _is_text_at(p: int) -> bool:
	return Doc.is_text(doc.paras[p])


func _clamp_caret() -> void:
	caret.x = clampi(caret.x, 0, doc.paras.size() - 1)
	caret.y = clampi(caret.y, 0, Doc.para_len(doc.paras[caret.x]))
	anchor.x = clampi(anchor.x, 0, doc.paras.size() - 1)
	anchor.y = clampi(anchor.y, 0, Doc.para_len(doc.paras[anchor.x]))


func set_caret(c: Vector2i, extend: bool = false, keep_x: bool = false) -> void:
	caret = c
	if not extend:
		anchor = c
	_clamp_caret()
	_typing = false
	pending.clear()
	if not keep_x:
		_want_x = -1.0
	_blink = true
	queue_redraw()
	emit_signal("caret_changed")


func select_all() -> void:
	anchor = Vector2i(0, 0)
	var last := doc.paras.size() - 1
	caret = Vector2i(last, Doc.para_len(doc.paras[last]))
	_typing = false
	queue_redraw()
	emit_signal("caret_changed")


func select_range(a: Vector2i, b: Vector2i) -> void:
	anchor = a
	caret = b
	_clamp_caret()
	queue_redraw()
	scroll_to_caret()
	emit_signal("caret_changed")


# ================================================================= undo / redo
func _snapshot() -> Dictionary:
	return {"paras": doc.paras.duplicate(true), "caret": caret, "anchor": anchor, "ink": doc.ink.duplicate(true)}


func push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()


func _begin(typing: bool = false) -> void:
	if not (typing and _typing):
		push_undo()
	_typing = typing


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_snapshot())
	_restore(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_snapshot())
	_restore(_redo.pop_back())


func _restore(s: Dictionary) -> void:
	doc.paras = s["paras"]
	doc.ink = s.get("ink", [])
	caret = s["caret"]
	anchor = s["anchor"]
	_typing = false
	_clamp_caret()
	_after_edit()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func _after_edit() -> void:
	_clamp_caret()
	relayout()
	_blink = true
	queue_redraw()
	scroll_to_caret()
	emit_signal("changed")
	emit_signal("caret_changed")


func replace_doc_paras(paras: Array) -> void:
	push_undo()
	doc.paras = paras
	if doc.paras.is_empty():
		doc.paras = [Doc.new_para()]
	caret = Vector2i(0, 0)
	anchor = caret
	_after_edit()


# ================================================================= editing
func _typing_fmt() -> Dictionary:
	var p: Dictionary = doc.paras[caret.x]
	var f: Dictionary = {}
	if Doc.is_text(p):
		f = Doc.fmt_at(p, caret.y)
		f.erase("url")
		f.erase("ins")
		f.erase("del")
	if track:
		f["ins"] = track_author
	for k in pending:
		if pending[k] == null or (pending[k] is bool and not pending[k]) or (pending[k] is String and pending[k] == ""):
			f.erase(k)
		else:
			f[k] = pending[k]
	return f


func _delete_sel() -> void:
	var r := _sel_range()
	var s: Vector2i = r[0]
	var e: Vector2i = r[1]
	if s == e:
		return
	var paras: Array = doc.paras
	if track:
		for rg in _text_ranges():
			_track_delete(paras[rg[0]], int(rg[1]), int(rg[2]))
		caret = s
		anchor = s
		return
	if s.x == e.x:
		if _is_text_at(s.x):
			Doc.delete_range(paras[s.x], s.y, e.y)
		caret = s
		anchor = s
		return
	var ps: Dictionary = paras[s.x]
	var pe: Dictionary = paras[e.x]
	var st := Doc.is_text(ps)
	var et := Doc.is_text(pe)
	if st:
		Doc.delete_range(ps, s.y, Doc.para_len(ps))
	if et:
		Doc.delete_range(pe, 0, e.y)
	if st and et:
		(ps["runs"] as Array).append_array(pe["runs"])
		Doc.normalize(ps)
		for i in range(e.x, s.x, -1):
			paras.remove_at(i)
		caret = s
	else:
		var from := s.x + 1 if st else s.x
		var to := e.x if not et else e.x - 1
		for i in range(to, from - 1, -1):
			paras.remove_at(i)
		if paras.is_empty():
			paras.append(Doc.new_para())
		if st:
			caret = s
		else:
			caret = Vector2i(mini(s.x, paras.size() - 1), 0)
	anchor = caret


## Marks [a, b) as deleted (text the same author typed while tracking is really removed). Returns the number removed.
func _track_delete(p: Dictionary, a: int, b: int) -> int:
	var spans: Array = []
	var pos := 0
	for r in p["runs"]:
		var n := String(r["t"]).length()
		var sa := maxi(a, pos)
		var sb := mini(b, pos + n)
		if sa < sb and String(r.get("ins", "")) != "":
			spans.append([sa, sb])
		pos += n
	Doc.set_fmt(p, a, b, "del", track_author)
	var removed := 0
	for k in range(spans.size() - 1, -1, -1):
		Doc.delete_range(p, int(spans[k][0]), int(spans[k][1]))
		removed += int(spans[k][1]) - int(spans[k][0])
	return removed


func resolve_changes(accept: bool, whole: bool) -> int:
	_begin(false)
	var n := 0
	var ranges: Array = []
	if whole:
		for i in doc.paras.size():
			if Doc.is_text(doc.paras[i]):
				ranges.append([i, 0, Doc.para_len(doc.paras[i])])
	else:
		ranges = _text_ranges()
	for rg in ranges:
		var p: Dictionary = doc.paras[rg[0]]
		var i0 := Doc.split_at(p, int(rg[1]))
		var i1 := Doc.split_at(p, int(rg[2]))
		var runs: Array = p["runs"]
		for k in range(i1 - 1, i0 - 1, -1):
			var r: Dictionary = runs[k]
			if String(r.get("ins", "")) != "":
				if accept:
					r.erase("ins")
				else:
					runs.remove_at(k)
				n += 1
			elif String(r.get("del", "")) != "":
				if accept:
					runs.remove_at(k)
				else:
					r.erase("del")
				n += 1
		Doc.normalize(p)
	_after_edit()
	return n


## Every tracked change in the document: {p, a, b, kind, author, text}.
func changes_list() -> Array:
	var out: Array = []
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		var pos := 0
		for r in p["runs"]:
			var n := String(r["t"]).length()
			var kind := "ins" if String(r.get("ins", "")) != "" else ("del" if String(r.get("del", "")) != "" else "")
			if kind != "" and n > 0:
				out.append({"p": i, "a": pos, "b": pos + n, "kind": kind, "author": String(r[kind]), "text": String(r["t"])})
			pos += n
	return out


func _ensure_text() -> void:
	if not _is_text_at(caret.x):
		doc.paras.insert(caret.x + 1, Doc.new_para())
		caret = Vector2i(caret.x + 1, 0)
		anchor = caret


func type_text(s: String) -> void:
	if _ro() or s == "":
		return
	_begin(true)
	_delete_sel()
	_ensure_text()
	var p: Dictionary = doc.paras[caret.x]
	Doc.insert_text(p, caret.y, s, _typing_fmt())
	caret.y += s.length()
	anchor = caret
	pending.clear()
	_after_edit()


func insert_runs_plain(s: String) -> void:
	type_text(s)


func enter() -> void:
	if _ro():
		return
	_begin(false)
	_delete_sel()
	if not _is_text_at(caret.x):
		doc.paras.insert(caret.x + 1, Doc.new_para())
		caret = Vector2i(caret.x + 1, 0)
		anchor = caret
		_after_edit()
		return
	var p: Dictionary = doc.paras[caret.x]
	if String(p.get("li", "")) != "" and Doc.para_len(p) == 0:
		p["li"] = ""
		p["lv"] = 0
		p["il"] = 0.0
		_after_edit()
		return
	var fmt := Doc.fmt_at(p, caret.y)
	var i := Doc.split_at(p, caret.y)
	var runs: Array = p["runs"]
	var tail: Array = runs.slice(i)
	p["runs"] = runs.slice(0, i)
	if (p["runs"] as Array).is_empty():
		p["runs"] = [Doc.new_run("", fmt)]
	var np := Doc.new_para()
	np["runs"] = tail if not tail.is_empty() else [Doc.new_run("", fmt)]
	for k in ["al", "il", "ir", "fi", "li", "lv", "sb", "sa", "ls", "bg"]:
		np[k] = p.get(k, np[k])
	var st := String(p.get("st", "Normal"))
	np["st"] = "Normal" if st in ["Heading 1", "Heading 2", "Heading 3", "Title", "Subtitle", "Caption"] else st
	Doc.normalize(p)
	Doc.normalize(np)
	doc.paras.insert(caret.x + 1, np)
	caret = Vector2i(caret.x + 1, 0)
	anchor = caret
	pending.clear()
	_after_edit()


func backspace() -> void:
	if _ro():
		return
	if has_sel():
		_begin(false)
		_delete_sel()
		_after_edit()
		return
	var p: Dictionary = doc.paras[caret.x]
	if not Doc.is_text(p):
		_begin(false)
		doc.paras.remove_at(caret.x)
		if doc.paras.is_empty():
			doc.paras.append(Doc.new_para())
		caret = Vector2i(maxi(caret.x - 1, 0), 0)
		if _is_text_at(caret.x):
			caret.y = Doc.para_len(doc.paras[caret.x])
		anchor = caret
		_after_edit()
		return
	if caret.y > 0:
		_begin(true)
		if track:
			if String(Doc.fmt_at(p, caret.y).get("del", "")) == "":
				_track_delete(p, caret.y - 1, caret.y)
		else:
			Doc.delete_range(p, caret.y - 1, caret.y)
		caret.y -= 1
		anchor = caret
	elif String(p.get("li", "")) != "":
		_begin(false)
		p["li"] = ""
		p["lv"] = 0
	elif caret.x > 0:
		_begin(false)
		var prev: Dictionary = doc.paras[caret.x - 1]
		if Doc.is_text(prev):
			var no := Doc.para_len(prev)
			(prev["runs"] as Array).append_array(p["runs"])
			Doc.normalize(prev)
			doc.paras.remove_at(caret.x)
			caret = Vector2i(caret.x - 1, no)
		else:
			doc.paras.remove_at(caret.x - 1)
			caret.x -= 1
		anchor = caret
	else:
		return
	_after_edit()


func delete_forward() -> void:
	if _ro():
		return
	if has_sel():
		_begin(false)
		_delete_sel()
		_after_edit()
		return
	var p: Dictionary = doc.paras[caret.x]
	if not Doc.is_text(p):
		backspace()
		return
	if caret.y < Doc.para_len(p):
		_begin(true)
		if track:
			var removed := 0
			if String(Doc.fmt_at(p, caret.y + 1).get("del", "")) == "":
				removed = _track_delete(p, caret.y, caret.y + 1)
			caret.y += 1 - removed
			anchor = caret
		else:
			Doc.delete_range(p, caret.y, caret.y + 1)
	elif caret.x < doc.paras.size() - 1:
		_begin(false)
		var nxt: Dictionary = doc.paras[caret.x + 1]
		if Doc.is_text(nxt):
			(p["runs"] as Array).append_array(nxt["runs"])
			Doc.normalize(p)
		doc.paras.remove_at(caret.x + 1)
	else:
		return
	_after_edit()


# ----------------------------------------------------------------- formatting
func _text_ranges() -> Array:
	var out: Array = []
	var r := _sel_range()
	var s: Vector2i = r[0]
	var e: Vector2i = r[1]
	for i in range(s.x, e.x + 1):
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		var a := s.y if i == s.x else 0
		var b := e.y if i == e.x else Doc.para_len(p)
		out.append([i, a, b])
	return out


func fmt_all_have(key: String) -> bool:
	if not has_sel():
		var f := _typing_fmt()
		return bool(f.get(key, false))
	var any := false
	for rg in _text_ranges():
		var p: Dictionary = doc.paras[rg[0]]
		var pos := 0
		for r in p["runs"]:
			var n := String(r["t"]).length()
			if maxi(int(rg[1]), pos) < mini(int(rg[2]), pos + n):
				any = true
				if not bool(r.get(key, false)):
					return false
			pos += n
	return any


func get_fmt() -> Dictionary:
	var p: Dictionary = doc.paras[caret.x]
	var f: Dictionary = {}
	if Doc.is_text(p):
		if has_sel():
			var r := _sel_range()
			var s: Vector2i = r[0]
			var sp: Dictionary = doc.paras[s.x]
			if Doc.is_text(sp):
				f = Doc.fmt_at(sp, mini(s.y + 1, Doc.para_len(sp)))
		else:
			f = _typing_fmt()
	return f


func apply_char(key: String, val) -> void:
	if _ro():
		return
	if not has_sel():
		pending[key] = val
		if key == "sup" and val:
			pending["sub"] = false
		if key == "sub" and val:
			pending["sup"] = false
		emit_signal("caret_changed")
		return
	_begin(false)
	for rg in _text_ranges():
		var p: Dictionary = doc.paras[rg[0]]
		Doc.set_fmt(p, int(rg[1]), int(rg[2]), key, val)
		if key == "sup" and val:
			Doc.set_fmt(p, int(rg[1]), int(rg[2]), "sub", false)
		if key == "sub" and val:
			Doc.set_fmt(p, int(rg[1]), int(rg[2]), "sup", false)
	_after_edit()


func toggle_char(key: String) -> void:
	apply_char(key, not fmt_all_have(key))


func map_selection_text(fn: Callable) -> void:
	if _ro() or not has_sel():
		return
	_begin(false)
	for rg in _text_ranges():
		var p: Dictionary = doc.paras[rg[0]]
		var a: int = rg[1]
		var b: int = rg[2]
		var i0 := Doc.split_at(p, a)
		var i1 := Doc.split_at(p, b)
		for k in range(i0, i1):
			p["runs"][k]["t"] = String(fn.call(String(p["runs"][k]["t"])))
		Doc.normalize(p)
	_after_edit()


func clear_formatting() -> void:
	if _ro():
		return
	_begin(false)
	if has_sel():
		for rg in _text_ranges():
			var p: Dictionary = doc.paras[rg[0]]
			for k in Doc.FMT_KEYS:
				Doc.set_fmt(p, int(rg[1]), int(rg[2]), k, null)
	pending.clear()
	_after_edit()


func para_range() -> Array:
	var r := _sel_range()
	var out: Array = []
	for i in range((r[0] as Vector2i).x, (r[1] as Vector2i).x + 1):
		out.append(i)
	return out


func apply_para(key: String, val) -> void:
	if _ro():
		return
	_begin(false)
	for i in para_range():
		(doc.paras[i] as Dictionary)[key] = val
	_after_edit()


func set_style(name: String) -> void:
	if _ro():
		return
	_begin(false)
	for i in para_range():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		p["st"] = name
		for r in p["runs"]:
			for k in ["sz", "c", "f", "b", "i"]:
				(r as Dictionary).erase(k)
		Doc.normalize(p)
	_after_edit()


func toggle_list(kind: String) -> void:
	if _ro():
		return
	_begin(false)
	var all_on := true
	for i in para_range():
		if String((doc.paras[i] as Dictionary).get("li", "")) != kind:
			all_on = false
	for i in para_range():
		var p: Dictionary = doc.paras[i]
		if Doc.is_text(p):
			p["li"] = "" if all_on else kind
			if all_on:
				p["lv"] = 0
	_after_edit()


func change_indent(dir: int) -> void:
	if _ro():
		return
	_begin(false)
	for i in para_range():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		if String(p.get("li", "")) != "":
			p["lv"] = clampi(int(p.get("lv", 0)) + dir, 0, 8)
		else:
			p["il"] = maxf(float(p.get("il", 0.0)) + 48.0 * float(dir), 0.0)
	_after_edit()


func _sort_asc(a: Dictionary, b: Dictionary) -> bool:
	return Doc.para_text(a).to_lower() < Doc.para_text(b).to_lower()


func _sort_desc(a: Dictionary, b: Dictionary) -> bool:
	return Doc.para_text(a).to_lower() > Doc.para_text(b).to_lower()


func sort_paragraphs(desc: bool) -> void:
	var idx := para_range()
	if idx.size() < 2:
		return
	_begin(false)
	var items: Array = []
	for i in idx:
		items.append(doc.paras[i])
	items.sort_custom(_sort_desc if desc else _sort_asc)
	for k in idx.size():
		doc.paras[idx[k]] = items[k]
	_after_edit()


# ----------------------------------------------------------------- inserting blocks
func insert_block(b: Dictionary) -> void:
	if _ro():
		return
	_begin(false)
	_delete_sel()
	var at := caret.x + 1
	doc.paras.insert(at, b)
	if at + 1 >= doc.paras.size() or not _is_text_at(at + 1):
		doc.paras.insert(at + 1, Doc.new_para())
	caret = Vector2i(at + 1, 0)
	anchor = caret
	_after_edit()


func insert_page_break() -> void:
	if _ro():
		return
	_begin(false)
	_delete_sel()
	_ensure_text()
	var p: Dictionary = doc.paras[caret.x]
	var fmt := Doc.fmt_at(p, caret.y)
	var i := Doc.split_at(p, caret.y)
	var runs: Array = p["runs"]
	var tail: Array = runs.slice(i)
	p["runs"] = runs.slice(0, i)
	if (p["runs"] as Array).is_empty():
		p["runs"] = [Doc.new_run("", fmt)]
	var np := Doc.new_para()
	np["runs"] = tail if not tail.is_empty() else [Doc.new_run("", fmt)]
	Doc.normalize(p)
	Doc.normalize(np)
	doc.paras.insert(caret.x + 1, {"kind": "pbreak"})
	doc.paras.insert(caret.x + 2, np)
	caret = Vector2i(caret.x + 2, 0)
	anchor = caret
	_after_edit()


func insert_paras_after(arr: Array) -> void:
	_begin(false)
	var at := caret.x + 1
	for k in arr.size():
		doc.paras.insert(at + k, arr[k])
	caret = Vector2i(at + arr.size() - 1, 0)
	anchor = caret
	_after_edit()


# ----------------------------------------------------------------- clipboard
func _selection_paras() -> Array:
	var out: Array = []
	var r := _sel_range()
	var s: Vector2i = r[0]
	var e: Vector2i = r[1]
	for i in range(s.x, e.x + 1):
		var p: Dictionary = doc.paras[i]
		if Doc.is_text(p):
			var a := s.y if i == s.x else 0
			var b := e.y if i == e.x else Doc.para_len(p)
			var c := p.duplicate(true)
			c["runs"] = Doc.slice_runs(p, a, b)
			if (c["runs"] as Array).is_empty():
				c["runs"] = [Doc.new_run("", Doc.fmt_at(p, a))]
			out.append(c)
		elif s != e:
			out.append(p.duplicate(true))
	return out


func selected_text() -> String:
	var parts: Array = []
	for p in _selection_paras():
		if Doc.is_text(p):
			parts.append(Doc.para_text(p))
		elif String(p["kind"]) == "table":
			for row in p["cells"]:
				parts.append("\t".join(PackedStringArray(row)))
	return "\n".join(PackedStringArray(parts))


func copy_sel() -> void:
	if not has_sel():
		return
	_clip = _selection_paras()
	_clip_text = selected_text()
	DisplayServer.clipboard_set(_clip_text)


func cut_sel() -> void:
	if not has_sel() or _ro():
		return
	copy_sel()
	_begin(false)
	_delete_sel()
	_after_edit()


func paste() -> void:
	if _ro():
		return
	var txt := DisplayServer.clipboard_get()
	var arr: Array = []
	if not _clip.is_empty() and txt == _clip_text:
		for p in _clip:
			arr.append((p as Dictionary).duplicate(true))
	else:
		if txt == "":
			return
		txt = txt.replace("\r\n", "\n").replace("\r", "\n")
		var fmt := _typing_fmt()
		for line in txt.split("\n"):
			arr.append(Doc.new_para(line, "Normal", fmt))
	_begin(false)
	_delete_sel()
	_ensure_text()
	var p: Dictionary = doc.paras[caret.x]
	var i := Doc.split_at(p, caret.y)
	var runs: Array = p["runs"]
	var tail: Array = runs.slice(i)
	p["runs"] = runs.slice(0, i)
	if (p["runs"] as Array).is_empty():
		p["runs"] = [Doc.new_run("", Doc.fmt_at(p, caret.y))]
	var idx := caret.x
	for k in arr.size():
		var q: Dictionary = arr[k]
		if k == 0 and Doc.is_text(q):
			(p["runs"] as Array).append_array(q["runs"])
			Doc.normalize(p)
		else:
			idx += 1
			doc.paras.insert(idx, q)
	var last: Dictionary = doc.paras[idx]
	if Doc.is_text(last):
		var no := Doc.para_len(last)
		(last["runs"] as Array).append_array(tail)
		Doc.normalize(last)
		caret = Vector2i(idx, no)
	else:
		var np := Doc.new_para()
		np["runs"] = tail if not tail.is_empty() else [Doc.new_run("", {})]
		Doc.normalize(np)
		doc.paras.insert(idx + 1, np)
		caret = Vector2i(idx + 1, 0)
	anchor = caret
	pending.clear()
	_after_edit()


# ----------------------------------------------------------------- find / replace
func find_all(text: String, match_case: bool, whole: bool) -> Array:
	var out: Array = []
	if text == "":
		return out
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		var t := Doc.para_text(p)
		var hay := t if match_case else t.to_lower()
		var nd := text if match_case else text.to_lower()
		var from := 0
		while true:
			var k := hay.find(nd, from)
			if k < 0:
				break
			var ok := true
			if whole:
				var before_ok := k == 0 or not _is_word_char(t[k - 1])
				var after_ok := k + nd.length() >= t.length() or not _is_word_char(t[k + nd.length()])
				ok = before_ok and after_ok
			if ok:
				out.append(Vector3i(i, k, k + nd.length()))
			from = k + maxi(nd.length(), 1)
	return out


static func _is_word_char(c: String) -> bool:
	var u := c.unicode_at(0)
	return (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or u == 95 or u > 127


func set_found(list: Array) -> void:
	_found = list
	queue_redraw()


func find_next(text: String, match_case: bool, whole: bool, forward: bool = true) -> bool:
	var all := find_all(text, match_case, whole)
	_found = all
	if all.is_empty():
		queue_redraw()
		return false
	var r := _sel_range()
	var pick: Vector3i = all[0] if forward else all[all.size() - 1]
	if forward:
		var e: Vector2i = r[1]
		for f in all:
			var fv: Vector3i = f
			if fv.x > e.x or (fv.x == e.x and fv.y >= e.y):
				pick = fv
				break
	else:
		var s: Vector2i = r[0]
		for k in range(all.size() - 1, -1, -1):
			var fv2: Vector3i = all[k]
			if fv2.x < s.x or (fv2.x == s.x and fv2.z <= s.y):
				pick = fv2
				break
	select_range(Vector2i(pick.x, pick.y), Vector2i(pick.x, pick.z))
	return true


func replace_all_text(text: String, repl: String, match_case: bool, whole: bool) -> int:
	var all := find_all(text, match_case, whole)
	if all.is_empty() or _ro():
		return 0
	_begin(false)
	for k in range(all.size() - 1, -1, -1):
		var f: Vector3i = all[k]
		var p: Dictionary = doc.paras[f.x]
		var fmt := Doc.fmt_at(p, f.y + 1)
		Doc.delete_range(p, f.y, f.z)
		if repl != "":
			Doc.insert_text(p, f.y, repl, fmt)
	_found = []
	_after_edit()
	return all.size()


func replace_selection(repl: String) -> void:
	if not has_sel() or _ro():
		return
	_begin(false)
	var r := _sel_range()
	var s: Vector2i = r[0]
	var e: Vector2i = r[1]
	if s.x == e.x and _is_text_at(s.x):
		var p: Dictionary = doc.paras[s.x]
		var fmt := Doc.fmt_at(p, s.y + 1)
		Doc.delete_range(p, s.y, e.y)
		if repl != "":
			Doc.insert_text(p, s.y, repl, fmt)
		caret = Vector2i(s.x, s.y + repl.length())
		anchor = caret
	_after_edit()


# ----------------------------------------------------------------- queries for the frame
func outline() -> Array:
	var out: Array = []
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		var lvl := int(doc.style(String(p["st"])).get("lvl", 0))
		if lvl > 0 and Doc.para_len(p) > 0:
			out.append({"p": i, "level": lvl, "text": Doc.para_text(p)})
	return out


func page_of_para(p: int) -> int:
	if p < 0 or p >= _pfirst.size():
		return 1
	var i := _pfirst[p]
	if i >= lines.size():
		return page_count
	return int((lines[i] as Dictionary)["pg"]) + 1


func goto_para(p: int) -> void:
	set_caret(Vector2i(clampi(p, 0, doc.paras.size() - 1), 0))
	scroll_to_caret()


func para_at_caret() -> Dictionary:
	return doc.paras[caret.x]


# ================================================================= blocks (picture, shape, text box, chart, SmartArt)
func _poly(kind: String, r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := r.get_center()
	match kind:
		"ellipse":
			for k in 48:
				var a := TAU * float(k) / 48.0
				pts.append(c + Vector2(cos(a) * r.size.x / 2.0, sin(a) * r.size.y / 2.0))
		"triangle":
			pts = PackedVector2Array([Vector2(c.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)])
		"diamond":
			pts = PackedVector2Array([Vector2(c.x, r.position.y), Vector2(r.end.x, c.y), Vector2(c.x, r.end.y), Vector2(r.position.x, c.y)])
		"hexagon":
			for k in 6:
				var a2 := TAU * float(k) / 6.0
				pts.append(c + Vector2(cos(a2) * r.size.x / 2.0, sin(a2) * r.size.y / 2.0))
		"star":
			for k in 10:
				var a3 := -PI / 2.0 + TAU * float(k) / 10.0
				var rad := 1.0 if k % 2 == 0 else 0.42
				pts.append(c + Vector2(cos(a3) * r.size.x / 2.0 * rad, sin(a3) * r.size.y / 2.0 * rad))
		"pentagon":
			for k in 5:
				var a4 := -PI / 2.0 + TAU * float(k) / 5.0
				pts.append(c + Vector2(cos(a4) * r.size.x / 2.0, sin(a4) * r.size.y / 2.0))
		"right_arrow":
			var h := r.size.y
			pts = PackedVector2Array([Vector2(r.position.x, r.position.y + h * 0.3), Vector2(r.position.x + r.size.x * 0.6, r.position.y + h * 0.3), Vector2(r.position.x + r.size.x * 0.6, r.position.y), Vector2(r.end.x, c.y), Vector2(r.position.x + r.size.x * 0.6, r.end.y), Vector2(r.position.x + r.size.x * 0.6, r.position.y + h * 0.7), Vector2(r.position.x, r.position.y + h * 0.7)])
		"callout":
			pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + r.size.y * 0.75), Vector2(r.position.x + r.size.x * 0.4, r.position.y + r.size.y * 0.75), Vector2(r.position.x + r.size.x * 0.2, r.end.y), Vector2(r.position.x + r.size.x * 0.25, r.position.y + r.size.y * 0.75), Vector2(r.position.x, r.position.y + r.size.y * 0.75)])
		_:
			pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	return pts


func _draw_block(l: Dictionary, ox: float, top: float) -> void:
	var p: Dictionary = doc.paras[int(l["p"])]
	var kind := String(l["kind"])
	var r := Rect2(ox + float(l["left"]) * zoom, top, float(l["w"]) * zoom, float(l["h"]) * zoom)
	var fnt := _font("", false, false)
	var fpx := int(maxf(11.0 * PT * zoom, 6.0))
	var ink := Color("202020") if not dark else Color("e8e8e8")
	match kind:
		"image":
			var tx := _tex_of(p)
			if tx != null:
				draw_texture_rect(tx, r, false)
			else:
				draw_rect(r, Color(0.6, 0.6, 0.6, 0.4))
		"shape":
			var sh := String(p.get("shape", "rect"))
			var fill := String(p.get("fill", "4472c4"))
			var stroke := Color(String(p.get("stroke", "2f528f")))
			var sw := maxf(float(p.get("sw", 1.5)) * zoom, 1.0)
			if sh == "line" or sh == "arrow":
				var a := Vector2(r.position.x, r.get_center().y)
				var b := Vector2(r.end.x, r.get_center().y)
				draw_line(a, b, stroke, sw)
				if sh == "arrow":
					draw_colored_polygon(PackedVector2Array([b, b + Vector2(-12, -6) * zoom, b + Vector2(-12, 6) * zoom]), stroke)
			else:
				var pts := _poly("round" if sh == "round" else sh, r)
				if fill != "":
					draw_colored_polygon(pts, Color(fill))
				pts.append(pts[0])
				draw_polyline(pts, stroke, sw)
			if String(p.get("glyph", "")) != "":
				var gs := int(minf(r.size.x, r.size.y) * 0.75)
				draw_string(fnt, Vector2(r.position.x, r.get_center().y + float(gs) * 0.32), String(p["glyph"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, gs, stroke)
			if String(p.get("text", "")) != "":
				draw_multiline_string(fnt, Vector2(r.position.x + 6.0 * zoom, r.get_center().y - 4.0 * zoom), String(p["text"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0 * zoom, fpx, -1, Color.WHITE if fill != "" else ink)
		"textbox":
			draw_rect(r, Color(1, 1, 1, 0.0) if not dark else Color(0, 0, 0, 0.2))
			draw_rect(r, Color(0.35, 0.35, 0.4), false, 1.2)
			draw_multiline_string(fnt, Vector2(r.position.x + 8.0 * zoom, r.position.y + 8.0 * zoom + float(fpx)), String(p.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0 * zoom, fpx, -1, ink)
		"chart":
			_draw_chart(p, r, fnt, fpx, ink)
		"smartart":
			_draw_smartart(p, r, fnt, fpx)
	if caret.x == int(l["p"]):
		draw_rect(r, Color("2b79ff"), false, 2.0)


const CHART_COLORS: Array[String] = ["4472c4", "ed7d31", "a5a5a5", "ffc000", "5b9bd5", "70ad47", "264478", "9e480e"]


func _draw_chart(p: Dictionary, r: Rect2, fnt: Font, fpx: int, ink: Color) -> void:
	draw_rect(r, Color(1, 1, 1, 0.05))
	var labels: Array = p.get("labels", [])
	var vals: Array = p.get("values", [])
	var ctype := String(p.get("ctype", "bar"))
	draw_string(fnt, Vector2(r.position.x + 8.0 * zoom, r.position.y + 16.0 * zoom), String(p.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, r.size.x, int(float(fpx) * 1.2), ink)
	if vals.is_empty():
		return
	var area := Rect2(r.position.x + 36.0 * zoom, r.position.y + 28.0 * zoom, r.size.x - 48.0 * zoom, r.size.y - 52.0 * zoom)
	var vmax := 0.0
	var total := 0.0
	for v in vals:
		vmax = maxf(vmax, float(v))
		total += maxf(float(v), 0.0)
	vmax = maxf(vmax, 0.0001)
	if ctype == "pie":
		var c := area.get_center()
		var rad := minf(area.size.x, area.size.y) / 2.0
		var a0 := -PI / 2.0
		for k in vals.size():
			var sweep := TAU * maxf(float(vals[k]), 0.0) / maxf(total, 0.0001)
			var pts := PackedVector2Array([c])
			var steps := maxi(int(sweep / 0.1), 2)
			for j in steps + 1:
				var a := a0 + sweep * float(j) / float(steps)
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			draw_colored_polygon(pts, Color(CHART_COLORS[k % CHART_COLORS.size()]))
			a0 += sweep
		return
	draw_line(Vector2(area.position.x, area.end.y), area.end, ink, 1.0)
	draw_line(area.position, Vector2(area.position.x, area.end.y), ink, 1.0)
	draw_string(fnt, Vector2(r.position.x + 2.0 * zoom, area.position.y + 6.0 * zoom), String.num(vmax).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_LEFT, 34.0 * zoom, int(float(fpx) * 0.8), ink)
	var n := vals.size()
	var step := area.size.x / float(n)
	var line_pts := PackedVector2Array()
	for k in n:
		var h := area.size.y * maxf(float(vals[k]), 0.0) / vmax
		var x := area.position.x + step * float(k)
		if ctype == "line":
			line_pts.append(Vector2(x + step / 2.0, area.end.y - h))
		else:
			draw_rect(Rect2(x + step * 0.15, area.end.y - h, step * 0.7, h), Color(CHART_COLORS[0]))
		if k < labels.size():
			draw_string(fnt, Vector2(x, area.end.y + 14.0 * zoom), String(labels[k]), HORIZONTAL_ALIGNMENT_CENTER, step, int(float(fpx) * 0.8), ink)
	if ctype == "line" and line_pts.size() > 1:
		draw_polyline(line_pts, Color(CHART_COLORS[0]), 2.0 * zoom)
		for pt in line_pts:
			draw_circle(pt, 3.0 * zoom, Color(CHART_COLORS[0]))


func _draw_smartart(p: Dictionary, r: Rect2, fnt: Font, fpx: int) -> void:
	var items: Array = p.get("items", [])
	var n := items.size()
	if n == 0:
		return
	var kind := String(p.get("sa", "process"))
	var fill := Color("4472c4")
	if kind == "cycle":
		var c := r.get_center()
		var rad := minf(r.size.x, r.size.y) * 0.34
		for k in n:
			var a := -PI / 2.0 + TAU * float(k) / float(n)
			var bc := c + Vector2(cos(a), sin(a)) * rad
			var bw := minf(r.size.x * 0.28, 120.0 * zoom)
			var br := Rect2(bc - Vector2(bw / 2.0, 16.0 * zoom), Vector2(bw, 32.0 * zoom))
			draw_rect(br, fill)
			draw_string(fnt, Vector2(br.position.x, br.get_center().y + 4.0 * zoom), String(items[k]), HORIZONTAL_ALIGNMENT_CENTER, bw, fpx, Color.WHITE)
			var a2 := -PI / 2.0 + TAU * (float(k) + 0.5) / float(n)
			var mp := c + Vector2(cos(a2), sin(a2)) * rad * 1.05
			draw_circle(mp, 3.0 * zoom, Color(0.5, 0.5, 0.5))
		return
	for k in n:
		var br: Rect2
		if kind == "list":
			var bh := (r.size.y - 6.0 * zoom * float(n - 1)) / float(n)
			br = Rect2(r.position.x, r.position.y + float(k) * (bh + 6.0 * zoom), r.size.x, bh)
		else:
			var gap := 22.0 * zoom
			var bw2 := (r.size.x - gap * float(n - 1)) / float(n)
			br = Rect2(r.position.x + float(k) * (bw2 + gap), r.position.y + r.size.y * 0.25, bw2, r.size.y * 0.5)
			if k < n - 1:
				var ax := br.end.x + 3.0 * zoom
				draw_colored_polygon(PackedVector2Array([Vector2(ax, br.get_center().y - 7.0 * zoom), Vector2(ax + gap - 6.0 * zoom, br.get_center().y), Vector2(ax, br.get_center().y + 7.0 * zoom)]), Color(0.5, 0.5, 0.5))
		draw_rect(br, fill)
		draw_multiline_string(fnt, Vector2(br.position.x + 4.0 * zoom, br.get_center().y + 4.0 * zoom), String(items[k]), HORIZONTAL_ALIGNMENT_CENTER, br.size.x - 8.0 * zoom, fpx, -1, Color.WHITE)


# ================================================================= ink
func _page_at(pos: Vector2) -> int:
	if side:
		return clampi(int(floor((pos.x - PAD) / (float(doc.setup["w"]) * zoom + _gap()))), 0, page_count - 1)
	return clampi(int(floor((pos.y - PAD) / (page_h_eff * zoom + _gap()))), 0, page_count - 1)


func _ink_pt(pos: Vector2, k: int) -> Vector2:
	return Vector2((pos.x - _px(k)) / zoom, (pos.y - page_top(k)) / zoom)


func _draw_ink(ox: float, vt: float, vb: float) -> void:
	var count := int(float(doc.ink.size()) * replay)
	for si in count:
		var st: Dictionary = doc.ink[si]
		var k := int(st["pg"])
		if k >= page_count:
			continue
		var oy := page_top(k)
		if oy + page_h_eff * zoom < vt or oy > vb:
			continue
		var sox := _px(k)
		_draw_stroke(st, sox, oy)
		if ink_sel.has(si):
			var sr: Array = st["pts"]
			var mn := Vector2(1.0e9, 1.0e9)
			var mx := Vector2(-1.0e9, -1.0e9)
			for j in range(0, sr.size() - 1, 2):
				mn = Vector2(minf(mn.x, float(sr[j])), minf(mn.y, float(sr[j + 1])))
				mx = Vector2(maxf(mx.x, float(sr[j])), maxf(mx.y, float(sr[j + 1])))
			draw_rect(Rect2(sox + mn.x * zoom - 3.0, oy + mn.y * zoom - 3.0, (mx.x - mn.x) * zoom + 6.0, (mx.y - mn.y) * zoom + 6.0), Color("2b79ff"), false, 1.2)
	if not _stroke.is_empty():
		_draw_stroke(_stroke, _px(int(_stroke["pg"])), page_top(int(_stroke["pg"])))


func move_ink_selection(dx: float, dy: float) -> void:
	if ink_sel.is_empty():
		return
	push_undo()
	for si in ink_sel:
		var raw: Array = (doc.ink[si] as Dictionary)["pts"]
		for j in range(0, raw.size() - 1, 2):
			raw[j] = float(raw[j]) + dx
			raw[j + 1] = float(raw[j + 1]) + dy
	queue_redraw()
	emit_signal("changed")


func delete_ink_selection() -> void:
	if ink_sel.is_empty():
		return
	push_undo()
	var idx := ink_sel.duplicate()
	idx.sort()
	for k in range(idx.size() - 1, -1, -1):
		doc.ink.remove_at(int(idx[k]))
	ink_sel = []
	queue_redraw()
	emit_signal("changed")


func _draw_stroke(st: Dictionary, ox: float, oy: float) -> void:
	var raw: Array = st["pts"]
	var pts := PackedVector2Array()
	var k := 0
	while k + 1 < raw.size():
		pts.append(Vector2(ox + float(raw[k]) * zoom, oy + float(raw[k + 1]) * zoom))
		k += 2
	var col := Color(String(st["c"]))
	col.a = float(st.get("a", 1.0))
	if pts.size() == 1:
		draw_circle(pts[0], float(st["w"]) * zoom / 2.0, col)
	elif pts.size() > 1:
		draw_polyline(pts, col, maxf(float(st["w"]) * zoom, 1.0), true)


func _ink_press(pos: Vector2) -> void:
	var k := _page_at(pos)
	var pt := _ink_pt(pos, k)
	if ink_tool == "eraser":
		push_undo()
		_ink_erase(k, pt)
		return
	if ink_tool == "lasso":
		ink_sel = []
		_stroke = {"pg": k, "pts": [pt.x, pt.y], "c": "2b79ff", "w": 1.2, "a": 1.0, "tool": "lasso"}
		queue_redraw()
		return
	push_undo()
	var w := ink_width
	var a := 1.0
	if ink_tool == "highlighter":
		w = ink_width * 6.0
		a = 0.35
	elif ink_tool == "pencil":
		w = maxf(ink_width * 0.7, 1.0)
		a = 0.8
	_stroke = {"pg": k, "pts": [pt.x, pt.y], "c": ink_color, "w": w, "a": a, "tool": ink_tool}
	queue_redraw()


func _ink_move(pos: Vector2) -> void:
	if ink_tool == "eraser":
		var k := _page_at(pos)
		_ink_erase(k, _ink_pt(pos, k))
		return
	if _stroke.is_empty():
		return
	var pt := _ink_pt(pos, int(_stroke["pg"]))
	(_stroke["pts"] as Array).append_array([pt.x, pt.y])
	queue_redraw()


func _ink_release() -> void:
	if _stroke.is_empty():
		return
	if String(_stroke.get("tool", "")) == "lasso":
		var poly := PackedVector2Array()
		var raw: Array = _stroke["pts"]
		var j := 0
		while j + 1 < raw.size():
			poly.append(Vector2(float(raw[j]), float(raw[j + 1])))
			j += 2
		ink_sel = []
		if poly.size() > 2:
			for si in doc.ink.size():
				var st: Dictionary = doc.ink[si]
				if int(st["pg"]) != int(_stroke["pg"]):
					continue
				var all_in := true
				var q := 0
				var sr: Array = st["pts"]
				while q + 1 < sr.size():
					if not Geometry2D.is_point_in_polygon(Vector2(float(sr[q]), float(sr[q + 1])), poly):
						all_in = false
						break
					q += 2
				if all_in:
					ink_sel.append(si)
		_stroke = {}
		queue_redraw()
		emit_signal("caret_changed")
		return
	doc.ink.append(_stroke)
	_stroke = {}
	emit_signal("changed")
	queue_redraw()


func _ink_erase(k: int, pt: Vector2) -> void:
	var removed := false
	for si in range(doc.ink.size() - 1, -1, -1):
		var st: Dictionary = doc.ink[si]
		if int(st["pg"]) != k:
			continue
		var raw: Array = st["pts"]
		var j := 0
		while j + 1 < raw.size():
			if Vector2(float(raw[j]), float(raw[j + 1])).distance_to(pt) < 8.0 + float(st["w"]) * 0.5:
				doc.ink.remove_at(si)
				removed = true
				break
			j += 2
	if removed:
		emit_signal("changed")
		queue_redraw()


## Replaces the newest stroke by the nearest clean shape (line, rectangle or ellipse). Returns false when there is none.
func ink_to_shape() -> bool:
	if doc.ink.is_empty():
		return false
	var st: Dictionary = doc.ink[doc.ink.size() - 1]
	var raw: Array = st["pts"]
	if raw.size() < 6:
		return false
	var mn := Vector2(1.0e9, 1.0e9)
	var mx := Vector2(-1.0e9, -1.0e9)
	var j := 0
	while j + 1 < raw.size():
		mn = Vector2(minf(mn.x, float(raw[j])), minf(mn.y, float(raw[j + 1])))
		mx = Vector2(maxf(mx.x, float(raw[j])), maxf(mx.y, float(raw[j + 1])))
		j += 2
	var first := Vector2(float(raw[0]), float(raw[1]))
	var last := Vector2(float(raw[raw.size() - 2]), float(raw[raw.size() - 1]))
	var sz := mx - mn
	var pts: Array = []
	if first.distance_to(last) > 0.6 * maxf(sz.x, sz.y):
		pts = [first.x, first.y, last.x, last.y]
	else:
		var cx := (mn.x + mx.x) / 2.0
		var cy := (mn.y + mx.y) / 2.0
		# decide rectangle or ellipse by how far the points sit from the box edges versus the ellipse
		var edge_score := 0.0
		var ell_score := 0.0
		j = 0
		while j + 1 < raw.size():
			var px := float(raw[j])
			var py := float(raw[j + 1])
			edge_score += minf(minf(absf(px - mn.x), absf(px - mx.x)), minf(absf(py - mn.y), absf(py - mx.y)))
			var ex := (px - cx) / maxf(sz.x / 2.0, 1.0)
			var ey := (py - cy) / maxf(sz.y / 2.0, 1.0)
			ell_score += absf(sqrt(ex * ex + ey * ey) - 1.0) * (sz.x + sz.y) / 4.0
			j += 2
		if edge_score < ell_score:
			pts = [mn.x, mn.y, mx.x, mn.y, mx.x, mx.y, mn.x, mx.y, mn.x, mn.y]
		else:
			for q in 41:
				var a := TAU * float(q) / 40.0
				pts.append(cx + cos(a) * sz.x / 2.0)
				pts.append(cy + sin(a) * sz.y / 2.0)
	push_undo()
	st["pts"] = pts
	emit_signal("changed")
	queue_redraw()
	return true


# ================================================================= dictionary and spelling
func ensure_dict() -> void:
	if _dict_loaded:
		return
	_dict_loaded = true
	var f := FileAccess.open("res://addons/zetra_blue/daz/en_words.txt", FileAccess.READ)
	if f == null:
		return
	for w in f.get_as_text().split("\n"):
		if w != "":
			_dict[w] = true


func dict_ready() -> bool:
	return not _dict.is_empty()


func word_ok(w: String) -> bool:
	if not dict_ready():
		return true
	var lw := w.to_lower().replace("\u2019", "'")
	while lw.begins_with("'"):
		lw = lw.substr(1)
	while lw.ends_with("'"):
		lw = lw.substr(0, lw.length() - 1)
	if lw.length() <= 1 or _dict.has(lw) or user_words.has(lw):
		return true
	if lw.ends_with("'s") and (_dict.has(lw.substr(0, lw.length() - 2)) or user_words.has(lw.substr(0, lw.length() - 2))):
		return true
	if w == w.to_upper() and w.length() <= 6:
		return true
	return false


func _bad_ranges(text: String) -> Array:
	if _bad.has(text):
		return _bad[text]
	ensure_dict()
	var out: Array = []
	var n := text.length()
	var i := 0
	while i < n:
		var c := text.unicode_at(i)
		var is_letter := (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c > 191
		if is_letter:
			var j := i
			var digits := false
			while j < n:
				var d := text.unicode_at(j)
				var ok := (d >= 65 and d <= 90) or (d >= 97 and d <= 122) or d > 191 or d == 39 or d == 8217 or (d >= 48 and d <= 57)
				if d >= 48 and d <= 57:
					digits = true
				if not ok:
					break
				j += 1
			var w := text.substr(i, j - i)
			if not digits and not word_ok(w):
				out.append([i, j])
			i = j
		else:
			i += 1
	if _bad.size() > 4000:
		_bad.clear()
	_bad[text] = out
	return out


func suggest(word: String) -> Array:
	ensure_dict()
	var w := word.to_lower()
	var out: Array = []
	var letters := "abcdefghijklmnopqrstuvwxyz'"
	var cands: Array = []
	for i in w.length() + 1:
		if i < w.length():
			cands.append(w.substr(0, i) + w.substr(i + 1))
		if i < w.length() - 1:
			cands.append(w.substr(0, i) + w[i + 1] + w[i] + w.substr(i + 2))
		for k in letters.length():
			if i < w.length():
				cands.append(w.substr(0, i) + letters[k] + w.substr(i + 1))
			cands.append(w.substr(0, i) + letters[k] + w.substr(i))
	for c in cands:
		var cs := String(c)
		if cs != w and _dict.has(cs) and not out.has(cs):
			out.append(cs)
			if out.size() >= 8:
				break
	if word != "" and word[0] == word[0].to_upper() and word[0] != word[0].to_lower():
		for k in out.size():
			out[k] = String(out[k]).capitalize() if false else String(out[k]).substr(0, 1).to_upper() + String(out[k]).substr(1)
	return out


## First misspelled word at or after the caret: [paragraph, start, end] or an empty array.
func next_misspelled(from: Vector2i) -> Array:
	ensure_dict()
	for i in range(from.x, doc.paras.size()):
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		for rg in _bad_ranges(Doc.para_text(p)):
			if i > from.x or int(rg[0]) >= from.y:
				return [i, int(rg[0]), int(rg[1])]
	return []


func spell_changed() -> void:
	_bad.clear()
	queue_redraw()


# ================================================================= input
func _word_left(c: Vector2i) -> Vector2i:
	var t: String = _ptext[c.x] if c.x < _ptext.size() else ""
	var o := c.y
	if o == 0:
		return Vector2i(c.x - 1, 1 << 20) if c.x > 0 else c
	while o > 0 and t[o - 1] == " ":
		o -= 1
	while o > 0 and t[o - 1] != " ":
		o -= 1
	return Vector2i(c.x, o)


func _word_right(c: Vector2i) -> Vector2i:
	var t: String = _ptext[c.x] if c.x < _ptext.size() else ""
	var o := c.y
	if o >= t.length():
		return Vector2i(c.x + 1, 0) if c.x < doc.paras.size() - 1 else c
	while o < t.length() and t[o] != " ":
		o += 1
	while o < t.length() and t[o] == " ":
		o += 1
	return Vector2i(c.x, o)


func _move_vertical(dir: int, extend: bool) -> void:
	var li := _line_idx(caret.x, caret.y)
	var tgt := li + dir
	if tgt < 0 or tgt >= lines.size():
		return
	var cur: Dictionary = lines[li]
	if _want_x < 0.0:
		_want_x = _x_at(cur, caret.y)
	var l: Dictionary = lines[tgt]
	set_caret(Vector2i(int(l["p"]), _off_at(l, _want_x)), extend, true)
	scroll_to_caret()


func _gui_input(ev: InputEvent) -> void:
	if doc == null:
		return
	if ink_tool != "":
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (ev as InputEventMouseButton).pressed:
				grab_focus()
				_ink_press((ev as InputEventMouseButton).position)
				_drag = true
			else:
				_ink_release()
				_drag = false
			accept_event()
			return
		if ev is InputEventMouseMotion and _drag:
			_ink_move((ev as InputEventMouseMotion).position)
			accept_event()
			return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.ctrl_pressed:
				emit_signal("zoom_wheel", 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				grab_focus()
				var c := hit(mb.position)
				if mb.double_click:
					var par: Dictionary = doc.paras[c.x]
					if not Doc.is_text(par):
						emit_signal("block_activated", c.x)
					else:
						var a := _word_left(Vector2i(c.x, mini(c.y + 1, Doc.para_len(par))))
						var b := _word_right(Vector2i(c.x, maxi(c.y - 1, 0)))
						if a.x == c.x and b.x == c.x:
							anchor = Vector2i(c.x, a.y)
							caret = Vector2i(c.x, b.y)
							var t := Doc.para_text(par)
							while caret.y > anchor.y and t[caret.y - 1] == " ":
								caret.y -= 1
							queue_redraw()
							emit_signal("caret_changed")
					_drag = false
				else:
					if mb.ctrl_pressed and Doc.is_text(doc.paras[c.x]):
						var f := Doc.fmt_at(doc.paras[c.x], c.y + 1)
						if String(f.get("url", "")) != "":
							OS.shell_open(String(f["url"]))
					set_caret(c, mb.shift_pressed)
					_drag = true
			else:
				_drag = false
			accept_event()
		return
	if ev is InputEventMouseMotion and _drag:
		var c2 := hit((ev as InputEventMouseMotion).position)
		if c2 != caret:
			caret = c2
			_typing = false
			queue_redraw()
			emit_signal("caret_changed")
		accept_event()
		return
	if ev is InputEventKey and (ev as InputEventKey).pressed:
		var k := ev as InputEventKey
		if _key(k):
			accept_event()


func _key(k: InputEventKey) -> bool:
	if not ink_sel.is_empty() and ink_tool == "lasso":
		match k.keycode:
			KEY_DELETE, KEY_BACKSPACE:
				delete_ink_selection()
				return true
			KEY_LEFT:
				move_ink_selection(-4.0, 0.0)
				return true
			KEY_RIGHT:
				move_ink_selection(4.0, 0.0)
				return true
			KEY_UP:
				move_ink_selection(0.0, -4.0)
				return true
			KEY_DOWN:
				move_ink_selection(0.0, 4.0)
				return true
	var ctrl := k.ctrl_pressed or k.meta_pressed
	var shift := k.shift_pressed
	if ctrl and not k.alt_pressed:
		match k.keycode:
			KEY_A:
				select_all()
			KEY_C:
				copy_sel()
			KEY_X:
				cut_sel()
			KEY_V:
				paste()
			KEY_Z:
				undo()
			KEY_Y:
				redo()
			KEY_B:
				toggle_char("b")
			KEY_I:
				toggle_char("i")
			KEY_U:
				toggle_char("u")
			KEY_L:
				apply_para("al", "l")
			KEY_E:
				apply_para("al", "c")
			KEY_R:
				apply_para("al", "r")
			KEY_J:
				apply_para("al", "j")
			KEY_S, KEY_O, KEY_N, KEY_P, KEY_F, KEY_H, KEY_K:
				emit_signal("request", {KEY_S: "save", KEY_O: "open", KEY_N: "new", KEY_P: "print", KEY_F: "find", KEY_H: "replace", KEY_K: "link"}[k.keycode])
			KEY_ENTER, KEY_KP_ENTER:
				insert_page_break()
			KEY_LEFT:
				set_caret(_word_left(caret), shift)
			KEY_RIGHT:
				set_caret(_word_right(caret), shift)
			KEY_HOME:
				set_caret(Vector2i(0, 0), shift)
			KEY_END:
				var lp := doc.paras.size() - 1
				set_caret(Vector2i(lp, Doc.para_len(doc.paras[lp])), shift)
			KEY_BACKSPACE:
				set_caret(_word_left(caret), true)
				backspace()
			KEY_EQUAL, KEY_PLUS:
				toggle_char("sup" if shift else "sub")
			_:
				return false
		return true
	match k.keycode:
		KEY_LEFT:
			if has_sel() and not shift:
				set_caret((_sel_range()[0] as Vector2i), false)
			elif caret.y > 0:
				set_caret(Vector2i(caret.x, caret.y - 1), shift)
			elif caret.x > 0:
				set_caret(Vector2i(caret.x - 1, Doc.para_len(doc.paras[caret.x - 1])), shift)
		KEY_RIGHT:
			if has_sel() and not shift:
				set_caret((_sel_range()[1] as Vector2i), false)
			elif caret.y < Doc.para_len(doc.paras[caret.x]):
				set_caret(Vector2i(caret.x, caret.y + 1), shift)
			elif caret.x < doc.paras.size() - 1:
				set_caret(Vector2i(caret.x + 1, 0), shift)
		KEY_UP:
			_move_vertical(-1, shift)
		KEY_DOWN:
			_move_vertical(1, shift)
		KEY_PAGEUP:
			for _i in 30:
				_move_vertical(-1, shift)
		KEY_PAGEDOWN:
			for _i in 30:
				_move_vertical(1, shift)
		KEY_HOME:
			var l: Dictionary = lines[_line_idx(caret.x, caret.y)]
			set_caret(Vector2i(caret.x, int(l.get("a", 0))), shift)
		KEY_END:
			var l2: Dictionary = lines[_line_idx(caret.x, caret.y)]
			set_caret(Vector2i(caret.x, int(l2.get("b", 0)) if bool(l2.get("last", true)) else int(l2.get("te", 0))), shift)
		KEY_BACKSPACE:
			backspace()
		KEY_DELETE:
			delete_forward()
		KEY_ENTER, KEY_KP_ENTER:
			enter()
		KEY_TAB:
			var par: Dictionary = doc.paras[caret.x]
			if Doc.is_text(par) and String(par.get("li", "")) != "":
				change_indent(-1 if shift else 1)
			elif not shift:
				type_text("    ")
		KEY_ESCAPE:
			return false
		_:
			if k.unicode >= 32 and k.unicode != 127 and (not ctrl or k.alt_pressed):
				type_text(String.chr(k.unicode))
			else:
				return false
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_RESIZED:
		queue_redraw()
