@tool
extends "res://addons/zetra_blue/daz/daz_core.gd"
## DazCraft extra commands: ink (pen, pencil, highlighter, eraser, lasso, ink to shape, replay), shapes, icons, SmartArt,
## charts, text boxes, WordArt, drop caps, columns, Track Changes and Compare, spelling and thesaurus, envelopes and
## labels, merge rules / preview / checks, macros, index and authorities, cross-references, arranging blocks,
## split view and extra windows. Original code.

const SHAPES := [["Rectangle", "rect"], ["Rounded Rectangle", "round"], ["Ellipse", "ellipse"], ["Triangle", "triangle"], ["Diamond", "diamond"],
	["Pentagon", "pentagon"], ["Hexagon", "hexagon"], ["Star", "star"], ["Right Arrow", "right_arrow"], ["Callout", "callout"], ["Line", "line"], ["Arrow", "arrow"]]
const ICONS: Array[String] = ["★", "♥", "✓", "✗", "☎", "✉", "☂", "☀", "☺", "♫", "⚑", "⚙", "✎", "✈", "⌘", "☼"]
const SA_KINDS := ["process", "list", "cycle"]

var _recording := false
var _recorded: Array = []
var _preview_backup: Array = []
var _preview_idx := 0
var _preview_on := false
var _ink_anim: Timer
var _split_scroll: ScrollContainer
var _split_page: Page
var _windows: Array = []
var _thes: Dictionary = {}
var _typing_macro := false


# ================================================================= small helpers
func _block_size(kind: String) -> Vector2:
	match kind:
		"line", "arrow":
			return Vector2(200, 24)
		"chart":
			return Vector2(380, 220)
		"smartart":
			return Vector2(460, 120)
		"textbox":
			return Vector2(260, 90)
	return Vector2(160, 100)


## Defined for real in daz_editor.gd (which extends this file). Declared here so the code below can call them.
func _touch() -> void:
	pass


func _c_select_recipients() -> void:
	pass


func _insert_sized(b: Dictionary) -> void:
	page.insert_block(b)


func _c_type(text = "") -> void:
	page.type_text(String(text))


# ================================================================= ink
func _set_tool(t: String) -> void:
	page.ink_tool = t
	page.ink_sel = []
	page.mouse_default_cursor_shape = Control.CURSOR_CROSS if t != "" else Control.CURSOR_IBEAM
	page.queue_redraw()
	_say("Ink tool: %s" % (t if t != "" else "none (text editing)"))


func _c_ink_select() -> void:
	_set_tool("")


func _c_ink_lasso() -> void:
	_set_tool("lasso")
	_say("Lasso: draw a loop around ink, then Delete or the arrow keys.")


func _c_ink_eraser() -> void:
	_set_tool("eraser")


func _c_ink_pen() -> void:
	page.ink_width = 2.5
	_set_tool("pen")


func _c_ink_pencil() -> void:
	_set_tool("pencil")


func _c_ink_highlighter() -> void:
	if page.ink_color == "1f1f1f":
		page.ink_color = "ffeb3b"
	_set_tool("highlighter")


func _c_ink_add_pen() -> void:
	Tools.ask(self, "Add Pen", [{"id": "c", "label": "Colour", "type": "color", "default": "#" + page.ink_color}, {"id": "w", "label": "Width", "type": "number", "default": str(page.ink_width)}], _do_add_pen)


func _do_add_pen(v: Dictionary) -> void:
	page.ink_color = String(v["c"]).trim_prefix("#")
	page.ink_width = clampf(float(v["w"]), 0.5, 40.0)
	_set_tool("pen")


func _c_ink_color(hex = "1f1f1f") -> void:
	page.ink_color = String(hex)


func _c_ink_width(v = 2.0) -> void:
	page.ink_width = float(v)


func _c_ink_shape() -> void:
	if page.ink_to_shape():
		_say("Last stroke converted to a clean shape.")
	else:
		_say("Draw a line, rectangle or circle first.")


func _c_ink_canvas() -> void:
	_insert_sized({"kind": "shape", "shape": "rect", "fill": "", "stroke": "9e9e9e", "sw": 1.0, "w": 440.0, "h": 260.0, "al": ""})
	_say("Drawing canvas inserted. Pick a pen and draw on it.")


func _c_hide_ink() -> void:
	page.show_ink = not page.show_ink
	page.queue_redraw()
	_say("Ink hidden." if not page.show_ink else "Ink shown.")


func _c_ink_replay() -> void:
	if doc.ink.is_empty():
		_say("No ink to replay.")
		return
	if _ink_anim == null:
		_ink_anim = Timer.new()
		_ink_anim.wait_time = 0.05
		_ink_anim.timeout.connect(_replay_tick)
		add_child(_ink_anim)
	page.replay = 0.0
	_ink_anim.start()


func _replay_tick() -> void:
	page.replay = minf(page.replay + 1.0 / maxf(float(doc.ink.size()) * 2.0, 8.0), 1.0)
	page.queue_redraw()
	if page.replay >= 1.0:
		_ink_anim.stop()


# ================================================================= shapes, icons, SmartArt, charts, text boxes
func _c_shapes() -> void:
	var labels: Array = []
	for s in SHAPES:
		labels.append(String(s[0]))
	Tools.pick_list(self, "Shapes", labels, _do_shape, "Insert", Vector2i(360, 380))


func _do_shape(i: int, _label: String) -> void:
	var kind := String(SHAPES[i][1])
	var sz := _block_size(kind)
	_insert_sized({"kind": "shape", "shape": kind, "fill": "" if kind in ["line", "arrow"] else "4472c4", "stroke": "2f528f", "sw": 1.5, "w": sz.x, "h": sz.y, "text": "", "al": ""})


func _c_icons() -> void:
	Tools.pick_list(self, "Icons", ICONS, func(_i: int, label: String): _insert_sized({"kind": "shape", "shape": "rect", "fill": "", "stroke": "2f528f", "sw": 0.0, "w": 64.0, "h": 64.0, "glyph": label, "al": ""}), "Insert", Vector2i(300, 360))


