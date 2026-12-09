@tool
extends RefCounted
## DotCraft PDF export: lays the print area of each sheet out on pages (using the Page Layout settings: size,
## orientation, margins, scale, print area, manual breaks, repeated title rows, gridlines and headings) and writes a
## PDF 1.4 file with the standard Helvetica fonts. Original code; no external library.

const F := preload("res://addons/zetra_blue/dotcraft/dc_formula.gd")
const Ops := preload("res://addons/zetra_blue/dotcraft/dc_ops.gd")

# Helvetica widths (1/1000 em) for characters 32..126.
const W: Array[int] = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278,
	556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
	1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611,
	278, 278, 278, 469, 556, 333,
	556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500,
	334, 260, 334, 584]


static func text_width(text: String, size: float, bold: bool) -> float:
	var total := 0.0
	for k in text.length():
		var u := text.unicode_at(k)
		total += float(W[u - 32]) if u >= 32 and u <= 126 else 556.0
	return total * size / 1000.0 * (1.06 if bold else 1.0)


static func _esc(text: String) -> String:
	var out := ""
	for k in text.length():
		var u := text.unicode_at(k)
		if u == 40 or u == 41 or u == 92:
			out += "\\" + String.chr(u)
		elif u >= 32 and u <= 126:
			out += String.chr(u)
		elif u < 256 and u > 126:
			out += "\\%03o" % u
		elif u == 8211 or u == 8212:
			out += "-"
		elif u == 8226:
			out += "\\225"
		else:
			out += "?"
	return out


static func _rgb(col: Color) -> String:
	return "%.3f %.3f %.3f" % [col.r, col.g, col.b]


## Words wrapped to a width in points.
static func _wrap(text: String, size: float, bold: bool, width: float) -> Array:
	var lines: Array = []
	for para in text.split("\n"):
		var cur := ""
		for word in para.split(" "):
			var trial := word if cur == "" else cur + " " + word
			if text_width(trial, size, bold) <= width or cur == "":
				cur = trial
			else:
				lines.append(cur)
				cur = word
		lines.append(cur)
	return lines


class _Page:
	var ops: PackedStringArray = PackedStringArray()


