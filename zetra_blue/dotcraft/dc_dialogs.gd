@tool
extends "res://addons/zetra_blue/dotcraft/dc_core.gd"
## DotCraft dialogs and pop-ups: command palette, find / replace, go to, names, conditional formatting, data
## validation, what-if, forecast, data analysis, protection, page setup, macros, agent control, journal, filter
## drop-down, context menu, charts and the File backstage. Original code.


## A plain window with a VBox body. Freed when closed.
func _dlg(title: String, size: Vector2i, ok_text: String = "Close") -> AcceptDialog:
	var d := AcceptDialog.new()
	d.title = title
	d.ok_button_text = ok_text
	var box := VBoxContainer.new()
	box.name = "Body"
	box.add_theme_constant_override("separation", 6)
	d.add_child(box)
	Tools._free_on_close(d)
	add_child(d)
	d.set_meta("size", size)
	return d


func _show_dlg(d: Window) -> void:
	d.popup_centered(d.get_meta("size", Vector2i(520, 400)))


func _body(d: Node) -> VBoxContainer:
	return d.get_node("Body") as VBoxContainer


func _go_cell(si: int, c: int, r: int) -> void:
	if si != _book.active and si >= 0 and si < _book.sheets.size():
		_switch_sheet(si)
	_grid.select(Vector2i(c, r))
	_grid.ensure_visible(c, r)


func _cell_arg(text: String) -> Vector2i:
	var rect := _parse_sel(text)
	if rect.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(rect[0]), int(rect[1]))


# --- Command palette -------------------------------------------------------------------------

func _open_palette() -> void:
	var items: Array = []
	for e in _palette:
		items.append(String(e[0]))
	items.sort()
	Tools.pick_list(self, "Command Palette", items, func(_i: int, label: String):
		for e in _palette:
			if String(e[0]) == label:
				(e[1] as Callable).call()
				return, "Run", Vector2i(520, 460))


# --- Insert function -------------------------------------------------------------------------

func _insert_function_dialog() -> void:
	var items: Array = []
	for cat in Model.FUNCTIONS.keys():
		for fn in Model.FUNCTIONS[cat]:
			items.append(["%s  (%s)" % [fn, cat], "%s(...) in %s. Select it, press Insert and finish the arguments in the formula bar." % [fn, cat]])
	items.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	Tools.pick_list(self, "Insert Function", items, func(_i: int, label: String):
		_insert_fn(label.split(" ")[0]), "Insert", Vector2i(500, 460))


func _insert_fn(fn: String) -> void:
	if _grid.is_editing():
		_grid.set_edit_text(_grid.edit_text() + fn + "(")
	else:
		_grid.begin_edit("=" + fn + "(", true)


func _function_items(cat: String) -> Array:
	var out: Array = []
	for fn in Model.FUNCTIONS.get(cat, []):
		var f: String = String(fn)
		out.append([f, func(): _insert_fn(f)])
	return out


# --- Find, replace, go to --------------------------------------------------------------------

func _find_dialog(replace_mode: bool) -> void:
	Tools.ask(self, "Find and Replace", [
		{"id": "find", "label": "Find what", "type": "text"},
		{"id": "with", "label": "Replace with", "type": "text"},
		{"id": "action", "label": "Action", "type": "option", "options": ["Find next", "Find all", "Replace all"], "default": "Replace all" if replace_mode else "Find next"},
		{"id": "case", "label": "Match case", "type": "check"},
		{"id": "whole", "label": "Match entire cell contents", "type": "check"},
		{"id": "formulas", "label": "Look in formulas", "type": "check"},
		{"id": "all", "label": "All sheets", "type": "check"},
	], func(v: Dictionary): _find_run(v), "Go", Vector2i(440, 0))


func _find_run(v: Dictionary) -> void:
	var text := String(v["find"])
	if text == "":
		return
	var hits: Array = An.find_all(_book, text, bool(v["case"]), bool(v["whole"]), bool(v["formulas"]), bool(v["all"]))
	match String(v["action"]):
		"Replace all":
			_push_undo()
			var n: int = An.replace_all(_book, text, String(v["with"]), bool(v["case"]), bool(v["whole"]), bool(v["all"]))
			_on_grid_changed()
			_set_status("Replaced in %d cell%s." % [n, "" if n == 1 else "s"])
		"Find all":
			var rows: Array = []
			for h in hits:
				rows.append([String(_book.sheets[int(h[0])]["name"]), Model.key(int(h[1]), int(h[2])), _book.raw_at(int(h[0]), int(h[1]), int(h[2]))])
			Tools.table(self, "Find All: %d found" % hits.size(), ["Sheet", "Cell", "Contents"], rows, func(i: int):
				_go_cell(int(hits[i][0]), int(hits[i][1]), int(hits[i][2])))
		_:
			if hits.is_empty():
				_set_status("Nothing found.")
				return
			# next hit after the active cell
			var pick: Array = hits[0]
			for h in hits:
				if int(h[0]) == _book.active and (int(h[2]) > _grid.anchor.y or (int(h[2]) == _grid.anchor.y and int(h[1]) > _grid.anchor.x)):
					pick = h
					break
			_go_cell(int(pick[0]), int(pick[1]), int(pick[2]))
			_set_status("%d match%s." % [hits.size(), "" if hits.size() == 1 else "es"])


func _goto_dialog() -> void:
	var specials := ["(none)", "Formulas", "Constants", "Blanks", "Notes", "Comments", "Data validation", "Conditional formats", "Errors"]
	Tools.ask(self, "Go To", [
		{"id": "ref", "label": "Reference or name", "type": "text", "hint": "B7, A1:C5 or a defined name"},
		{"id": "special", "label": "Go To Special", "type": "option", "options": specials},
	], func(v: Dictionary):
		if String(v["special"]) != "(none)":
			_go_special(String(v["special"]))
			return
		_on_name_submitted(String(v["ref"])), "Go", Vector2i(420, 0))


func _go_special(label: String) -> void:
	var kind: String = {"Formulas": "formulas", "Constants": "constants", "Blanks": "blanks", "Notes": "notes", "Comments": "comments", "Data validation": "validation", "Conditional formats": "formats", "Errors": "errors"}.get(label, "")
	if kind == "":
		return
	var cells: Array = An.go_to_special(_book, kind, _grid.sel_rect())
	if cells.is_empty():
		_set_status("No %s cells found." % label.to_lower())
		return
	var rows: Array = []
	for p in cells:
		rows.append([Model.key((p as Vector2i).x, (p as Vector2i).y), _book.display((p as Vector2i).x, (p as Vector2i).y)])
	_go_cell(_book.active, (cells[0] as Vector2i).x, (cells[0] as Vector2i).y)
	Tools.table(self, "%s: %d cell%s" % [label, cells.size(), "" if cells.size() == 1 else "s"], ["Cell", "Value"], rows, func(i: int):
		_go_cell(_book.active, (cells[i] as Vector2i).x, (cells[i] as Vector2i).y), Vector2i(380, 360))


# --- Sheets ----------------------------------------------------------------------------------

func _rename_sheet_dialog() -> void:
	Tools.ask(self, "Rename Sheet", [{"id": "n", "label": "Name", "type": "text", "default": String(_book.sheet()["name"])}], func(v: Dictionary):
		_do("sheet rename \"%s\"" % String(v["n"]).replace("\"", "")), "Rename", Vector2i(360, 0))


func _tab_color_dialog() -> void:
	Tools.ask(self, "Tab Color", [{"id": "c", "label": "Colour", "type": "color", "default": String(_book.sheet().get("color", "#ff5a5a"))}, {"id": "none", "label": "No colour", "type": "check"}], func(v: Dictionary):
		_push_undo()
		if bool(v["none"]):
			_book.sheet().erase("color")
		else:
			_book.sheet()["color"] = String(v["c"])
		_dirty = true
		_rebuild_sheet_tabs(), "OK", Vector2i(320, 0))