func _c_smartart() -> void:
	Tools.ask(self, "SmartArt", [{"id": "k", "label": "Layout", "type": "option", "options": ["Process (arrows)", "List (stacked)", "Cycle (circle)"]}, {"id": "t", "label": "Items, one per line", "type": "multiline", "default": "Plan\nBuild\nTest\nShip", "width": 300, "height": 110}], _do_smartart)


func _do_smartart(v: Dictionary) -> void:
	var items: Array = []
	for line in String(v["t"]).split("\n"):
		if line.strip_edges() != "":
			items.append(line.strip_edges())
	if items.is_empty():
		return
	var kind: String = SA_KINDS[int(v["k_i"])]
	var h := 120.0 if kind == "process" else (30.0 * float(items.size()) + 10.0 if kind == "list" else 260.0)
	_insert_sized({"kind": "smartart", "sa": kind, "items": items, "w": 460.0, "h": h, "al": ""})


func _c_chart() -> void:
	Tools.ask(self, "Chart", [{"id": "k", "label": "Type", "type": "option", "options": ["Column", "Line", "Pie"]}, {"id": "title", "label": "Title", "type": "text", "default": "Chart title"}, {"id": "d", "label": "Data (label, value per line)", "type": "multiline", "default": "Q1, 12\nQ2, 19\nQ3, 7\nQ4, 15", "width": 300, "height": 120}], _do_chart)


func _parse_chart(text: String) -> Array:
	var labels: Array = []
	var vals: Array = []
	for line in text.split("\n"):
		var parts := line.split(",")
		if parts.size() >= 2 and parts[1].strip_edges().is_valid_float():
			labels.append(parts[0].strip_edges())
			vals.append(parts[1].strip_edges().to_float())
	return [labels, vals]


func _do_chart(v: Dictionary) -> void:
	var data := _parse_chart(String(v["d"]))
	if (data[1] as Array).is_empty():
		_say("Chart needs lines like: Q1, 12")
		return
	_insert_sized({"kind": "chart", "ctype": ["bar", "line", "pie"][int(v["k_i"])], "title": String(v["title"]), "labels": data[0], "values": data[1], "w": 380.0, "h": 230.0, "al": "", "src": String(v["d"])})


func _c_text_box() -> void:
	Tools.ask(self, "Text Box", [{"id": "t", "label": "Text", "type": "multiline", "default": "Type here", "width": 300, "height": 90}], func(v: Dictionary): _insert_sized({"kind": "textbox", "text": String(v["t"]), "w": 260.0, "h": 90.0, "al": ""}))


func _c_wordart() -> void:
	Tools.ask(self, "WordArt", [{"id": "t", "label": "Text", "type": "text", "default": "Your text"}, {"id": "s", "label": "Style", "type": "option", "options": ["Blue shadow", "Orange glow", "Outlined", "Purple bold"]}], _do_wordart)


func _do_wordart(v: Dictionary) -> void:
	var presets := [["2f5496", "shadow"], ["ed7d31", "glow"], ["202020", "outline"], ["7030a0", ""]]
	var pr: Array = presets[int(v["s_i"])]
	var p := Doc.new_para(String(v["t"]), "Normal", {"sz": 40.0, "b": true, "c": String(pr[0]), "fx": String(pr[1])})
	p["al"] = "c"
	page.insert_block(p)


func _c_drop_cap() -> void:
	var p: Dictionary = page.para_at_caret()
	if not Doc.is_text(p) or Doc.para_len(p) == 0:
		_say("Click in a paragraph with text first.")
		return
	page.push_undo()
	Doc.set_fmt(p, 0, 1, "sz", 36.0)
	Doc.set_fmt(p, 0, 1, "b", true)
	Doc.set_fmt(p, 0, 1, "c", "2f5496")
	_touch()
	_say("Drop cap applied (a large first letter; the text does not wrap around it).")


func _c_text_effects() -> void:
	Tools.ask(self, "Text Effects", [{"id": "e", "label": "Effect", "type": "option", "options": ["None", "Shadow", "Outline", "Glow"]}], func(v: Dictionary): page.apply_char("fx", ["", "shadow", "outline", "glow"][int(v["e_i"])]))


func _c_theme_effects() -> void:
	Tools.ask(self, "Theme Effects", [{"id": "e", "label": "Effect on titles and headings", "type": "option", "options": ["None", "Shadow", "Glow"]}], _do_theme_fx)


func _do_theme_fx(v: Dictionary) -> void:
	var fx: String = ["", "shadow", "glow"][int(v["e_i"])]
	for n in ["Title", "Heading 1", "Heading 2"]:
		var o: Dictionary = doc.style_over.get(n, {})
		o["fx"] = fx
		doc.style_over[n] = o
	_touch()


func _c_columns() -> void:
	Tools.ask(self, "Columns", [{"id": "n", "label": "Number of columns", "type": "option", "options": ["One", "Two", "Three"]}, {"id": "g", "label": "Gap (px)", "type": "number", "default": str(int(doc.setup.get("gap", 36.0)))}], _do_columns)


func _do_columns(v: Dictionary) -> void:
	doc.setup["cols"] = int(v["n_i"]) + 1
	doc.setup["gap"] = clampf(float(v["g"]), 8.0, 120.0)
	_touch()


func _c_column_break() -> void:
	_say("Column break: use Page Break; text flows into the next column automatically.")


func _c_section_break() -> void:
	page.insert_page_break()


func _c_text_direction() -> void:
	Tools.ask(self, "Text Direction", [{"id": "d", "label": "Direction", "type": "option", "options": ["Left to right", "Right to left (align right)"]}], func(v: Dictionary): page.apply_para("al", "l" if int(v["d_i"]) == 0 else "r"))