## One printed page of a sheet: columns c0..c1, rows r0..r1 (plus repeated title rows).
static func _draw_page(m, setup: Dictionary, pc: Array, pr: Array, page_no: int, total: int, sheet_name: String) -> String:
	var page_size: Vector2 = Ops.page_size_pt(setup)
	var mar: float = float(Ops.MARGINS.get(String(setup["margin"]), 54.0))
	var scale := maxf(0.1, float(setup["scale"]) / 100.0)
	var k := 0.75 * scale
	var out := PackedStringArray()
	var heads: bool = bool(setup["heads"])
	var grid: bool = bool(setup["grid"])
	var ox := mar + (30.0 * k if heads else 0.0)
	var oy := mar + (20.0 * k if heads else 0.0)
	# Which rows are drawn: repeated title rows first (on pages after the first block), then the page rows.
	var rows: Array = []
	var tr: Array = setup["title_rows"]
	if tr.size() == 2 and int(pr[0]) > int(tr[0]):
		for r in range(int(tr[0]), int(tr[1]) + 1):
			if not Ops.row_hidden(m, r):
				rows.append(r)
	for r in range(int(pr[0]), int(pr[1]) + 1):
		if not Ops.row_hidden(m, r):
			rows.append(r)
	var cols: Array = []
	for c in range(int(pc[0]), int(pc[1]) + 1):
		if not Ops.col_hidden(m, c):
			cols.append(c)
	var xs := {}
	var x := ox
	for c in cols:
		xs[c] = x
		x += float(m.col_width(c)) * k
	var x_end := x
	var ys := {}
	var y := oy
	for r in rows:
		ys[r] = y
		y += float(Ops.row_height(m, r)) * k
	var y_end := y
	var ph := page_size.y
	var merges: Array = m.sheet().get("merges", [])
	var skip := {}
	for mg in merges:
		for r in range(int(mg[1]), int(mg[3]) + 1):
			for c in range(int(mg[0]), int(mg[2]) + 1):
				if c != int(mg[0]) or r != int(mg[1]):
					skip["%d,%d" % [c, r]] = true
	var cell_box := func(c: int, r: int) -> Rect2:
		var x0: float = xs[c]
		var y0: float = ys[r]
		var x1 := x0 + float(m.col_width(c)) * k
		var y1 := y0 + float(Ops.row_height(m, r)) * k
		var mg: Array = Ops.merge_at(m, c, r)
		if not mg.is_empty() and int(mg[0]) == c and int(mg[1]) == r:
			x1 = x0
			for cc in range(int(mg[0]), int(mg[2]) + 1):
				if not Ops.col_hidden(m, cc):
					x1 += float(m.col_width(cc)) * k
			y1 = y0
			for rr in range(int(mg[1]), int(mg[3]) + 1):
				if not Ops.row_hidden(m, rr):
					y1 += float(Ops.row_height(m, rr)) * k
		return Rect2(x0, y0, x1 - x0, y1 - y0)
	# fills
	for r in rows:
		for c in cols:
			if skip.has("%d,%d" % [c, r]):
				continue
			var cd: Dictionary = m.cell(c, r)
			var cf: Dictionary = Ops.cf_style(m, c, r)
			var fill := String(cf.get("fill", cd.get("fill", "")))
			var box: Rect2 = cell_box.call(c, r)
			if fill != "":
				out.append("%s rg %.2f %.2f %.2f %.2f re f" % [_rgb(Color.html(fill)), box.position.x, ph - box.end.y, box.size.x, box.size.y])
			if cf.has("bar"):
				out.append("%s rg %.2f %.2f %.2f %.2f re f" % [_rgb(Color.html(String(cf.get("bar_color", "#638ec6")))), box.position.x + 1, ph - box.end.y + 2, (box.size.x - 2) * float(cf["bar"]), box.size.y - 4])
	# grid lines
	if grid:
		out.append("0.78 0.78 0.78 RG 0.4 w")
		for c in cols:
			var xe: float = float(xs[c]) + float(m.col_width(c)) * k
			out.append("%.2f %.2f m %.2f %.2f l S" % [xe, ph - oy, xe, ph - y_end])
		out.append("%.2f %.2f m %.2f %.2f l S" % [ox, ph - oy, ox, ph - y_end])
		for r in rows:
			var ye: float = float(ys[r]) + float(Ops.row_height(m, r)) * k
			out.append("%.2f %.2f m %.2f %.2f l S" % [ox, ph - ye, x_end, ph - ye])
		out.append("%.2f %.2f m %.2f %.2f l S" % [ox, ph - oy, x_end, ph - oy])
	# text
	for r in rows:
		for c in cols:
			if skip.has("%d,%d" % [c, r]):
				continue
			var text: String = m.display(c, r)
			if text == "":
				continue
			var cd2: Dictionary = m.cell(c, r)
			var cf2: Dictionary = Ops.cf_style(m, c, r)
			var box2: Rect2 = cell_box.call(c, r)
			var size := float(cd2.get("size", 11)) * scale
			var bold := bool(cd2.get("b", false)) or bool(cf2.get("b", false))
			var ital := bool(cd2.get("i", false))
			var font := "/F%d" % (1 + (1 if bold else 0) + (2 if ital else 0))
			var fg := Color(0.1, 0.1, 0.12)
			if cd2.has("fg"):
				fg = Color.html(String(cd2["fg"]))
			if cf2.has("fg"):
				fg = Color.html(String(cf2["fg"]))
			var val: Variant = m.value(c, r)
			var al := String(cd2.get("al", ""))
			if al == "" or al == "general":
				al = "right" if typeof(val) == TYPE_FLOAT else ("center" if (typeof(val) == TYPE_BOOL or F.is_err(val)) else "left")
			var pad := 3.0 * k
			var avail := box2.size.x - pad * 2.0
			var clip_w := box2.size.x
			if al == "left" and typeof(val) != TYPE_FLOAT and text_width(text, size, bold) > avail and Ops.merge_at(m, c, r).is_empty():
				var ci: int = cols.find(c)
				while ci + 1 < cols.size() and m.raw(int(cols[ci + 1]), r) == "":
					ci += 1
					clip_w += float(m.col_width(int(cols[ci]))) * k
			var lines: Array = [text]
			if bool(cd2.get("wrap", false)):
				lines = _wrap(text, size, bold, avail)
			var line_h := size * 1.2
			var total_h := line_h * float(lines.size())
			var top := box2.end.y - total_h - 2.0
			if String(cd2.get("va", "bottom")) == "top":
				top = box2.position.y + 2.0
			elif String(cd2.get("va", "bottom")) == "middle":
				top = box2.position.y + (box2.size.y - total_h) * 0.5
			out.append("q %.2f %.2f %.2f %.2f re W n" % [box2.position.x, ph - box2.end.y, clip_w, box2.size.y])
			out.append("%s rg" % _rgb(fg))
			for li in lines.size():
				var ln := String(lines[li])
				var tw := text_width(ln, size, bold)
				var tx := box2.position.x + pad
				if al == "right":
					tx = box2.end.x - pad - tw
				elif al == "center":
					tx = box2.position.x + (box2.size.x - tw) * 0.5
				var base := ph - (top + line_h * float(li)) - size
				out.append("BT %s %.2f Tf %.2f %.2f Td (%s) Tj ET" % [font, size, tx, base, _esc(ln)])
				if bool(cd2.get("u", false)):
					out.append("%s RG 0.5 w %.2f %.2f m %.2f %.2f l S" % [_rgb(fg), tx, base - 1.5, tx + tw, base - 1.5])
				if bool(cd2.get("s", false)):
					out.append("%s RG 0.5 w %.2f %.2f m %.2f %.2f l S" % [_rgb(fg), tx, base + size * 0.3, tx + tw, base + size * 0.3])
			out.append("Q")
	# borders
	for r in rows:
		for c in cols:
			if skip.has("%d,%d" % [c, r]):
				continue
			var cd3: Dictionary = m.cell(c, r)
			if cd3.is_empty():
				continue
			var b3: Rect2 = cell_box.call(c, r)
			for key in ["bt", "bb", "bl", "br"]:
				var spec := String(cd3.get(key, ""))
				if spec == "":
					continue
				var parts := spec.split(":")
				var w := float(parts[1]) if parts.size() > 1 else 1.0
				var p0 := Vector2.ZERO
				var p1 := Vector2.ZERO
				match key:
					"bt":
						p0 = b3.position
						p1 = Vector2(b3.end.x, b3.position.y)
					"bb":
						p0 = Vector2(b3.position.x, b3.end.y)
						p1 = b3.end
					"bl":
						p0 = b3.position
						p1 = Vector2(b3.position.x, b3.end.y)
					"br":
						p0 = Vector2(b3.end.x, b3.position.y)
						p1 = b3.end
				out.append("%s RG %.2f w %.2f %.2f m %.2f %.2f l S" % [_rgb(Color.html(parts[0])), w * k, p0.x, ph - p0.y, p1.x, ph - p1.y])
	# headings
	if heads:
		out.append("0.93 0.93 0.95 rg %.2f %.2f %.2f %.2f re f" % [ox, ph - oy, x_end - ox, 20.0 * k])
		out.append("0.93 0.93 0.95 rg %.2f %.2f %.2f %.2f re f" % [mar, ph - y_end, 30.0 * k, y_end - oy])
		var hs := 9.0 * scale
		for c in cols:
			var lab: String = F.col_name(c)
			var cw := float(m.col_width(c)) * k
			out.append("0.3 0.3 0.33 rg BT /F1 %.2f Tf %.2f %.2f Td (%s) Tj ET" % [hs, float(xs[c]) + (cw - text_width(lab, hs, false)) * 0.5, ph - oy + 6.0 * k, lab])
		for r in rows:
			out.append("0.3 0.3 0.33 rg BT /F1 %.2f Tf %.2f %.2f Td (%d) Tj ET" % [hs, mar + 4.0 * k, ph - float(ys[r]) - float(Ops.row_height(m, r)) * k * 0.6, r + 1])
	# header / footer
	var foot := String(setup.get("footer", "Page &P of &N"))
	var head := String(setup.get("header", ""))
	var today := Time.get_date_string_from_system()
	var fmt := func(t: String) -> String:
		return t.replace("&P", str(page_no)).replace("&N", str(total)).replace("&A", sheet_name).replace("&D", today)
	if foot != "":
		var ft: String = fmt.call(foot)
		out.append("0.4 0.4 0.42 rg BT /F1 9 Tf %.2f %.2f Td (%s) Tj ET" % [(page_size.x - text_width(ft, 9.0, false)) * 0.5, mar * 0.5, _esc(ft)])
	if head != "":
		var ht: String = fmt.call(head)
		out.append("0.4 0.4 0.42 rg BT /F1 9 Tf %.2f %.2f Td (%s) Tj ET" % [(page_size.x - text_width(ht, 9.0, false)) * 0.5, ph - mar * 0.5, _esc(ht)])
	return "\n".join(out)


