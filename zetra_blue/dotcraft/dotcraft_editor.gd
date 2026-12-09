@tool
extends "res://addons/zetra_blue/dotcraft/dc_dialogs.gd"
## DotCraft: a full spreadsheet editor in the Zetra Red tab. This file builds the ribbon tabs (File backstage, Home,
## Insert, Draw, Page Layout, Formulas, Data, Review, View, Automate); the frame, command language and files live in
## dc_core.gd, the dialogs in dc_dialogs.gd. Original code; it follows what spreadsheet programs commonly do and uses
## nothing from any commercial program.

const CELL_STYLES: Dictionary = {
	"Normal": {"fill": null, "fg": null, "b": null, "i": null, "fmt": null},
	"Good": {"fill": "#c6efce", "fg": "#006100"},
	"Bad": {"fill": "#ffc7ce", "fg": "#9c0006"},
	"Neutral": {"fill": "#ffeb9c", "fg": "#9c5700"},
	"Input": {"fill": "#ffcc99", "fg": "#3f3f76"},
	"Calculation": {"fill": "#f2f2f2", "fg": "#fa7d00", "b": true},
	"Check Cell": {"fill": "#a5a5a5", "fg": "#ffffff", "b": true},
	"Note": {"fill": "#ffffcc", "fg": "#000000"},
	"Title": {"fg": "#44546a", "b": true, "size": 18.0},
	"Heading": {"fg": "#44546a", "b": true, "size": 14.0},
	"Total": {"b": true, "bt": "#202124"},
	"Percent": {"fmt": "percent"},
	"Currency": {"fmt": "currency"},
}

var _tool_buttons: Dictionary = {}


func _build_pages() -> void:
	_ctx = "Home"
	_page_home()
	_ctx = "Insert"
	_page_insert()
	_ctx = "Draw"
	_page_draw()
	_ctx = "Page Layout"
	_page_layout()
	_ctx = "Formulas"
	_page_formulas()
	_ctx = "Data"
	_page_data()
	_ctx = "Review"
	_page_review()
	_ctx = "View"
	_page_view()
	_ctx = "Automate"
	_page_automate()
	_ctx = ""


func _register_palette_extras() -> void:
	for p in [["Go To…", func(): _goto_dialog()], ["Go To Special: Formulas", func(): _go_special("Formulas")], ["Go To Special: Blanks", func(): _go_special("Blanks")],
			["Sheet: New", func(): _new_sheet("")], ["Sheet: Duplicate", func(): _copy_sheet()], ["Sheet: Delete", func(): _delete_sheet()], ["Sheet: Rename…", func(): _rename_sheet_dialog()],
			["File: Save", func(): _save_pressed()], ["File: Save As…", func(): _save_as_pressed()], ["File: Open…", func(): _open_pressed()], ["File: New workbook", func(): _new_book()],
			["File: Export PDF (sheet)…", func(): _export_pdf_dialog(false)], ["File: Export PDF (workbook)…", func(): _export_pdf_dialog(true)], ["File: Export CSV…", func(): _export_csv()], ["File: Import CSV…", func(): _import_csv()],
			["File: Print", func(): _print_pdf()]]:
		_reg(String(p[0]), p[1])


func _open_palette() -> void:
	for k in (_book.macros as Dictionary).keys():
		var nm: String = String(k)
		_reg("Run macro: " + nm, func(): _do("run " + nm))
	super()


# --- small helpers ---------------------------------------------------------------------------

func _cbtn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := _btn(text, cb, tip)
	_compact(b)
	b.flat = false
	return b


func _c(line: String) -> Callable:
	return func(): _do(line)


## Runs `fn` so the whole thing is one undo step.
func _multi(fn: Callable) -> void:
	var linked: bool = _grid.before_change.is_connected(_push_undo)
	if linked:
		_grid.before_change.disconnect(_push_undo)
	_push_undo()
	fn.call()
	if linked:
		_grid.before_change.connect(_push_undo)


func _chk(parent: Control, text: String, getter: Callable, setter: Callable, tip: String = "") -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.focus_mode = Control.FOCUS_NONE
	cb.button_pressed = bool(getter.call())
	cb.tooltip_text = tip if tip != "" else text
	cb.add_theme_font_size_override("font_size", 12)
	_compact(cb)
	var label := _label_of(text)
	_reg(label, func():
		cb.button_pressed = not cb.button_pressed)
	cb.toggled.connect(func(on: bool):
		_log("%s = %s" % [label, on])
		setter.call(on))
	parent.add_child(cb)
	return cb


func _fn_menu(title: String, cat: String, icon: String = "") -> MenuButton:
	return _mbtn(title, icon, func(): return _function_items(cat), "", false)