func _c_multilevel() -> void:
	page.apply_para("li", "n")
	page.apply_para("ml", true)


func _c_borders() -> void:
	var p: Dictionary = page.para_at_caret()
	page.apply_para("bd", not bool(p.get("bd", false)))


# ================================================================= arranging blocks
func _c_arr_forward() -> void:
	_move_block(1)


func _c_arr_backward() -> void:
	_move_block(-1)


func _move_block(dir: int) -> void:
	var i := page.caret.x
	var j := i + dir
	if j < 0 or j >= doc.paras.size():
		return
	page.push_undo()
	var t: Dictionary = doc.paras[i]
	doc.paras[i] = doc.paras[j]
	doc.paras[j] = t
	page.set_caret(Vector2i(j, 0))
	_touch()


func _c_arr_position() -> void:
	var p: Dictionary = page.para_at_caret()
	if Doc.is_text(p):
		_say("Click a picture, shape, text box or chart first.")
		return
	Tools.ask(self, "Position", [{"id": "a", "label": "Horizontal", "type": "option", "options": ["Left", "Center", "Right"]}], func(v: Dictionary): page.apply_para("al", ["l", "c", "r"][int(v["a_i"])]))


func _c_arr_wrap() -> void:
	_say("Objects sit in line with the text; wrapping text around them is not built.")


func _c_arr_selection() -> void:
	var labels: Array = []
	var idx: Array = []
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		var k := String(p.get("kind", "text"))
		if k != "text":
			labels.append("%d: %s" % [i + 1, k])
			idx.append(i)
	if labels.is_empty():
		_say("No objects in this document.")
		return
	Tools.pick_list(self, "Selection Pane", labels, func(i: int, _l: String): page.goto_para(int(idx[i])), "Go to", Vector2i(360, 320))


# ================================================================= Track Changes and Compare
func _c_track_changes() -> void:
	page.track = not page.track
	page.track_author = author
	_say("Track Changes is on: edits show as insertions and deletions." if page.track else "Track Changes is off.")


func _c_all_markup() -> void:
	page.show_markup = not page.show_markup
	page.relayout()
	page.queue_redraw()
	_say("Markup shown." if page.show_markup else "Markup hidden (changes still pending).")


func _select_change(c: Dictionary) -> void:
	page.select_range(Vector2i(int(c["p"]), int(c["a"])), Vector2i(int(c["p"]), int(c["b"])))


func _step_change(dir: int) -> Dictionary:
	var list: Array = page.changes_list()
	if list.is_empty():
		_say("No tracked changes.")
		return {}
	var cur := page.caret
	var pick: Dictionary = list[0] if dir > 0 else list[list.size() - 1]
	if dir > 0:
		for c in list:
			if int(c["p"]) > cur.x or (int(c["p"]) == cur.x and int(c["a"]) >= cur.y):
				pick = c
				break
	else:
		var s: Vector2i = page.sel_range()[0]
		for k in range(list.size() - 1, -1, -1):
			var c2: Dictionary = list[k]
			if int(c2["p"]) < s.x or (int(c2["p"]) == s.x and int(c2["b"]) <= s.y):
				pick = c2
				break
	_select_change(pick)
	return pick


func _c_next_change() -> void:
	_step_change(1)


func _c_prev_change() -> void:
	_step_change(-1)


func _resolve_current(accept: bool) -> void:
	if not page.has_sel():
		if _step_change(1).is_empty():
			return
	var n := page.resolve_changes(accept, false)
	_say("%s %d change(s)." % ["Accepted" if accept else "Rejected", n])


func _c_accept_change() -> void:
	_resolve_current(true)


func _c_reject_change() -> void:
	_resolve_current(false)


func _c_accept_all() -> void:
	_say("Accepted %d change(s)." % page.resolve_changes(true, true))


func _c_reject_all() -> void:
	_say("Rejected %d change(s)." % page.resolve_changes(false, true))


func _c_reviewing_pane() -> void:
	var list: Array = page.changes_list()
	if list.is_empty():
		Tools.info(self, "Reviewing Pane", "No tracked changes.")
		return
	var rows: Array = []
	for c in list:
		rows.append([("Inserted" if String(c["kind"]) == "ins" else "Deleted"), String(c["author"]), String(c["text"]).substr(0, 60)])
	Tools.table(self, "Reviewing Pane (%d changes)" % list.size(), ["Change", "Author", "Text"], rows, Callable(), Vector2i(560, 380))


func _c_compare() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, PackedStringArray(["*.dazcraft,*.docx,*.txt,*.md ; Document to compare with"]), "", _do_compare)


func _load_any(p: String) -> Doc:
	var ext := p.get_extension().to_lower()
	if ext == "docx":
		return Export.from_docx(p)
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	var t := f.get_as_text()
	if ext == "dazcraft":
		var data = JSON.parse_string(t)
		if data is Dictionary:
			var d := Doc.new()
			d.from_data(data)
			return d
		return null
	return Export.from_markdown(t) if ext == "md" else Export.from_text(t)


