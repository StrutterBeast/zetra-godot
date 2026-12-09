@tool
extends "res://addons/zetra_blue/daz/daz_more.gd"
## DazCraft ribbon: Home, Insert, Draw, Design, Layout, References, Mailings, Review, View, Developer and Help, plus the
## command handlers (_c_<id>) that the buttons run. A button whose handler does not exist yet says so in the status bar.
## Original code.

const SIZES: Array[float] = [8, 9, 10, 10.5, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72]
const FONTS: Array[String] = ["Calibri", "Arial", "Times New Roman", "Courier New", "Georgia", "Verdana", "Segoe UI", "Cambria", "Consolas", "Tahoma", "Trebuchet MS", "Comic Sans MS", "Impact", "DejaVu Sans", "Liberation Serif"]
const MARGINS := {"Normal": [96, 96, 96, 96], "Narrow": [48, 48, 48, 48], "Moderate": [72, 72, 96, 96], "Wide": [192, 192, 96, 96], "Mirrored": [120, 96, 96, 96]}
const THEMES := {
	"Office": {"font": "Calibri", "h1": "2f5496", "h2": "2f5496", "h3": "1f3763"},
	"Ion": {"font": "Century Gothic", "h1": "1e5155", "h2": "1e5155", "h3": "2a7b88"},
	"Slate": {"font": "Gill Sans MT", "h1": "3e4a56", "h2": "3e4a56", "h3": "7a8a99"},
	"Wood Type": {"font": "Rockwell", "h1": "7b4a12", "h2": "7b4a12", "h3": "a06a2a"},
	"Retrospect": {"font": "Calibri", "h1": "e48312", "h2": "bd582c", "h3": "6a1f1f"},
}
const SYMBOLS: Array[String] = ["©", "®", "™", "°", "±", "×", "÷", "≈", "≠", "≤", "≥", "∞", "√", "∑", "∏", "π", "µ", "Ω", "α", "β", "γ", "δ", "θ", "λ", "→", "←", "↑", "↓", "↔", "•", "…", "§", "¶", "†", "‡", "€", "£", "¥", "¢", "½", "¼", "¾", "²", "³", "☐", "☑", "✓", "✗", "★", "♥"]

var _font_opt: OptionButton
var _size_opt: OptionButton
var _style_btns: Dictionary = {}
var _sp_il: SpinBox
var _sp_ir: SpinBox
var _sp_sb: SpinBox
var _sp_sa: SpinBox
var _painter: Dictionary = {}
var _find_win: Window
var _find_edit: LineEdit
var _rep_edit: LineEdit
var _find_case: CheckBox
var _find_whole: CheckBox
var _rep_row: HBoxContainer
var _cmt_cursor := -1
var _speaking := false


# ================================================================= ribbon
func _fill_ribbon() -> void:
	_build_home()
	_build_insert()
	_build_draw()
	_build_design()
	_build_layout()
	_build_references()
	_build_mailings()
	_build_review()
	_build_view()
	_build_developer()
	_build_help()


func _build_home() -> void:
	var pg := _make_page("Home")
	var g := _group(pg, "Clipboard")
	_big(g, "Paste", "paste", "ActionPaste")
	var s := _stack(g)
	_small(s, "Cut", "cut")
	_small(s, "Copy", "copy")
	_small(s, "Format Painter", "painter")
	g = _group(pg, "Font")
	s = _stack(g)
	var r1 := _hrow(s)
	var names: Array = FONTS.duplicate()
	var sys := OS.get_system_fonts()
	if sys.size() > 0:
		var extra: Array = []
		for f in sys:
			if not names.has(f) and extra.size() < 150:
				extra.append(f)
		extra.sort()
		names.append_array(extra)
	_font_opt = _opt(r1, names, "set_font", 150)
	var sz_items: Array = []
	for z in SIZES:
		sz_items.append(("%d" % int(z)) if z == floorf(z) else str(z))
	_size_opt = _opt(r1, sz_items, "set_size", 64)
	_small(r1, "A+", "grow", "", "Increase font size")
	_small(r1, "A-", "shrink", "", "Decrease font size")
	_menu(r1, "Aa", [["UPPERCASE", "case:upper"], ["lowercase", "case:lower"], ["Capitalize Each Word", "case:title"], ["Sentence case", "case:sentence"], ["tOGGLE cASE", "case:toggle"]])
	_small(r1, "Clear", "clear_fmt", "", "Clear all formatting")
	var r2 := _hrow(s)
	_tog_btn(r2, "B", "b", "Bold (Ctrl+B)")
	_tog_btn(r2, "I", "i", "Italic (Ctrl+I)")
	_tog_btn(r2, "U", "u", "Underline (Ctrl+U)")
	_tog_btn(r2, "S", "s", "Strikethrough")
	_tog_btn(r2, "x₂", "sub", "Subscript (Ctrl+=)")
	_tog_btn(r2, "x²", "sup", "Superscript (Ctrl+Shift+=)")
	_small(r2, "Effects", "text_effects")
	_color_btn(r2, "highlight", Color("ffff00"), "Text highlight colour")
	_color_btn(r2, "font_color", Color("c00000"), "Font colour")
	g = _group(pg, "Paragraph")
	s = _stack(g)
	r1 = _hrow(s)
	_tog_btn(r1, "•", "", "Bullets", "bullets")
	_tog_btn(r1, "1.", "", "Numbering", "numbering")
	_small(r1, "Multilevel", "multilevel")
	_small(r1, "<-", "indent_dec", "", "Decrease indent")
	_small(r1, "->", "indent_inc", "", "Increase indent")
	_small(r1, "Sort", "sort")
	_tog_btn(r1, "¶", "", "Show / hide paragraph marks", "show_marks")
	r2 = _hrow(s)
	_tog_btn(r2, "L", "", "Align left (Ctrl+L)", "align:l")
	_tog_btn(r2, "C", "", "Center (Ctrl+E)", "align:c")
	_tog_btn(r2, "R", "", "Align right (Ctrl+R)", "align:r")
	_tog_btn(r2, "J", "", "Justify (Ctrl+J)", "align:j")
	_menu(r2, "Spacing", [["1.0", "line_spacing:1.0"], ["1.15", "line_spacing:1.15"], ["1.5", "line_spacing:1.5"], ["2.0", "line_spacing:2.0"], ["3.0", "line_spacing:3.0"]])
	_color_btn(r2, "shading", Color("d9e2f3"), "Shading")
	_small(r2, "Borders", "borders")
	g = _group(pg, "Styles")
	for st in ["Normal", "No Spacing", "Heading 1", "Title", "Heading 2", "Subtitle"]:
		var b := _big(g, st, "style:" + st)
		b.custom_minimum_size = Vector2(76, 70)
		_style_btns[st] = b
	g = _group(pg, "Editing")
	s = _stack(g)
	_small(s, "Find", "find")
	_small(s, "Replace", "replace")
	_menu(s, "Select", [["Select All", "select_all"]])
	g = _group(pg, "Voice")
	_big(g, "Dictate", "dictate")
	g = _group(pg, "Editor")
	_big(g, "Editor", "spelling")


