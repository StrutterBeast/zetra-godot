@tool
extends RefCounted
## DazCraft file formats: text, Markdown, HTML, Word (.docx, written with ZIPPacker and read with ZIPReader +
## XMLParser) and a simple PDF 1.4 writer (standard Helvetica fonts). Original code, no external library.

const Doc := preload("res://addons/zetra_blue/daz/daz_doc.gd")


static func _esc(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")


# ================================================================= text / markdown / html
static func to_txt(d: Doc) -> String:
	return d.plain_text().replace("\f", "\n\n")


static func to_md(d: Doc) -> String:
	var out: Array = []
	var num := 0
	for p in d.paras:
		if not Doc.is_text(p):
			if String(p["kind"]) == "table":
				var rows: Array = p["cells"]
				for r in rows.size():
					out.append("| " + " | ".join(PackedStringArray(rows[r])) + " |")
					if r == 0:
						var sep: Array = []
						for _c in (rows[r] as Array).size():
							sep.append("---")
						out.append("| " + " | ".join(PackedStringArray(sep)) + " |")
				out.append("")
			elif String(p["kind"]) == "pbreak":
				out.append("\n---\n")
			continue
		var t := ""
		for r in p["runs"]:
			var s := String(r["t"])
			if s == "":
				continue
			if bool(r.get("b", false)):
				s = "**" + s + "**"
			if bool(r.get("i", false)):
				s = "*" + s + "*"
			if String(r.get("url", "")) != "":
				s = "[" + s + "](" + String(r["url"]) + ")"
			t += s
		var li := String(p.get("li", ""))
		if li == "n":
			num += 1
		else:
			num = 0
		var pre := ""
		match String(p["st"]):
			"Heading 1", "Title":
				pre = "# "
			"Heading 2":
				pre = "## "
			"Heading 3":
				pre = "### "
			"Quote":
				pre = "> "
		if li == "b":
			pre = "  ".repeat(int(p.get("lv", 0))) + "- "
		elif li == "n":
			pre = "  ".repeat(int(p.get("lv", 0))) + "%d. " % num
		out.append(pre + t)
		if li == "":
			out.append("")
	return "\n".join(PackedStringArray(out))


static func to_html(d: Doc) -> String:
	var body := ""
	var open_list := ""
	for p in d.paras:
		var kind := String(p.get("kind", "text"))
		var li := String(p.get("li", "")) if kind == "text" else ""
		var want := "" if li == "" else ("ul" if li == "b" else "ol")
		if open_list != want:
			if open_list != "":
				body += "</%s>\n" % open_list
			if want != "":
				body += "<%s>\n" % want
			open_list = want
		if kind == "table":
			body += "<table border=\"1\" cellpadding=\"4\" style=\"border-collapse:collapse\">\n"
			var rows: Array = p["cells"]
			for r in rows.size():
				body += "<tr>"
				for cell in rows[r]:
					var tag := "th" if r == 0 and bool(p.get("hdr", true)) else "td"
					body += "<%s>%s</%s>" % [tag, _esc(String(cell)), tag]
				body += "</tr>\n"
			body += "</table>\n"
			continue
		if kind == "image":
			body += "<p><img src=\"data:image/png;base64,%s\" width=\"%d\"></p>\n" % [String(p.get("data", "")), int(p.get("w", 320))]
			continue
		if kind == "pbreak":
			body += "<div style=\"page-break-after:always\"></div>\n"
			continue
		var inner := ""
		for r in p["runs"]:
			var s := _esc(String(r["t"]))
			if s == "":
				continue
			var css := ""
			if String(r.get("c", "")) != "":
				css += "color:#%s;" % String(r["c"])
			if String(r.get("h", "")) != "":
				css += "background:#%s;" % String(r["h"])
			if float(r.get("sz", 0.0)) > 0.0:
				css += "font-size:%.1fpt;" % float(r["sz"])
			if String(r.get("f", "")) != "":
				css += "font-family:'%s';" % String(r["f"])
			if css != "":
				s = "<span style=\"%s\">%s</span>" % [css, s]
			for pair in [["b", "b"], ["i", "i"], ["u", "u"], ["s", "s"], ["sup", "sup"], ["sub", "sub"]]:
				if bool(r.get(pair[0], false)):
					s = "<%s>%s</%s>" % [pair[1], s, pair[1]]
			if String(r.get("url", "")) != "":
				s = "<a href=\"%s\">%s</a>" % [_esc(String(r["url"])), s]
			inner += s
		var tag := "p"
		match String(p["st"]):
			"Heading 1", "Title":
				tag = "h1"
			"Heading 2":
				tag = "h2"
			"Heading 3":
				tag = "h3"
			"Quote":
				tag = "blockquote"
		var al := {"c": "center", "r": "right", "j": "justify"}.get(String(p.get("al", "")), "")
		var style := "" if al == "" else " style=\"text-align:%s\"" % al
		if li != "":
			body += "<li%s>%s</li>\n" % [style, inner]
		else:
			body += "<%s%s>%s</%s>\n" % [tag, style, inner if inner != "" else "&nbsp;", tag]
	if open_list != "":
		body += "</%s>\n" % open_list
	return "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>%s</title>\n<style>body{font-family:'%s',sans-serif;max-width:8.5in;margin:1in auto;line-height:1.4}</style></head>\n<body>\n%s</body></html>\n" % [_esc(String(d.props["title"])), d.font, body]


# ================================================================= docx
static func _rpr(r: Dictionary) -> String:
	var x := ""
	if String(r.get("f", "")) != "":
		x += "<w:rFonts w:ascii=\"%s\" w:hAnsi=\"%s\"/>" % [_esc(String(r["f"])), _esc(String(r["f"]))]
	if bool(r.get("b", false)):
		x += "<w:b/>"
	if bool(r.get("i", false)):
		x += "<w:i/>"
	if bool(r.get("s", false)):
		x += "<w:strike/>"
	if String(r.get("c", "")) != "":
		x += "<w:color w:val=\"%s\"/>" % String(r["c"]).to_upper()
	if float(r.get("sz", 0.0)) > 0.0:
		x += "<w:sz w:val=\"%d\"/>" % int(float(r["sz"]) * 2.0)
	if bool(r.get("u", false)):
		x += "<w:u w:val=\"single\"/>"
	if bool(r.get("sup", false)):
		x += "<w:vertAlign w:val=\"superscript\"/>"
	elif bool(r.get("sub", false)):
		x += "<w:vertAlign w:val=\"subscript\"/>"
	return "" if x == "" else "<w:rPr>%s</w:rPr>" % x


const STYLE_IDS := {"Normal": "Normal", "No Spacing": "NoSpacing", "Heading 1": "Heading1", "Heading 2": "Heading2",
	"Heading 3": "Heading3", "Title": "Title", "Subtitle": "Subtitle", "Quote": "Quote", "Caption": "Caption", "List Paragraph": "ListParagraph"}


static func to_docx(d: Doc, path: String) -> int:
	var body := ""
	var media: Array = []
	for p in d.paras:
		var kind := String(p.get("kind", "text"))
		if kind == "pbreak":
			body += "<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>"
		elif kind == "image":
			var im := Image.new()
			var raw := Marshalls.base64_to_raw(String(p.get("data", "")))
			if raw.size() > 0 and im.load_png_from_buffer(raw) == OK:
				media.append(raw)
				var wpx := float(p.get("w", 320.0))
				var hpx := wpx * float(im.get_height()) / maxf(float(im.get_width()), 1.0)
				var n := media.size()
				var jc2 := {"c": "center", "r": "right"}.get(String(p.get("al", "")), "")
				body += "<w:p><w:pPr>%s</w:pPr><w:r><w:drawing><wp:inline distT=\"0\" distB=\"0\" distL=\"0\" distR=\"0\"><wp:extent cx=\"%d\" cy=\"%d\"/><wp:docPr id=\"%d\" name=\"Picture %d\" descr=\"%s\"/><a:graphic xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/picture\"><pic:pic xmlns:pic=\"http://schemas.openxmlformats.org/drawingml/2006/picture\"><pic:nvPicPr><pic:cNvPr id=\"%d\" name=\"image%d.png\"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed=\"rIdImg%d\"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"%d\" cy=\"%d\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>" % [
					"" if jc2 == "" else "<w:jc w:val=\"%s\"/>" % jc2, int(wpx * 9525.0), int(hpx * 9525.0), n, n, _esc(String(p.get("alt", ""))), n, n, n, int(wpx * 9525.0), int(hpx * 9525.0)]
			else:
				body += "<w:p><w:r><w:t>[Picture]</w:t></w:r></w:p>"
		elif kind == "textbox" or kind == "shape":
			if String(p.get("text", "")) != "":
				body += "<w:p><w:pPr><w:pBdr><w:top w:val=\"single\" w:sz=\"4\" w:space=\"4\" w:color=\"808080\"/><w:left w:val=\"single\" w:sz=\"4\" w:space=\"4\" w:color=\"808080\"/><w:bottom w:val=\"single\" w:sz=\"4\" w:space=\"4\" w:color=\"808080\"/><w:right w:val=\"single\" w:sz=\"4\" w:space=\"4\" w:color=\"808080\"/></w:pBdr></w:pPr><w:r><w:t xml:space=\"preserve\">%s</w:t></w:r></w:p>" % _esc(String(p["text"]))
		elif kind == "chart":
			body += "<w:p><w:r><w:t xml:space=\"preserve\">%s</w:t></w:r></w:p><w:tbl><w:tblPr><w:tblBorders><w:top w:val=\"single\" w:sz=\"4\"/><w:bottom w:val=\"single\" w:sz=\"4\"/><w:insideH w:val=\"single\" w:sz=\"4\"/></w:tblBorders></w:tblPr>" % _esc(String(p.get("title", "Chart")))
			var labs: Array = p.get("labels", [])
			var vals: Array = p.get("values", [])
			for k in vals.size():
				body += "<w:tr><w:tc><w:p><w:r><w:t>%s</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>%s</w:t></w:r></w:p></w:tc></w:tr>" % [_esc(String(labs[k]) if k < labs.size() else str(k + 1)), String.num(float(vals[k])).trim_suffix(".0")]
			body += "</w:tbl><w:p/>"
		elif kind == "smartart":
			for it in p.get("items", []):
				body += "<w:p><w:r><w:t xml:space=\"preserve\">%s</w:t></w:r></w:p>" % _esc(String(it))
		elif kind == "table":
			body += "<w:tbl><w:tblPr><w:tblBorders>"
			for side in ["top", "left", "bottom", "right", "insideH", "insideV"]:
				body += "<w:%s w:val=\"single\" w:sz=\"4\" w:color=\"808080\"/>" % side
			body += "</w:tblBorders></w:tblPr>"
			for row in p["cells"]:
				body += "<w:tr>"
				for cell in row:
					body += "<w:tc><w:p><w:r><w:t xml:space=\"preserve\">%s</w:t></w:r></w:p></w:tc>" % _esc(String(cell))
				body += "</w:tr>"
			body += "</w:tbl><w:p/>"
		else:
			var ppr := "<w:pStyle w:val=\"%s\"/>" % String(STYLE_IDS.get(String(p["st"]), "Normal"))
			if String(p.get("li", "")) != "":
				ppr += "<w:numPr><w:ilvl w:val=\"%d\"/><w:numId w:val=\"%d\"/></w:numPr>" % [int(p.get("lv", 0)), 1 if String(p["li"]) == "b" else 2]
			var jc := {"c": "center", "r": "right", "j": "both"}.get(String(p.get("al", "")), "")
			if jc != "":
				ppr += "<w:jc w:val=\"%s\"/>" % jc
			if float(p.get("il", 0.0)) > 0.0:
				ppr += "<w:ind w:left=\"%d\"/>" % int(float(p["il"]) * 15.0)
			var runs := ""
			for r in p["runs"]:
				if String(r["t"]) != "":
					runs += "<w:r>%s<w:t xml:space=\"preserve\">%s</w:t></w:r>" % [_rpr(r), _esc(String(r["t"]))]
			body += "<w:p><w:pPr>%s</w:pPr>%s</w:p>" % [ppr, runs]
	var pw := int(float(d.setup["w"]) * 15.0)
	var ph := int(float(d.setup["h"]) * 15.0)
	var sect := "<w:sectPr><w:pgSz w:w=\"%d\" w:h=\"%d\"%s/><w:pgMar w:top=\"%d\" w:right=\"%d\" w:bottom=\"%d\" w:left=\"%d\"/></w:sectPr>" % [
		pw, ph, " w:orient=\"landscape\"" if String(d.setup["orient"]) == "landscape" else "",
		int(float(d.setup["mt"]) * 15.0), int(float(d.setup["mr"]) * 15.0), int(float(d.setup["mb"]) * 15.0), int(float(d.setup["ml"]) * 15.0)]
	var ns := "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" xmlns:wp=\"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing\""
	var doc_xml := "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:document %s><w:body>%s%s</w:body></w:document>" % [ns, body, sect]
	var styles := "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:styles %s>" % ns
	styles += "<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"%s\" w:hAnsi=\"%s\"/><w:sz w:val=\"22\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"160\" w:line=\"276\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults>" % [_esc(d.font), _esc(d.font)]
	for nm in Doc.BASE_STYLES:
		var st: Dictionary = d.style(String(nm))
		var rp := "<w:sz w:val=\"%d\"/>" % int(float(st["sz"]) * 2.0)
		if String(st.get("c", "")) != "":
			rp += "<w:color w:val=\"%s\"/>" % String(st["c"]).to_upper()
		if bool(st.get("i", false)):
			rp += "<w:i/>"
		styles += "<w:style w:type=\"paragraph\" w:styleId=\"%s\"><w:name w:val=\"%s\"/><w:pPr><w:spacing w:before=\"%d\" w:after=\"%d\"/></w:pPr><w:rPr>%s</w:rPr></w:style>" % [
			STYLE_IDS.get(String(nm), "Normal"), nm, int(float(st["sb"]) * 20.0), int(float(st["sa"]) * 20.0), rp]
	styles += "</w:styles>"
	var ctypes := "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"png\" ContentType=\"image/png\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/><Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/></Types>"
	var rels := "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>"
	var drels := "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
	for mi in media.size():
		drels += "<Relationship Id=\"rIdImg%d\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"media/image%d.png\"/>" % [mi + 1, mi + 1]
	drels += "</Relationships>"
	var z := ZIPPacker.new()
	var err := z.open(path)
	if err != OK:
		return err
	for entry in [["[Content_Types].xml", ctypes], ["_rels/.rels", rels], ["word/document.xml", doc_xml], ["word/styles.xml", styles], ["word/_rels/document.xml.rels", drels]]:
		z.start_file(String(entry[0]))
		z.write_file(String(entry[1]).to_utf8_buffer())
		z.close_file()
	for mi2 in media.size():
		z.start_file("word/media/image%d.png" % (mi2 + 1))
		z.write_file(media[mi2])
		z.close_file()
	z.close()
	return OK


## Reads the text, basic formatting, headings, lists, tables and page breaks of a .docx into a new document.
static func from_docx(path: String) -> Doc:
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return null
	var bytes := z.read_file("word/document.xml")
	z.close()
	if bytes.is_empty():
		return null
	var d := Doc.new()
	d.paras = []
	var x := XMLParser.new()
	if x.open_buffer(bytes) != OK:
		return null
	var cur: Dictionary = {}
	var fmt: Dictionary = {}
	var in_t := false
	var in_rpr := false
	var tbl: Array = []
	var in_tbl := false
	var cell_text := ""
	var row: Array = []
	var sty_map := {"Heading1": "Heading 1", "Heading2": "Heading 2", "Heading3": "Heading 3", "Title": "Title", "Subtitle": "Subtitle", "Quote": "Quote", "Caption": "Caption", "NoSpacing": "No Spacing", "ListParagraph": "List Paragraph"}
	while x.read() == OK:
		var nt := x.get_node_type()
		if nt == XMLParser.NODE_ELEMENT:
			var n := x.get_node_name()
			var val := x.get_named_attribute_value_safe("w:val")
			match n:
				"w:tbl":
					in_tbl = true
					tbl = []
				"w:tr":
					row = []
				"w:tc":
					cell_text = ""
				"w:p":
					cur = Doc.new_para()
					cur["runs"] = []
				"w:pStyle":
					if not cur.is_empty():
						cur["st"] = sty_map.get(val, "Normal")
				"w:numPr":
					if not cur.is_empty():
						cur["li"] = "b"
				"w:numId":
					if not cur.is_empty() and val == "2":
						cur["li"] = "n"
				"w:ilvl":
					if not cur.is_empty():
						cur["lv"] = int(val)
				"w:jc":
					if not cur.is_empty():
						cur["al"] = {"center": "c", "right": "r", "both": "j", "left": "l"}.get(val, "")
				"w:r":
					fmt = {}
				"w:rPr":
					in_rpr = true
				"w:b":
					if in_rpr and val != "0":
						fmt["b"] = true
				"w:i":
					if in_rpr and val != "0":
						fmt["i"] = true
				"w:strike":
					if in_rpr:
						fmt["s"] = true
				"w:u":
					if in_rpr and val != "none":
						fmt["u"] = true
				"w:sz":
					if in_rpr:
						fmt["sz"] = float(val) / 2.0
				"w:color":
					if in_rpr and val != "auto":
						fmt["c"] = val.to_lower()
				"w:rFonts":
					if in_rpr:
						fmt["f"] = x.get_named_attribute_value_safe("w:ascii")
				"w:vertAlign":
					if in_rpr:
						fmt[("sup" if val == "superscript" else "sub")] = true
				"w:t":
					in_t = not x.is_empty()
				"w:br":
					if x.get_named_attribute_value_safe("w:type") == "page":
						d.paras.append({"kind": "pbreak"})
				"w:tab":
					if in_tbl:
						cell_text += " "
					elif not cur.is_empty():
						(cur["runs"] as Array).append(Doc.new_run("    ", fmt))
		elif nt == XMLParser.NODE_TEXT:
			if in_t:
				var txt := x.get_node_data()
				if in_tbl:
					cell_text += txt
				elif not cur.is_empty():
					(cur["runs"] as Array).append(Doc.new_run(txt, fmt))
		elif nt == XMLParser.NODE_ELEMENT_END:
			match x.get_node_name():
				"w:t":
					in_t = false
				"w:rPr":
					in_rpr = false
				"w:tc":
					row.append(cell_text)
				"w:tr":
					tbl.append(row)
				"w:tbl":
					in_tbl = false
					if not tbl.is_empty():
						d.paras.append({"kind": "table", "cells": tbl, "hdr": true})
				"w:p":
					if not in_tbl and not cur.is_empty():
						Doc.normalize(cur)
						d.paras.append(cur)
					cur = {}
	if d.paras.is_empty():
		d.paras = [Doc.new_para()]
	return d


# ================================================================= import of simple formats
static func from_text(text: String) -> Doc:
	var d := Doc.new()
	d.paras = []
	for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		d.paras.append(Doc.new_para(line))
	if d.paras.is_empty():
		d.paras = [Doc.new_para()]
	return d


static func from_markdown(text: String) -> Doc:
	var d := Doc.new()
	d.paras = []
	for raw in text.replace("\r\n", "\n").split("\n"):
		var line := raw
		var p: Dictionary
		if line.begins_with("### "):
			p = Doc.new_para(line.substr(4), "Heading 3")
		elif line.begins_with("## "):
			p = Doc.new_para(line.substr(3), "Heading 2")
		elif line.begins_with("# "):
			p = Doc.new_para(line.substr(2), "Heading 1")
		elif line.begins_with("- ") or line.begins_with("* "):
			p = Doc.new_para(line.substr(2))
			p["li"] = "b"
		elif line.length() > 2 and line[0].is_valid_int() and line.substr(1, 2) == ". ":
			p = Doc.new_para(line.substr(3))
			p["li"] = "n"
		elif line.begins_with("> "):
			p = Doc.new_para(line.substr(2), "Quote")
		else:
			p = Doc.new_para(line)
		d.paras.append(p)
	if d.paras.is_empty():
		d.paras = [Doc.new_para()]
	return d


static func from_html(text: String) -> Doc:
	var t := text
	for tag in ["</p>", "</h1>", "</h2>", "</h3>", "</li>", "<br>", "<br/>", "</div>", "</tr>"]:
		t = t.replace(tag, "\n")
	var out := ""
	var depth := 0
	for k in t.length():
		var c := t[k]
		if c == "<":
			depth += 1
		elif c == ">":
			depth = maxi(depth - 1, 0)
		elif depth == 0:
			out += c
	out = out.replace("&nbsp;", " ").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&")
	return from_text(out.strip_edges())


# ================================================================= PDF
const HW: Array[int] = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278,
	556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
	1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611,
	278, 278, 278, 469, 556, 333,
	556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500,
	334, 260, 334, 584]