func _do_compare(p: String) -> void:
	var other := _load_any(p)
	if other == null:
		Tools.info(self, "Compare", "Could not read that file.")
		return
	var a: Array = []
	var b: Array = []
	for q in doc.paras:
		a.append(Doc.para_text(q) if Doc.is_text(q) else "\u0001" + String(q.get("kind", "")))
	for q2 in other.paras:
		b.append(Doc.para_text(q2) if Doc.is_text(q2) else "\u0001" + String(q2.get("kind", "")))
	var n := a.size()
	var m := b.size()
	if n * m > 4000000:
		Tools.info(self, "Compare", "The documents are too long to compare in one go.")
		return
	var lcs: Array = []
	for i in n + 1:
		var row: Array = []
		row.resize(m + 1)
		row.fill(0)
		lcs.append(row)
	for i in range(n - 1, -1, -1):
		for j in range(m - 1, -1, -1):
			lcs[i][j] = int(lcs[i + 1][j + 1]) + 1 if a[i] == b[j] else maxi(int(lcs[i + 1][j]), int(lcs[i][j + 1]))
	var out: Array = []
	var i2 := 0
	var j2 := 0
	while i2 < n or j2 < m:
		if i2 < n and j2 < m and a[i2] == b[j2]:
			out.append(doc.paras[i2])
			i2 += 1
			j2 += 1
		elif j2 < m and (i2 >= n or int(lcs[i2][j2 + 1]) >= int(lcs[i2 + 1][j2])):
			var np: Dictionary = (other.paras[j2] as Dictionary).duplicate(true)
			if Doc.is_text(np):
				for r in np["runs"]:
					r["ins"] = "Compare"
			out.append(np)
			j2 += 1
		else:
			var op: Dictionary = (doc.paras[i2] as Dictionary).duplicate(true)
			if Doc.is_text(op):
				for r2 in op["runs"]:
					r2["del"] = "Compare"
			out.append(op)
			i2 += 1
	page.replace_doc_paras(out)
	_say("Compared with %s: %d change(s) marked. Accept or reject them on the Review tab." % [p.get_file(), page.changes_list().size()])


func _c_block_authors() -> void:
	if not page.has_sel():
		_say("Select the paragraphs to lock first (select again and press Block Authors to unlock).")
		return
	var all_locked := true
	for i in page.para_range():
		if not bool((doc.paras[i] as Dictionary).get("lock", false)):
			all_locked = false
	for i in page.para_range():
		(doc.paras[i] as Dictionary)["lock"] = not all_locked
	_say("Selected paragraphs unlocked." if all_locked else "Selected paragraphs are locked against editing.")
	page.queue_redraw()


# ================================================================= spelling, thesaurus, language, web tools
func _c_spelling() -> void:
	page.spell = true
	page.ensure_dict()
	if not page.dict_ready():
		Tools.info(self, "Spelling", "The word list (daz/en_words.txt) was not found.")
		return
	page.spell_changed()
	_spell_next(Vector2i(0, 0) if not page.has_sel() else page.sel_range()[1])


func _spell_next(from: Vector2i) -> void:
	var hit: Array = page.next_misspelled(from)
	if hit.is_empty():
		_say("Spelling check finished.")
		_grammar_report()
		return
	page.select_range(Vector2i(int(hit[0]), int(hit[1])), Vector2i(int(hit[0]), int(hit[2])))
	var word := page.selected_text()
	var sug: Array = page.suggest(word)
	var opts: Array = sug.duplicate()
	opts.append("(Ignore)")
	opts.append("(Add to dictionary)")
	Tools.ask(self, "Spelling: \"%s\"" % word, [{"id": "s", "label": "Change to", "type": "option", "options": opts}], _spell_apply.bind(word, sug.size(), Vector2i(int(hit[0]), int(hit[2]))), "Apply")


func _spell_apply(v: Dictionary, word: String, nsug: int, after: Vector2i) -> void:
	var i := int(v["s_i"])
	if i < nsug:
		var repl := String(v["s"])
		page.replace_selection(repl)
		_spell_next(Vector2i(after.x, after.y - word.length() + repl.length()))
		return
	if i == nsug + 1:
		page.user_words[word.to_lower()] = true
		page.spell_changed()
	_spell_next(after)


func _grammar_report() -> void:
	var issues: Array = []
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		var t := Doc.para_text(p)
		if t.contains("  ") and not t.begins_with("    ") and String(p.get("li", "")) == "":
			issues.append("Paragraph %d: double space" % (i + 1))
		var words := t.split(" ", false)
		for k in range(1, words.size()):
			if words[k].to_lower() == words[k - 1].to_lower() and words[k].length() > 1 and words[k].is_valid_identifier():
				issues.append("Paragraph %d: repeated word '%s'" % [i + 1, words[k]])
		if t.length() > 1 and t[0] != t[0].to_upper() and String(p.get("li", "")) == "":
			issues.append("Paragraph %d: starts with a lowercase letter" % (i + 1))
	if not issues.is_empty():
		Tools.info(self, "Grammar notes", "\n".join(PackedStringArray(issues.slice(0, 40))), Vector2i(460, 0))


func _load_thes() -> void:
	if not _thes.is_empty():
		return
	var f := FileAccess.open("res://addons/zetra_blue/daz/thesaurus.txt", FileAccess.READ)
	if f == null:
		return
	for line in f.get_as_text().split("\n"):
		var parts := line.split(":", true, 1)
		if parts.size() == 2:
			var key := parts[0].strip_edges().to_lower()
			var syns: Array = _thes.get(key, [])
			for s in parts[1].split(","):
				if not syns.has(s.strip_edges()):
					syns.append(s.strip_edges())
			_thes[key] = syns
	for key2 in _thes.keys():
		for s2 in _thes[key2]:
			var back: Array = _thes.get(String(s2), [])
			if not back.has(key2) and back.size() < 12 and not _thes.has(String(s2)):
				back.append(key2)
				_thes[String(s2)] = back


func _c_thesaurus() -> void:
	_load_thes()
	var word := page.selected_text().strip_edges().to_lower()
	if word == "":
		Tools.ask(self, "Thesaurus", [{"id": "w", "label": "Word", "type": "text"}], func(v: Dictionary): _thes_lookup(String(v["w"]).strip_edges().to_lower()))
	else:
		_thes_lookup(word)


func _thes_lookup(word: String) -> void:
	var syns: Array = _thes.get(word, [])
	if syns.is_empty():
		Tools.info(self, "Thesaurus", "No synonyms for \"%s\" in the built-in list (about 130 common words)." % word)
		return
	Tools.pick_list(self, "Synonyms for \"%s\"" % word, syns, func(_i: int, label: String): _thes_use(label), "Replace", Vector2i(360, 340))


func _thes_use(word: String) -> void:
	if page.has_sel():
		page.replace_selection(word)
	else:
		page.type_text(word)