func _build_insert() -> void:
	var pg := _make_page("Insert")
	var g := _group(pg, "Pages")
	var s := _stack(g)
	_small(s, "Cover Page", "cover_page")
	_small(s, "Blank Page", "blank_page")
	_small(s, "Page Break", "page_break")
	g = _group(pg, "Tables")
	_menu(g, "Table", [["Insert Table...", "table"], ["Edit Table Text...", "edit_block"], ["Add Row", "table_row"], ["Add Column", "table_col"], ["Delete Row", "table_del_row"], ["Delete Column", "table_del_col"]], true)
	g = _group(pg, "Illustrations")
	_big(g, "Pictures", "pictures", "Image")
	s = _stack(g)
	_small(s, "Shapes", "shapes")
	_small(s, "Icons", "icons")
	_small(s, "SmartArt", "smartart")
	_small(s, "Chart", "chart")
	g = _group(pg, "Links")
	s = _stack(g)
	_small(s, "Link", "link")
	_small(s, "Bookmark", "bookmark")
	_small(s, "Cross-reference", "cross_reference")
	g = _group(pg, "Comments")
	_big(g, "Comment", "new_comment")
	g = _group(pg, "Header & Footer")
	s = _stack(g)
	_small(s, "Header", "header")
	_small(s, "Footer", "footer")
	_menu(s, "Page Number", [["Top, left", "page_number:top_l"], ["Top, center", "page_number:top_c"], ["Top, right", "page_number:top_r"], ["Bottom, left", "page_number:bottom_l"], ["Bottom, center", "page_number:bottom_c"], ["Bottom, right", "page_number:bottom_r"], "-", ["Remove page numbers", "page_number:none"]])
	g = _group(pg, "Text")
	s = _stack(g)
	_small(s, "Text Box", "text_box")
	_menu(s, "Quick Parts", [["Author", "quick:author"], ["Date", "quick:date"], ["Time", "quick:time"], ["File name", "quick:file"], ["Page number field", "quick:page"]])
	_small(s, "WordArt", "wordart")
	_small(s, "Drop Cap", "drop_cap")
	g = _group(pg, "Symbols")
	s = _stack(g)
	_small(s, "Equation", "equation")
	_small(s, "Symbol", "symbol")


func _build_draw() -> void:
	var pg := _make_page("Draw")
	var g := _group(pg, "Tools")
	for t in [["Select", "ink_select"], ["Lasso", "ink_lasso"], ["Eraser", "ink_eraser"], ["Pen", "ink_pen"], ["Pencil", "ink_pencil"], ["Highlighter", "ink_highlighter"], ["Add Pen", "ink_add_pen"]]:
		_big(g, String(t[0]), String(t[1]))
	g = _group(pg, "Pen")
	var ps := _stack(g)
	var pr := _hrow(ps)
	var pl := Label.new()
	pl.text = "Colour"
	pr.add_child(pl)
	_color_btn(pr, "ink_color", Color("1f1f1f"), "Pen colour")
	_spin(ps, "Width", "ink_width", 0.5, 40.0, 0.5, 2.5)
	g = _group(pg, "Convert")
	var s := _stack(g)
	_small(s, "Ink to Shape", "ink_shape")
	_small(s, "Ink to Math", "ink_math")
	g = _group(pg, "Insert")
	_big(g, "Drawing Canvas", "ink_canvas")
	g = _group(pg, "Replay")
	_big(g, "Ink Replay", "ink_replay")


func _build_design() -> void:
	var pg := _make_page("Design")
	var g := _group(pg, "Document Formatting")
	var items: Array = []
	for t in THEMES:
		items.append([String(t), "theme:" + String(t)])
	_menu(g, "Themes", items, true)
	for st in ["Default", "Elegant", "Lines", "Minimal", "Shaded", "Casual", "Black & White"]:
		var b := _big(g, st, "styleset:" + st)
		b.custom_minimum_size = Vector2(74, 70)
	_menu(g, "Colors", [["Blue", "colors:2f5496,2f5496,1f3763"], ["Green", "colors:38761d,38761d,274e13"], ["Red", "colors:c00000,c00000,7f0000"], ["Purple", "colors:674ea7,674ea7,351c75"], ["Grayscale", "colors:404040,404040,202020"]], true)
	var fonts: Array = []
	for f in ["Calibri", "Arial", "Times New Roman", "Georgia", "Verdana", "Cambria", "Courier New"]:
		fonts.append([f, "fonts:" + f])
	_menu(g, "Fonts", fonts, true)
	_menu(g, "Paragraph Spacing", [["Default", "pspacing:default"], ["No Paragraph Space", "pspacing:none"], ["Compact", "pspacing:compact"], ["Relaxed", "pspacing:relaxed"], ["Double", "pspacing:double"]], true)
	_big(g, "Effects", "theme_effects")
	_big(g, "Set as Default", "set_default")
	g = _group(pg, "Page Background")
	_big(g, "Watermark", "watermark")
	var s := _stack(g)
	var r := _hrow(s)
	var lb := Label.new()
	lb.text = "Page Color"
	r.add_child(lb)
	_color_btn(r, "page_color", Color.WHITE, "Page color")
	_chk(s, "Page Borders", "page_borders", false)


func _build_layout() -> void:
	var pg := _make_page("Layout")
	var g := _group(pg, "Page Setup")
	_big(g, "Text Direction", "text_direction")
	var mi: Array = []
	for m in MARGINS:
		mi.append([String(m), "margins:" + String(m)])
	_menu(g, "Margins", mi, true)
	_menu(g, "Orientation", [["Portrait", "orientation:portrait"], ["Landscape", "orientation:landscape"]], true)
	var pi: Array = []
	for p in Doc.PAPER:
		pi.append([String(p), "paper:" + String(p)])
	_menu(g, "Size", pi, true)
	_big(g, "Columns", "columns")
	_menu(g, "Breaks", [["Page Break", "page_break"], ["Column Break", "column_break"], ["Section Break", "section_break"]], true)
	var s := _stack(g)
	_chk(s, "Line Numbers", "line_numbers", false)
	_small(s, "Hyphenation", "hyphenation")
	g = _group(pg, "Paragraph")
	s = _stack(g)
	_sp_il = _spin(s, "Indent Left", "indent_left", 0, 10, 0.1, 0)
	_sp_ir = _spin(s, "Right", "indent_right", 0, 10, 0.1, 0)
	s = _stack(g)
	_sp_sb = _spin(s, "Spacing Before", "space_before", 0, 200, 1, 0)
	_sp_sa = _spin(s, "After", "space_after", 0, 200, 1, 8)
	g = _group(pg, "Arrange")
	for t in [["Position", "arr_position"], ["Wrap Text", "arr_wrap"], ["Bring Forward", "arr_forward"], ["Send Backward", "arr_backward"], ["Selection Pane", "arr_selection"]]:
		_big(g, String(t[0]), String(t[1]))


