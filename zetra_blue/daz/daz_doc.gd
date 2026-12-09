@tool
extends RefCounted
## DazCraft document model. A document is a list of blocks ("paras"): text paragraphs made of formatted runs, plus
## picture, table and page-break blocks. Static helpers edit runs (split, insert, delete, format); the instance keeps
## the page setup, header / footer, styles, comments, sources and properties, and saves / loads as JSON.
## Original code; nothing here comes from any commercial word processor.

const FMT_KEYS: Array[String] = ["b", "i", "u", "s", "sup", "sub", "sz", "f", "c", "h", "url", "ins", "del", "fx", "ix"]

const BASE_STYLES := {
	"Normal": {"sz": 11.0, "sb": 0.0, "sa": 8.0, "ls": 1.15},
	"No Spacing": {"sz": 11.0, "sb": 0.0, "sa": 0.0, "ls": 1.0},
	"Heading 1": {"sz": 16.0, "sb": 16.0, "sa": 4.0, "ls": 1.15, "c": "2f5496", "lvl": 1},
	"Heading 2": {"sz": 13.0, "sb": 8.0, "sa": 4.0, "ls": 1.15, "c": "2f5496", "lvl": 2},
	"Heading 3": {"sz": 12.0, "sb": 8.0, "sa": 4.0, "ls": 1.15, "c": "1f3763", "lvl": 3},
	"Title": {"sz": 28.0, "sb": 0.0, "sa": 4.0, "ls": 1.0},
	"Subtitle": {"sz": 11.0, "sb": 0.0, "sa": 8.0, "ls": 1.15, "c": "5a5a5a"},
	"Quote": {"sz": 11.0, "sb": 10.0, "sa": 8.0, "ls": 1.15, "i": true, "c": "404040", "al": "c"},
	"Caption": {"sz": 9.0, "sb": 0.0, "sa": 8.0, "ls": 1.0, "i": true, "c": "44546a"},
	"List Paragraph": {"sz": 11.0, "sb": 0.0, "sa": 0.0, "ls": 1.15},
}

const PAPER := {
	"Letter": Vector2(816, 1056), "Legal": Vector2(816, 1344), "A4": Vector2(794, 1123),
	"A5": Vector2(559, 794), "A3": Vector2(1123, 1587), "Executive": Vector2(696, 1008), "Tabloid": Vector2(1056, 1632),
}

var paras: Array = []
var setup := {"w": 816.0, "h": 1056.0, "ml": 96.0, "mr": 96.0, "mt": 96.0, "mb": 96.0, "orient": "portrait", "paper": "Letter", "cols": 1, "gap": 36.0}
var header := ""
var footer := ""
var page_numbers := ""      # "", "top", "bottom"
var page_num_align := "c"
var watermark := ""
var page_color := "ffffff"
var page_border := false
var line_numbers := false
var font := "Calibri"
var style_over: Dictionary = {}
var comments: Array = []     # {p, o, text, author, time}
var sources: Array = []      # {tag, author, title, year, publisher}
var bookmarks: Dictionary = {}
var notes: Array = []        # footnote texts
var props := {"title": "", "author": "", "subject": "", "keywords": ""}
var recipients: Array = []   # mail merge: Array of Dictionary
var cite_style := "APA"
var ink: Array = []          # strokes: {pg, pts (flat x,y in page px), c, w, a}
var macros: Dictionary = {}  # name -> Array of command ids
var lang := "English (United States)"


func _init() -> void:
	paras = [new_para()]


# ----------------------------------------------------------------- styles
func style(name: String) -> Dictionary:
	var out: Dictionary = (BASE_STYLES.get(name, BASE_STYLES["Normal"]) as Dictionary).duplicate()
	if style_over.has(name):
		for k in (style_over[name] as Dictionary):
			out[k] = style_over[name][k]
	return out


func style_names() -> Array:
	return BASE_STYLES.keys()


# ----------------------------------------------------------------- blocks
static func new_run(t: String, fmt: Dictionary = {}) -> Dictionary:
	var r := {"t": t}
	for k in FMT_KEYS:
		if fmt.has(k):
			r[k] = fmt[k]
	return r