func _web_query(base: String, text: String) -> void:
	OS.shell_open(base + text.uri_encode())


func _c_researcher() -> void:
	var t := page.selected_text() if page.has_sel() else ""
	if t == "":
		Tools.ask(self, "Researcher", [{"id": "q", "label": "Search for", "type": "text"}], func(v: Dictionary): _web_query("https://duckduckgo.com/?q=", String(v["q"])))
	else:
		_web_query("https://duckduckgo.com/?q=", t)


func _c_translate() -> void:
	var t := page.selected_text() if page.has_sel() else doc.plain_text().substr(0, 1500)
	Tools.ask(self, "Translate", [{"id": "l", "label": "Translate into", "type": "option", "options": ["Spanish", "French", "German", "Italian", "Portuguese", "Japanese", "Chinese (Simplified)", "Russian"]}, {"id": "n", "type": "note", "label": "DazCraft has no translation engine of its own: this opens your browser's translation service with the selected text (or the start of the document)."}], func(v: Dictionary): _web_query("https://translate.google.com/?sl=auto&tl=%s&op=translate&text=" % ["es", "fr", "de", "it", "pt", "ja", "zh-CN", "ru"][int(v["l_i"])], t))


func _c_language() -> void:
	Tools.ask(self, "Language", [{"id": "l", "label": "Document language", "type": "option", "options": ["English (United States)", "English (United Kingdom)", "Spanish", "French", "German"]}, {"id": "n", "type": "note", "label": "Spelling checks use the English word list."}], func(v: Dictionary): doc.lang = String(v["l"]); _lbl_lang.text = doc.lang)


# ================================================================= mailings
func _heads() -> Array:
	if doc.recipients.is_empty():
		return []
	return (doc.recipients[0] as Dictionary).keys()


func _c_start_merge() -> void:
	Tools.ask(self, "Start Mail Merge", [{"id": "k", "label": "Document type", "type": "option", "options": ["Letters", "Labels", "Directory"]}], func(v: Dictionary): doc.props["merge_kind"] = ["letters", "labels", "directory"][int(v["k_i"])]; _c_select_recipients())


func _c_highlight_fields() -> void:
	page.hl_fields = not page.hl_fields
	page.queue_redraw()


func _c_match_fields() -> void:
	var heads := _heads()
	if heads.is_empty():
		_say("Select recipients first.")
		return
	var opts: Array = heads.duplicate()
	opts.push_front("(none)")
	Tools.ask(self, "Match Fields", [{"id": "name", "label": "Name column", "type": "option", "options": opts}, {"id": "addr", "label": "Address column", "type": "option", "options": opts}, {"id": "city", "label": "City column", "type": "option", "options": opts}, {"id": "zip", "label": "Postal code column", "type": "option", "options": opts}], func(v: Dictionary): doc.props["map"] = {"name": String(v["name"]), "addr": String(v["addr"]), "city": String(v["city"]), "zip": String(v["zip"])}; _say("Fields matched."))


func _mapped(key: String, fallback_index: int) -> String:
	var heads := _heads()
	var m: Dictionary = doc.props.get("map", {})
	if m.has(key) and String(m[key]) != "(none)":
		return String(m[key])
	return String(heads[fallback_index]) if fallback_index < heads.size() else ""


func _c_address_block() -> void:
	if _heads().is_empty():
		_say("Select recipients first.")
		return
	var arr: Array = []
	var seen: Array = []
	for pair in [["name", 0], ["addr", 1], ["city", 2], ["zip", 3]]:
		var h := _mapped(String(pair[0]), int(pair[1]))
		if h != "" and not seen.has(h):
			seen.append(h)
			arr.append(Doc.new_para("«%s»" % h, "No Spacing"))
	page.insert_paras_after(arr)


func _c_greeting_line() -> void:
	var h := _mapped("name", 0)
	if h == "":
		_say("Select recipients first.")
		return
	page.type_text("Dear «%s»," % h)


func _c_merge_rules() -> void:
	var heads := _heads()
	if heads.is_empty():
		_say("Select recipients first.")
		return
	Tools.ask(self, "Rules: If...Then...Else", [{"id": "f", "label": "Field", "type": "option", "options": heads}, {"id": "o", "label": "Comparison", "type": "option", "options": ["is equal to", "is not equal to"]}, {"id": "v", "label": "Compare to", "type": "text"}, {"id": "t", "label": "Insert this text", "type": "text"}, {"id": "e", "label": "Otherwise insert", "type": "text"}], func(v: Dictionary): page.type_text("«IF %s %s \"%s\" THEN \"%s\" ELSE \"%s\"»" % [v["f"], "=" if int(v["o_i"]) == 0 else "<>", v["v"], v["t"], v["e"]]))


func _merge_text(t: String, rec: Dictionary) -> String:
	var rx := RegEx.new()
	rx.compile("«IF (\\S+) (=|<>) \"([^\"]*)\" THEN \"([^\"]*)\"(?: ELSE \"([^\"]*)\")?»")
	var out := t
	for m in rx.search_all(t):
		var val := String(rec.get(m.get_string(1), ""))
		var eq := val == m.get_string(3)
		var yes := eq if m.get_string(2) == "=" else not eq
		out = out.replace(m.get_string(0), m.get_string(4) if yes else m.get_string(5))
	for k in rec:
		out = out.replace("«%s»" % String(k), String(rec[k]))
	return out


func _merged_paras(rec: Dictionary) -> Array:
	var out: Array = []
	for p in doc.paras:
		var c: Dictionary = (p as Dictionary).duplicate(true)
		if Doc.is_text(c):
			for r in c["runs"]:
				r["t"] = _merge_text(String(r["t"]), rec)
		out.append(c)
	return out