func _build_references() -> void:
	var pg := _make_page("References")
	var g := _group(pg, "Table of Contents")
	_menu(g, "Table of Contents", [["Automatic Table", "toc"]], true)
	var s := _stack(g)
	_menu(s, "Add Text", [["Level 1", "add_text:1"], ["Level 2", "add_text:2"], ["Level 3", "add_text:3"], ["Do Not Show in Table", "add_text:0"]])
	_small(s, "Update Table", "update_toc")
	g = _group(pg, "Footnotes")
	_big(g, "Insert Footnote", "footnote")
	s = _stack(g)
	_small(s, "Insert Endnote", "endnote")
	_small(s, "Next Footnote", "next_footnote")
	_small(s, "Show Notes", "show_notes")
	g = _group(pg, "Research")
	_big(g, "Researcher", "researcher")
	g = _group(pg, "Citations & Bibliography")
	_big(g, "Insert Citation", "citation")
	s = _stack(g)
	_small(s, "Manage Sources", "manage_sources")
	var r := _hrow(s)
	var lb := Label.new()
	lb.text = "Style:"
	r.add_child(lb)
	_opt(r, ["APA", "MLA", "Chicago"], "cite_style", 90)
	_small(s, "Bibliography", "bibliography")
	g = _group(pg, "Captions")
	_big(g, "Insert Caption", "caption")
	s = _stack(g)
	_small(s, "Table of Figures", "table_figures")
	_small(s, "Cross-reference", "cross_reference")
	g = _group(pg, "Index")
	s = _stack(g)
	_small(s, "Mark Entry", "index_mark")
	_small(s, "Insert Index", "index")
	g = _group(pg, "Table of Authorities")
	_big(g, "Table of Authorities", "authorities")


func _build_mailings() -> void:
	var pg := _make_page("Mailings")
	var g := _group(pg, "Create")
	_big(g, "Envelopes", "envelopes")
	_big(g, "Labels", "labels")
	g = _group(pg, "Start Mail Merge")
	_big(g, "Start Mail Merge", "start_merge")
	var s := _stack(g)
	_small(s, "Select Recipients", "select_recipients")
	_small(s, "Edit Recipient List", "edit_recipients")
	g = _group(pg, "Write & Insert Fields")
	_big(g, "Highlight Merge Fields", "highlight_fields")
	s = _stack(g)
	_small(s, "Address Block", "address_block")
	_small(s, "Greeting Line", "greeting_line")
	_small(s, "Insert Merge Field", "merge_field")
	_small(s, "Rules", "merge_rules")
	_small(s, "Match Fields", "match_fields")
	g = _group(pg, "Preview Results")
	_big(g, "Preview Results", "preview_merge")
	s = _stack(g)
	var pv := _hrow(s)
	_small(pv, "<", "preview_prev", "", "Previous record")
	_small(pv, ">", "preview_next", "", "Next record")
	_small(s, "Find Recipient", "find_recipient")
	_small(s, "Check for Errors", "merge_check")
	g = _group(pg, "Finish")
	_big(g, "Finish & Merge", "finish_merge")


func _build_review() -> void:
	var pg := _make_page("Review")
	var g := _group(pg, "Proofing")
	_big(g, "Spelling & Grammar", "spelling")
	var s := _stack(g)
	_small(s, "Thesaurus", "thesaurus")
	_small(s, "Word Count", "word_count")
	g = _group(pg, "Speech")
	_big(g, "Read Aloud", "read_aloud")
	g = _group(pg, "Accessibility")
	_big(g, "Check Accessibility", "accessibility")
	g = _group(pg, "Language")
	s = _stack(g)
	_small(s, "Translate", "translate")
	_small(s, "Language", "language")
	g = _group(pg, "Comments")
	_big(g, "New Comment", "new_comment")
	s = _stack(g)
	_small(s, "Delete", "delete_comment")
	_small(s, "Previous", "prev_comment")
	_small(s, "Next", "next_comment")
	_small(s, "Show Comments", "show_comments_pane")
	g = _group(pg, "Tracking")
	_big(g, "Track Changes", "track_changes")
	s = _stack(g)
	_small(s, "All Markup", "all_markup")
	_small(s, "Reviewing Pane", "reviewing_pane")
	g = _group(pg, "Changes")
	_big(g, "Accept", "accept_change")
	_big(g, "Reject", "reject_change")
	s = _stack(g)
	_small(s, "Previous", "prev_change")
	_small(s, "Next", "next_change")
	_small(s, "Accept All", "accept_all")
	_small(s, "Reject All", "reject_all")
	g = _group(pg, "Compare")
	_big(g, "Compare", "compare")
	g = _group(pg, "Protect")
	s = _stack(g)
	_small(s, "Block Authors", "block_authors")
	_small(s, "Restrict Editing", "restrict_editing")
	g = _group(pg, "Ink")
	_big(g, "Hide Ink", "hide_ink")


func _build_view() -> void:
	var pg := _make_page("View")
	var g := _group(pg, "Views")
	_big(g, "Read Mode", "view_read")
	_big(g, "Print Layout", "view_print")
	_big(g, "Web Layout", "view_web")
	var s := _stack(g)
	_small(s, "Outline", "view_outline")
	_small(s, "Draft", "view_draft")
	g = _group(pg, "Immersive")
	_big(g, "Focus", "focus")
	_big(g, "Immersive Reader", "immersive")
	g = _group(pg, "Page Movement")
	s = _stack(g)
	_small(s, "Vertical", "page_vertical")
	_small(s, "Side to Side", "page_side")
	g = _group(pg, "Show")
	s = _stack(g)
	_chk(s, "Ruler", "ruler", true)
	_chk(s, "Gridlines", "gridlines", false)
	_chk(s, "Navigation Pane", "nav_pane", false)
	_small(s, "Hide White Space", "hide_white")
	g = _group(pg, "Zoom")
	_big(g, "Zoom", "zoom_dialog")
	_big(g, "100%", "zoom_100")
	s = _stack(g)
	_small(s, "Zoom In", "zoom_in")
	_small(s, "Zoom Out", "zoom_out")
	g = _group(pg, "Fit")
	s = _stack(g)
	_small(s, "One Page", "zoom_one_page")
	_small(s, "Multiple Pages", "zoom_multi")
	_small(s, "Page Width", "zoom_width")
	g = _group(pg, "Dark")
	_big(g, "Switch Modes", "dark_mode")
	_big(g, "Interface Theme", "interface_theme")
	g = _group(pg, "Window")
	s = _stack(g)
	_small(s, "New Window", "new_window")
	_small(s, "Arrange All", "arrange_all")
	_small(s, "Split", "split_window")
	g = _group(pg, "Macros")
	_big(g, "Macros", "macros")
	g = _group(pg, "Templates")
	_big(g, "Templates", "templates")