# --- Names -----------------------------------------------------------------------------------

func _define_name_dialog(prefill: String = "") -> void:
	Tools.ask(self, "New Name", [
		{"id": "n", "label": "Name", "type": "text", "default": prefill},
		{"id": "ref", "label": "Refers to", "type": "text", "default": _quote_sheet(String(_book.sheet()["name"])) + "!" + Ops.ref_text(_grid.sel_rect()).replace(":", ":")},
	], func(v: Dictionary):
		_push_undo()
		if not _book.define_name(String(v["n"]), String(v["ref"])):
			Tools.info(self, "Name", "'%s' isn't a valid name. Use letters, digits and underscores, don't start with a digit, and don't look like a cell address." % v["n"])
			return
		_on_grid_changed(), "Add", Vector2i(440, 0))


func _name_manager() -> void:
	var d := _dlg("Name Manager", Vector2i(560, 380))
	var body := _body(d)
	var tree := Tree.new()
	tree.columns = 2
	tree.column_titles_visible = true
	tree.hide_root = true
	tree.set_column_title(0, "Name")
	tree.set_column_title(1, "Refers to")
	tree.custom_minimum_size = Vector2(520, 240)
	body.add_child(tree)
	var fill := func():
		tree.clear()
		var root := tree.create_item()
		for k in (_book.names as Dictionary).keys():
			var it := tree.create_item(root)
			it.set_text(0, String(k))
			it.set_text(1, String(_book.names[k]))
	fill.call()
	var row := HBoxContainer.new()
	body.add_child(row)
	var b_new := Button.new()
	b_new.text = "New…"
	b_new.pressed.connect(func():
		_define_name_dialog()
		d.hide()
		d.queue_free())
	row.add_child(b_new)
	var b_del := Button.new()
	b_del.text = "Delete"
	b_del.pressed.connect(func():
		var s := tree.get_selected()
		if s != null:
			_push_undo()
			_book.names.erase(s.get_text(0))
			_on_grid_changed()
			fill.call())
	row.add_child(b_del)
	var b_go := Button.new()
	b_go.text = "Go to"
	b_go.pressed.connect(func():
		var s := tree.get_selected()
		if s != null:
			_on_name_submitted(s.get_text(0)))
	row.add_child(b_go)
	_show_dlg(d)


func _use_in_formula_items() -> Array:
	var out: Array = []
	for k in (_book.names as Dictionary).keys():
		var nm: String = String(k)
		out.append([nm, func():
			if _grid.is_editing():
				_grid.set_edit_text(_grid.edit_text() + nm)
			else:
				_grid.begin_edit("=" + nm, true)])
	if out.is_empty():
		out.append(["(no names defined)", func(): pass])
	return out