func _c_finish_merge() -> void:
	if doc.recipients.is_empty():
		_say("Select recipients first.")
		return
	if _preview_on:
		_c_preview_merge()
	var out: Array = []
	var kind := String(doc.props.get("merge_kind", "letters"))
	for ri in doc.recipients.size():
		out.append_array(_merged_paras(doc.recipients[ri]))
		if ri < doc.recipients.size() - 1 and kind == "letters":
			out.append({"kind": "pbreak"})
	page.replace_doc_paras(out)
	_say("Merged %d records. Undo (Ctrl+Z) returns to the template." % doc.recipients.size())


func _show_preview() -> void:
	_preview_idx = clampi(_preview_idx, 0, doc.recipients.size() - 1)
	doc.paras = _merged_paras(doc.recipients[_preview_idx])
	page.read_only = true
	page.relayout()
	page.queue_redraw()
	_say("Preview: record %d of %d (Next / Previous Record, or Preview Results again to stop)." % [_preview_idx + 1, doc.recipients.size()])


func _c_preview_merge() -> void:
	if _preview_on:
		doc.paras = _preview_backup
		_preview_backup = []
		_preview_on = false
		page.read_only = false
		page.relayout()
		page.queue_redraw()
		_say("Preview off.")
		return
	if doc.recipients.is_empty():
		_say("Select recipients first.")
		return
	_preview_backup = doc.paras.duplicate(true)
	_preview_on = true
	_preview_idx = 0
	_show_preview()


func _c_preview_next() -> void:
	if _preview_on:
		_preview_idx = mini(_preview_idx + 1, doc.recipients.size() - 1)
		_show_preview()


func _c_preview_prev() -> void:
	if _preview_on:
		_preview_idx = maxi(_preview_idx - 1, 0)
		_show_preview()


func _c_find_recipient() -> void:
	if doc.recipients.is_empty():
		_say("Select recipients first.")
		return
	Tools.ask(self, "Find Recipient", [{"id": "q", "label": "Find", "type": "text"}], _do_find_recipient)


func _do_find_recipient(v: Dictionary) -> void:
	var q := String(v["q"]).to_lower()
	for i in doc.recipients.size():
		for k in (doc.recipients[i] as Dictionary):
			if String(doc.recipients[i][k]).to_lower().contains(q):
				if not _preview_on:
					_c_preview_merge()
				_preview_idx = i
				_show_preview()
				return
	_say("No recipient matches '%s'." % String(v["q"]))


func _c_merge_check() -> void:
	var heads := _heads()
	if heads.is_empty():
		_say("Select recipients first.")
		return
	var rx := RegEx.new()
	rx.compile("«([^»]+)»")
	var issues: Array = []
	var src := _preview_backup if _preview_on else doc.paras
	for p in src:
		if Doc.is_text(p):
			for m in rx.search_all(Doc.para_text(p)):
				var f := m.get_string(1)
				if not f.begins_with("IF ") and not heads.has(f):
					issues.append("Field «%s» is not a column in the recipient list" % f)
	for i in doc.recipients.size():
		for h in heads:
			if String(doc.recipients[i].get(h, "")) == "":
				issues.append("Record %d has no %s" % [i + 1, h])
	Tools.info(self, "Check for Errors", "No errors found." if issues.is_empty() else "\n".join(PackedStringArray(issues.slice(0, 40))), Vector2i(460, 0))


func _c_envelopes() -> void:
	Tools.ask(self, "Envelopes", [{"id": "to", "label": "Delivery address", "type": "multiline", "default": "Recipient name\n123 Street\nCity, ST 00000", "width": 300, "height": 80}, {"id": "from", "label": "Return address", "type": "multiline", "default": author + "\nYour street\nYour city", "width": 300, "height": 80}], _do_envelope)


func _do_envelope(v: Dictionary) -> void:
	var arr: Array = []
	var first := true
	for line in String(v["from"]).split("\n"):
		var p := Doc.new_para(line, "No Spacing", {"sz": 10.0})
		if first:
			p["pb"] = true
			first = false
		arr.append(p)
	var top := true
	for line2 in String(v["to"]).split("\n"):
		var q := Doc.new_para(line2, "No Spacing", {"sz": 13.0})
		q["il"] = 384.0
		if top:
			q["sb"] = 150.0
			top = false
		arr.append(q)
	arr.append(Doc.new_para(""))
	page.insert_paras_after(arr)
	_say("Envelope text inserted on its own page (it uses the document's page size).")


func _c_labels() -> void:
	Tools.ask(self, "Labels", [{"id": "t", "label": "Label text", "type": "multiline", "default": "Name\nStreet\nCity, ST 00000", "width": 300, "height": 80}, {"id": "r", "label": "Rows", "type": "number", "default": "10"}, {"id": "c", "label": "Columns", "type": "number", "default": "3"}], _do_labels)


func _do_labels(v: Dictionary) -> void:
	var rows := clampi(int(v["r"]), 1, 30)
	var cols := clampi(int(v["c"]), 1, 6)
	var text := String(v["t"]).replace("\n", " / ")
	var cells: Array = []
	for _r in rows:
		var row: Array = []
		for _c in cols:
			row.append(text)
		cells.append(row)
	page.insert_block({"kind": "table", "cells": cells, "hdr": false})


# ================================================================= macros
func _run(id: String, arg = null) -> void:
	if _recording and not id.begins_with("macro") and id != "macros":
		if arg == null:
			_recorded.append(id)
		elif arg is String or arg is float or arg is int:
			var base := id.split(":")[0]
			_recorded.append("%s:%s" % [base, str(arg)])
	super(id, arg)


func _c_macros() -> void:
	var names: Array = doc.macros.keys()
	var items: Array = ["Record a new macro...", "Stop recording"] if _recording else ["Record a new macro..."]
	items.append("Run a macro...")
	items.append("Edit / delete a macro...")
	Tools.pick_list(self, "Macros", items, func(_i: int, label: String): _macro_menu(label), "OK", Vector2i(360, 260))
	if names.is_empty():
		_say("No macros saved in this document yet.")