func _style_items() -> Array:
	var out: Array = []
	for k in CELL_STYLES.keys():
		var nm: String = String(k)
		out.append([nm, func(): _apply_cell_style(nm)])
	return out


func _apply_cell_style(nm: String) -> void:
	var st: Dictionary = CELL_STYLES[nm]
	_multi(func():
		if nm == "Normal":
			_grid.clear_part("formats")
			return
		for k in st.keys():
			if k == "bt":
				_grid.apply_border("top", String(st[k]))
			else:
				_grid.apply_style(String(k), st[k]))
	_rec_note("cell style " + nm)


func _rec_note(_what: String) -> void:
	pass


func _table_style(style: String) -> void:
	var r: Array = _grid.sel_rect()
	if r[0] == r[2] and r[1] == r[3]:
		r = _current_region()
	_push_undo()
	An.format_as_table(_book, r, style)
	_on_grid_changed()


func _set_tool(t: String) -> void:
	_grid.tool = t
	for k in _tool_buttons.keys():
		(_tool_buttons[k] as Button).set_pressed_no_signal(k == t)
	_grid.mouse_default_cursor_shape = Control.CURSOR_CROSS if t != "" and t != "objects" else Control.CURSOR_ARROW
	_set_status("Draw tool: %s. Press Esc to stop." % (t if t != "" else "off"))


func _on_tool_finished() -> void:
	_set_tool("")