func _build_developer() -> void:
	var pg := _make_page("Developer")
	var g := _group(pg, "Controls")
	var s := _stack(g)
	_small(s, "Check Box Content Control", "checkbox_control")
	_small(s, "Rich Text Content Control", "rich_control")
	_small(s, "Date Picker Control", "date_control")
	_small(s, "Drop-Down List Control", "list_control")
	_big(g, "Design Mode", "design_mode")
	_big(g, "Properties", "properties")


func _build_help() -> void:
	var pg := _make_page("Help")
	var g := _group(pg, "Help")
	_big(g, "Help", "help")
	_big(g, "Commands", "list_commands")
	_big(g, "About", "about")


# ================================================================= keeping the ribbon in step
func _sync_ribbon() -> void:
	if _font_opt == null or page == null or doc == null:
		return
	for k in ["b", "i", "u", "s", "sub", "sup"]:
		var b: Button = _tog.get("toggle:" + k)
		if b != null:
			b.set_pressed_no_signal(page.fmt_all_have(k))
	var p: Dictionary = page.para_at_caret()
	var textp := Doc.is_text(p)
	var st: Dictionary = doc.style(String(p.get("st", "Normal"))) if textp else {}
	var al := String(p.get("al", ""))
	if al == "":
		al = String(st.get("al", "l"))
	for a in ["l", "c", "r", "j"]:
		var ab: Button = _tog.get("align:" + a)
		if ab != null:
			ab.set_pressed_no_signal(a == al)
	if _tog.has("bullets"):
		(_tog["bullets"] as Button).set_pressed_no_signal(String(p.get("li", "")) == "b")
		(_tog["numbering"] as Button).set_pressed_no_signal(String(p.get("li", "")) == "n")
	var f: Dictionary = page.get_fmt()
	var fname := String(f.get("f", ""))
	if fname == "":
		fname = doc.font
	for i in _font_opt.item_count:
		if _font_opt.get_item_text(i) == fname:
			_font_opt.select(i)
			break
	var sz := float(f.get("sz", 0.0))
	if sz <= 0.0:
		sz = float(st.get("sz", 11.0))
	for i in SIZES.size():
		if absf(SIZES[i] - sz) < 0.01:
			_size_opt.select(i)
			break
	for k in _style_btns:
		(_style_btns[k] as Button).modulate = Color(0.7, 0.85, 1.0) if k == String(p.get("st", "")) else Color.WHITE
	if _sp_il != null and textp:
		_sp_il.set_value_no_signal(float(p.get("il", 0.0)) / 96.0)
		_sp_ir.set_value_no_signal(float(p.get("ir", 0.0)) / 96.0)
		_sp_sb.set_value_no_signal(float(p.get("sb", -1.0)) if float(p.get("sb", -1.0)) >= 0.0 else float(st.get("sb", 0.0)))
		_sp_sa.set_value_no_signal(float(p.get("sa", -1.0)) if float(p.get("sa", -1.0)) >= 0.0 else float(st.get("sa", 8.0)))


func _on_caret() -> void:
	super()
	if not _painter.is_empty() and page.has_sel() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var pf := _painter
		_painter = {}
		for k in ["b", "i", "u", "s", "sz", "f", "c", "h"]:
			page.apply_char(k, pf.get(k, null))
		_say("Format painted.")


func _touch() -> void:
	dirty = true
	_update_title()
	page.relayout()
	page.queue_redraw()
	_refresh_side_panes()


# ================================================================= Home handlers
func _c_paste() -> void:
	page.paste()
	page.grab_focus()


func _c_cut() -> void:
	page.cut_sel()


func _c_copy() -> void:
	page.copy_sel()


func _c_painter() -> void:
	_painter = page.get_fmt()
	if _painter.is_empty():
		_painter = {"_": true}
	_say("Format Painter: select the text to paint.")


func _c_set_font(name = "") -> void:
	page.apply_char("f", String(name))
	page.grab_focus()


func _c_set_size(txt = "11") -> void:
	page.apply_char("sz", float(String(txt)))
	page.grab_focus()


func _step_size(dir: int) -> void:
	var f: Dictionary = page.get_fmt()
	var p: Dictionary = page.para_at_caret()
	var sz := float(f.get("sz", 0.0))
	if sz <= 0.0:
		sz = float(doc.style(String(p.get("st", "Normal"))).get("sz", 11.0))
	var pick := sz + float(dir)
	if dir > 0:
		for z in SIZES:
			if z > sz + 0.01:
				pick = z
				break
	else:
		for k in range(SIZES.size() - 1, -1, -1):
			if SIZES[k] < sz - 0.01:
				pick = SIZES[k]
				break
	page.apply_char("sz", pick)


func _c_grow() -> void:
	_step_size(1)


func _c_shrink() -> void:
	_step_size(-1)


func _case_upper(t: String) -> String:
	return t.to_upper()


func _case_lower(t: String) -> String:
	return t.to_lower()


func _case_title(t: String) -> String:
	var out := ""
	var up := true
	for k in t.length():
		var c := t[k]
		out += c.to_upper() if up else c.to_lower()
		up = c == " "
	return out


func _case_sentence(t: String) -> String:
	var out := ""
	var up := true
	for k in t.length():
		var c := t[k]
		out += c.to_upper() if up and c != " " else c.to_lower()
		if c != " ":
			up = c == "." or c == "!" or c == "?"
	return out


func _case_toggle(t: String) -> String:
	var out := ""
	for k in t.length():
		var c := t[k]
		out += c.to_lower() if c != c.to_lower() else c.to_upper()
	return out


func _c_case(mode = "upper") -> void:
	page.map_selection_text(Callable(self, "_case_" + String(mode)))


func _c_clear_fmt() -> void:
	page.clear_formatting()


func _c_toggle(key = "b") -> void:
	page.toggle_char(String(key))
	page.grab_focus()


func _c_font_color(hex = "c00000") -> void:
	page.apply_char("c", String(hex))


func _c_highlight(hex = "ffff00") -> void:
	page.apply_char("h", String(hex))


func _c_bullets() -> void:
	page.toggle_list("b")


func _c_numbering() -> void:
	page.toggle_list("n")


func _c_indent_dec() -> void:
	page.change_indent(-1)


func _c_indent_inc() -> void:
	page.change_indent(1)


func _c_show_marks() -> void:
	page.show_marks = not page.show_marks
	page.queue_redraw()


func _c_sort() -> void:
	Tools.ask(self, "Sort Paragraphs", [{"id": "o", "label": "Order", "type": "option", "options": ["Ascending (A to Z)", "Descending (Z to A)"]}], func(v: Dictionary): page.sort_paragraphs(int(v["o_i"]) == 1))


func _c_align(a = "l") -> void:
	page.apply_para("al", String(a))
	page.grab_focus()


func _c_line_spacing(v = "1.15") -> void:
	page.apply_para("ls", float(String(v)))