func _macro_menu(label: String) -> void:
	match label:
		"Record a new macro...":
			Tools.ask(self, "Record Macro", [{"id": "n", "label": "Name", "type": "text", "default": "Macro%d" % (doc.macros.size() + 1)}], func(v: Dictionary): _recorded = []; _recording = true; doc.props["_macro_name"] = String(v["n"]); _say("Recording... run commands, then Macros > Stop recording."))
		"Stop recording":
			_recording = false
			if not _recorded.is_empty():
				doc.macros[String(doc.props.get("_macro_name", "Macro"))] = _recorded.duplicate()
			_say("Saved macro with %d steps." % _recorded.size())
		"Run a macro...":
			_pick_macro(false)
		"Edit / delete a macro...":
			_pick_macro(true)


func _pick_macro(edit: bool) -> void:
	var names: Array = doc.macros.keys()
	if names.is_empty():
		_say("No macros saved in this document yet.")
		return
	Tools.pick_list(self, "Macros", names, _macro_picked.bind(names, edit), "Edit" if edit else "Run", Vector2i(360, 300))


func _macro_picked(i: int, _label: String, names: Array, edit: bool) -> void:
	if edit:
		_edit_macro(String(names[i]))
	else:
		_play_macro(String(names[i]))


func _play_macro(name: String) -> void:
	for step in doc.macros.get(name, []):
		var s := String(step)
		if s.begins_with("type:"):
			page.type_text(s.substr(5))
		else:
			_run(s)
	_say("Macro '%s' finished." % name)


func _edit_macro(name: String) -> void:
	var steps: Array = doc.macros.get(name, [])
	Tools.ask(self, "Macro '%s' (one command per line; type:text types text; empty deletes the macro)" % name, [{"id": "s", "label": "Steps", "type": "multiline", "default": "\n".join(PackedStringArray(steps)), "width": 420, "height": 200}], func(v: Dictionary): _save_macro(name, String(v["s"])), "Save", Vector2i(560, 0))


func _save_macro(name: String, text: String) -> void:
	var steps: Array = []
	for line in text.split("\n"):
		if line.strip_edges() != "":
			steps.append(line.strip_edges())
	if steps.is_empty():
		doc.macros.erase(name)
	else:
		doc.macros[name] = steps
	_touch()


# ================================================================= index, authorities, cross-references
func _c_index_mark() -> void:
	var sel := page.selected_text() if page.has_sel() else ""
	if sel == "":
		_say("Select the word or phrase to index first.")
		return
	Tools.ask(self, "Mark Index Entry", [{"id": "e", "label": "Main entry", "type": "text", "default": sel}], func(v: Dictionary): page.apply_char("ix", String(v["e"])))


func _marks(prefix_ta: bool) -> Dictionary:
	var out: Dictionary = {}
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if not Doc.is_text(p):
			continue
		for r in p["runs"]:
			var e := String(r.get("ix", ""))
			if e == "" or e.begins_with("TA|") != prefix_ta:
				continue
			var pgs: Array = out.get(e, [])
			var pn := page.page_of_para(i)
			if not pgs.has(pn):
				pgs.append(pn)
			out[e] = pgs
	return out


func _c_index() -> void:
	var m := _marks(false)
	if m.is_empty():
		_say("Mark entries first (Mark Entry).")
		return
	var keys: Array = m.keys()
	keys.sort_custom(func(a, b): return String(a).to_lower() < String(b).to_lower())
	var arr: Array = [Doc.new_para("Index", "Heading 1")]
	for k in keys:
		var pg: Array = m[k]
		pg.sort()
		arr.append(Doc.new_para("%s, %s" % [k, ", ".join(PackedStringArray(pg.map(func(x): return str(x))))], "No Spacing"))
	page.insert_paras_after(arr)


func _c_authorities() -> void:
	var sel := page.selected_text() if page.has_sel() else ""
	var m := _marks(true)
	Tools.ask(self, "Table of Authorities", [{"id": "n", "type": "note", "label": "Mark a citation (select it first, give a category), or leave 'Citation' empty to insert the table of %d marked authorities." % m.size()}, {"id": "c", "label": "Citation", "type": "text", "default": sel}, {"id": "k", "label": "Category", "type": "option", "options": ["Cases", "Statutes", "Other authorities"]}], _do_authorities)


func _do_authorities(v: Dictionary) -> void:
	var cit := String(v["c"]).strip_edges()
	if cit != "" and page.has_sel():
		page.apply_char("ix", "TA|%s|%s" % [["Cases", "Statutes", "Other authorities"][int(v["k_i"])], cit])
		return
	var m := _marks(true)
	if m.is_empty():
		_say("No authorities marked.")
		return
	var cats: Dictionary = {}
	for k in m:
		var parts := String(k).split("|")
		var arr2: Array = cats.get(parts[1], [])
		arr2.append("%s, %s" % [parts[2], ", ".join(PackedStringArray((m[k] as Array).map(func(x): return str(x))))])
		cats[parts[1]] = arr2
	var out: Array = [Doc.new_para("Table of Authorities", "Heading 1")]
	for c in cats:
		out.append(Doc.new_para(String(c), "Heading 3"))
		for line in cats[c]:
			out.append(Doc.new_para(String(line), "No Spacing"))
	page.insert_paras_after(out)


func _c_cross_reference() -> void:
	var labels: Array = []
	var kinds: Array = []
	for h in page.outline():
		labels.append("Heading: " + String(h["text"]))
		kinds.append(["p", int(h["p"]), String(h["text"])])
	for b in doc.bookmarks:
		labels.append("Bookmark: " + String(b))
		kinds.append(["p", int(doc.bookmarks[b]), String(b)])
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if String(p.get("st", "")) == "Caption":
			labels.append("Caption: " + Doc.para_text(p))
			kinds.append(["p", i, Doc.para_text(p)])
	if labels.is_empty():
		_say("Nothing to refer to yet: add headings, bookmarks or captions.")
		return
	Tools.pick_list(self, "Cross-reference to", labels, _do_xref.bind(kinds), "Insert", Vector2i(440, 380))