static func new_para(text: String = "", st: String = "Normal", fmt: Dictionary = {}) -> Dictionary:
	return {"kind": "text", "runs": [new_run(text, fmt)], "st": st, "al": "", "il": 0.0, "ir": 0.0, "fi": 0.0,
		"sb": -1.0, "sa": -1.0, "ls": -1.0, "li": "", "lv": 0, "pb": false, "bg": ""}


static func is_text(p: Dictionary) -> bool:
	return String(p.get("kind", "text")) == "text"


static func para_text(p: Dictionary) -> String:
	if not is_text(p):
		return ""
	var s := ""
	for r in p["runs"]:
		s += String(r["t"])
	return s


static func para_len(p: Dictionary) -> int:
	return para_text(p).length()


static func same_fmt(a: Dictionary, b: Dictionary) -> bool:
	for k in FMT_KEYS:
		if a.get(k, null) != b.get(k, null):
			return false
	return true


static func normalize(p: Dictionary) -> void:
	var runs: Array = p["runs"]
	var keep: Dictionary = {}
	if not runs.is_empty():
		keep = runs[0]
	var out: Array = []
	for r in runs:
		if String(r["t"]) == "":
			continue
		if not out.is_empty() and same_fmt(out[out.size() - 1], r):
			out[out.size() - 1]["t"] = String(out[out.size() - 1]["t"]) + String(r["t"])
		else:
			out.append(r)
	if out.is_empty():
		out.append(new_run("", keep))
	p["runs"] = out


## Makes sure a run boundary exists at offset o and returns the index of the run that starts there.
static func split_at(p: Dictionary, o: int) -> int:
	var runs: Array = p["runs"]
	var pos := 0
	for i in runs.size():
		var r: Dictionary = runs[i]
		var t: String = r["t"]
		var n := t.length()
		if o == pos:
			return i
		if o < pos + n:
			var left: Dictionary = r.duplicate()
			var right: Dictionary = r.duplicate()
			left["t"] = t.substr(0, o - pos)
			right["t"] = t.substr(o - pos)
			runs[i] = left
			runs.insert(i + 1, right)
			return i + 1
		pos += n
	return runs.size()


## Format of the character before offset o (or the first character when o is 0).
static func fmt_at(p: Dictionary, o: int) -> Dictionary:
	var runs: Array = p["runs"]
	var pos := 0
	var want := maxi(o - 1, 0)
	for r in runs:
		var n := String(r["t"]).length()
		if want < pos + n:
			return new_run("", r)
		pos += n
	if runs.is_empty():
		return {}
	return new_run("", runs[runs.size() - 1])


static func slice_runs(p: Dictionary, a: int, b: int) -> Array:
	var out: Array = []
	var pos := 0
	for r in p["runs"]:
		var t: String = r["t"]
		var n := t.length()
		var sa := maxi(a, pos)
		var sb := mini(b, pos + n)
		if sa < sb:
			var c: Dictionary = (r as Dictionary).duplicate()
			c["t"] = t.substr(sa - pos, sb - sa)
			out.append(c)
		pos += n
	return out


static func delete_range(p: Dictionary, a: int, b: int) -> void:
	if a >= b:
		return
	var i0 := split_at(p, a)
	var i1 := split_at(p, b)
	var runs: Array = p["runs"]
	for k in range(i1 - 1, i0 - 1, -1):
		runs.remove_at(k)
	normalize(p)


static func insert_text(p: Dictionary, o: int, text: String, fmt: Dictionary) -> void:
	var runs: Array = p["runs"]
	var i := split_at(p, o)
	if i > 0 and same_fmt(runs[i - 1], fmt):
		runs[i - 1]["t"] = String(runs[i - 1]["t"]) + text
	elif i < runs.size() and same_fmt(runs[i], fmt):
		runs[i]["t"] = text + String(runs[i]["t"])
	else:
		runs.insert(i, new_run(text, fmt))


static func set_fmt(p: Dictionary, a: int, b: int, key: String, val) -> void:
	if a >= b:
		return
	var i0 := split_at(p, a)
	var i1 := split_at(p, b)
	var runs: Array = p["runs"]
	for k in range(i0, i1):
		var empty: bool = (val == null) or (val is bool and not val) or (val is String and val == "") or (val is float and val <= 0.0)
		if empty:
			(runs[k] as Dictionary).erase(key)
		else:
			runs[k][key] = val
	normalize(p)