func _tool_button(text: String, key: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(60, 62)
	b.tooltip_text = tip
	var label := _label_of(text)
	_reg(label, func(): _set_tool("" if _grid.tool == key else key))
	b.pressed.connect(func():
		_log(label)
		_set_tool(key if b.button_pressed else ""))
	_tool_buttons[key] = b
	return b


func _size_dialog(row: bool) -> void:
	var r: Array = _grid.sel_rect()
	var cur: int = Ops.row_height(_book, int(r[1])) if row else _book.col_width(int(r[0]))
	Tools.ask(self, "Row Height" if row else "Column Width", [{"id": "v", "label": "Pixels", "type": "number", "default": str(cur)}], func(v: Dictionary): _apply_size(row, r, int(v["v"])), "OK", Vector2i(300, 0))


func _apply_size(row: bool, r: Array, px: int) -> void:
	var lo: int = int(r[1]) if row else int(r[0])
	var hi: int = int(r[3]) if row else int(r[2])
	for k in range(lo, hi + 1):
		if row:
			_do("height %d %d" % [k + 1, px])
		else:
			_do("width %s %d" % [Model.col_name(k), px])


func _group_line(axis_rows: bool, on: bool) -> void:
	_do(("group" if on else "ungroup") + (" rows" if axis_rows else " cols"))


func _detail(show: bool) -> void:
	var r: Array = _grid.sel_rect()
	_push_undo()
	Ops.set_detail(_book, 1, int(r[1]), int(r[3]), show)
	Ops.set_detail(_book, 0, int(r[0]), int(r[2]), show)
	_on_grid_changed()


func _freeze(kind: String) -> void:
	match kind:
		"top":
			_do("freeze off")
			_do("freeze rows 1")
		"first":
			_do("freeze off")
			_do("freeze cols 1")
		"off":
			_do("freeze off")
		_:
			_do("freeze both")


func _toggle_filter() -> void:
	_do("filter")


func _reapply_filter() -> void:
	Ops.apply_filter(_book)
	_on_grid_changed()


func _get_data_text() -> void:
	Tools.ask(self, "Get Data: From Text", [{"id": "t", "label": "Paste comma- or tab-separated text", "type": "multiline", "default": "", "height": 140}], func(v: Dictionary):
		_push_undo()
		var text := String(v["t"]).replace("\t", ",")
		var n: int = _book.from_csv(text)
		_dirty = true
		_refresh_all()
		_set_status("Loaded %d rows." % n), "Load", Vector2i(460, 0))


func _show_formulas(on: bool) -> void:
	_book.show_formulas = on
	_book.invalidate()
	_grid.refresh()


# --- HOME ------------------------------------------------------------------------------------

func _page_home() -> void:
	var page: Control = _ribbon_pages["home"]

	var g := _group(page, "Clipboard")
	g.add_child(_mbtn("Paste", "ActionPaste", [["Paste", func(): _grid.paste("all")], ["Paste Values", func(): _grid.paste("values")], ["Paste Formats", func(): _grid.paste("formats")], ["Paste Transposed", func(): _grid.paste("transpose")]], "Paste (Ctrl+V)"))
	var v := _vstack(g)
	v.add_child(_sbtn("Cut", "ActionCut", func(): _grid.copy(true), "Cut (Ctrl+X)"))
	v.add_child(_sbtn("Copy", "ActionCopy", func(): _grid.copy(false), "Copy (Ctrl+C)"))
	v.add_child(_sbtn("Format Painter", "", func():
		_grid.painter = _grid.get_style(_grid.anchor.x, _grid.anchor.y)
		_set_status("Format Painter: select the cells to format."), "Copy the formatting of the active cell, then select cells to paste it"))

	g = _group(page, "Font")
	v = _vstack(g)
	var r1 := _hrow(v)
	_font_box = _opt(FONTS, func(i: int): _do("font \"%s\"" % FONTS[i]), 0, 120, "Font")
	r1.add_child(_font_box)
	var sizes: Array = []
	for s in SIZES:
		sizes.append(str(s))
	_size_box = _opt(sizes, func(i: int): _do("size %d" % SIZES[i]), SIZES.find(11), 56, "Font size")
	r1.add_child(_size_box)
	var r2 := _hrow(v)
	for spec in [["B", "bold", "Bold (Ctrl+B)"], ["I", "italic", "Italic (Ctrl+I)"], ["U", "underline", "Underline (Ctrl+U)"], ["S", "strike", "Strikethrough (Ctrl+5)"]]:
		var b := _cbtn(String(spec[0]), _c(String(spec[1])), String(spec[2]))
		b.custom_minimum_size.x = 30
		r2.add_child(b)
	r2.add_child(_mbtn("Borders", "", func(): return [["Bottom Border", _c("border bottom")], ["Top Border", _c("border top")], ["Left Border", _c("border left")], ["Right Border", _c("border right")], "-", ["No Border", _c("border none")], ["All Borders", _c("border all")], ["Outside Borders", _c("border outside")], ["Inside Borders", _c("border inside")], ["Thick Outside Borders", _c("border thick_outside")], ["Thick Bottom Border", _c("border bottom_double")]], "Borders", false))
	var r3 := _hrow(v)
	r3.add_child(_color_pick("Fill", Color("ffeb9c"), func(h: String): _do("fill " + (h if h != "" else "none")), "Fill colour"))
	r3.add_child(_color_pick("A", Color("c00000"), func(h: String): _do("font-color " + (h if h != "" else "none")), "Font colour"))

	g = _group(page, "Alignment")
	v = _vstack(g)
	r1 = _hrow(v)
	for spec in [["⤒", "valign top", "Top Align"], ["↕", "valign middle", "Middle Align"], ["⤓", "valign bottom", "Bottom Align"], ["Wrap Text", "wrap", "Wrap Text"]]:
		r1.add_child(_cbtn(String(spec[0]), _c(String(spec[1])), String(spec[2])))
	r2 = _hrow(v)
	for spec in [["◧", "align left", "Align Left"], ["▥", "align center", "Center"], ["◨", "align right", "Align Right"], ["⇤", "indent 0", "Decrease Indent"], ["⇥", "indent", "Increase Indent"]]:
		r2.add_child(_cbtn(String(spec[0]), _c(String(spec[1])), String(spec[2])))
	r3 = _hrow(v)
	r3.add_child(_mbtn("Merge & Center", "", [["Merge & Center", func():
		_do("merge")
		_do("align center")], ["Merge Cells", _c("merge")], ["Unmerge Cells", _c("unmerge")]], "Merge cells", false))

	g = _group(page, "Number")
	v = _vstack(g)
	r1 = _hrow(v)
	var labels: Array = []
	for f in Model.FORMATS:
		labels.append(String(Model.FORMAT_LABELS.get(f, f)))
	_fmt_box = _opt(labels, func(i: int): _do("format " + Model.FORMATS[i]), 0, 130, "Number format")
	r1.add_child(_fmt_box)
	r2 = _hrow(v)
	for spec in [["$", "format currency", "Currency"], ["%", "format percent", "Percent"], [",", "format comma", "Comma Style"], ["+.0", "decimals %d", "Increase Decimal"], ["-.0", "decimals %d", "Decrease Decimal"]]:
		var line: String = String(spec[1])
		if line.begins_with("decimals"):
			var up: bool = String(spec[0]).begins_with("+")
			r2.add_child(_cbtn(String(spec[0]), func():
				var cur := int(_book.cell(_grid.anchor.x, _grid.anchor.y).get("dec", 2))
				_do("decimals %d" % clampi(cur + (1 if up else -1), 0, 15)), String(spec[2])))
		else:
			r2.add_child(_cbtn(String(spec[0]), _c(line), String(spec[2])))

	g = _group(page, "Styles")
	g.add_child(_mbtn("Conditional\nFormatting", "", func(): return [
		["Highlight: Greater Than…", func(): _cf_dialog("Greater than")], ["Highlight: Less Than…", func(): _cf_dialog("Less than")], ["Highlight: Between…", func(): _cf_dialog("Between")], ["Highlight: Equal To…", func(): _cf_dialog("Equal to")], ["Highlight: Text That Contains…", func(): _cf_dialog("Text contains")], ["Highlight: Duplicate Values", func(): _cf_dialog("Duplicate values")],
		"-", ["Top 10 Items…", func(): _cf_dialog("Top N items")], ["Bottom 10 Items…", func(): _cf_dialog("Bottom N items")], ["Above Average", func(): _cf_dialog("Above average")], ["Below Average", func(): _cf_dialog("Below average")],
		"-", ["Data Bars", func(): _cf_dialog("Data bars")], ["Color Scales", func(): _cf_dialog("Color scale")], ["Icon Sets", func(): _cf_dialog("Icon set")],
		"-", ["New Rule (custom formula)…", func(): _cf_dialog("Custom formula")],
		["Clear Rules", [["From Selected Cells", func(): _cf_clear(false)], ["From Entire Sheet", func(): _cf_clear(true)]]],
		["Manage Rules…", func(): _cf_manage()]], "Conditional Formatting"))
	g.add_child(_mbtn("Format as\nTable", "", func():
		var out: Array = []
		for k in An.TABLE_STYLES.keys():
			var nm: String = String(k)
			out.append([nm, func(): _table_style(nm)])
		return out, "Format as Table"))
	g.add_child(_mbtn("Cell\nStyles", "", _style_items, "Cell Styles"))

	g = _group(page, "Cells")
	g.add_child(_mbtn("Insert", "", [["Insert Sheet Rows", func(): _line_op(1, true)], ["Insert Sheet Columns", func(): _line_op(0, true)], ["Insert Sheet", func(): _new_sheet("")]], "Insert"))
	g.add_child(_mbtn("Delete", "", [["Delete Sheet Rows", func(): _line_op(1, false)], ["Delete Sheet Columns", func(): _line_op(0, false)], ["Delete Sheet", func(): _delete_sheet()]], "Delete"))
	g.add_child(_mbtn("Format", "", [
		["Row Height…", func(): _size_dialog(true)], ["Column Width…", func(): _size_dialog(false)], ["AutoFit Row Height", _c("autofit row")], ["AutoFit Column Width", _c("autofit col")],
		"-", ["Hide Rows", _c("hide row")], ["Hide Columns", _c("hide col")], ["Unhide Rows", _c("unhide row")], ["Unhide Columns", _c("unhide col")],
		"-", ["Rename Sheet…", func(): _rename_sheet_dialog()], ["Duplicate Sheet", func(): _copy_sheet()], ["Move Sheet Left", func(): _move_sheet(-1)], ["Move Sheet Right", func(): _move_sheet(1)], ["Tab Color…", func(): _tab_color_dialog()],
		"-", ["Lock Cell", func(): _lock_cell(true)], ["Unlock Cell", func(): _lock_cell(false)], ["Protect Sheet…", func(): _protect_sheet_dialog()]], "Format"))

	g = _group(page, "Editing")
	g.add_child(_mbtn("AutoSum", "", [["Sum", _c("autosum SUM")], ["Average", _c("autosum AVERAGE")], ["Count Numbers", _c("autosum COUNT")], ["Max", _c("autosum MAX")], ["Min", _c("autosum MIN")], ["More Functions…", func(): _insert_function_dialog()]], "AutoSum"))
	v = _vstack(g)
	v.add_child(_mbtn("Fill", "", [["Down", _c("fillseries down")], ["Right", _c("fillseries right")], ["Series…", func(): _series_dialog()], ["Flash Fill", _c("flash")]], "Fill", false))
	v.add_child(_mbtn("Clear", "", [["Clear All", _c("clear all")], ["Clear Formats", _c("clear formats")], ["Clear Contents", _c("clear contents")], ["Clear Notes & Comments", _c("clear notes")]], "Clear", false))
	g.add_child(_mbtn("Sort &\nFilter", "", [["Sort A to Z", _c("sort asc")], ["Sort Z to A", _c("sort desc")], ["Custom Sort…", func(): _sort_dialog()], "-", ["Filter", func(): _toggle_filter()], ["Clear Filter", func(): _clear_filters()], ["Reapply", func(): _reapply_filter()]], "Sort & Filter"))
	g.add_child(_mbtn("Find &\nSelect", "", [["Find…", func(): _find_dialog(false)], ["Replace…", func(): _find_dialog(true)], ["Go To…", func(): _goto_dialog()],
		"-", ["Formulas", func(): _go_special("Formulas")], ["Constants", func(): _go_special("Constants")], ["Blanks", func(): _go_special("Blanks")], ["Notes", func(): _go_special("Notes")], ["Comments", func(): _go_special("Comments")], ["Data Validation", func(): _go_special("Data validation")], ["Conditional Formatting", func(): _go_special("Conditional formats")], ["Errors", func(): _go_special("Errors")]], "Find & Select"))


func _clear_filters() -> void:
	var fl: Dictionary = _book.sheet().get("filter", {})
	if fl.is_empty():
		return
	_push_undo()
	fl["crit"] = {}
	Ops.apply_filter(_book)
	_on_grid_changed()


# --- INSERT ----------------------------------------------------------------------------------

func _page_insert() -> void:
	var page: Control = _ribbon_pages["insert"]
	var g := _group(page, "Tables")
	g.add_child(_mbtn("Table", "", func():
		var out: Array = []
		for k in An.TABLE_STYLES.keys():
			var nm: String = String(k)
			out.append([nm, func(): _table_style(nm)])
		return out, "Format the selection as a banded table"))
	g = _group(page, "Illustrations")
	g.add_child(_mbtn("Shapes", "", func():
		var out: Array = []
		for k in ["Rectangle", "Ellipse", "Triangle", "Diamond", "Line", "Arrow", "Star"]:
			var nm: String = String(k)
			out.append([nm, func(): _insert_shape(nm)])
		return out, "Insert a shape you can move and resize"))
	g = _group(page, "Charts")
	for spec in [["Column", "column"], ["Bar", "bar"], ["Line", "line"], ["Pie", "pie"], ["Scatter", "scatter"], ["Area", "area"]]:
		var kind: String = String(spec[1])
		g.add_child(_rbtn(String(spec[0]), "", func():
			var msg := _insert_chart(kind, "")
			_rec("chart " + kind)
			_set_status(msg), "Insert a %s chart from the selected cells" % kind))
	g = _group(page, "Cells")
	var v := _vstack(g)
	v.add_child(_sbtn("Insert Rows", "", func(): _line_op(1, true)))
	v.add_child(_sbtn("Insert Columns", "", func(): _line_op(0, true)))
	v.add_child(_sbtn("Delete Rows", "", func(): _line_op(1, false)))
	v = _vstack(g)
	v.add_child(_sbtn("Delete Columns", "", func(): _line_op(0, false)))
	v.add_child(_sbtn("New Sheet", "", func(): _new_sheet("")))
	v.add_child(_sbtn("Duplicate Sheet", "", func(): _copy_sheet()))
	g = _group(page, "Comments")
	g.add_child(_rbtn("Comment", "", func(): _comment_dialog(), "Add a threaded comment to the active cell"))
	g.add_child(_rbtn("Note", "", func(): _note_dialog(), "Add a plain note to the active cell"))
	g = _group(page, "Function")
	g.add_child(_rbtn("Function", "", func(): _insert_function_dialog(), "Insert Function"))


# --- DRAW ------------------------------------------------------------------------------------

func _page_draw() -> void:
	var page: Control = _ribbon_pages["draw"]
	var g := _group(page, "Tools")
	g.add_child(_tool_button("Select\nObjects", "objects", "Click a stroke or shape to select and move it"))
	g.add_child(_tool_button("Eraser", "eraser", "Drag across strokes to erase them"))
	g = _group(page, "Pens")
	g.add_child(_tool_button("Pen\nBlue", "pen_blue", "Draw freehand in blue"))
	g.add_child(_tool_button("Pen\nBlack", "pen_black", "Draw freehand in black"))
	g.add_child(_tool_button("Pen\nRed", "pen_red", "Draw freehand in red"))
	g.add_child(_tool_button("Highlighter", "hl", "Highlight with a translucent yellow marker"))
	g = _group(page, "Convert")
	g.add_child(_rbtn("Ink to\nShape", "", func():
		if not _grid.ink_to_shape():
			_set_status("Draw something first (the last stroke is converted, or the selected one)."), "Straighten the selected (or last) stroke into a line, rectangle or ellipse"))
	g.add_child(_rbtn("Delete\nSelected", "", func():
		if not _grid.delete_selected_ink():
			_grid.delete_selected_chart(), "Delete the selected stroke, shape or chart"))
	g.add_child(_rbtn("Done", "", func(): _set_tool(""), "Stop drawing"))


# --- PAGE LAYOUT -----------------------------------------------------------------------------

func _page_layout() -> void:
	var page: Control = _ribbon_pages["layout"]
	var g := _group(page, "Themes")
	g.add_child(_mbtn("Themes", "", func():
		var out: Array = []
		for k in Ops.THEMES.keys():
			var nm: String = String(k)
			out.append([nm, _c("theme " + nm), nm == String(_book.theme_name)])
		return out, "Colour theme for charts and tables"))
	g = _group(page, "Page Setup")
	g.add_child(_mbtn("Margins", "", func():
		var cur: String = String(Ops.page_setup(_book)["margin"])
		var out: Array = []
		for k in Ops.MARGINS.keys():
			var nm: String = String(k)
			out.append([nm, func(): _page_set("margin", nm), nm == cur])
		return out))
	g.add_child(_mbtn("Orientation", "", func():
		var cur: String = String(Ops.page_setup(_book)["orient"])
		return [["Portrait", func(): _page_set("orient", "portrait"), cur == "portrait"], ["Landscape", func(): _page_set("orient", "landscape"), cur == "landscape"]]))
	g.add_child(_mbtn("Size", "", func():
		var cur: String = String(Ops.page_setup(_book)["size"])
		var out: Array = []
		for k in Ops.PAPER.keys():
			var nm: String = String(k)
			out.append([nm, func(): _page_set("size", nm), nm == cur])
		return out))
	g.add_child(_mbtn("Print\nArea", "", [["Set Print Area", func(): _print_area_set(true)], ["Clear Print Area", func(): _print_area_set(false)]]))
	g.add_child(_mbtn("Breaks", "", [["Insert Page Break", func(): _break_set(true)], ["Remove Page Break", func(): _break_set(false)], ["Reset All Page Breaks", func():
		_page_set("breaks_r", [])
		_page_set("breaks_c", [])]]))
	g.add_child(_rbtn("Print\nTitles", "", func(): _page_dialog(), "Rows to repeat at the top of every page"))
	g.add_child(_rbtn("Page\nSetup…", "", func(): _page_dialog()))
	g = _group(page, "Sheet Options")
	var v := _vstack(g)
	var hl := Label.new()
	hl.text = "Gridlines          Headings"
	hl.add_theme_font_size_override("font_size", 11)
	hl.modulate = Color(1, 1, 1, 0.6)
	v.add_child(hl)
	var rv := _hrow(v)
	_chk(rv, "View", func(): return _grid.show_grid, func(on: bool):
		_grid.show_grid = on
		_grid.queue_redraw(), "Show gridlines")
	_chk(rv, "View ", func(): return _grid.show_heads, func(on: bool):
		_grid.show_heads = on
		_grid.refresh(), "Show row and column headings")
	var rp := _hrow(v)
	_chk(rp, "Print", func(): return bool(Ops.page_setup(_book)["grid"]), func(on: bool): _page_set("grid", on), "Print gridlines")
	_chk(rp, "Print ", func(): return bool(Ops.page_setup(_book)["heads"]), func(on: bool): _page_set("heads", on), "Print headings")


# --- FORMULAS --------------------------------------------------------------------------------

func _page_formulas() -> void:
	var page: Control = _ribbon_pages["formulas"]
	var g := _group(page, "Function Library")
	g.add_child(_rbtn("Insert\nFunction", "", func(): _insert_function_dialog()))
	g.add_child(_mbtn("AutoSum", "", [["Sum", _c("autosum SUM")], ["Average", _c("autosum AVERAGE")], ["Count Numbers", _c("autosum COUNT")], ["Max", _c("autosum MAX")], ["Min", _c("autosum MIN")]]))
	var v := _vstack(g)
	v.add_child(_fn_menu("Financial", "Financial", ""))
	v.add_child(_fn_menu("Logical", "Logical", ""))
	v.add_child(_fn_menu("Text", "Text", ""))
	v = _vstack(g)
	v.add_child(_fn_menu("Date & Time", "Date & Time", ""))
	v.add_child(_fn_menu("Lookup & Reference", "Lookup & Reference", ""))
	v.add_child(_fn_menu("Math & Trig", "Math & Trig", ""))
	g.add_child(_mbtn("More\nFunctions", "", [["Statistical", _function_items("Statistical")], ["Information", _function_items("Information")]]))
	g = _group(page, "Defined Names")
	g.add_child(_rbtn("Name\nManager", "", func(): _name_manager()))
	v = _vstack(g)
	v.add_child(_sbtn("Define Name…", "", func(): _define_name_dialog()))
	v.add_child(_mbtn("Use in Formula", "", _use_in_formula_items, "", false))
	v.add_child(_sbtn("Create from Selection", "", func(): _create_from_selection()))
	g = _group(page, "Formula Auditing")
	v = _vstack(g)
	v.add_child(_sbtn("Trace Precedents", "", func(): _trace("pre")))
	v.add_child(_sbtn("Trace Dependents", "", func(): _trace("dep")))
	v.add_child(_sbtn("Remove Arrows", "", func():
		_grid.traces.clear()
		_grid.queue_redraw()))
	v = _vstack(g)
	_chk(v, "Show Formulas", func(): return _book.show_formulas, func(on: bool): _show_formulas(on), "Show formulas instead of results")
	v.add_child(_sbtn("Error Checking", "", func(): _error_check()))
	v.add_child(_sbtn("Evaluate Formula", "", func(): _evaluate_formula()))
	g.add_child(_rbtn("Watch\nWindow", "", func(): _watch_window()))
	g = _group(page, "Calculation")
	g.add_child(_mbtn("Calculation\nOptions", "", func(): return [["Automatic", _c("calc auto"), not _book.manual_calc], ["Manual", _c("calc manual"), _book.manual_calc]]))
	g.add_child(_rbtn("Calculate\nNow", "", _c("calculate"), "Recalculate everything (F9)"))


# --- DATA ------------------------------------------------------------------------------------

func _page_data() -> void:
	var page: Control = _ribbon_pages["data"]
	var g := _group(page, "Get Data")
	g.add_child(_mbtn("Get\nData", "", [["From CSV file…", func(): _import_csv()], ["From pasted text…", func(): _get_data_text()], ["From DotCraft workbook…", func(): _open_pressed()]]))
	g = _group(page, "Sort & Filter")
	var v := _vstack(g)
	var r1 := _hrow(v)
	r1.add_child(_cbtn("A→Z", _c("sort asc"), "Sort A to Z"))
	r1.add_child(_cbtn("Z→A", _c("sort desc"), "Sort Z to A"))
	v.add_child(_sbtn("Sort…", "", func(): _sort_dialog()))
	g.add_child(_rbtn("Filter", "", func(): _toggle_filter()))
	v = _vstack(g)
	v.add_child(_sbtn("Clear", "", func(): _clear_filters()))
	v.add_child(_sbtn("Reapply", "", func(): _reapply_filter()))
	g = _group(page, "Data Tools")
	g.add_child(_rbtn("Text to\nColumns", "", func(): _text_to_columns_dialog()))
	g.add_child(_rbtn("Flash\nFill", "", _c("flash"), "Fill the column from a pattern in the cells beside it"))
	g.add_child(_rbtn("Remove\nDuplicates", "", func(): _dedupe()))
	g.add_child(_mbtn("Data\nValidation", "", [["Data Validation…", func(): _validation_dialog()], ["Circle Invalid Data", func(): _circle_invalid(true)], ["Clear Validation Circles", func(): _circle_invalid(false)], ["Clear Validation", _c("validate clear")]]))
	g = _group(page, "Forecast")
	g.add_child(_mbtn("What-If\nAnalysis", "", [["Goal Seek…", func(): _goal_seek_dialog()]]))
	g.add_child(_rbtn("Forecast\nSheet", "", func(): _forecast_dialog()))
	g = _group(page, "Outline")
	v = _vstack(g)
	v.add_child(_mbtn("Group", "", [["Group Rows", func(): _group_line(true, true)], ["Group Columns", func(): _group_line(false, true)]], "", false))
	v.add_child(_mbtn("Ungroup", "", [["Ungroup Rows", func(): _group_line(true, false)], ["Ungroup Columns", func(): _group_line(false, false)]], "", false))
	v.add_child(_sbtn("Subtotal…", "", func(): _subtotal_dialog()))
	v = _vstack(g)
	v.add_child(_sbtn("Show Detail", "", func(): _detail(true)))
	v.add_child(_sbtn("Hide Detail", "", func(): _detail(false)))
	g = _group(page, "Analysis")
	g.add_child(_rbtn("Data\nAnalysis", "", func(): _analysis_dialog(), "Descriptive statistics, correlation, moving average, regression"))


# --- REVIEW ----------------------------------------------------------------------------------

func _page_review() -> void:
	var page: Control = _ribbon_pages["review"]
	var g := _group(page, "Proofing")
	g.add_child(_rbtn("Workbook\nStatistics", "", func(): _workbook_statistics()))
	g = _group(page, "Accessibility")
	g.add_child(_rbtn("Check\nAccessibility", "", func(): _accessibility()))
	g = _group(page, "Comments")
	g.add_child(_rbtn("New\nComment", "", func(): _comment_dialog()))
	g.add_child(_rbtn("Delete", "", func(): _delete_comment(), "Delete the note and comments on the active cell"))
	var v := _vstack(g)
	v.add_child(_sbtn("Previous", "", func(): _step_comment(-1)))
	v.add_child(_sbtn("Next", "", func(): _step_comment(1)))
	_chk(v, "Show All", func(): return _grid.show_all_notes, func(on: bool):
		_grid.show_all_notes = on
		_grid.queue_redraw(), "Show every note and comment on the sheet")
	g = _group(page, "Notes")
	g.add_child(_rbtn("New\nNote", "", func(): _note_dialog()))
	g = _group(page, "Protect")
	g.add_child(_rbtn("Protect\nSheet", "", func(): _protect_sheet_dialog()))
	g.add_child(_rbtn("Protect\nWorkbook", "", func(): _protect_workbook_dialog()))
	g.add_child(_rbtn("Allow Edit\nRanges", "", func(): _allow_ranges_dialog()))


# --- VIEW ------------------------------------------------------------------------------------

func _page_view() -> void:
	var page: Control = _ribbon_pages["view"]
	var g := _group(page, "Workbook Views")
	g.add_child(_rbtn("Normal", "", func(): _set_view("normal")))
	g.add_child(_rbtn("Page Break\nPreview", "", func(): _set_view("pagebreak")))
	g.add_child(_rbtn("Page\nLayout", "", func(): _set_view("layout")))
	g = _group(page, "Show")
	var v := _vstack(g)
	_chk(v, "Ruler", func(): return _grid.ruler_on, func(on: bool):
		_grid.ruler_on = on
		if on and _grid.view_mode != "layout":
			_set_view("layout")
		_grid.refresh())
	_chk(v, "Formula Bar", func(): return _formula_row.visible, func(on: bool): _formula_row.visible = on)
	v = _vstack(g)
	_chk(v, "Gridlines", func(): return _grid.show_grid, func(on: bool):
		_grid.show_grid = on
		_grid.queue_redraw())
	_chk(v, "Headings", func(): return _grid.show_heads, func(on: bool):
		_grid.show_heads = on
		_grid.refresh())
	g = _group(page, "Zoom")
	g.add_child(_rbtn("Zoom…", "", func(): _zoom_dialog()))
	g.add_child(_rbtn("100%", "", func(): _set_zoom(1.0)))
	g.add_child(_rbtn("Zoom to\nSelection", "", func(): _set_zoom(_grid.zoom_to_selection())))
	g = _group(page, "Window")
	g.add_child(_mbtn("Freeze\nPanes", "", [["Freeze Panes", func(): _freeze("both")], ["Freeze Top Row", func(): _freeze("top")], ["Freeze First Column", func(): _freeze("first")], ["Unfreeze Panes", func(): _freeze("off")]]))
	g = _group(page, "Display")
	g.add_child(_mbtn("Theme", "", func():
		var out: Array = []
		for k in DISPLAY_THEMES.keys():
			var nm: String = String(k)
			out.append([nm, func(): _apply_display_theme(nm), nm == _display_theme])
		return out, "Colour theme of the sheet area"))
	g.add_child(_mbtn("Interface\nSize", "", func():
		var out: Array = []
		for k in ["Small", "Normal", "Large"]:
			var nm: String = String(k)
			out.append([nm, func(): _apply_interface_size(nm), nm == _theme_scale])
		return out, "Size of the ribbon and dialogs"))
	v = _vstack(g)
	_chk(v, "Animations", func(): return _grid.smooth, func(on: bool): _grid.smooth = on, "Smooth scrolling")


# --- AUTOMATE --------------------------------------------------------------------------------

func _page_automate() -> void:
	var page: Control = _ribbon_pages["automate"]
	var g := _group(page, "Macros")
	g.add_child(_mbtn("Macros", "", func(): return [["View Macros…", func(): _macros_dialog()], ["Record Macro", func(): _start_recording(), _recording], ["Stop Recording", func(): _stop_recording()]]))
	g.add_child(_rbtn("Record", "", func(): _start_recording(), "Record your next actions as a macro"))
	g.add_child(_rbtn("Stop", "", func(): _stop_recording()))
	g = _group(page, "Commands")
	g.add_child(_rbtn("Command\nPalette", "", func(): _open_palette(), "Search every command (Ctrl+Shift+P)"))
	g.add_child(_rbtn("Agent\nControl", "", func(): _agent_dialog(), "Run a script of DotCraft commands"))
	g.add_child(_rbtn("Action\nJournal", "", func(): _journal_dialog(), "Everything done in this session"))
	g = _group(page, "Help")
	g.add_child(_rbtn("About\nDotCraft", "", func(): _about_dialog()))