func _c_shading(hex = "d9e2f3") -> void:
	page.apply_para("bg", String(hex))


func _c_style(name = "Normal") -> void:
	page.set_style(String(name))
	page.grab_focus()


func _c_select_all() -> void:
	page.select_all()


# ----------------------------------------------------------------- find / replace window
func _open_find(with_replace: bool) -> void:
	if _find_win == null:
		_find_win = Window.new()
		_find_win.title = "Find and Replace"
		_find_win.wrap_controls = true
		_find_win.transient = true
		_find_win.close_requested.connect(func(): _find_win.hide(); page.set_found([]))
		var pc := PanelContainer.new()
		pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_find_win.add_child(pc)
		var v := VBoxContainer.new()
		pc.add_child(v)
		_find_edit = LineEdit.new()
		_find_edit.placeholder_text = "Find what"
		_find_edit.text_submitted.connect(func(_t: String): _find_step(true))
		v.add_child(_find_edit)
		_rep_row = HBoxContainer.new()
		v.add_child(_rep_row)
		_rep_edit = LineEdit.new()
		_rep_edit.placeholder_text = "Replace with"
		_rep_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rep_row.add_child(_rep_edit)
		var opts := HBoxContainer.new()
		v.add_child(opts)
		_find_case = CheckBox.new()
		_find_case.text = "Match case"
		opts.add_child(_find_case)
		_find_whole = CheckBox.new()
		_find_whole.text = "Whole words"
		opts.add_child(_find_whole)
		var btns := HBoxContainer.new()
		v.add_child(btns)
		for e in [["Find Previous", "fp"], ["Find Next", "fn"], ["Replace", "r"], ["Replace All", "ra"]]:
			var b := Button.new()
			b.text = String(e[0])
			b.pressed.connect(_find_action.bind(String(e[1])))
			btns.add_child(b)
		add_child(_find_win)
	_rep_row.visible = with_replace
	if page.has_sel():
		var t := page.selected_text()
		if not t.contains("\n"):
			_find_edit.text = t
	_find_win.popup_centered(Vector2i(430, 190 if with_replace else 150))
	_find_edit.grab_focus()


func _find_step(fwd: bool) -> void:
	if not page.find_next(_find_edit.text, _find_case.button_pressed, _find_whole.button_pressed, fwd):
		_say("No matches for '%s'." % _find_edit.text)
	else:
		_say("%d match(es)." % page.find_all(_find_edit.text, _find_case.button_pressed, _find_whole.button_pressed).size())


func _find_action(which: String) -> void:
	match which:
		"fp":
			_find_step(false)
		"fn":
			_find_step(true)
		"r":
			if page.has_sel() and page.selected_text().to_lower() == _find_edit.text.to_lower():
				page.replace_selection(_rep_edit.text)
			_find_step(true)
		"ra":
			var n := page.replace_all_text(_find_edit.text, _rep_edit.text, _find_case.button_pressed, _find_whole.button_pressed)
			_say("Replaced %d occurrence(s)." % n)


func _c_find() -> void:
	_open_find(false)


func _c_replace() -> void:
	_open_find(true)


# ================================================================= Insert handlers
func _c_cover_page() -> void:
	var t := Doc.new_para("Document title", "Title")
	t["al"] = "c"
	t["sb"] = 200.0
	var s := Doc.new_para("Subtitle", "Subtitle")
	s["al"] = "c"
	var a := Doc.new_para(author)
	a["al"] = "c"
	var d := Doc.new_para(Time.get_date_string_from_system())
	d["al"] = "c"
	var arr: Array = [t, s, a, d, {"kind": "pbreak"}]
	arr.append_array(doc.paras)
	page.replace_doc_paras(arr)


func _c_blank_page() -> void:
	page.insert_page_break()
	page.insert_page_break()


func _c_page_break() -> void:
	page.insert_page_break()


func _c_table() -> void:
	Tools.ask(self, "Insert Table", [{"id": "r", "label": "Rows", "type": "number", "default": "3"}, {"id": "c", "label": "Columns", "type": "number", "default": "3"}], _do_table)


func _do_table(v: Dictionary) -> void:
	var rows := clampi(int(v["r"]), 1, 50)
	var cols := clampi(int(v["c"]), 1, 12)
	var cells: Array = []
	for _r in rows:
		var row: Array = []
		for _c in cols:
			row.append("")
		cells.append(row)
	page.insert_block({"kind": "table", "cells": cells, "hdr": true})


func _table_at_caret() -> Dictionary:
	var p: Dictionary = page.para_at_caret()
	if String(p.get("kind", "")) != "table":
		_say("Click a table first.")
		return {}
	return p


func _c_table_row() -> void:
	var p := _table_at_caret()
	if p.is_empty():
		return
	page.push_undo()
	var row: Array = []
	for _c in (p["cells"][0] as Array).size():
		row.append("")
	(p["cells"] as Array).append(row)
	_touch()


func _c_table_col() -> void:
	var p := _table_at_caret()
	if p.is_empty():
		return
	page.push_undo()
	for row in p["cells"]:
		(row as Array).append("")
	_touch()


func _c_table_del_row() -> void:
	var p := _table_at_caret()
	if p.is_empty() or (p["cells"] as Array).size() < 2:
		return
	page.push_undo()
	(p["cells"] as Array).pop_back()
	_touch()


func _c_table_del_col() -> void:
	var p := _table_at_caret()
	if p.is_empty() or (p["cells"][0] as Array).size() < 2:
		return
	page.push_undo()
	for row in p["cells"]:
		(row as Array).pop_back()
	_touch()


func _c_edit_block(idx = -1) -> void:
	var i := int(idx) if int(idx) >= 0 else page.caret.x
	var p: Dictionary = doc.paras[i]
	var kind := String(p.get("kind", "text"))
	if kind == "table":
		var lines: Array = []
		for row in p["cells"]:
			lines.append("\t".join(PackedStringArray(row)))
		Tools.ask(self, "Edit Table (one row per line, columns separated by Tab)", [{"id": "t", "label": "Cells", "type": "multiline", "default": "\n".join(PackedStringArray(lines)), "width": 520, "height": 220}], _do_edit_table.bind(i), "Apply", Vector2i(620, 0))
	elif kind == "image":
		Tools.ask(self, "Picture", [{"id": "w", "label": "Width (px)", "type": "number", "default": str(int(p.get("w", 320)))}, {"id": "alt", "label": "Alt text", "type": "text", "default": String(p.get("alt", ""))}], _do_edit_image.bind(i))
	else:
		_say("Double-click a table or picture to edit it.")


func _do_edit_table(v: Dictionary, i: int) -> void:
	var p: Dictionary = doc.paras[i]
	page.push_undo()
	var cells: Array = []
	for line in String(v["t"]).split("\n"):
		cells.append(Array(line.split("\t")))
	if cells.is_empty():
		return
	p["cells"] = cells
	_touch()