func _create_from_selection() -> void:
	Tools.ask(self, "Create Names from Selection", [
		{"id": "top", "label": "Top row", "type": "check", "default": true},
		{"id": "left", "label": "Left column", "type": "check"},
		{"id": "note", "label": "Each name refers to the cells under the heading (or right of it).", "type": "note"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		_push_undo()
		var n := 0
		if bool(v["top"]):
			for c in range(int(r[0]), int(r[2]) + 1):
				var nm := String(_book.display(c, int(r[1]))).strip_edges().replace(" ", "_")
				if nm != "" and int(r[3]) > int(r[1]) and _book.define_name(nm, "%s!%s:%s" % [_quote_sheet(String(_book.sheet()["name"])), Model.key(c, int(r[1]) + 1), Model.key(c, int(r[3]))]):
					n += 1
		if bool(v["left"]):
			for rr in range(int(r[1]), int(r[3]) + 1):
				var nm2 := String(_book.display(int(r[0]), rr)).strip_edges().replace(" ", "_")
				if nm2 != "" and int(r[2]) > int(r[0]) and _book.define_name(nm2, "%s!%s:%s" % [_quote_sheet(String(_book.sheet()["name"])), Model.key(int(r[0]) + 1, rr), Model.key(int(r[2]), rr)]):
					n += 1
		_on_grid_changed()
		_set_status("Created %d name%s." % [n, "" if n == 1 else "s"]), "Create", Vector2i(420, 0))


# --- Conditional formatting -------------------------------------------------------------------

const CF_KINDS := ["Greater than", "Less than", "Equal to", "Between", "Text contains", "Duplicate values", "Unique values", "Top N items", "Bottom N items", "Above average", "Below average", "Color scale", "Data bars", "Icon set", "Custom formula"]


func _cf_dialog(kind: String = "") -> void:
	Tools.ask(self, "Conditional Formatting", [
		{"id": "kind", "label": "Rule", "type": "option", "options": CF_KINDS, "default": kind if kind != "" else CF_KINDS[0]},
		{"id": "a", "label": "Value / text / N / formula", "type": "text"},
		{"id": "b", "label": "Second value (Between)", "type": "text"},
		{"id": "fill", "label": "Fill", "type": "color", "default": "#ffc7ce"},
		{"id": "fg", "label": "Font colour", "type": "color", "default": "#9c0006"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		var rule := {"rng": r.duplicate()}
		var a := String(v["a"])
		match String(v["kind"]):
			"Greater than": rule.merge({"type": "cell", "op": "gt", "a": a})
			"Less than": rule.merge({"type": "cell", "op": "lt", "a": a})
			"Equal to": rule.merge({"type": "cell", "op": "eq", "a": a})
			"Between": rule.merge({"type": "cell", "op": "between", "a": a, "b": String(v["b"])})
			"Text contains": rule.merge({"type": "text", "op": "contains", "a": a})
			"Duplicate values": rule["type"] = "dup"
			"Unique values": rule["type"] = "unique"
			"Top N items": rule.merge({"type": "top", "n": int(a) if a.is_valid_int() else 10})
			"Bottom N items": rule.merge({"type": "bottom", "n": int(a) if a.is_valid_int() else 10})
			"Above average": rule.merge({"type": "avg", "op": "above"})
			"Below average": rule.merge({"type": "avg", "op": "below"})
			"Color scale": rule.merge({"type": "scale", "c1": "#f8696b", "c2": "#63be7b", "c3": "#ffeb84"})
			"Data bars": rule.merge({"type": "bar", "color": "#638ec6"})
			"Icon set": rule["type"] = "icons"
			"Custom formula": rule.merge({"type": "formula", "expr": a})
		if not ["scale", "bar", "icons"].has(String(rule["type"])):
			rule["fill"] = String(v["fill"])
			rule["fg"] = String(v["fg"])
		_push_undo()
		(_book.extra("cf", []) as Array).append(rule)
		_on_grid_changed()
		_set_status("Rule added to %s." % Ops.ref_text(r)), "Add rule", Vector2i(460, 0))


func _cf_manage() -> void:
	var d := _dlg("Manage Rules (this sheet)", Vector2i(560, 360))
	var body := _body(d)
	var tree := Tree.new()
	tree.columns = 2
	tree.column_titles_visible = true
	tree.hide_root = true
	tree.set_column_title(0, "Rule")
	tree.set_column_title(1, "Applies to")
	tree.custom_minimum_size = Vector2(520, 240)
	body.add_child(tree)
	var fill := func():
		tree.clear()
		var root := tree.create_item()
		var list: Array = _book.extra("cf", [])
		for i in list.size():
			var it := tree.create_item(root)
			var rule: Dictionary = list[i]
			it.set_text(0, "%s %s %s" % [String(rule.get("type", "")), String(rule.get("op", "")), String(rule.get("a", rule.get("expr", "")))])
			it.set_text(1, Ops.ref_text(rule["rng"]))
			it.set_metadata(0, i)
	fill.call()
	var row := HBoxContainer.new()
	body.add_child(row)
	var b_del := Button.new()
	b_del.text = "Delete rule"
	b_del.pressed.connect(func():
		var s := tree.get_selected()
		if s != null:
			_push_undo()
			(_book.extra("cf", []) as Array).remove_at(int(s.get_metadata(0)))
			_on_grid_changed()
			fill.call())
	row.add_child(b_del)
	var b_all := Button.new()
	b_all.text = "Delete all"
	b_all.pressed.connect(func():
		_push_undo()
		(_book.extra("cf", []) as Array).clear()
		_on_grid_changed()
		fill.call())
	row.add_child(b_all)
	_show_dlg(d)


func _cf_clear(whole_sheet: bool) -> void:
	_push_undo()
	var list: Array = _book.extra("cf", [])
	var r: Array = _grid.sel_rect()
	for k in range(list.size() - 1, -1, -1):
		if whole_sheet or Ops.intersects(list[k]["rng"], r):
			list.remove_at(k)
	_on_grid_changed()


# --- Data validation --------------------------------------------------------------------------

func _validation_dialog() -> void:
	var cur: Dictionary = Ops.dv_for(_book, _grid.anchor.x, _grid.anchor.y)
	Tools.ask(self, "Data Validation", [
		{"id": "type", "label": "Allow", "type": "option", "options": ["Any value", "Whole number", "Decimal", "List", "Date", "Text length"], "default": {"list": "List", "whole": "Whole number", "decimal": "Decimal", "date": "Date", "length": "Text length"}.get(String(cur.get("type", "")), "Any value")},
		{"id": "a", "label": "Minimum / list (a,b,c or =A1:A5)", "type": "text", "default": String(cur.get("list", cur.get("a", "")))},
		{"id": "b", "label": "Maximum", "type": "text", "default": String(cur.get("b", ""))},
		{"id": "blank", "label": "Ignore blank", "type": "check", "default": bool(cur.get("blank", true))},
		{"id": "msg", "label": "Error message", "type": "text", "default": String(cur.get("msg", ""))},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		_push_undo()
		var dv: Array = _book.extra("dv", [])
		for k in range(dv.size() - 1, -1, -1):
			if Ops.intersects(dv[k]["rng"], r):
				dv.remove_at(k)
		var t: String = {"Whole number": "whole", "Decimal": "decimal", "List": "list", "Date": "date", "Text length": "length"}.get(String(v["type"]), "")
		if t != "":
			var rule := {"rng": r.duplicate(), "type": t, "blank": bool(v["blank"])}
			if String(v["msg"]) != "":
				rule["msg"] = String(v["msg"])
			if t == "list":
				rule["list"] = String(v["a"])
			else:
				rule.merge({"op": "between", "a": String(v["a"]), "b": String(v["b"])})
			dv.append(rule)
		_on_grid_changed(), "OK", Vector2i(460, 0))


func _circle_invalid(on: bool) -> void:
	if on:
		_grid.circles = Ops.dv_invalid(_book)
		_set_status("%d invalid cell%s circled." % [_grid.circles.size(), "" if _grid.circles.size() == 1 else "s"])
	else:
		_grid.circles = []
	_grid.queue_redraw()


# --- What-if, forecast, text to columns, subtotal --------------------------------------------

func _goal_seek_dialog() -> void:
	Tools.ask(self, "Goal Seek", [
		{"id": "set", "label": "Set cell (a formula)", "type": "text", "default": Model.key(_grid.anchor.x, _grid.anchor.y)},
		{"id": "to", "label": "To value", "type": "number", "default": "0"},
		{"id": "by", "label": "By changing cell", "type": "text"},
	], func(v: Dictionary):
		var tgt := _cell_arg(String(v["set"]))
		var chg := _cell_arg(String(v["by"]))
		if tgt.x < 0 or chg.x < 0:
			Tools.info(self, "Goal Seek", "Enter two cell addresses such as B5 and B2.")
			return
		_push_undo()
		var res: Dictionary = An.goal_seek(_book, tgt.x, tgt.y, float(v["to"]), chg.x, chg.y)
		_on_grid_changed()
		if bool(res.get("ok", false)):
			_set_status("Goal Seek found a solution: %s = %s." % [String(v["by"]).to_upper(), Model.format_number(float(res["value"]), "general")])
		else:
			Tools.info(self, "Goal Seek", "No solution found. The changing cell may not affect the target, or the target can't reach that value."), "Solve", Vector2i(420, 0))


func _forecast_dialog() -> void:
	Tools.ask(self, "Forecast Sheet", [
		{"id": "n", "label": "Periods to forecast", "type": "number", "default": "5"},
		{"id": "note", "label": "Select two columns first: x values (dates or numbers) on the left and the history on the right, with or without a header row. The forecast, with 95% bounds, goes to the right.", "type": "note"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		if int(r[2]) - int(r[0]) < 1:
			Tools.info(self, "Forecast Sheet", "Select two columns: x values and history.")
			return
		var xs: Array = []
		var ys: Array = []
		var first := int(r[1])
		if not _book.is_number_cell(int(r[0]), first) or not _book.is_number_cell(int(r[2]), first):
			first += 1
		for rr in range(first, int(r[3]) + 1):
			var xv: Variant = _book.value(int(r[0]), rr)
			var yv: Variant = _book.value(int(r[2]), rr)
			if typeof(xv) == TYPE_FLOAT and typeof(yv) == TYPE_FLOAT:
				xs.append(float(xv))
				ys.append(float(yv))
		if xs.size() < 3:
			Tools.info(self, "Forecast Sheet", "Need at least three numeric rows.")
			return
		var step: float = (float(xs[xs.size() - 1]) - float(xs[0])) / float(xs.size() - 1)
		var fut: Array = []
		for i in int(v["n"]):
			fut.append(float(xs[xs.size() - 1]) + step * float(i + 1))
		var res: Dictionary = An.forecast(xs, ys, fut)
		if res.is_empty():
			Tools.info(self, "Forecast Sheet", "Could not fit a trend to this data.")
			return
		_push_undo()
		var out_c := int(r[2]) + 2
		var out_r := int(r[1])
		for i in 4:
			_book.set_raw(out_c + i, out_r, ["x", "Forecast", "Lower 95%", "Upper 95%"][i])
			_book.set_style(out_c + i, out_r, "b", true)
		var k := 1
		for p in res["points"]:
			for i in 4:
				_book.set_raw(out_c + i, out_r + k, F.gen(float(p[i])))
				_book.set_style(out_c + i, out_r + k, "fmt", "number")
			k += 1
		_book.invalidate()
		_on_grid_changed()
		_set_status("Forecast written at %s. Slope %s, R² %.3f." % [Model.key(out_c, out_r), String.num(float(res["slope"]), 4).trim_suffix(".0"), float(res["r2"])]), "Forecast", Vector2i(460, 0))


func _text_to_columns_dialog() -> void:
	Tools.ask(self, "Convert Text to Columns", [
		{"id": "d", "label": "Delimiter", "type": "option", "options": ["Comma", "Tab", "Semicolon", "Space", "Other"]},
		{"id": "o", "label": "Other delimiter", "type": "text"},
		{"id": "m", "label": "Treat consecutive delimiters as one", "type": "check"},
	], func(v: Dictionary):
		var d: String = {"Comma": ",", "Tab": "\t", "Semicolon": ";", "Space": " ", "Other": String(v["o"])}.get(String(v["d"]), ",")
		if d == "":
			return
		var r: Array = _grid.sel_rect()
		_push_undo()
		var w: int = An.text_to_columns(_book, int(r[0]), int(r[1]), mini(int(r[3]), maxi(0, _book.used_size().y - 1)), d, bool(v["m"]))
		_on_grid_changed()
		_set_status("Split into up to %d columns." % w), "Split", Vector2i(400, 0))


func _subtotal_dialog() -> void:
	Tools.ask(self, "Subtotal", [
		{"id": "g", "label": "At each change in column", "type": "text", "default": Model.col_name(_grid.anchor.x)},
		{"id": "fn", "label": "Use function", "type": "option", "options": ["SUM", "COUNT", "AVERAGE", "MAX", "MIN"]},
		{"id": "cols", "label": "Add subtotal to columns", "type": "text", "default": Model.col_name(_grid.anchor.x + 1), "hint": "B,C"},
		{"id": "note", "label": "The selected range must be sorted by the group column and begin with a header row.", "type": "note"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		if int(r[1]) == int(r[3]):
			r = _current_region()
		var gc: int = F.parse_ref(String(v["g"]).to_upper() + "1").x
		var cols: Array = []
		for t in String(v["cols"]).split(","):
			var ci: int = F.parse_ref(t.strip_edges().to_upper() + "1").x
			if ci >= 0:
				cols.append(ci)
		if gc < 0 or cols.is_empty():
			Tools.info(self, "Subtotal", "Enter valid column letters.")
			return
		_push_undo()
		var n: int = An.subtotal(_book, r, gc, String(v["fn"]), cols)
		_on_grid_changed()
		_set_status("Inserted %d subtotal rows." % n), "OK", Vector2i(440, 0))


func _sort_dialog() -> void:
	Tools.ask(self, "Sort", [
		{"id": "col", "label": "Sort by column", "type": "text", "default": Model.col_name(_grid.anchor.x)},
		{"id": "ord", "label": "Order", "type": "option", "options": ["A to Z / smallest first", "Z to A / largest first"]},
	], func(v: Dictionary):
		var ci: int = F.parse_ref(String(v["col"]).to_upper() + "1").x
		_set_status(_sort(int(v["ord_i"]) == 0, ci)), "Sort", Vector2i(380, 0))


func _series_dialog() -> void:
	Tools.ask(self, "Series", [
		{"id": "start", "label": "Start value", "type": "number", "default": "1"},
		{"id": "step", "label": "Step value", "type": "number", "default": "1"},
		{"id": "kind", "label": "Type", "type": "option", "options": ["Linear", "Growth"]},
		{"id": "dir", "label": "Series in", "type": "option", "options": ["Rows", "Columns"], "default": "Columns"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		_push_undo()
		var x := float(v["start"])
		var cols := String(v["dir"]) == "Columns"
		var n := (int(r[3]) - int(r[1]) + 1) if cols else (int(r[2]) - int(r[0]) + 1)
		for i in n:
			var c := int(r[0]) + (0 if cols else i)
			var rr := int(r[1]) + (i if cols else 0)
			_book.set_raw(c, rr, F.gen(x))
			x = x * float(v["step"]) if String(v["kind"]) == "Growth" else x + float(v["step"])
		_on_grid_changed(), "Fill", Vector2i(380, 0))


# --- Data analysis ----------------------------------------------------------------------------

func _analysis_dialog() -> void:
	Tools.ask(self, "Data Analysis", [
		{"id": "tool", "label": "Analysis tool", "type": "option", "options": ["Descriptive Statistics", "Correlation", "Moving Average", "Regression"]},
		{"id": "n", "label": "Moving average interval", "type": "number", "default": "3"},
		{"id": "note", "label": "Runs on the selected columns (numbers only). Results go to a new sheet called Analysis.", "type": "note"},
	], func(v: Dictionary):
		var r: Array = _grid.sel_rect()
		if r[0] == r[2] and r[1] == r[3]:
			r = _current_region()
		var rows: Array = []
		match String(v["tool"]):
			"Descriptive Statistics":
				rows = An.descriptive(_book, r)
			"Correlation":
				rows = An.correlation_matrix(_book, r)
			"Moving Average":
				var n := maxi(2, int(v["n"]))
				rows = [["Row", "Value", "Moving avg (%d)" % n]]
				var nums: Array = An.column_numbers(_book, int(r[0]), int(r[1]), int(r[3]))
				for i in nums.size():
					var avg: Variant = ""
					if i >= n - 1:
						var s := 0.0
						for j in range(i - n + 1, i + 1):
							s += float(nums[j])
						avg = F.gen(s / float(n))
					rows.append([str(i + 1), F.gen(float(nums[i])), avg])
			"Regression":
				if int(r[2]) - int(r[0]) < 1:
					Tools.info(self, "Regression", "Select two columns: X on the left, Y on the right.")
					return
				var xs: Array = []
				var ys: Array = []
				for rr in range(int(r[1]), int(r[3]) + 1):
					var xv: Variant = _book.value(int(r[0]), rr)
					var yv: Variant = _book.value(int(r[2]), rr)
					if typeof(xv) == TYPE_FLOAT and typeof(yv) == TYPE_FLOAT:
						xs.append(float(xv))
						ys.append(float(yv))
				var res: Dictionary = An.forecast(xs, ys, [])
				if res.is_empty():
					Tools.info(self, "Regression", "Could not fit a line to this data.")
					return
				rows = [["Statistic", "Value"], ["Observations", str(xs.size())], ["Slope", F.gen(float(res["slope"]))], ["Intercept", F.gen(float(res["intercept"]))], ["R squared", F.gen(float(res["r2"]))], ["Standard error", F.gen(float(res["se"]))]]
		if rows.is_empty():
			return
		_push_undo()
		var idx: int = _book.find_sheet("Analysis")
		if idx < 0:
			_book.sheets.append(Model.new_sheet("Analysis"))
			idx = _book.sheets.size() - 1
		_book.active = idx
		for k in range(rows.size()):
			for j in range((rows[k] as Array).size()):
				_book.set_raw(j, k, String(rows[k][j]))
				if k == 0:
					_book.set_style(j, k, "b", true)
		_book.invalidate()
		_dirty = true
		_refresh_all(), "Analyze", Vector2i(480, 0))


# --- Auditing --------------------------------------------------------------------------------

func _error_check() -> void:
	var errs: Array = An.error_cells(_book)
	if errs.is_empty():
		Tools.info(self, "Error Checking", "No errors found in this workbook.")
		return
	var rows: Array = []
	for e in errs:
		rows.append([String(_book.sheets[int(e["sheet"])]["name"]), Model.key(int(e["c"]), int(e["r"])), String(e["err"]), String(e["formula"])])
	Tools.table(self, "Error Checking: %d" % errs.size(), ["Sheet", "Cell", "Error", "Formula"], rows, func(i: int):
		_go_cell(int(errs[i]["sheet"]), int(errs[i]["c"]), int(errs[i]["r"])), Vector2i(620, 360), "Double-click a row to jump to the cell.")


func _evaluate_formula() -> void:
	var a: Vector2i = _grid.anchor
	var steps: Array = An.evaluate_steps(_book, a.x, a.y)
	if steps.size() <= 1 and not _book.raw(a.x, a.y).begins_with("="):
		Tools.info(self, "Evaluate Formula", "The active cell has no formula.")
		return
	var lines := PackedStringArray()
	for i in steps.size():
		lines.append("%d.  %s" % [i + 1, String(steps[i])])
	Tools.info(self, "Evaluate Formula: " + Model.key(a.x, a.y), "\n".join(lines), Vector2i(560, 0))


func _trace(kind: String) -> void:
	var a: Vector2i = _grid.anchor
	var cells: Array = Ops.precedents(_book, a.x, a.y) if kind == "pre" else Ops.dependents(_book, a.x, a.y)
	for p in cells:
		var pv: Vector2i = p as Vector2i
		_grid.traces.append([pv, a] if kind == "pre" else [a, pv])
	_grid.queue_redraw()
	_set_status("%d %s found." % [cells.size(), "precedent cells" if kind == "pre" else "dependent cells"])


func _watch_window() -> void:
	if _watch_dialog != null and is_instance_valid(_watch_dialog):
		_watch_dialog.popup_centered()
		return
	var d := AcceptDialog.new()
	d.title = "Watch Window"
	d.ok_button_text = "Close"
	d.exclusive = false
	var box := VBoxContainer.new()
	d.add_child(box)
	_watch_tree = Tree.new()
	_watch_tree.columns = 4
	_watch_tree.column_titles_visible = true
	_watch_tree.hide_root = true
	for i in 4:
		_watch_tree.set_column_title(i, ["Sheet", "Cell", "Value", "Formula"][i])
	_watch_tree.custom_minimum_size = Vector2(500, 220)
	_watch_tree.item_activated.connect(func():
		var s := _watch_tree.get_selected()
		if s != null:
			var w: Array = _watch[int(s.get_metadata(0))]
			_go_cell(int(w[0]), int(w[1]), int(w[2])))
	box.add_child(_watch_tree)
	var row := HBoxContainer.new()
	box.add_child(row)
	var add := Button.new()
	add.text = "Add Watch (active cell)"
	add.pressed.connect(func():
		_watch.append([_book.active, _grid.anchor.x, _grid.anchor.y])
		_update_watch())
	row.add_child(add)
	var del := Button.new()
	del.text = "Delete Watch"
	del.pressed.connect(func():
		var s := _watch_tree.get_selected()
		if s != null:
			_watch.remove_at(int(s.get_metadata(0)))
			_update_watch())
	row.add_child(del)
	add_child(d)
	_watch_dialog = d
	_update_watch()
	d.popup_centered(Vector2i(540, 340))


func _update_watch() -> void:
	if _watch_tree == null or not is_instance_valid(_watch_tree) or _book == null:
		return
	_watch_tree.clear()
	var root := _watch_tree.create_item()
	for i in _watch.size():
		var w: Array = _watch[i]
		if int(w[0]) >= _book.sheets.size():
			continue
		var it := _watch_tree.create_item(root)
		it.set_text(0, String(_book.sheets[int(w[0])]["name"]))
		it.set_text(1, Model.key(int(w[1]), int(w[2])))
		var v: Variant = _book.value_at(int(w[0]), int(w[1]), int(w[2]))
		it.set_text(2, str(v) if typeof(v) != TYPE_FLOAT else Model.format_number(float(v), "general"))
		it.set_text(3, _book.raw_at(int(w[0]), int(w[1]), int(w[2])))
		it.set_metadata(0, i)


func _workbook_statistics() -> void:
	var s: Dictionary = An.workbook_stats(_book)
	var rows: Array = []
	for k in s.keys():
		rows.append([String(k).capitalize(), str(s[k])])
	Tools.table(self, "Workbook Statistics", ["Item", "Count"], rows, Callable(), Vector2i(360, 440))


func _accessibility() -> void:
	var res: Array = An.accessibility(_book)
	if res.is_empty():
		Tools.info(self, "Accessibility Checker", "No accessibility problems found.")
		return
	var rows: Array = []
	for x in res:
		rows.append([String(x["msg"])])
	Tools.table(self, "Accessibility Checker: %d finding%s" % [res.size(), "" if res.size() == 1 else "s"], ["Finding"], rows, func(i: int):
		_go_cell(int(res[i]["sheet"]), int(res[i]["c"]), int(res[i]["r"])), Vector2i(640, 360), "Double-click a finding to jump to it.")


# --- Comments and notes ----------------------------------------------------------------------

func _comment_dialog() -> void:
	var a: Vector2i = _grid.anchor
	var thread: Array = _book.cell(a.x, a.y).get("cmt", [])
	var existing := PackedStringArray()
	for cm in thread:
		existing.append("%s (%s): %s" % [String(cm.get("by", "You")), String(cm.get("t", "")).replace("T", " "), String(cm.get("text", ""))])
	Tools.ask(self, "Comment on " + Model.key(a.x, a.y), [
		{"id": "old", "label": "\n".join(existing) if not existing.is_empty() else "No comments yet.", "type": "note"},
		{"id": "text", "label": "Reply", "type": "multiline", "default": "", "height": 80},
	], func(v: Dictionary):
		if String(v["text"]).strip_edges() == "":
			return
		_do("comment \"%s\"" % String(v["text"]).replace("\"", "'")), "Post", Vector2i(460, 0))


func _note_dialog() -> void:
	var a: Vector2i = _grid.anchor
	Tools.ask(self, "Note on " + Model.key(a.x, a.y), [{"id": "text", "label": "Note", "type": "multiline", "default": String(_book.cell(a.x, a.y).get("note", "")), "height": 100}], func(v: Dictionary):
		_do("note \"%s\"" % String(v["text"]).replace("\"", "'")), "Save", Vector2i(420, 0))


func _delete_comment() -> void:
	var a: Vector2i = _grid.anchor
	_push_undo()
	_book.set_style(a.x, a.y, "note", null)
	_book.set_style(a.x, a.y, "cmt", null)
	_on_grid_changed()


func _step_comment(dir: int) -> void:
	var cells: Array = An.go_to_special(_book, "comments", [0, 0, 0, 0]) + An.go_to_special(_book, "notes", [0, 0, 0, 0])
	if cells.is_empty():
		_set_status("No comments or notes on this sheet.")
		return
	cells.sort_custom(func(p, q): return (p as Vector2i).y < (q as Vector2i).y or ((p as Vector2i).y == (q as Vector2i).y and (p as Vector2i).x < (q as Vector2i).x))
	var cur := -1
	for i in cells.size():
		var p: Vector2i = cells[i]
		if p.y < _grid.anchor.y or (p.y == _grid.anchor.y and p.x <= _grid.anchor.x):
			cur = i
	var nxt := (cur + 1) % cells.size() if dir > 0 else (cur if cur >= 0 else 0) - (1 if cur >= 0 else 0)
	if dir < 0:
		nxt = (cur - 1 + cells.size()) % cells.size() if cur >= 0 else cells.size() - 1
		var here: Vector2i = _grid.anchor
		if cur >= 0 and cells[cur] != here:
			nxt = cur
	_go_cell(_book.active, (cells[nxt] as Vector2i).x, (cells[nxt] as Vector2i).y)


# --- Protection ------------------------------------------------------------------------------

func _hash_pw(pw: String) -> String:
	return pw.sha256_text() if pw != "" else ""


func _protect_sheet_dialog() -> void:
	var sh: Dictionary = _book.sheet()
	if bool(sh.get("protect", false)):
		Tools.ask(self, "Unprotect Sheet", [{"id": "pw", "label": "Password", "type": "text"}], func(v: Dictionary):
			if String(sh.get("pw", "")) != "" and _hash_pw(String(v["pw"])) != String(sh["pw"]):
				Tools.info(self, "Unprotect Sheet", "Wrong password.")
				return
			_push_undo()
			sh["protect"] = false
			sh.erase("pw")
			_on_grid_changed()
			_set_status("Sheet unprotected."), "Unprotect", Vector2i(360, 0))
		return
	Tools.ask(self, "Protect Sheet", [
		{"id": "pw", "label": "Password (optional)", "type": "text"},
		{"id": "note", "label": "Locked cells can't be edited while the sheet is protected. Unlock cells first with Home > Format > Lock Cell, or add ranges in Allow Edit Ranges.", "type": "note"},
	], func(v: Dictionary):
		_push_undo()
		sh["protect"] = true
		sh["pw"] = _hash_pw(String(v["pw"]))
		_on_grid_changed()
		_set_status("Sheet protected."), "Protect", Vector2i(440, 0))


func _protect_workbook_dialog() -> void:
	if _book.protect_wb:
		Tools.ask(self, "Unprotect Workbook", [{"id": "pw", "label": "Password", "type": "text"}], func(v: Dictionary):
			if String(_book.wb_password) != "" and _hash_pw(String(v["pw"])) != String(_book.wb_password):
				Tools.info(self, "Unprotect Workbook", "Wrong password.")
				return
			_book.protect_wb = false
			_book.wb_password = ""
			_dirty = true
			_set_status("Workbook structure unprotected."), "Unprotect", Vector2i(360, 0))
		return
	Tools.ask(self, "Protect Workbook Structure", [{"id": "pw", "label": "Password (optional)", "type": "text"}], func(v: Dictionary):
		_book.protect_wb = true
		_book.wb_password = _hash_pw(String(v["pw"]))
		_dirty = true
		_set_status("Workbook structure protected: sheets can't be added, deleted, renamed or moved."), "Protect", Vector2i(380, 0))


func _allow_ranges_dialog() -> void:
	var cur := PackedStringArray()
	for rect in _book.sheet().get("allow", []):
		cur.append(Ops.ref_text(rect))
	Tools.ask(self, "Allow Edit Ranges", [
		{"id": "r", "label": "Ranges (one per line)", "type": "multiline", "default": "\n".join(cur), "height": 100},
		{"id": "note", "label": "These ranges stay editable when the sheet is protected.", "type": "note"},
	], func(v: Dictionary):
		_push_undo()
		var list: Array = []
		for line in String(v["r"]).split("\n"):
			var rect := _parse_sel(line)
			if not rect.is_empty():
				list.append(rect)
		_book.sheet()["allow"] = list
		_on_grid_changed(), "Save", Vector2i(400, 0))


func _lock_cell(lock: bool) -> void:
	_grid.apply_style("ul", null if lock else true)


# --- Page setup ------------------------------------------------------------------------------

func _page_set(key: String, value: Variant) -> void:
	_push_undo()
	var sh: Dictionary = _book.sheet()
	var pg: Dictionary = sh.get("page", {})
	pg[key] = value
	sh["page"] = pg
	_dirty = true
	_grid.refresh()


func _page_dialog() -> void:
	var s: Dictionary = Ops.page_setup(_book)
	Tools.ask(self, "Page Setup", [
		{"id": "orient", "label": "Orientation", "type": "option", "options": ["portrait", "landscape"], "default": s["orient"]},
		{"id": "size", "label": "Paper size", "type": "option", "options": Ops.PAPER.keys(), "default": s["size"]},
		{"id": "margin", "label": "Margins", "type": "option", "options": Ops.MARGINS.keys(), "default": s["margin"]},
		{"id": "scale", "label": "Scale %", "type": "number", "default": str(int(s["scale"]))},
		{"id": "grid", "label": "Print gridlines", "type": "check", "default": bool(s["grid"])},
		{"id": "heads", "label": "Print row and column headings", "type": "check", "default": bool(s["heads"])},
		{"id": "trows", "label": "Rows to repeat at top", "type": "text", "default": "" if (s["title_rows"] as Array).size() < 2 else "%d:%d" % [int(s["title_rows"][0]) + 1, int(s["title_rows"][1]) + 1], "hint": "1:1"},
		{"id": "header", "label": "Header text", "type": "text", "default": String(s.get("header", "")), "hint": "&A  = sheet name"},
		{"id": "footer", "label": "Footer text", "type": "text", "default": String(s.get("footer", "Page &P of &N"))},
	], func(v: Dictionary):
		_push_undo()
		var pg: Dictionary = _book.sheet().get("page", {})
		for k in ["orient", "size", "margin", "grid", "heads", "header", "footer"]:
			pg[k] = v[k]
		pg["scale"] = clampi(int(v["scale"]), 10, 400)
		var tr := String(v["trows"]).split(":")
		if tr.size() == 2 and tr[0].is_valid_int() and tr[1].is_valid_int():
			pg["title_rows"] = [int(tr[0]) - 1, int(tr[1]) - 1]
		else:
			pg["title_rows"] = []
		_book.sheet()["page"] = pg
		_dirty = true
		_grid.refresh(), "OK", Vector2i(440, 0))


func _print_area_set(on: bool) -> void:
	_page_set("area", _grid.sel_rect().duplicate() if on else [])


func _break_set(add: bool) -> void:
	var pg: Dictionary = Ops.page_setup(_book)
	var br: Array = (pg["breaks_r"] as Array).duplicate()
	var bc: Array = (pg["breaks_c"] as Array).duplicate()
	var a: Vector2i = _grid.anchor
	if add:
		if a.y > 0 and not br.has(a.y):
			br.append(a.y)
		if a.x > 0 and not bc.has(a.x):
			bc.append(a.x)
	else:
		br.erase(a.y)
		bc.erase(a.x)
	_page_set("breaks_r", br)
	_page_set("breaks_c", bc)


func _zoom_dialog() -> void:
	Tools.ask(self, "Zoom", [{"id": "z", "label": "Percent", "type": "number", "default": str(int(_grid.zoom * 100.0))}], func(v: Dictionary):
		_set_zoom(float(v["z"]) / 100.0), "OK", Vector2i(300, 0))


# --- Macros, agent control, journal -----------------------------------------------------------

func _start_recording() -> void:
	_recording = true
	_macro_lines = PackedStringArray()
	_last_rec_sel = ""
	_set_status("Recording macro… use the ribbon and the grid, then Automate > Stop Recording.")


func _stop_recording() -> void:
	if not _recording:
		return
	_recording = false
	var lines := _macro_lines.duplicate()
	if lines.is_empty():
		_set_status("Nothing was recorded.")
		return
	Tools.ask(self, "Save Macro", [{"id": "n", "label": "Macro name", "type": "text", "default": "Macro%d" % ((_book.macros as Dictionary).size() + 1)}], func(v: Dictionary):
		var nm := String(v["n"]).strip_edges().replace(" ", "_")
		if nm == "":
			return
		_book.macros[nm] = "\n".join(lines)
		_dirty = true
		_set_status("Saved macro '%s' (%d steps)." % [nm, lines.size()]), "Save", Vector2i(380, 0))


func _macros_dialog() -> void:
	var d := _dlg("Macros", Vector2i(640, 420))
	var body := _body(d)
	var split := HSplitContainer.new()
	body.add_child(split)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(180, 300)
	split.add_child(list)
	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(400, 300)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(edit)
	var cur := [""]
	var fill := func():
		list.clear()
		for k in (_book.macros as Dictionary).keys():
			list.add_item(String(k))
	fill.call()
	list.item_selected.connect(func(i: int):
		cur[0] = list.get_item_text(i)
		edit.text = String(_book.macros.get(cur[0], "")))
	var row := HBoxContainer.new()
	body.add_child(row)
	for spec in [["Run", 0], ["Save edits", 1], ["Delete", 2], ["New", 3]]:
		var b := Button.new()
		b.text = String(spec[0])
		var kind: int = int(spec[1])
		b.pressed.connect(func(): _macro_action(kind, cur, edit, fill))
		row.add_child(b)
	_show_dlg(d)


func _macro_action(kind: int, cur: Array, edit: TextEdit, fill: Callable) -> void:
	var name: String = String(cur[0])
	if kind == 0 and name != "":
		_push_undo()
		var log := run_script(edit.text)
		_on_grid_changed()
		_set_status("Ran %s: %d lines. %s" % [name, log.size(), log[log.size() - 1] if not log.is_empty() else ""])
	elif kind == 1 and name != "":
		_book.macros[name] = edit.text
		_dirty = true
	elif kind == 2 and name != "":
		_book.macros.erase(name)
		cur[0] = ""
		edit.text = ""
		fill.call()
	elif kind == 3:
		_book.macros["Macro%d" % ((_book.macros as Dictionary).size() + 1)] = "# commands go here"
		fill.call()


func _agent_dialog() -> void:
	var d := _dlg("Agent Control: script runner", Vector2i(720, 560))
	var body := _body(d)
	var l := Label.new()
	l.text = "Run DotCraft commands, one per line. This is the same language the macro recorder writes."
	body.add_child(l)
	var script := TextEdit.new()
	script.custom_minimum_size = Vector2(680, 200)
	script.placeholder_text = "select A1\nset A1 \"Hello\"\nbold on"
	body.add_child(script)
	var out := TextEdit.new()
	out.editable = false
	out.custom_minimum_size = Vector2(680, 120)
	body.add_child(out)
	var row := HBoxContainer.new()
	body.add_child(row)
	var run := Button.new()
	run.text = "Run script"
	run.pressed.connect(func():
		_push_undo()
		var log := run_script(script.text)
		_on_grid_changed()
		out.text = "\n".join(log))
	row.add_child(run)
	var help := Button.new()
	help.text = "Command reference"
	help.pressed.connect(func(): out.text = COMMAND_HELP)
	row.add_child(help)
	out.text = COMMAND_HELP
	_show_dlg(d)


func _journal_dialog() -> void:
	var rows: Array = []
	for i in range(_journal.size() - 1, -1, -1):
		rows.append([String(_journal[i]["t"]), String(_journal[i]["what"])])
	Tools.table(self, "Action Journal (%d)" % _journal.size(), ["Time", "Action"], rows, Callable(), Vector2i(620, 420), "Every ribbon action, command and cell entry in this session.")


func _about_dialog() -> void:
	Tools.info(self, "About DotCraft", "DotCraft 2.16: a spreadsheet editor inside the Zetra Red tab.\n\nOriginal code. It follows what spreadsheet programs commonly do and uses no code, files or assets from any commercial program.\n\nFormats: .dotcraft workbooks, CSV import / export, PDF export.", Vector2i(460, 0))


# --- Charts and shapes ------------------------------------------------------------------------

func _insert_chart(type: String, title: String) -> String:
	if not ["column", "bar", "line", "pie", "scatter", "area"].has(type):
		return "Error: chart type column|bar|line|pie|scatter|area"
	var r: Array = _grid.sel_rect()
	if r[0] == r[2] and r[1] == r[3]:
		r = _current_region()
	if r[0] == r[2] and r[1] == r[3] and _book.raw(int(r[0]), int(r[1])) == "":
		return "Error: select the cells to chart first"
	_push_undo()
	var charts: Array = _book.extra("charts", [])
	charts.append({"type": type, "rng": r.duplicate(), "ac": int(r[2]) + 2, "ar": int(r[1]), "dx": 0.0, "dy": 0.0, "w": 420, "h": 260, "title": title if title != "" else type.capitalize() + " chart"})
	_grid.chart_sel = charts.size() - 1
	_on_grid_changed()
	return "Inserted a %s chart. Drag to move, drag the corner to resize, Delete to remove." % type


func _insert_shape(kind: String) -> void:
	var a: Vector2i = _grid.anchor
	_push_undo()
	var ink: Array = _book.extra("ink", [])
	var x := float(a.x) + 0.1
	var y := float(a.y) + 0.1
	var w := 3.0
	var h := 3.0
	var pts: Array = []
	match kind:
		"Rectangle":
			pts = [[x, y], [x + w, y], [x + w, y + h], [x, y + h], [x, y]]
		"Ellipse":
			for k in 49:
				var t := TAU * float(k) / 48.0
				pts.append([x + w * 0.5 + cos(t) * w * 0.5, y + h * 0.5 + sin(t) * h * 0.5])
		"Triangle":
			pts = [[x + w * 0.5, y], [x + w, y + h], [x, y + h], [x + w * 0.5, y]]
		"Diamond":
			pts = [[x + w * 0.5, y], [x + w, y + h * 0.5], [x + w * 0.5, y + h], [x, y + h * 0.5], [x + w * 0.5, y]]
		"Line":
			pts = [[x, y], [x + w, y + h]]
		"Arrow":
			pts = [[x, y + 1.0], [x + w - 1.0, y + 1.0], [x + w - 1.0, y], [x + w, y + 1.5], [x + w - 1.0, y + 3.0], [x + w - 1.0, y + 2.0], [x, y + 2.0], [x, y + 1.0]]
		"Star":
			for k in 11:
				var rad := 1.5 if k % 2 == 0 else 0.65
				var t2 := -PI / 2.0 + TAU * float(k) / 10.0
				pts.append([x + 1.5 + cos(t2) * rad, y + 1.5 + sin(t2) * rad])
	if pts.is_empty():
		return
	ink.append({"pen": "black", "pts": pts})
	_grid.ink_sel = ink.size() - 1
	_grid.tool = "objects"
	_on_grid_changed()
	_set_status("%s inserted. Drag it to move; Delete removes it." % kind)


# --- Filter, drop-down, context menu ----------------------------------------------------------

func _on_filter_requested(col: int, rect: Rect2) -> void:
	var values: Array = Ops.filter_values(_book, col)
	var crit: Dictionary = _book.sheet().get("filter", {}).get("crit", {})
	var allowed: Variant = crit.get(str(col), null)
	var d := ConfirmationDialog.new()
	d.title = "Filter: column " + Model.col_name(col)
	d.ok_button_text = "Apply"
	var box := VBoxContainer.new()
	d.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var sa := Button.new()
	sa.text = "Sort A→Z"
	sa.pressed.connect(func():
		_set_status(_sort(true, col))
		d.hide()
		d.queue_free())
	row.add_child(sa)
	var sz := Button.new()
	sz.text = "Sort Z→A"
	sz.pressed.connect(func():
		_set_status(_sort(false, col))
		d.hide()
		d.queue_free())
	row.add_child(sz)
	var search := LineEdit.new()
	search.placeholder_text = "Search"
	box.add_child(search)
	var tree := Tree.new()
	tree.hide_root = true
	tree.custom_minimum_size = Vector2(260, 240)
	box.add_child(tree)
	var all_item: Array = [null]
	var items: Array = []
	var fill := func(q: String):
		tree.clear()
		items.clear()
		var root := tree.create_item()
		for v in values:
			var s := String(v)
			if q != "" and not s.to_lower().contains(q.to_lower()):
				continue
			var it := tree.create_item(root)
			it.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
			it.set_text(0, s if s != "" else "(Blanks)")
			it.set_editable(0, true)
			it.set_checked(0, allowed == null or (allowed as Array).has(s))
			it.set_metadata(0, s)
			items.append(it)
	fill.call("")
	search.text_changed.connect(fill)
	var clear := Button.new()
	clear.text = "Clear filter on this column"
	clear.pressed.connect(func():
		_push_undo()
		Ops.set_filter_allowed(_book, col, null)
		_on_grid_changed()
		d.hide()
		d.queue_free())
	box.add_child(clear)
	d.confirmed.connect(func():
		var keep: Array = []
		var all_on := true
		for it in items:
			if (it as TreeItem).is_checked(0):
				keep.append(String((it as TreeItem).get_metadata(0)))
			else:
				all_on = false
		# items hidden by the search box keep their previous state
		if items.size() < values.size():
			for v in values:
				var s := String(v)
				var seen := false
				for it in items:
					if String((it as TreeItem).get_metadata(0)) == s:
						seen = true
				if not seen and (allowed == null or (allowed as Array).has(s)):
					keep.append(s)
					all_on = false if false else all_on
			all_on = keep.size() == values.size()
		_push_undo()
		Ops.set_filter_allowed(_book, col, null if all_on else keep)
		_on_grid_changed())
	Tools._free_on_close(d)
	add_child(d)
	d.popup_centered(Vector2i(320, 0))


func _on_dropdown_requested(c: int, r: int, rect: Rect2) -> void:
	var rule: Dictionary = Ops.dv_for(_book, c, r)
	var pm := PopupMenu.new()
	add_child(pm)
	var items: Array = Ops.dv_items(_book, rule)
	for i in items.size():
		pm.add_item(String(items[i]), i)
	pm.id_pressed.connect(func(id: int):
		_grid.set_cell_text(c, r, String(items[id])))
	pm.popup_hide.connect(func(): pm.queue_free.call_deferred())
	pm.popup(Rect2i(Vector2i(_grid.get_screen_position() + Vector2(rect.position.x, rect.end.y)), Vector2i(maxi(120, int(rect.size.x)), 0)))


func _on_context_requested(at: Vector2) -> void:
	var pm := PopupMenu.new()
	add_child(pm)
	var items: Array = [
		["Cut", func(): _grid.copy(true)], ["Copy", func(): _grid.copy(false)], ["Paste", func(): _grid.paste("all")],
		["Paste Values", func(): _grid.paste("values")], ["Paste Formats", func(): _grid.paste("formats")], ["Paste Transposed", func(): _grid.paste("transpose")],
		"-",
		["Insert Rows", func(): _line_op(1, true)], ["Insert Columns", func(): _line_op(0, true)],
		["Delete Rows", func(): _line_op(1, false)], ["Delete Columns", func(): _line_op(0, false)],
		"-",
		["Clear Contents", func(): _grid.clear_part("contents")], ["Clear Formats", func(): _grid.clear_part("formats")],
		"-",
		["Insert Note…", func(): _note_dialog()], ["New Comment…", func(): _comment_dialog()],
		["Merge Cells", func(): _do("merge")], ["Unmerge Cells", func(): _do("unmerge")],
		["Hide Rows", func(): _do("hide row")], ["Hide Columns", func(): _do("hide col")],
	]
	_fill_popup(pm, items, "Context menu > ")
	pm.popup_hide.connect(func(): pm.queue_free.call_deferred())
	pm.popup(Rect2i(Vector2i(_grid.get_screen_position() + at), Vector2i(0, 0)))


# --- File backstage ---------------------------------------------------------------------------

func _build_backstage() -> Control:
	var root := PanelContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.13, 0.14, 0.17)
	root.add_theme_stylebox_override("panel", bg)
	var split := HBoxContainer.new()
	root.add_child(split)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 190
	nav.add_theme_constant_override("separation", 2)
	split.add_child(nav)
	var back := Button.new()
	back.text = "←  Back"
	back.flat = true
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.pressed.connect(func(): _hide_backstage())
	nav.add_child(back)
	for p in [["info", "Info"], ["new", "New"], ["open", "Open"], ["save", "Save"], ["saveas", "Save As"], ["export", "Export"], ["print", "Print"], ["options", "Options"], ["about", "About"]]:
		var b := Button.new()
		b.text = String(p[1])
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var pid: String = String(p[0])
		_reg("File > " + String(p[1]), func(): _show_backstage(pid))
		b.pressed.connect(func(): _show_backstage(pid))
		nav.add_child(b)
	var close := Button.new()
	close.text = "Close workbook"
	close.flat = true
	close.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_reg("File > Close workbook", func(): _new_book())
	close.pressed.connect(func():
		_new_book()
		_hide_backstage())
	nav.add_child(close)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 20)
	split.add_child(margin)
	_back_body = VBoxContainer.new()
	_back_body.add_theme_constant_override("separation", 8)
	margin.add_child(_back_body)
	return root


func _set_backstage(on: bool) -> void:
	_backstage.visible = on
	var i := 0
	for ch in _main.get_children():
		if ch != _backstage and i > 0:
			(ch as Control).visible = not on
		i += 1


func _hide_backstage() -> void:
	_set_backstage(false)


func _bs_title(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	_back_body.add_child(l)


func _bs_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(300, 34)
	b.pressed.connect(func():
		_log("File > " + text)
		cb.call())
	_back_body.add_child(b)
	return b


func _show_backstage(page: String) -> void:
	for c in _back_body.get_children():
		_back_body.remove_child(c)
		c.queue_free()
	_set_backstage(true)
	match page:
		"info":
			_bs_title(_path.get_file() if _path != "" else "Book1")
			var s: Dictionary = An.workbook_stats(_book)
			var l := Label.new()
			l.text = "%s\n%d sheet%s · %d cells · %d formulas · %d charts · %d comments\nSaved: %s" % [_path if _path != "" else "Not saved yet", int(s["sheets"]), "" if int(s["sheets"]) == 1 else "s", int(s["cells"]), int(s["formulas"]), int(s["charts"]), int(s["comments"]), "yes" if not _dirty else "has unsaved changes"]
			l.modulate = Color(1, 1, 1, 0.8)
			_back_body.add_child(l)
			_bs_button("Protect Workbook…", func():
				_hide_backstage()
				_protect_workbook_dialog())
			_bs_button("Check for Issues: Accessibility", func():
				_hide_backstage()
				_accessibility())
			_bs_button("Workbook Statistics", func():
				_hide_backstage()
				_workbook_statistics())
		"new":
			_bs_title("New")
			_bs_button("Blank workbook", func():
				_new_book()
				_hide_backstage())
		"open":
			_bs_title("Open")
			_bs_button("Browse…", func():
				_hide_backstage()
				_open_pressed())
			_bs_button("Import CSV…", func():
				_hide_backstage()
				_import_csv())
			var rl := Label.new()
			rl.text = "Recent"
			rl.modulate = Color(1, 1, 1, 0.6)
			_back_body.add_child(rl)
			for p in _recent:
				var path: String = String(p)
				_bs_button(path, func():
					_open_path(path)
					_hide_backstage())
		"save":
			_hide_backstage()
			_save_pressed()
		"saveas":
			_hide_backstage()
			_save_as_pressed()
		"export":
			_bs_title("Export")
			_bs_button("Export sheet as PDF…", func():
				_hide_backstage()
				_export_pdf_dialog(false))
			_bs_button("Export whole workbook as PDF…", func():
				_hide_backstage()
				_export_pdf_dialog(true))
			_bs_button("Export sheet as CSV…", func():
				_hide_backstage()
				_export_csv())
		"print":
			_bs_title("Print")
			_bs_button("Page Setup…", func():
				_hide_backstage()
				_page_dialog())
			_bs_button("Print (opens a PDF in your viewer)", func():
				_hide_backstage()
				_print_pdf())
		"options":
			_bs_title("Options")
			var cb := CheckBox.new()
			cb.text = "AutoSave every 30 seconds"
			cb.button_pressed = _autosave_check.button_pressed
			cb.toggled.connect(func(on: bool): _autosave_check.button_pressed = on)
			_back_body.add_child(cb)
			var sm := CheckBox.new()
			sm.text = "Smooth scrolling animation"
			sm.button_pressed = _grid.smooth
			sm.toggled.connect(func(on: bool): _grid.smooth = on)
			_back_body.add_child(sm)
		"about":
			_hide_backstage()
			_about_dialog()