# ----------------------------------------------------------------- whole document helpers
func plain_text() -> String:
	var out: Array = []
	for p in paras:
		if is_text(p):
			out.append(para_text(p))
		elif String(p["kind"]) == "table":
			for row in p["cells"]:
				out.append("\t".join(PackedStringArray(row)))
		elif String(p["kind"]) == "pbreak":
			out.append("\f")
	return "\n".join(PackedStringArray(out))


func word_count() -> Dictionary:
	var text := plain_text()
	var words := 0
	var in_word := false
	var chars := 0
	var chars_ns := 0
	for k in text.length():
		var c := text[k]
		var ws := c == " " or c == "\n" or c == "\t" or c == "\f"
		if not ws:
			chars_ns += 1
		if c != "\n" and c != "\f":
			chars += 1
		if ws:
			in_word = false
		elif not in_word:
			in_word = true
			words += 1
	var pcount := 0
	for p in paras:
		if is_text(p) and para_len(p) > 0:
			pcount += 1
	return {"words": words, "chars": chars, "chars_ns": chars_ns, "paras": pcount}


func apply_orientation(orient: String) -> void:
	var sz: Vector2 = PAPER.get(String(setup["paper"]), PAPER["Letter"])
	if orient == "landscape":
		setup["w"] = sz.y
		setup["h"] = sz.x
	else:
		setup["w"] = sz.x
		setup["h"] = sz.y
	setup["orient"] = orient


func apply_paper(name: String) -> void:
	setup["paper"] = name
	apply_orientation(String(setup["orient"]))


# ----------------------------------------------------------------- save / load (.dazcraft = JSON)
func to_data() -> Dictionary:
	return {"v": 1, "app": "DazCraft", "paras": paras, "setup": setup, "header": header, "footer": footer,
		"page_numbers": page_numbers, "page_num_align": page_num_align, "watermark": watermark,
		"page_color": page_color, "page_border": page_border, "line_numbers": line_numbers, "font": font,
		"style_over": style_over, "comments": comments, "sources": sources, "bookmarks": bookmarks,
		"notes": notes, "props": props, "recipients": recipients, "cite_style": cite_style, "ink": ink, "macros": macros, "lang": lang}


func from_data(d: Dictionary) -> void:
	paras = d.get("paras", [new_para()])
	if paras.is_empty():
		paras = [new_para()]
	for p in paras:
		_fix_floats(p)
	for k in (d.get("setup", {}) as Dictionary):
		setup[k] = d["setup"][k]
	for k in ["w", "h", "ml", "mr", "mt", "mb", "gap"]:
		setup[k] = float(setup[k])
	header = String(d.get("header", ""))
	footer = String(d.get("footer", ""))
	page_numbers = String(d.get("page_numbers", ""))
	page_num_align = String(d.get("page_num_align", "c"))
	watermark = String(d.get("watermark", ""))
	page_color = String(d.get("page_color", "ffffff"))
	page_border = bool(d.get("page_border", false))
	line_numbers = bool(d.get("line_numbers", false))
	font = String(d.get("font", "Calibri"))
	style_over = d.get("style_over", {})
	comments = d.get("comments", [])
	sources = d.get("sources", [])
	bookmarks = d.get("bookmarks", {})
	notes = d.get("notes", [])
	var pr: Dictionary = d.get("props", {})
	for k in pr:
		props[k] = pr[k]
	recipients = d.get("recipients", [])
	cite_style = String(d.get("cite_style", "APA"))
	ink = d.get("ink", [])
	macros = d.get("macros", {})
	lang = String(d.get("lang", "English (United States)"))


static func _fix_floats(p: Dictionary) -> void:
	for k in ["il", "ir", "fi", "sb", "sa", "ls", "w"]:
		if p.has(k):
			p[k] = float(p[k])
	if p.has("lv"):
		p["lv"] = int(p["lv"])
	for r in p.get("runs", []):
		if r.has("sz"):
			r["sz"] = float(r["sz"])