static func _pdf_esc(s: String) -> String:
	var o := ""
	for k in s.length():
		var u := s.unicode_at(k)
		if u == 40 or u == 41 or u == 92:
			o += "\\" + String.chr(u)
		elif u >= 32 and u <= 126:
			o += String.chr(u)
		elif u == 8226 or u == 9702:
			o += "\\225"
		elif u == 8211 or u == 8212:
			o += "-"
		elif u == 8216 or u == 8217:
			o += "'"
		elif u == 8220 or u == 8221:
			o += "\""
		elif u > 160 and u < 256:
			o += "\\%03o" % u
		else:
			o += "?"
	return o


static func _pdf_w(s: String, size: float, bold: bool) -> float:
	var t := 0.0
	for k in s.length():
		var u := s.unicode_at(k)
		t += float(HW[u - 32]) if u >= 32 and u <= 126 else 556.0
	return t * size / 1000.0 * (1.06 if bold else 1.0)


static func _hex_rgb(hex: String) -> String:
	var c := Color(hex if hex != "" else "000000")
	return "%.3f %.3f %.3f" % [c.r, c.g, c.b]


static func _ascii(t: String) -> PackedByteArray:
	return t.to_ascii_buffer()


## lines: the page view's laid-out lines; one PDF page per layout page. Pictures are embedded; shapes, text boxes,
## charts (bars) and ink are drawn as simple vectors.
static func to_pdf(d: Doc, lines: Array, page_count: int) -> PackedByteArray:
	var pw := float(d.setup["w"]) * 0.75
	var ph := float(d.setup["h"]) * 0.75
	var mt := float(d.setup["mt"]) * 0.75
	var streams: Array = []
	for _k in page_count:
		streams.append("")
	var imgs: Dictionary = {}   # hash -> {n, w, h, bytes}
	var img_order: Array = []
	for l in lines:
		var pg: int = l["pg"]
		var top := mt + float(l["y"]) * 0.75
		var s := ""
		var kind := String(l["kind"])
		if kind == "text":
			var par: Dictionary = d.paras[int(l["p"])]
			var text := Doc.para_text(par)
			var base := top + float(l["base"]) * 0.75
			if String(l["bullet"]) != "":
				s += "BT /F1 11 Tf 0 g %.2f %.2f Td (%s) Tj ET\n" % [float(l["bx"]) * 0.75, ph - base, _pdf_esc(String(l["bullet"]))]
			for pc in l["pieces"]:
				var inf: Dictionary = pc["i"]
				var sz := float(inf["px"]) * 0.75
				var bold := false
				var ital := false
				if inf["font"] is SystemFont:
					bold = (inf["font"] as SystemFont).font_weight >= 600
					ital = (inf["font"] as SystemFont).font_italic
				var fid := 1 + (1 if bold else 0) + (2 if ital else 0)
				var c: Color = inf["col"]
				var t := text.substr(int(pc["a"]), int(pc["b"]) - int(pc["a"]))
				if bool(pc.get("hy", false)):
					t += "-"
				var x := float(pc["x"]) * 0.75
				var y := ph - base
				if bool(inf["sup"]):
					y += sz * 0.9
				if String(inf["h"]) != "":
					s += "%s rg %.2f %.2f %.2f %.2f re f\n" % [_hex_rgb(String(inf["h"])), x, y - sz * 0.25, float(pc["w"]) * 0.75, sz * 1.1]
				s += "BT /F%d %.1f Tf %.3f %.3f %.3f rg %.2f %.2f Td (%s) Tj ET\n" % [fid, sz, c.r, c.g, c.b, x, y, _pdf_esc(t)]
				if bool(inf["u"]):
					s += "%.3f %.3f %.3f RG 0.5 w %.2f %.2f m %.2f %.2f l S\n" % [c.r, c.g, c.b, x, y - 1.5, x + float(pc["w"]) * 0.75, y - 1.5]
				if bool(inf["s"]):
					s += "%.3f %.3f %.3f RG 0.5 w %.2f %.2f m %.2f %.2f l S\n" % [c.r, c.g, c.b, x, y + sz * 0.3, x + float(pc["w"]) * 0.75, y + sz * 0.3]
		elif kind == "trow":
			var par2: Dictionary = d.paras[int(l["p"])]
			var row: Array = (par2["cells"] as Array)[int(l["row"])]
			var cols := maxi(row.size(), 1)
			var cwid := float(l["w"]) * 0.75 / float(cols)
			for ci in cols:
				var rx := float(l["left"]) * 0.75 + cwid * float(ci)
				s += "0.4 G 0.5 w %.2f %.2f %.2f %.2f re S\n" % [rx, ph - top - float(l["h"]) * 0.75, cwid, float(l["h"]) * 0.75]
				s += "BT /F1 10 Tf 0 g %.2f %.2f Td (%s) Tj ET\n" % [rx + 4.0, ph - top - float(l["h"]) * 0.75 + 7.0, _pdf_esc(String(row[ci]))]
		elif kind == "image":
			var par3: Dictionary = d.paras[int(l["p"])]
			var key := String(par3.get("data", "")).hash()
			if not imgs.has(key):
				var im := Image.new()
				if im.load_png_from_buffer(Marshalls.base64_to_raw(String(par3.get("data", "")))) == OK:
					im.convert(Image.FORMAT_RGB8)
					imgs[key] = {"n": img_order.size(), "w": im.get_width(), "h": im.get_height(), "bytes": im.get_data().compress(FileAccess.COMPRESSION_DEFLATE)}
					img_order.append(key)
			if imgs.has(key):
				s += "q %.2f 0 0 %.2f %.2f %.2f cm /Im%d Do Q\n" % [float(l["w"]) * 0.75, float(l["h"]) * 0.75, float(l["left"]) * 0.75, ph - top - float(l["h"]) * 0.75, int(imgs[key]["n"])]
		elif kind == "shape" or kind == "textbox" or kind == "chart" or kind == "smartart":
			var par4: Dictionary = d.paras[int(l["p"])]
			var bx := float(l["left"]) * 0.75
			var bw := float(l["w"]) * 0.75
			var bh := float(l["h"]) * 0.75
			var by := ph - top - bh
			if kind == "shape":
				var sh := String(par4.get("shape", "rect"))
				var stroke := _hex_rgb(String(par4.get("stroke", "2f528f")))
				if sh == "line" or sh == "arrow":
					s += "%s RG 1.5 w %.2f %.2f m %.2f %.2f l S\n" % [stroke, bx, by + bh / 2.0, bx + bw, by + bh / 2.0]
				else:
					s += "%s rg %s RG 1.5 w %.2f %.2f %.2f %.2f re B\n" % [_hex_rgb(String(par4.get("fill", "4472c4"))), stroke, bx, by, bw, bh]
				if String(par4.get("text", "")) != "":
					s += "BT /F1 11 Tf 1 g %.2f %.2f Td (%s) Tj ET\n" % [bx + 6.0, by + bh / 2.0 - 4.0, _pdf_esc(String(par4["text"]))]
			elif kind == "textbox":
				s += "0.35 G 1 w %.2f %.2f %.2f %.2f re S\nBT /F1 11 Tf 0 g %.2f %.2f Td (%s) Tj ET\n" % [bx, by, bw, bh, bx + 6.0, by + bh - 16.0, _pdf_esc(String(par4.get("text", "")).split("\n")[0])]
			elif kind == "chart":
				var vals: Array = par4.get("values", [])
				var vmax := 0.0001
				for v in vals:
					vmax = maxf(vmax, float(v))
				for k2 in vals.size():
					var bhh := (bh - 30.0) * float(vals[k2]) / vmax
					var bwd := bw / float(vals.size())
					s += "0.27 0.45 0.77 rg %.2f %.2f %.2f %.2f re f\n" % [bx + bwd * float(k2) + bwd * 0.15, by + 10.0, bwd * 0.7, bhh]
				s += "BT /F1 10 Tf 0 g %.2f %.2f Td (%s) Tj ET\n" % [bx + 4.0, by + bh - 12.0, _pdf_esc(String(par4.get("title", "")))]
			else:
				var items: Array = par4.get("items", [])
				for k3 in items.size():
					var iw2 := bw / float(maxi(items.size(), 1))
					s += "0.27 0.45 0.77 rg %.2f %.2f %.2f %.2f re f\nBT /F1 10 Tf 1 g %.2f %.2f Td (%s) Tj ET\n" % [bx + iw2 * float(k3) + 2.0, by + bh * 0.25, iw2 - 4.0, bh * 0.5, bx + iw2 * float(k3) + 6.0, by + bh * 0.5, _pdf_esc(String(items[k3]))]
		if s != "" and pg < streams.size():
			streams[pg] = String(streams[pg]) + s
	# ink strokes
	for st in d.ink:
		var ipg := int(st["pg"])
		if ipg >= streams.size():
			continue
		var raw: Array = st["pts"]
		if raw.size() < 4:
			continue
		var c2 := Color(String(st["c"]))
		var a2 := float(st.get("a", 1.0))
		c2 = c2.lerp(Color.WHITE, 1.0 - a2)
		var path := ""
		var j := 0
		while j + 1 < raw.size():
			path += "%.2f %.2f %s " % [float(raw[j]) * 0.75, ph - float(raw[j + 1]) * 0.75, "m" if j == 0 else "l"]
			j += 2
		streams[ipg] = String(streams[ipg]) + "%.3f %.3f %.3f RG %.2f w 1 J 1 j %sS\n" % [c2.r, c2.g, c2.b, float(st["w"]) * 0.75, path]
	# assemble objects
	var objs: Array = []   # PackedByteArray each (dictionary + optional stream)
	objs.append(_ascii("<< /Type /Catalog /Pages 2 0 R >>"))
	var first_page_id := 7 + img_order.size()
	var kids := ""
	for k in page_count:
		kids += "%d 0 R " % (first_page_id + k * 2)
	objs.append(_ascii("<< /Type /Pages /Kids [%s] /Count %d >>" % [kids, page_count]))
	for fn in ["Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Helvetica-BoldOblique"]:
		objs.append(_ascii("<< /Type /Font /Subtype /Type1 /BaseFont /%s /Encoding /WinAnsiEncoding >>" % fn))
	var xobj := ""
	for key2 in img_order:
		var info: Dictionary = imgs[key2]
		var bytes: PackedByteArray = info["bytes"]
		var head := _ascii("<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length %d >>\nstream\n" % [int(info["w"]), int(info["h"]), bytes.size()])
		head.append_array(bytes)
		head.append_array(_ascii("\nendstream"))
		objs.append(head)
		xobj += "/Im%d %d 0 R " % [int(info["n"]), 7 + int(info["n"])]
	for k in page_count:
		var content := String(streams[k])
		objs.append(_ascii("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] /Contents %d 0 R /Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R >> /XObject << %s>> >> >>" % [pw, ph, first_page_id + k * 2 + 1, xobj]))
		objs.append(_ascii("<< /Length %d >>\nstream\n%sendstream" % [content.length(), content]))
	objs.append(_ascii("<< /Title (%s) /Producer (DazCraft) >>" % _pdf_esc(String(d.props["title"]))))
	var out := _ascii("%PDF-1.4\n")
	var offs: Array = []
	for i in objs.size():
		offs.append(out.size())
		out.append_array(_ascii("%d 0 obj\n" % (i + 1)))
		out.append_array(objs[i])
		out.append_array(_ascii("\nendobj\n"))
	var xref := out.size()
	var tail := "xref\n0 %d\n0000000000 65535 f \n" % (objs.size() + 1)
	for o in offs:
		tail += "%010d 00000 n \n" % int(o)
	tail += "trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % [objs.size() + 1, objs.size(), xref]
	out.append_array(_ascii(tail))
	return out