func _do_xref(i: int, _label: String, kinds: Array) -> void:
	var k: Array = kinds[i]
	Tools.ask(self, "Insert reference as", [{"id": "w", "label": "Show", "type": "option", "options": ["Text", "Page number"]}], func(v: Dictionary): page.type_text(String(k[2]) if int(v["w_i"]) == 0 else "page %d" % page.page_of_para(int(k[1]))))


# ================================================================= Developer controls
func _c_rich_control() -> void:
	page.pending["h"] = "e8f0fe"
	page.type_text("[Click to enter text]")


func _c_date_control() -> void:
	page.type_text(Time.get_date_string_from_system())


func _c_list_control() -> void:
	Tools.ask(self, "Drop-Down List", [{"id": "i", "label": "Items, one per line", "type": "multiline", "default": "Choice 1\nChoice 2\nChoice 3", "width": 260, "height": 90}], _do_list_control)


func _do_list_control(v: Dictionary) -> void:
	var items: Array = []
	for line in String(v["i"]).split("\n"):
		if line.strip_edges() != "":
			items.append(line.strip_edges())
	if items.is_empty():
		return
	Tools.pick_list(self, "Choose an item", items, func(_i: int, label: String): page.type_text(label), "Insert", Vector2i(320, 300))


func _c_design_mode() -> void:
	page.hl_fields = not page.hl_fields
	page.queue_redraw()
	_say("Design mode: merge fields and controls are highlighted." if page.hl_fields else "Design mode off.")


# ================================================================= view extras
func _c_hide_white() -> void:
	page.hide_white = not page.hide_white
	page.relayout()
	page.queue_redraw()
	_say("White space hidden: pages sit close together, headers and footers are not shown." if page.hide_white else "White space shown.")


func _c_interface_theme() -> void:
	Tools.ask(self, "Interface Theme", [{"id": "t", "label": "Background around the page", "type": "option", "options": ["Editor default", "Dark gray", "Black", "White", "Colorful (blue)"]}], func(v: Dictionary): page.backdrop = [Color(0, 0, 0, 0), Color("3a3a3e"), Color("101012"), Color("f3f3f3"), Color("2b579a")][int(v["t_i"])]; page.queue_redraw())


func _c_set_default() -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("daz", "default_font", doc.font)
	c.set_value("daz", "default_styles", doc.style_over)
	c.set_value("daz", "default_setup", doc.setup)
	c.set_value("daz", "default_color", doc.page_color)
	c.save(CFG)
	_say("Saved as the default for new blank documents.")


func _apply_defaults(d: Doc) -> void:
	var c := ConfigFile.new()
	if c.load(CFG) != OK or not c.has_section_key("daz", "default_font"):
		return
	d.font = String(c.get_value("daz", "default_font", "Calibri"))
	d.style_over = (c.get_value("daz", "default_styles", {}) as Dictionary).duplicate(true)
	var su: Dictionary = c.get_value("daz", "default_setup", {})
	for k in su:
		d.setup[k] = su[k]
	d.page_color = String(c.get_value("daz", "default_color", "ffffff"))


func _do_new(template: String) -> void:
	var d := _template(template)
	if template == "blank":
		_apply_defaults(d)
	d.props["author"] = author
	_load_doc(d)


func _c_split_window() -> void:
	if _split_scroll != null:
		_split_scroll.queue_free()
		_split_scroll = null
		_split_page = null
		_say("Split removed.")
		return
	_split_scroll = ScrollContainer.new()
	_split_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rulers_box.add_child(_split_scroll)
	_split_page = Page.new()
	_split_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split_scroll.add_child(_split_page)
	_split_page.zoom = page.zoom
	_split_page.set_doc(doc)
	_split_page.changed.connect(_split_edited)
	page.changed.connect(_split_sync)
	_say("Window split: both views show the same document.")


func _load_doc(d: Doc, new_path: String = "") -> void:
	if _split_scroll != null:
		_c_split_window()
	_preview_on = false
	_preview_backup = []
	super(d, new_path)


func _split_sync() -> void:
	if _split_page != null and is_instance_valid(_split_page):
		_split_page.relayout()
		_split_page.queue_redraw()


func _split_edited() -> void:
	page.relayout()
	page.queue_redraw()
	_on_changed()


func _c_new_window() -> void:
	var w := Window.new()
	w.title = "DazCraft"
	w.wrap_controls = false
	w.close_requested.connect(_close_window.bind(w))
	var ed = get_script().new()
	w.add_child(ed)
	ed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(w)
	ed._register()
	w.popup_centered(Vector2i(1100, 760))
	_windows.append(w)


func _close_window(w: Window) -> void:
	_windows.erase(w)
	w.queue_free()


func _c_arrange_all() -> void:
	var live: Array = []
	for w in _windows:
		if is_instance_valid(w):
			live.append(w)
	if live.is_empty():
		_say("No extra windows are open.")
		return
	var screen := DisplayServer.screen_get_size()
	var wd := int(screen.x / float(live.size()))
	for i in live.size():
		(live[i] as Window).position = Vector2i(i * wd, 40)
		(live[i] as Window).size = Vector2i(wd, screen.y - 120)
	_say("Windows arranged side by side.")


func _c_hyphenation() -> void:
	var on := not bool(doc.setup.get("hyph", false))
	doc.setup["hyph"] = on
	_touch()
	_say("Automatic hyphenation on (simple rules for English)." if on else "Hyphenation off.")


func _c_page_side() -> void:
	page.side = true
	page.relayout()
	page.queue_redraw()
	_say("Side to side: pages in a row, scroll sideways.")


func _c_page_vertical() -> void:
	page.side = false
	page.relayout()
	page.queue_redraw()
	_say("Vertical page movement.")
