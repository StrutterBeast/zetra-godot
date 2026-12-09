@tool
extends RefCounted
## DeckCraft export: builds a .pptx (PowerPoint) file and an image-based PDF. The .pptx layout was checked with
## python-pptx and LibreOffice (not PowerPoint); the PDF with qpdf. Text, shapes, tables and pictures are native
## PowerPoint objects; charts and pen drawings are exported as pictures. Notes, transitions, animations, comments
## and audio / video are not exported.

const TPL := "res://addons/zetra_blue/deckcraft/export_tpl/"
const Themes := preload("res://addons/zetra_blue/deckcraft/deck_themes.gd")
const GEOM := {"rect": "rect", "rounded": "roundRect", "ellipse": "ellipse", "triangle": "triangle"}


static func _t(file: String, vars: Dictionary) -> String:
	var s := FileAccess.get_file_as_string(TPL + file)
	for k in vars:
		s = s.replace("{{%s}}" % k, str(vars[k]))
	return s


static func _esc(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")


static func _emu(px) -> int:
	return roundi(float(px) * 9525.0)


static func _hex6(c, d: String = "000000") -> String:
	var s := String(c).trim_prefix("#")
	return (s.substr(0, 6) if s.length() >= 6 else d).to_upper()


static func _paras(text: String, item: Dictionary, color: String) -> String:
	var out := ""
	var sz := roundi(float(item.get("size", 28)) * 0.75 * 100.0)
	var algn: String = ["l", "ctr", "r"][clampi(int(item.get("align", 0)), 0, 2)]
	var lines: PackedStringArray = text.split("\n") if text != "" else PackedStringArray([""])
	for line in lines:
		var run := ""
		if line == "":
			run = "<a:endParaRPr lang=\"en-US\" sz=\"%d\"/>" % sz
		else:
			run = _t("run.xml.tpl", {"SZ": sz, "B": "1" if bool(item.get("bold", false)) else "0", "I": "1" if bool(item.get("italic", false)) else "0",
					"U": "sng" if bool(item.get("underline", false)) else "none", "COLOR": color, "TEXT": _esc(line)})
		out += _t("para.xml.tpl", {"ALGN": algn, "RUN": run})
	return out


## Rows of a CSV-like text, padded to the widest row. Returns {"rows": Array, "cols": int}.
static func parse_csv(text: String) -> Dictionary:
	var rows: Array = []
	var n := 0
	for l in text.split("\n"):
		if l.strip_edges() == "":
			continue
		var cells: Array = []
		for c in l.split(","):
			cells.append(c.strip_edges())
		rows.append(cells)
		n = maxi(n, cells.size())
	for r in rows:
		while (r as Array).size() < n:
			(r as Array).append("")
	return {"rows": rows, "cols": n}


static func build_pptx(deck: Dictionary, images: Dictionary, path: String) -> bool:
	var th := Themes.get_theme(String(deck.get("theme", "deckcraft")))
	var size: Array = deck["size"]
	var cx := _emu(size[0])
	var cy := _emu(size[1])
	var files: Dictionary = {}
	var order: Array = []
	var acc: Array = []
	for a in (th["accents"] as Array):
		acc.append(_hex6(a))
	var media_n := 0
	var slide_overrides := ""
	var slide_ids := ""
	var slide_rels := ""
	var slides: Array = deck["slides"]
	for i in slides.size():
		var sl: Dictionary = slides[i]
		var n := i + 1
		var shapes := ""
		var image_rels := ""
		var rid := 1
		var sid := 2
		var pending: Array = []   # [png bytes, name, alt, x, y, w, h]
		for it in (sl["items"] as Array):
			var t := String(it["type"])
			var name := _esc("%s %d" % [t.capitalize(), sid])
			var x := _emu(it["x"])
			var y := _emu(it["y"])
			var w := _emu(it["w"])
			var h := _emu(it["h"])
			var color := _hex6(String(it.get("color", "")), _hex6(th["text"]))
			if t == "text" or t == "shape":
				var fill := "<a:noFill/>"
				var geom := "rect"
				var txbox := " txBox=\"1\""
				if t == "shape":
					var fsrc := String(it.get("fill", ""))
					fill = "<a:solidFill><a:srgbClr val=\"%s\"/></a:solidFill>" % (_hex6(fsrc, acc[0]) if fsrc != "" else acc[0])
					geom = String(GEOM.get(String(it.get("shape", "rect")), "rect"))
					txbox = ""
				var ph := String(it.get("placeholder", ""))
				var anchor := "ctr" if (ph == "title" or ph == "subtitle" or t == "shape") else "t"
				shapes += _t("sp.xml.tpl", {"ID": sid, "NAME": name, "TXBOX": txbox, "X": x, "Y": y, "W": w, "H": h, "GEOM": geom, "FILL": fill,
						"ANCHOR": anchor, "PARAS": _paras(String(it.get("text", "")), it, color)})
				sid += 1
			elif t == "image" or t == "chart":
				var key := "item:%d" % int(it["uid"])
				if not images.has(key):
					continue
				rid += 1
				media_n += 1
				var fn := "image%d.png" % media_n
				files["ppt/media/" + fn] = images[key]
				order.append("ppt/media/" + fn)
				image_rels += _t("image_rel.tpl", {"RID": rid, "FILE": fn})
				shapes += _t("pic.xml.tpl", {"ID": sid, "NAME": name, "ALT": _esc(String(it.get("alt", ""))), "RID": rid, "X": x, "Y": y, "W": w, "H": h})
				sid += 1
			elif t == "table":
				var tbl := parse_csv(String(it.get("text", "")))
				var rows: Array = tbl["rows"]
				var ncols := int(tbl["cols"])
				if rows.is_empty():
					continue
				var cols := ""
				for c in ncols:
					cols += _t("gridcol.tpl", {"W": int(float(w) / ncols)})
				var rh := int(float(h) / rows.size())
				var rs := ""
				for ri in rows.size():
					var cells := ""
					for cell in (rows[ri] as Array):
						var head := ri == 0
						var cfill := "<a:solidFill><a:srgbClr val=\"%s\"/></a:solidFill>" % acc[0] if head else ""
						cells += _t("tc.xml.tpl", {"PARAS": _paras(String(cell), it, "FFFFFF" if head else color), "FILL": cfill})
					rs += _t("tr.xml.tpl", {"H": rh, "CELLS": cells})
				shapes += _t("table.xml.tpl", {"ID": sid, "NAME": name, "X": x, "Y": y, "W": w, "H": h, "COLS": cols, "ROWS": rs})
				sid += 1
		var ink_key := "ink:%d" % i
		if images.has(ink_key):
			rid += 1
			media_n += 1
			var fn2 := "image%d.png" % media_n
			files["ppt/media/" + fn2] = images[ink_key]
			order.append("ppt/media/" + fn2)
			image_rels += _t("image_rel.tpl", {"RID": rid, "FILE": fn2})
			shapes += _t("pic.xml.tpl", {"ID": sid, "NAME": "Ink", "ALT": "Pen drawing", "RID": rid, "X": 0, "Y": 0, "W": cx, "H": cy})
			sid += 1
		var bg_src := String(sl.get("bg", ""))
		files["ppt/slides/slide%d.xml" % n] = _t("slide.xml.tpl", {"BG": _hex6(bg_src, _hex6(th["bg"])), "SHAPES": shapes})
		order.append("ppt/slides/slide%d.xml" % n)
		files["ppt/slides/_rels/slide%d.xml.rels" % n] = _t("slide_rels.xml.tpl", {"IMAGE_RELS": image_rels})
		order.append("ppt/slides/_rels/slide%d.xml.rels" % n)
		slide_overrides += _t("slide_override.tpl", {"N": n})
		slide_ids += _t("slide_id.tpl", {"ID": 256 + i, "RID": n + 1})
		slide_rels += _t("slide_rel.tpl", {"RID": n + 1, "N": n})
	var head_files := {
		"[Content_Types].xml": _t("content_types.xml.tpl", {"SLIDE_OVERRIDES": slide_overrides}),
		"_rels/.rels": _t("rels_root.xml.tpl", {}),
		"ppt/presentation.xml": _t("presentation.xml.tpl", {"SLIDE_IDS": slide_ids, "CX": cx, "CY": cy}),
		"ppt/_rels/presentation.xml.rels": _t("presentation_rels.xml.tpl", {"SLIDE_RELS": slide_rels, "THEME_RID": slides.size() + 2}),
		"ppt/slideMasters/slideMaster1.xml": _t("master.xml.tpl", {}),
		"ppt/slideMasters/_rels/slideMaster1.xml.rels": _t("master_rels.xml.tpl", {}),
		"ppt/slideLayouts/slideLayout1.xml": _t("layout.xml.tpl", {}),
		"ppt/slideLayouts/_rels/slideLayout1.xml.rels": _t("layout_rels.xml.tpl", {}),
		"ppt/theme/theme1.xml": _t("theme.xml.tpl", {"NAME": _esc(String(th["name"])), "TEXT": _hex6(th["text"]), "BG": _hex6(th["bg"]),
				"A1": acc[0], "A2": acc[1], "A3": acc[2], "A4": acc[3], "A5": acc[4], "A6": acc[5]}),
	}
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return false
	for k in head_files:
		z.start_file(String(k))
		z.write_file(String(head_files[k]).to_utf8_buffer())
		z.close_file()
	for k in order:
		z.start_file(String(k))
		var data = files[k]
		z.write_file(data if data is PackedByteArray else String(data).to_utf8_buffer())
		z.close_file()
	z.close()
	return true


## An image-based PDF: one JPEG per slide (jpgs: Array of PackedByteArray), slide size in pixels.
static func build_pdf(jpgs: Array, wpx: int, hpx: int) -> PackedByteArray:
	var wpt := float(wpx) * 0.75
	var hpt := float(hpx) * 0.75
	var out := PackedByteArray()
	out.append_array("%PDF-1.4\n".to_utf8_buffer())
	out.append_array(PackedByteArray([37, 226, 227, 207, 211, 10]))
	var offsets := {}
	var n_slides := jpgs.size()
	var kids := ""
	for i in n_slides:
		kids += ("%d 0 R " % (3 + i * 3))
	_pdf_obj(out, offsets, 1, "<< /Type /Catalog /Pages 2 0 R >>".to_utf8_buffer())
	_pdf_obj(out, offsets, 2, ("<< /Type /Pages /Kids [%s] /Count %d >>" % [kids.strip_edges(), n_slides]).to_utf8_buffer())
	for i in n_slides:
		var p := 3 + i * 3
		var c := 4 + i * 3
		var im := 5 + i * 3
		var jpg: PackedByteArray = jpgs[i]
		_pdf_obj(out, offsets, p, ("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] /Resources << /XObject << /Im0 %d 0 R >> >> /Contents %d 0 R >>" % [wpt, hpt, im, c]).to_utf8_buffer())
		var content := ("q %.2f 0 0 %.2f 0 0 cm /Im0 Do Q" % [wpt, hpt]).to_utf8_buffer()
		var cbody := ("<< /Length %d >>\nstream\n" % content.size()).to_utf8_buffer()
		cbody.append_array(content)
		cbody.append_array("\nendstream".to_utf8_buffer())
		_pdf_obj(out, offsets, c, cbody)
		var ibody := ("<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n" % [wpx, hpx, jpg.size()]).to_utf8_buffer()
		ibody.append_array(jpg)
		ibody.append_array("\nendstream".to_utf8_buffer())
		_pdf_obj(out, offsets, im, ibody)
	var total := 2 + n_slides * 3
	var xref := out.size()
	var tail := "xref\n0 %d\n0000000000 65535 f \n" % (total + 1)
	for n in range(1, total + 1):
		tail += "%010d 00000 n \n" % int(offsets[n])
	tail += "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % [total + 1, xref]
	out.append_array(tail.to_utf8_buffer())
	return out


static func _pdf_obj(out: PackedByteArray, offsets: Dictionary, n: int, body: PackedByteArray) -> void:
	offsets[n] = out.size()
	out.append_array(("%d 0 obj\n" % n).to_utf8_buffer())
	out.append_array(body)
	out.append_array("\nendobj\n".to_utf8_buffer())