func _do_edit_image(v: Dictionary, i: int) -> void:
	var p: Dictionary = doc.paras[i]
	page.push_undo()
	p["w"] = maxf(float(v["w"]), 16.0)
	p["alt"] = String(v["alt"])
	_touch()


func _c_pictures() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp ; Pictures"]), "", _insert_picture)


func _insert_picture(p: String) -> void:
	var img := Image.load_from_file(p)
	if img == null or img.is_empty():
		Tools.info(self, "Pictures", "Could not read that picture.")
		return
	if img.get_width() > 1600:
		img.resize(1600, int(1600.0 * float(img.get_height()) / float(img.get_width())))
	var data := Marshalls.raw_to_base64(img.save_png_to_buffer())
	page.insert_block({"kind": "image", "data": data, "w": minf(float(img.get_width()), 420.0), "al": "", "alt": ""})


func _c_link() -> void:
	var sel := page.selected_text() if page.has_sel() else ""
	Tools.ask(self, "Insert Link", [{"id": "t", "label": "Text to display", "type": "text", "default": sel}, {"id": "u", "label": "Address", "type": "text", "default": "https://"}], _do_link)


func _do_link(v: Dictionary) -> void:
	var url := String(v["u"]).strip_edges()
	if url == "":
		return
	if page.has_sel():
		page.apply_char("url", url)
	else:
		page.pending["url"] = url
		page.type_text(String(v["t"]) if String(v["t"]) != "" else url)


func _c_bookmark() -> void:
	Tools.ask(self, "Bookmark", [{"id": "n", "label": "Name", "type": "text"}], func(v: Dictionary): doc.bookmarks[String(v["n"])] = page.caret.x; _say("Bookmark added."))


func _c_new_comment() -> void:
	Tools.ask(self, "New Comment", [{"id": "t", "label": "Comment", "type": "multiline", "default": "", "width": 340, "height": 90}], _do_comment)


func _do_comment(v: Dictionary) -> void:
	if String(v["t"]).strip_edges() == "":
		return
	doc.comments.append({"p": page.caret.x, "o": page.caret.y, "text": String(v["t"]), "author": author, "time": Time.get_datetime_string_from_system()})
	_comment_box.visible = true
	_touch()


func _c_header() -> void:
	Tools.ask(self, "Header", [{"id": "t", "label": "Text", "type": "text", "default": doc.header, "hint": "{page} {pages} {title} {author}"}], func(v: Dictionary): doc.header = String(v["t"]); _touch())


func _c_footer() -> void:
	Tools.ask(self, "Footer", [{"id": "t", "label": "Text", "type": "text", "default": doc.footer, "hint": "{page} {pages} {title} {author}"}], func(v: Dictionary): doc.footer = String(v["t"]); _touch())


func _c_page_number(spec = "none") -> void:
	var s := String(spec)
	if s == "none":
		doc.page_numbers = ""
	else:
		var parts := s.split("_")
		doc.page_numbers = parts[0]
		doc.page_num_align = parts[1]
	_touch()


func _c_quick(what = "author") -> void:
	match String(what):
		"author":
			page.type_text(author)
		"date":
			page.type_text(Time.get_date_string_from_system())
		"time":
			page.type_text(Time.get_time_string_from_system().substr(0, 5))
		"file":
			page.type_text(path.get_file() if path != "" else "Document1")
		"page":
			page.type_text(str(page.current_page()))


func _c_equation() -> void:
	Tools.ask(self, "Equation", [{"id": "t", "label": "Equation text", "type": "text", "hint": "E = mc²"}], _do_equation)


func _do_equation(v: Dictionary) -> void:
	var p := Doc.new_para(String(v["t"]), "Normal", {"i": true})
	p["al"] = "c"
	page.insert_block(p)


func _c_symbol() -> void:
	Tools.pick_list(self, "Symbol", SYMBOLS, func(_i: int, label: String): page.type_text(label), "Insert", Vector2i(360, 380))


# ================================================================= Design handlers
func _set_heading_colors(h1: String, h2: String, h3: String) -> void:
	doc.style_over["Heading 1"] = {"c": h1}
	doc.style_over["Heading 2"] = {"c": h2}
	doc.style_over["Heading 3"] = {"c": h3}
	_touch()


func _c_theme(name = "Office") -> void:
	var t: Dictionary = THEMES.get(String(name), THEMES["Office"])
	doc.font = String(t["font"])
	_set_heading_colors(String(t["h1"]), String(t["h2"]), String(t["h3"]))


func _c_colors(spec = "2f5496,2f5496,1f3763") -> void:
	var c := String(spec).split(",")
	_set_heading_colors(c[0], c[1], c[2])


func _c_fonts(name = "Calibri") -> void:
	doc.font = String(name)
	_touch()


func _c_pspacing(kind = "default") -> void:
	match String(kind):
		"default":
			doc.style_over.erase("Normal")
		"none":
			doc.style_over["Normal"] = {"sa": 0.0, "ls": 1.0}
		"compact":
			doc.style_over["Normal"] = {"sa": 4.0, "ls": 1.08}
		"relaxed":
			doc.style_over["Normal"] = {"sa": 12.0, "ls": 1.3}
		"double":
			doc.style_over["Normal"] = {"sa": 8.0, "ls": 2.0}
	_touch()


func _c_styleset(name = "Default") -> void:
	var o: Dictionary = {}
	match String(name):
		"Elegant":
			o = {"Title": {"al": "c", "sz": 30.0}, "Heading 1": {"al": "c", "c": "404040"}, "Heading 2": {"c": "595959"}}
		"Lines":
			o = {"Heading 1": {"c": "1f3763", "sz": 18.0, "b": true}, "Heading 2": {"c": "1f3763", "b": true}}
		"Minimal":
			o = {"Heading 1": {"sz": 14.0, "c": "202020", "b": true}, "Heading 2": {"sz": 12.0, "c": "202020", "b": true}, "Title": {"sz": 22.0}}
		"Shaded":
			o = {"Heading 1": {"c": "7030a0", "sz": 17.0}, "Title": {"c": "2f5496", "sz": 32.0}}
		"Casual":
			o = {"Heading 1": {"c": "c55a11", "sz": 18.0}, "Heading 2": {"c": "c55a11"}, "Normal": {"sa": 10.0, "ls": 1.3}}
		"Black & White":
			o = {"Heading 1": {"c": "000000"}, "Heading 2": {"c": "000000"}, "Heading 3": {"c": "000000"}, "Title": {"c": "000000"}, "Subtitle": {"c": "404040"}}
	doc.style_over = o
	_touch()


func _c_watermark() -> void:
	Tools.ask(self, "Watermark", [{"id": "t", "label": "Text (empty removes it)", "type": "text", "default": doc.watermark}], func(v: Dictionary): doc.watermark = String(v["t"]); _touch())


func _c_page_color(hex = "ffffff") -> void:
	doc.page_color = String(hex)
	_touch()


func _c_page_borders(on = false) -> void:
	doc.page_border = bool(on)
	_touch()