## Builds the PDF for the given sheet indices. Returns {"bytes": PackedByteArray, "pages": int}.
static func build(m, sheet_ids: Array) -> Dictionary:
	var keep: int = m.active
	var page_streams: Array = []   # [[content, w, h]]
	for si in sheet_ids:
		m.active = si
		var setup: Dictionary = Ops.page_setup(m)
		var pg: Dictionary = Ops.paginate(m)
		var page_size: Vector2 = Ops.page_size_pt(setup)
		var total: int = (pg["rows"] as Array).size() * (pg["cols"] as Array).size()
		var n := 0
		for pr in pg["rows"]:
			for pc in pg["cols"]:
				n += 1
				page_streams.append([_draw_page(m, setup, pc, pr, n, total, String(m.sheets[si]["name"])), page_size.x, page_size.y])
	m.active = keep
	# Assemble objects: 1 catalog, 2 pages, 3-6 fonts, then (content, page) pairs.
	var objs: Array = []
	objs.append("<< /Type /Catalog /Pages 2 0 R >>")
	var kids := PackedStringArray()
	for i in page_streams.size():
		kids.append("%d 0 R" % (7 + i * 2 + 1))
	objs.append("<< /Type /Pages /Kids [%s] /Count %d >>" % [" ".join(kids), page_streams.size()])
	for fnt in ["Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Helvetica-BoldOblique"]:
		objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /%s /Encoding /WinAnsiEncoding >>" % fnt)
	for i in page_streams.size():
		var content: String = page_streams[i][0]
		objs.append("<< /Length %d >>\nstream\n%s\nendstream" % [content.length(), content])
		objs.append("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] /Contents %d 0 R /Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R >> >> >>" % [page_streams[i][1], page_streams[i][2], 7 + i * 2])
	var text := "%PDF-1.4\n"
	var offsets: Array = []
	for i in objs.size():
		offsets.append(text.length())
		text += "%d 0 obj\n%s\nendobj\n" % [i + 1, objs[i]]
	var xref := text.length()
	text += "xref\n0 %d\n0000000000 65535 f \n" % (objs.size() + 1)
	for o in offsets:
		text += "%010d 00000 n \n" % int(o)
	text += "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % [objs.size() + 1, xref]
	return {"bytes": text.to_ascii_buffer(), "pages": page_streams.size()}