# ================================================================= Layout handlers
func _c_margins(name = "Normal") -> void:
	var m: Array = MARGINS.get(String(name), MARGINS["Normal"])
	doc.setup["ml"] = float(m[0])
	doc.setup["mr"] = float(m[1])
	doc.setup["mt"] = float(m[2])
	doc.setup["mb"] = float(m[3])
	_touch()


func _c_orientation(o = "portrait") -> void:
	doc.apply_orientation(String(o))
	_touch()


func _c_paper(name = "Letter") -> void:
	doc.apply_paper(String(name))
	_touch()


func _c_line_numbers(on = false) -> void:
	doc.line_numbers = bool(on)
	_touch()


func _c_indent_left(v = 0.0) -> void:
	page.apply_para("il", float(v) * 96.0)


func _c_indent_right(v = 0.0) -> void:
	page.apply_para("ir", float(v) * 96.0)


func _c_space_before(v = 0.0) -> void:
	page.apply_para("sb", float(v))


func _c_space_after(v = 8.0) -> void:
	page.apply_para("sa", float(v))


# ================================================================= References handlers
func _toc_build(at: int) -> void:
	var arr: Array = [Doc.new_para("Table of Contents", "Normal", {"b": true, "sz": 14.0})]
	for h in page.outline():
		var line := Doc.new_para("  ".repeat(int(h["level"]) - 1) + String(h["text"]))
		arr.append(line)
	for p in arr:
		p["toc"] = true
	for k in arr.size():
		doc.paras.insert(at + k, arr[k])
	page.relayout()
	var n := 1
	for h in page.outline():
		var q: Dictionary = doc.paras[at + n]
		var t := Doc.para_text(q)
		q["runs"] = [Doc.new_run("%s   ....   %d" % [t, page.page_of_para(int(h["p"]))], {})]
		n += 1
	page.relayout()


func _toc_clear() -> int:
	var first := -1
	for i in range(doc.paras.size() - 1, -1, -1):
		if bool((doc.paras[i] as Dictionary).get("toc", false)):
			doc.paras.remove_at(i)
			first = i
	if doc.paras.is_empty():
		doc.paras.append(Doc.new_para())
	return first


func _c_toc() -> void:
	page.push_undo()
	var at := _toc_clear()
	if at < 0:
		at = page.caret.x
	_toc_build(clampi(at, 0, doc.paras.size()))
	_touch()


func _c_update_toc() -> void:
	var has := false
	for p in doc.paras:
		if bool((p as Dictionary).get("toc", false)):
			has = true
	if not has:
		_say("There is no table of contents yet.")
		return
	_c_toc()


func _c_add_text(level = "1") -> void:
	var l := int(String(level))
	page.set_style("Normal" if l == 0 else "Heading %d" % l)


func _c_footnote() -> void:
	Tools.ask(self, "Insert Footnote", [{"id": "t", "label": "Note text", "type": "text"}], _do_note)


func _c_endnote() -> void:
	_c_footnote()


func _do_note(v: Dictionary) -> void:
	var txt := String(v["t"]).strip_edges()
	if txt == "":
		return
	doc.notes.append(txt)
	var n := doc.notes.size()
	page.pending["sup"] = true
	page.type_text(str(n))
	var np := Doc.new_para("", "Normal")
	np["runs"] = [Doc.new_run(str(n), {"sup": true, "sz": 9.0}), Doc.new_run(" " + txt, {"sz": 9.0})]
	np["note"] = true
	np["sa"] = 0.0
	doc.paras.append(np)
	_touch()


func _note_indices() -> Array:
	var out: Array = []
	for i in doc.paras.size():
		if bool((doc.paras[i] as Dictionary).get("note", false)):
			out.append(i)
	return out


func _c_next_footnote() -> void:
	for i in _note_indices():
		if int(i) > page.caret.x:
			page.goto_para(int(i))
			return
	var n := _note_indices()
	if not n.is_empty():
		page.goto_para(int(n[0]))


func _c_show_notes() -> void:
	var n := _note_indices()
	if n.is_empty():
		_say("No notes in this document.")
	else:
		page.goto_para(int(n[0]))


func _cite_text(s: Dictionary) -> String:
	var a := String(s.get("author", ""))
	var y := String(s.get("year", ""))
	if doc.cite_style == "MLA":
		return "(%s)" % a
	return "(%s, %s)" % [a, y]


func _c_cite_style(name = "APA") -> void:
	doc.cite_style = String(name)


func _c_manage_sources() -> void:
	Tools.ask(self, "Add Source (%d saved)" % doc.sources.size(), [{"id": "author", "label": "Author", "type": "text"}, {"id": "title", "label": "Title", "type": "text"}, {"id": "year", "label": "Year", "type": "text"}, {"id": "publisher", "label": "Publisher", "type": "text"}], _do_source, "Add")


func _do_source(v: Dictionary) -> void:
	if String(v["author"]).strip_edges() == "":
		return
	doc.sources.append({"author": String(v["author"]), "title": String(v["title"]), "year": String(v["year"]), "publisher": String(v["publisher"])})
	_say("Source added (%d)." % doc.sources.size())


func _c_citation() -> void:
	if doc.sources.is_empty():
		_c_manage_sources()
		return
	var labels: Array = []
	for s in doc.sources:
		labels.append("%s (%s) %s" % [s["author"], s["year"], s["title"]])
	Tools.pick_list(self, "Insert Citation", labels, func(i: int, _l: String): page.type_text(_cite_text(doc.sources[i])))


func _c_bibliography() -> void:
	if doc.sources.is_empty():
		_say("Add sources first (Manage Sources).")
		return
	var arr: Array = [Doc.new_para("References", "Heading 1")]
	var sorted: Array = doc.sources.duplicate()
	sorted.sort_custom(func(a, b): return String(a["author"]) < String(b["author"]))
	for s in sorted:
		var line := "%s (%s). %s. %s." % [s["author"], s["year"], s["title"], s["publisher"]]
		if doc.cite_style == "MLA":
			line = "%s. %s. %s, %s." % [s["author"], s["title"], s["publisher"], s["year"]]
		var p := Doc.new_para(line)
		p["fi"] = -36.0
		p["il"] = 36.0
		arr.append(p)
	page.insert_paras_after(arr)


func _c_caption() -> void:
	Tools.ask(self, "Insert Caption", [{"id": "l", "label": "Label", "type": "option", "options": ["Figure", "Table", "Equation"]}, {"id": "t", "label": "Text", "type": "text"}], _do_caption)


func _do_caption(v: Dictionary) -> void:
	var label: String = ["Figure", "Table", "Equation"][int(v["l_i"])]
	var n := 1
	for p in doc.paras:
		if String(p.get("st", "")) == "Caption" and Doc.para_text(p).begins_with(label):
			n += 1
	page.insert_paras_after([Doc.new_para("%s %d%s" % [label, n, (": " + String(v["t"])) if String(v["t"]) != "" else ""], "Caption")])


func _c_table_figures() -> void:
	var arr: Array = [Doc.new_para("Table of Figures", "Heading 2")]
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if String(p.get("st", "")) == "Caption":
			arr.append(Doc.new_para("%s   ....   %d" % [Doc.para_text(p), page.page_of_para(i)]))
	if arr.size() == 1:
		_say("No captions yet.")
		return
	page.insert_paras_after(arr)


# ================================================================= Mailings handlers
func _c_select_recipients() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, PackedStringArray(["*.csv,*.txt ; Comma-separated list"]), "", _load_recipients)


func _load_recipients(p: String) -> void:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return
	var head: PackedStringArray = PackedStringArray()
	var rows: Array = []
	while not f.eof_reached():
		var cols := f.get_csv_line()
		if cols.size() == 1 and cols[0] == "":
			continue
		if head.is_empty():
			head = cols
		else:
			var rec: Dictionary = {}
			for k in head.size():
				rec[head[k]] = cols[k] if k < cols.size() else ""
			rows.append(rec)
	doc.recipients = rows
	_say("%d recipients loaded (%s)." % [rows.size(), ", ".join(head)])


func _c_edit_recipients() -> void:
	if doc.recipients.is_empty():
		_say("Select recipients first.")
		return
	var heads: Array = (doc.recipients[0] as Dictionary).keys()
	var rows: Array = []
	for r in doc.recipients:
		var row: Array = []
		for h in heads:
			row.append(String(r.get(h, "")))
		rows.append(row)
	Tools.table(self, "Recipients", heads, rows)


func _c_merge_field() -> void:
	if doc.recipients.is_empty():
		_say("Select recipients first.")
		return
	var heads: Array = (doc.recipients[0] as Dictionary).keys()
	var labels: Array = []
	for h in heads:
		labels.append(String(h))
	Tools.pick_list(self, "Insert Merge Field", labels, func(_i: int, label: String): page.type_text("«%s»" % label))


# ================================================================= Review handlers
func _c_word_count() -> void:
	var w := doc.word_count()
	Tools.info(self, "Word Count", "Pages: %d\nWords: %d\nCharacters (no spaces): %d\nCharacters (with spaces): %d\nParagraphs: %d" % [page.page_count, int(w["words"]), int(w["chars_ns"]), int(w["chars"]), int(w["paras"])])


func _c_read_aloud() -> void:
	if _speaking:
		DisplayServer.tts_stop()
		_speaking = false
		_say("Stopped reading.")
		return
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty():
		_say("No text-to-speech voice is installed on this system.")
		return
	var text := page.selected_text() if page.has_sel() else doc.plain_text()
	DisplayServer.tts_speak(text, voices[0])
	_speaking = true
	_say("Reading aloud. Press Read Aloud again to stop.")


func _c_accessibility() -> void:
	var issues: Array = []
	for i in doc.paras.size():
		var p: Dictionary = doc.paras[i]
		if String(p.get("kind", "text")) == "image" and String(p.get("alt", "")) == "":
			issues.append("Block %d: picture has no alt text (double-click it to add)" % (i + 1))
		if Doc.is_text(p) and int(doc.style(String(p["st"])).get("lvl", 0)) > 0 and Doc.para_len(p) == 0:
			issues.append("Block %d: empty heading" % (i + 1))
	if String(doc.props["title"]) == "":
		issues.append("The document has no title (Developer > Properties)")
	Tools.info(self, "Accessibility Checker", "No issues found." if issues.is_empty() else "\n".join(PackedStringArray(issues)), Vector2i(480, 0))


func _c_delete_comment() -> void:
	var best := -1
	for i in doc.comments.size():
		if int(doc.comments[i]["p"]) == page.caret.x:
			best = i
	if best < 0:
		_say("Put the caret in the commented paragraph first.")
		return
	doc.comments.remove_at(best)
	_touch()


func _step_comment(dir: int) -> void:
	if doc.comments.is_empty():
		_say("No comments.")
		return
	_cmt_cursor = posmod(_cmt_cursor + dir, doc.comments.size())
	page.goto_para(int(doc.comments[_cmt_cursor]["p"]))
	_say("Comment: " + String(doc.comments[_cmt_cursor]["text"]))


func _c_next_comment() -> void:
	_step_comment(1)


func _c_prev_comment() -> void:
	_step_comment(-1)


func _c_show_comments_pane() -> void:
	_comment_box.visible = not _comment_box.visible
	_refresh_side_panes()


func _c_restrict_editing() -> void:
	page.read_only = not page.read_only
	_mode_opt.select(2 if page.read_only else 0)
	_say("Editing is restricted (read-only)." if page.read_only else "Editing allowed.")


# ================================================================= View handlers
func _c_ruler(on = true) -> void:
	_ruler_h.visible = bool(on)
	_ruler_v.visible = bool(on)


func _c_gridlines(on = false) -> void:
	page.show_grid = bool(on)
	page.queue_redraw()


func _c_nav_pane(on = false) -> void:
	_nav.visible = bool(on)
	_refresh_side_panes()


func _c_immersive() -> void:
	_c_view_read()
	_set_zoom(1.3)


func _c_dark_mode() -> void:
	page.dark = not page.dark
	page.relayout()
	page.queue_redraw()


func _c_templates() -> void:
	_bs_show("new")


# ================================================================= Developer / Help handlers
func _c_checkbox_control() -> void:
	page.type_text("☐")


func _c_properties() -> void:
	Tools.ask(self, "Document Properties", [{"id": "title", "label": "Title", "type": "text", "default": String(doc.props["title"])}, {"id": "author", "label": "Author", "type": "text", "default": String(doc.props["author"])}, {"id": "subject", "label": "Subject", "type": "text", "default": String(doc.props["subject"])}, {"id": "keywords", "label": "Keywords", "type": "text", "default": String(doc.props["keywords"])}], _do_props)


func _do_props(v: Dictionary) -> void:
	for k in ["title", "author", "subject", "keywords"]:
		doc.props[k] = String(v[k])
	_touch()


func _c_help() -> void:
	Tools.info(self, "DazCraft Help", "Type in the page, select text with the mouse or Shift+arrows, and use the ribbon to format it.\n\nShortcuts: Ctrl+B/I/U, Ctrl+L/E/R/J (align), Ctrl+Z/Y, Ctrl+F/H (find / replace), Ctrl+Enter (page break), Ctrl+S, Ctrl+O, Ctrl+N.\n\nType a command name in 'Search commands and help' to run it. Buttons that are not built yet say so in the status bar.", Vector2i(520, 0))


func _c_about() -> void:
	_bs_show("about")
	_backstage.show()


func _c_list_commands() -> void:
	var labels: Array = []
	for e in _palette:
		labels.append(String(e[0]))
	Tools.pick_list(self, "All commands", labels, func(i: int, _l: String): _run(String(_palette[i][1])), "Run", Vector2i(440, 460))
