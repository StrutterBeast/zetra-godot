@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Zia (formerly PdfCraft): lay out pages and write real PDF files (the "make a PDF" half of Acrobat, written from scratch).
## Pages hold text, rectangles, lines and images. Export writes a standard PDF 1.4 file using the built-in
## PDF fonts (Helvetica, Helvetica Bold, Times, Courier), so no fonts are embedded.
## Also: PDF Info reads the page count and title of an existing PDF.
## Godot cannot draw PDFs, so there is no viewer and no editing of existing PDF pages.
## v2.4.0: the window now follows an Acrobat-style layout (tabs, Menu, All tools / Read / Edit / Convert / E-Sign,
## command search, floating tool strip, icon sidebar, page and zoom controls). The PDF writer is unchanged.

const PAGE_SIZES := {"A4": Vector2(595, 842), "Letter": Vector2(612, 792), "A5": Vector2(420, 595), "Legal": Vector2(612, 1008)}
const FONTS: Array[String] = ["Helvetica", "Helvetica-Bold", "Times-Roman", "Courier"]
const STYLE_KEYS: Array[String] = ["title", "h1", "h2", "body"]
const STYLE_LABELS := {"title": "Title", "h1": "Heading 1", "h2": "Heading 2", "body": "Body"}
const STYLES := {"title": [30.0, "Helvetica-Bold"], "h1": [22.0, "Helvetica-Bold"], "h2": [16.0, "Helvetica-Bold"], "body": [12.0, "Helvetica"]}
const DEFAULT_PATH := "res://craft/untitled.zia"
const COMPRESS_IMAGES := true

var _pages: Array = []        # [{w, h, items: [...]}]
var _page := 0
var _sel := -1
var _zoom := 1.0
var _path := DEFAULT_PATH
var _dialog_mode := ""
var _drag := false
var _drag_last := Vector2.ZERO
var _textures: Dictionary = {}

var _canvas: Control
var _scroll: ScrollContainer
var _page_list: ItemList
var _item_list: ItemList
var _inspector: VBoxContainer
var _size_option: OptionButton
var _landscape: Button
var _path_edit: LineEdit
var _status: Label
var _file_dialog: EditorFileDialog
var _info_dialog: AcceptDialog
var _sign_dialog: ConfirmationDialog
var _sign_edit: LineEdit
var _shell: PanelContainer
var _tab_label: Label
var _light := true
var _dirty := false
var _mode := "all"
var _tool := "select"
var _tool_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _side_buttons: Dictionary = {}
var _side_panel: PanelContainer
var _side_title: Label
var _side_open := ""
var _pn_pages: Control
var _pn_layers: Control
var _pn_props: Control
var _pn_dyn: VBoxContainer
var _pn_dyn_scroll: ScrollContainer
var _toolbar: PanelContainer
var _page_edit: LineEdit
var _page_count: Label
var _zoom_label: Label
var _search: LineEdit
var _commands: Array = []   # [[name, Callable], ...] searched by the "Find tools and commands" box
var _creating := false
var _create_origin := Vector2.ZERO
var _hand_drag := false
var _fitted := false
var _props := {"title": "", "author": "", "subject": "", "keywords": ""}
var _hf := {"header": "", "footer": ""}
var _find_dialog: ConfirmationDialog
var _find_edit: LineEdit
var _repl_edit: LineEdit
var _find_hits: Array = []
var _find_pos := -1
var _hf_dialog: ConfirmationDialog
var _hf_head_edit: LineEdit
var _hf_foot_edit: LineEdit
var _props_dialog: ConfirmationDialog
var _prop_edits: Dictionary = {}
var _range_dialog: ConfirmationDialog
var _range_label: Label
var _range_edit: LineEdit
var _range_mode := ""
var _split_every := 1
var _extract_pages: Array = []
var _edit_box: TextEdit      # inline text editor drawn over the page
var _edit_idx := -1
var _edit_new := false
var _dbl := false
var _theme_dark: Theme


func _get_id() -> String:
	return "zia"


func _get_title() -> String:
	return "Zia"


func _get_icon_name() -> String:
	return "File"


func _register() -> void:
	_build_ui()
	_pages = [_new_page()]
	_refresh_all()
	_clean()


func _close() -> void:
	_end_text_edit()


func _save_changes() -> void:
	_end_text_edit()


func _open(_extra = null) -> void:
	if not _fitted:
		_fitted = true
		_fit_page.call_deferred()


# --- UI (Acrobat-style window) -----------------------------------------------------------------
# Layout: tab strip, then the nav row (Menu, All tools / Read / Edit / Convert / E-Sign, command search),
# then the page area with a floating tool strip on the left and an icon sidebar on the right
# (page number, zoom, fit, rotate). Light by default; the sun button switches to a dark look.

const PAL := {
	"shell": [Color("f6f6f7"), Color("2a2c31")],
	"tab": [Color("e4e4e7"), Color("202226")],
	"pill": [Color("f6f6f7"), Color("2a2c31")],
	"nav": [Color("f6f6f7"), Color("2a2c31")],
	"side": [Color("fbfbfc"), Color("26282c")],
	"strip": [Color("fbfbfc"), Color("26282c")],
	"tool": [Color.WHITE, Color("32343a")],
	"stage": [Color("e9e9eb"), Color("17181b")],
	"foot": [Color("e4e4e7"), Color("202226")],
}
const SIDE_TITLES := {
	"pages": "Pages", "layers": "Layers (items on this page)", "props": "Properties", "comments": "Comments",
	"bookmarks": "Bookmarks", "attachments": "Attachments", "signatures": "Signatures", "tags": "Tags",
	"mode_all": "All tools", "mode_read": "Read", "mode_edit": "Edit", "mode_write": "Write", "mode_convert": "Convert", "mode_esign": "E-Sign",
}

var _styled: Array = []   # [node, palette key, radius, margin x, margin y]
var _theme_light: Theme


func _build_ui() -> void:
	_theme_light = _make_light_theme()
	_theme_dark = _make_dark_theme()
	_commands = _make_commands()

	_shell = _styled_panel("shell", 0, 0, 0)
	_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_shell)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_shell.add_child(root)
	root.add_child(_build_tab_bar())
	root.add_child(_build_nav_bar())
	root.add_child(_build_body())
	root.add_child(_build_footer())

	_file_dialog = EditorFileDialog.new()
	_file_dialog.file_selected.connect(_on_file_picked)
	add_child(_file_dialog)
	_info_dialog = AcceptDialog.new()
	_info_dialog.title = "PDF Info"
	add_child(_info_dialog)
	_sign_dialog = ConfirmationDialog.new()
	_sign_dialog.title = "Add signature"
	_sign_edit = LineEdit.new()
	_sign_edit.placeholder_text = "Type your name"
	_sign_edit.custom_minimum_size.x = 280
	_sign_dialog.add_child(_sign_edit)
	_sign_dialog.confirmed.connect(func() -> void: _add_signature(_sign_edit.text))
	add_child(_sign_dialog)
	_file_dialog.dir_selected.connect(_on_file_picked)
	_build_writing_dialogs()
	_restyle()
	_update_tab()


func _build_tab_bar() -> Control:
	var bar := _styled_panel("tab", 0, 6, 3)
	var row := HBoxContainer.new()
	bar.add_child(row)
	row.add_child(_ibtn("Home", "New blank document", _new_doc, "Home"))
	var pill := _styled_panel("pill", 8, 10, 3)
	_tab_label = Label.new()
	pill.add_child(_tab_label)
	row.add_child(pill)
	row.add_child(_btn("+ Open", _open_project, "Open the project named in the box at the bottom"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	row.add_child(_btn("Light / Dark", _toggle_theme, "Switch between the light and dark look"))
	row.add_child(_ibtn("?", "About Zia", _show_about, "Help"))
	return bar


func _build_nav_bar() -> Control:
	var bar := _styled_panel("nav", 0, 10, 4)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var menu := MenuButton.new()
	menu.text = "Menu"
	menu.flat = true
	_fill_menu(menu.get_popup())
	row.add_child(menu)
	row.add_child(VSeparator.new())
	var group := ButtonGroup.new()
	for m in [["all", "All tools"], ["read", "Read"], ["edit", "Edit"], ["write", "Write"], ["convert", "Convert"], ["esign", "E-Sign"]]:
		var b := Button.new()
		b.text = String(m[1])
		b.toggle_mode = true
		b.flat = true
		b.button_group = group
		b.pressed.connect(_set_mode.bind(String(m[0])))
		row.add_child(b)
		_mode_buttons[String(m[0])] = b
	(_mode_buttons["all"] as Button).set_pressed_no_signal(true)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_search = LineEdit.new()
	_search.placeholder_text = "Find tools and commands      Ctrl+K"
	_search.custom_minimum_size.x = 300
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(_on_search_submitted)
	row.add_child(_search)
	row.add_child(_ibtn("Info", "PDF Info: page count and title of an existing PDF", _pick.bind("info"), "NodeInfo"))
	row.add_child(_ibtn("Save", "Save the project", _save_project, "Save"))
	row.add_child(_ibtn("Print", "Export as PDF (then print it from your PDF viewer)", _pick.bind("export"), "Load"))
	return bar


func _build_body() -> Control:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)

	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(320, 320)
	stage.clip_contents = true
	body.add_child(stage)
	var bg := ColorRect.new()
	stage.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_styled.append([bg, "stage", 0, 0, 0])

	_scroll = ScrollContainer.new()
	stage.add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.focus_mode = Control.FOCUS_ALL
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.draw.connect(_draw_page)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.resized.connect(_canvas.queue_redraw)
	_scroll.add_child(_canvas)

	# Floating tool strip (select, hand, text, highlight, line, image).
	_toolbar = _styled_panel("tool", 10, 4, 6)
	_toolbar.position = Vector2(14, 14)
	var tv := VBoxContainer.new()
	_toolbar.add_child(tv)
	for t in [["select", "Select", "Select and move items", "ToolSelect"], ["hand", "Hand", "Hand: drag to scroll the page", "ToolPan"],
			["text", "T", "Text: click the page to add text", "Font"], ["rect", "Box", "Highlight / box: drag on the page", ""],
			["line", "Line", "Line: drag on the page", ""], ["image", "Image", "Add an image...", "Image"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.flat = true
		b.tooltip_text = String(t[2])
		b.text = String(t[1])
		var ic := _icon(String(t[3]))
		if ic != null:
			b.icon = ic
			b.text = ""
		b.pressed.connect(_tool_pressed.bind(String(t[0])))
		tv.add_child(b)
		_tool_buttons[String(t[0])] = b
	(_tool_buttons["select"] as Button).set_pressed_no_signal(true)
	stage.add_child(_toolbar)

	body.add_child(_build_side_panel())
	body.add_child(_build_side_strip())
	return body


func _build_side_panel() -> Control:
	_side_panel = _styled_panel("side", 0, 8, 6)
	_side_panel.custom_minimum_size.x = 262
	_side_panel.visible = false
	var v := VBoxContainer.new()
	_side_panel.add_child(v)
	_side_title = Label.new()
	_side_title.add_theme_font_size_override("font_size", 15)
	v.add_child(_side_title)

	# Pages
	var pg := VBoxContainer.new()
	pg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pg)
	_pn_pages = pg
	_page_list = ItemList.new()
	_page_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_list.item_selected.connect(_on_page_selected)
	pg.add_child(_page_list)
	var prow := HBoxContainer.new()
	pg.add_child(prow)
	prow.add_child(_btn("+", _add_page, "Add page"))
	prow.add_child(_btn("Copy", _duplicate_page, "Duplicate page"))
	prow.add_child(_btn("↑", _move_page.bind(-1), "Move up"))
	prow.add_child(_btn("↓", _move_page.bind(1), "Move down"))
	prow.add_child(_btn("Del", _delete_page, "Delete page"))
	pg.add_child(_lbl("Page size"))
	_size_option = OptionButton.new()
	for k in PAGE_SIZES.keys():
		_size_option.add_item(String(k))
	_size_option.item_selected.connect(func(_i: int) -> void: _apply_size())
	pg.add_child(_size_option)
	_landscape = Button.new()
	_landscape.text = "Landscape"
	_landscape.toggle_mode = true
	_landscape.toggled.connect(func(_on: bool) -> void: _apply_size())
	pg.add_child(_landscape)

	# Layers
	var ly := VBoxContainer.new()
	ly.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(ly)
	_pn_layers = ly
	ly.add_child(_lbl("Back to front"))
	_item_list = ItemList.new()
	_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_item_list.item_selected.connect(_on_item_selected)
	ly.add_child(_item_list)
	var irow := HBoxContainer.new()
	ly.add_child(irow)
	irow.add_child(_btn("Copy", _duplicate_item))
	irow.add_child(_btn("↑", _move_item.bind(1), "Bring forward"))
	irow.add_child(_btn("↓", _move_item.bind(-1), "Send backward"))
	irow.add_child(_btn("Del", _delete_item))

	# Properties
	var pr := VBoxContainer.new()
	pr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pr)
	_pn_props = pr
	var iscroll := ScrollContainer.new()
	iscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	iscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pr.add_child(iscroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iscroll.add_child(_inspector)

	# Tool lists, comments, bookmarks...
	var dscroll := ScrollContainer.new()
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(dscroll)
	_pn_dyn = VBoxContainer.new()
	_pn_dyn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.add_child(_pn_dyn)
	_pn_dyn_scroll = dscroll
	return _side_panel


func _build_side_strip() -> Control:
	var strip := _styled_panel("strip", 0, 4, 6)
	var v := VBoxContainer.new()
	strip.add_child(v)
	for s in [["comments", "Cm", "Comments", "Comment"], ["bookmarks", "Bk", "Bookmarks", "Bookmark"], ["pages", "Pg", "Pages", "File"],
			["layers", "Ly", "Layers", "Groups"], ["props", "Pr", "Properties", "Tools"], ["attachments", "At", "Attachments", "Load"],
			["signatures", "Sg", "Signatures", "Edit"], ["tags", "#", "Tags", "Tag"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.flat = true
		b.text = String(s[1])
		b.tooltip_text = String(s[2])
		var ic := _icon(String(s[3]))
		if ic != null:
			b.icon = ic
			b.text = ""
		b.pressed.connect(_show_panel.bind(String(s[0])))
		v.add_child(b)
		_side_buttons[String(s[0])] = b
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	# Page number, zoom, fit, rotate.
	_page_edit = LineEdit.new()
	_page_edit.custom_minimum_size.x = 44
	_page_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_edit.text_submitted.connect(func(t: String) -> void: _goto_page(t.to_int() - 1))
	v.add_child(_page_edit)
	_page_count = Label.new()
	_page_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_page_count)
	v.add_child(_ibtn("▲", "Previous page", _step_page.bind(-1)))
	v.add_child(_ibtn("▼", "Next page", _step_page.bind(1)))
	_zoom_label = Label.new()
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_zoom_label)
	v.add_child(_ibtn("Fit", "Fit the page in the window", _fit_page))
	v.add_child(_ibtn("Rot", "Rotate the page (portrait / landscape)", _rotate_page, "Reload"))
	v.add_child(_ibtn("1:1", "Actual size (100%)", _set_zoom.bind(1.0)))
	v.add_child(_ibtn("+", "Zoom in", _zoom_by.bind(1.25), "ZoomMore"))
	v.add_child(_ibtn("-", "Zoom out", _zoom_by.bind(0.8), "ZoomLess"))
	return strip


func _build_footer() -> Control:
	var foot := _styled_panel("foot", 0, 8, 3)
	var row := HBoxContainer.new()
	foot.add_child(row)
	row.add_child(_lbl("Project file"))
	_path_edit = LineEdit.new()
	_path_edit.text = _path
	_path_edit.custom_minimum_size.x = 300
	_path_edit.text_changed.connect(func(t: String) -> void:
		_path = t
		_update_tab())
	row.add_child(_path_edit)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	return foot


# --- Menu (File / Edit / Pages / View / Help) ------------------------------------------------------------

func _fill_menu(popup: PopupMenu) -> void:
	_add_sub(popup, "File", [
		["New", _new_doc], ["Open project", _open_project], ["Save", _save_project], ["Save as...", _pick.bind("saveas")], ["-"],
		["Add image...", _pick.bind("image")], ["Export as PDF...", _pick.bind("export")], ["Export as Word (.docx)...", _pick.bind("docx")], ["PDF Info...", _pick.bind("info")], ["-"],
		["Document properties...", _ask_props], ["Extract pages...", _ask_range.bind("extract")], ["Split document...", _ask_range.bind("split")], ["Combine with project...", _pick.bind("combine")]])
	_add_sub(popup, "Edit", [
		["Add text", _add_item.bind("text")], ["Add rectangle", _add_item.bind("rect")], ["Add line", _add_item.bind("line")], ["-"],
		["Duplicate item", _duplicate_item], ["Delete item", _delete_item], ["Bring forward", _move_item.bind(1)], ["Send backward", _move_item.bind(-1)], ["-"],
		["Add signature...", _ask_signature], ["Add date stamp", _add_date]])
	_add_sub(popup, "Write", [
		["Title", _apply_style.bind("title")], ["Heading 1", _apply_style.bind("h1")], ["Heading 2", _apply_style.bind("h2")], ["Body text", _apply_style.bind("body")], ["-"],
		["Bulleted list", _make_list.bind(false)], ["Numbered list", _make_list.bind(true)], ["Add table", _add_table], ["Table of contents", _make_toc], ["-"],
		["Header and footer...", _ask_header_footer], ["Add page numbers", _add_page_numbers], ["-"],
		["Find and replace...", _ask_find], ["Word count", _word_count]])
	var sizes: Array = []
	for k in PAGE_SIZES.keys():
		sizes.append(["Size: " + String(k), _set_size_named.bind(String(k))])
	_add_sub(popup, "Pages", [
		["Add page", _add_page], ["Duplicate page", _duplicate_page], ["Move up", _move_page.bind(-1)], ["Move down", _move_page.bind(1)], ["Delete page", _delete_page], ["-"],
		["Rotate (portrait / landscape)", _rotate_page], ["-"]] + sizes)
	_add_sub(popup, "View", [
		["Zoom in", _zoom_by.bind(1.25)], ["Zoom out", _zoom_by.bind(0.8)], ["Fit page", _fit_page], ["Actual size", _set_zoom.bind(1.0)], ["-"],
		["Pages panel", _show_panel.bind("pages")], ["Layers panel", _show_panel.bind("layers")], ["Properties panel", _show_panel.bind("props")], ["-"],
		["Light / dark", _toggle_theme]])
	_add_sub(popup, "Help", [["About Zia", _show_about], ["Shortcuts", _show_shortcuts]])


func _add_sub(parent: PopupMenu, title: String, entries: Array) -> void:
	var sub := PopupMenu.new()
	var cbs: Array = []
	for e in entries:
		if String(e[0]) == "-":
			sub.add_separator()
		else:
			sub.add_item(String(e[0]), cbs.size())
			cbs.append(e[1])
	sub.id_pressed.connect(func(id: int) -> void: (cbs[id] as Callable).call())
	parent.add_child(sub)
	parent.add_submenu_node_item(title, sub)


# --- Commands, search, modes, side panels ------------------------------------------------------------------

func _make_commands() -> Array:
	return [
		["New document", _new_doc], ["Open project", _open_project], ["Save project", _save_project], ["Save project as", _pick.bind("saveas")],
		["Export as PDF", _pick.bind("export")], ["PDF Info (read an existing PDF)", _pick.bind("info")],
		["Add text", _add_item.bind("text")], ["Add rectangle / highlight", _add_item.bind("rect")], ["Add line", _add_item.bind("line")], ["Add image", _pick.bind("image")],
		["Add signature", _ask_signature], ["Add date stamp", _add_date],
		["Add page", _add_page], ["Duplicate page", _duplicate_page], ["Delete page", _delete_page], ["Rotate page", _rotate_page],
		["Duplicate item", _duplicate_item], ["Delete item", _delete_item], ["Bring forward", _move_item.bind(1)], ["Send backward", _move_item.bind(-1)],
		["Zoom in", _zoom_by.bind(1.25)], ["Zoom out", _zoom_by.bind(0.8)], ["Fit page", _fit_page], ["Actual size", _set_zoom.bind(1.0)],
		["Style: Title", _apply_style.bind("title")], ["Style: Heading 1", _apply_style.bind("h1")], ["Style: Heading 2", _apply_style.bind("h2")], ["Style: Body text", _apply_style.bind("body")],
		["Bulleted list", _make_list.bind(false)], ["Numbered list", _make_list.bind(true)], ["Add table", _add_table], ["Table of contents", _make_toc],
		["Header and footer...", _ask_header_footer], ["Add page numbers", _add_page_numbers], ["Find and replace...", _ask_find], ["Word count", _word_count],
		["Document properties...", _ask_props], ["Extract pages...", _ask_range.bind("extract")], ["Split document...", _ask_range.bind("split")],
		["Combine with project...", _pick.bind("combine")], ["Export as Word (.docx)...", _pick.bind("docx")],
		["Light / dark look", _toggle_theme], ["About Zia", _show_about],
	]


func _search_hits(t: String) -> Array:
	var q := t.strip_edges().to_lower()
	var out: Array = []
	if q == "":
		return out
	for c in _commands:
		if String(c[0]).to_lower().contains(q):
			out.append(c)
	return out


func _on_search_changed(t: String) -> void:
	if t.strip_edges() == "":
		_set_status("")
		return
	var hits := _search_hits(t)
	if hits.is_empty():
		_set_status("No tool or command matches.")
		return
	var names := PackedStringArray()
	for i in mini(5, hits.size()):
		names.append(String(hits[i][0]))
	_set_status("Enter runs the first match.  Matches: " + ", ".join(names))


func _on_search_submitted(t: String) -> void:
	var hits := _search_hits(t)
	if hits.is_empty():
		_set_status("No tool or command matches '%s'." % t)
		return
	_search.clear()
	(hits[0][1] as Callable).call()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and k.ctrl_pressed and k.keycode == KEY_F and is_visible_in_tree():
		_ask_find()
		get_viewport().set_input_as_handled()
		return
	if k != null and k.pressed and k.ctrl_pressed and k.keycode == KEY_K and is_visible_in_tree():
		_search.grab_focus()
		_search.select_all()
		get_viewport().set_input_as_handled()


func _set_mode(m: String) -> void:
	_mode = m
	for k in ["text", "rect", "line", "image"]:
		(_tool_buttons[k] as Button).visible = m != "read"
	_set_tool("hand" if m == "read" else "select")
	_show_panel("mode_" + m, true)


func _tool_pressed(t: String) -> void:
	if t == "image":
		_pick("image")
		_set_tool("select")
		return
	_set_tool(t)


func _set_tool(t: String) -> void:
	_tool = t
	for k in _tool_buttons:
		(_tool_buttons[k] as Button).set_pressed_no_signal(String(k) == t)
	match t:
		"hand":
			_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
		"text", "rect", "line":
			_canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS
		_:
			_canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _show_panel(panel: String, force: bool = false) -> void:
	if not force and (panel == _side_open or panel == ""):
		_side_open = ""
		_side_panel.visible = false
		for k in _side_buttons:
			(_side_buttons[k] as Button).set_pressed_no_signal(false)
		return
	_side_open = panel
	_side_panel.visible = true
	_pn_pages.visible = panel == "pages"
	_pn_layers.visible = panel == "layers"
	_pn_props.visible = panel == "props"
	var dyn := not (panel in ["pages", "layers", "props"])
	_pn_dyn_scroll.visible = dyn
	_side_title.text = String(SIDE_TITLES.get(panel, panel))
	if dyn:
		_fill_dyn(panel)
	for k in _side_buttons:
		(_side_buttons[k] as Button).set_pressed_no_signal(String(k) == panel)


func _dyn_button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	_pn_dyn.add_child(b)


func _dyn_note(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 230
	_pn_dyn.add_child(l)


func _fill_dyn(panel: String) -> void:
	for c in _pn_dyn.get_children():
		c.queue_free()
	match panel:
		"mode_all":
			for c in _commands:
				_dyn_button(String(c[0]), c[1] as Callable)
		"mode_read":
			_dyn_note("Read: look at the pages. Zia cannot draw existing PDF files, so this shows the document you are building.")
			_dyn_button("Fit page", _fit_page)
			_dyn_button("Actual size", _set_zoom.bind(1.0))
			_dyn_button("Zoom in", _zoom_by.bind(1.25))
			_dyn_button("Zoom out", _zoom_by.bind(0.8))
		"mode_edit":
			_dyn_note("Edit: use the tool strip on the left, or add something to the page:")
			_dyn_button("Add text", _add_item.bind("text"))
			_dyn_button("Add rectangle / highlight", _add_item.bind("rect"))
			_dyn_button("Add line", _add_item.bind("line"))
			_dyn_button("Add image...", _pick.bind("image"))
			_dyn_button("Layers", _show_panel.bind("layers", true))
			_dyn_button("Properties", _show_panel.bind("props", true))
		"mode_write":
			_dyn_note("Write: Word-style tools. Styles apply to the selected text (or add a new line of text).")
			for c in _commands:
				var cn := String(c[0])
				if cn.begins_with("Style:") or cn in ["Bulleted list", "Numbered list", "Add table", "Table of contents", "Header and footer...", "Add page numbers", "Find and replace...", "Word count", "Document properties..."]:
					_dyn_button(cn, c[1] as Callable)
		"mode_convert":
			_dyn_note("Convert: write the document out, or read the page count of another PDF.")
			_dyn_button("Export as PDF...", _pick.bind("export"))
			_dyn_button("PDF Info...", _pick.bind("info"))
			_dyn_button("Save project", _save_project)
			_dyn_button("Open project", _open_project)
			_dyn_button("Export as Word (.docx)...", _pick.bind("docx"))
			_dyn_button("Extract pages...", _ask_range.bind("extract"))
			_dyn_button("Split document...", _ask_range.bind("split"))
			_dyn_button("Combine with project...", _pick.bind("combine"))
		"mode_esign":
			_dyn_note("E-Sign: places your name as a signature line and a date on the page. It is a typed signature, not a certificate-based digital signature.")
			_dyn_button("Add signature...", _ask_signature)
			_dyn_button("Add date stamp", _add_date)
		"comments":
			var n := 0
			for pi in _pages.size():
				var items: Array = _pages[pi]["items"]
				for ii in items.size():
					if String(items[ii]["type"]) == "text":
						n += 1
						_dyn_button("p.%d  %s" % [pi + 1, String(items[ii]["text"]).replace("\n", " ").left(30)], _goto.bind(pi, ii))
			if n == 0:
				_dyn_note("No text on any page yet.")
		"bookmarks":
			for pi in _pages.size():
				var title := "Page %d" % (pi + 1)
				for it in _pages[pi]["items"]:
					if String(it["type"]) == "text":
						title += "  " + String(it["text"]).replace("\n", " ").left(24)
						break
				_dyn_button(title, _goto.bind(pi, -1))
		"attachments":
			var found := 0
			for pi in _pages.size():
				var items: Array = _pages[pi]["items"]
				for ii in items.size():
					if String(items[ii]["type"]) == "image":
						found += 1
						_dyn_button("p.%d  %s" % [pi + 1, String(items[ii]["path"]).get_file()], _goto.bind(pi, ii))
			if found == 0:
				_dyn_note("No images on any page.")
		"signatures":
			_dyn_button("Add signature...", _ask_signature)
			_dyn_button("Add date stamp", _add_date)
		"tags":
			_dyn_note("Tagged PDF (accessibility tags) is not written: Zia makes simple PDF 1.4 files.")


func _goto(pi: int, ii: int) -> void:
	_page = clampi(pi, 0, _pages.size() - 1)
	_sel = ii
	_refresh_all()


func _goto_page(i: int) -> void:
	_goto(i, -1)


func _step_page(d: int) -> void:
	_goto(_page + d, -1)


# --- Look --------------------------------------------------------------------------------------------------

func _sb(bg: Color, radius: int = 6, mx: int = 8, my: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


func _styled_panel(key: String, radius: int, mx: int, my: int) -> PanelContainer:
	var pc := PanelContainer.new()
	_styled.append([pc, key, radius, mx, my])
	return pc


func _restyle() -> void:
	var idx := 0 if _light else 1
	for e in _styled:
		var c: Color = (PAL[e[1]] as Array)[idx]
		if e[0] is ColorRect:
			(e[0] as ColorRect).color = c
		else:
			(e[0] as PanelContainer).add_theme_stylebox_override("panel", _sb(c, int(e[2]), int(e[3]), int(e[4])))
	_shell.theme = _theme_light if _light else _theme_dark


func _toggle_theme() -> void:
	_light = not _light
	_restyle()
	_canvas.queue_redraw()


func _make_light_theme() -> Theme:
	var t := Theme.new()
	var ink := Color("1d1d1f")
	var hov := Color("e2e2e6")
	var sel := Color("d6e4ff")
	var accent := Color("2f6df6")
	var accent_hi := Color("5287ff")
	var edge := Color("c9c9d1")
	for cls in ["Button", "MenuButton", "OptionButton", "ColorPickerButton"]:
		var n := _sb(Color("ececf0"), 6, 8, 4)
		n.border_color = edge
		n.set_border_width_all(1)
		t.set_stylebox("normal", cls, n)
		t.set_stylebox("hover", cls, _sb(hov, 6, 8, 4))
		t.set_stylebox("disabled", cls, _sb(Color(0, 0, 0, 0), 6, 8, 4))
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		var lit: bool = cls == "Button"
		# Pressed / toggled-on buttons are filled with the accent colour and drawn in white.
		t.set_stylebox("pressed", cls, _sb(accent if lit else sel, 6, 8, 4))
		t.set_stylebox("hover_pressed", cls, _sb(accent_hi if lit else sel, 6, 8, 4))
		for col in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_focus_color"]:
			t.set_color(col, cls, ink)
		var on := Color.WHITE if lit else ink
		for col in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
			t.set_color(col, cls, on)
		t.set_color("font_disabled_color", cls, Color(0.5, 0.5, 0.55))
	t.set_color("font_color", "Label", ink)
	var field := _sb(Color.WHITE, 6, 6, 4)
	field.border_color = Color("d0d0d6")
	field.set_border_width_all(1)
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, field)
		t.set_stylebox("focus", cls, field)
		t.set_stylebox("read_only", cls, field)
		t.set_color("font_color", cls, ink)
		t.set_color("caret_color", cls, ink)
		t.set_color("font_placeholder_color", cls, Color(0.5, 0.5, 0.55))
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("selected", "ItemList", _sb(sel, 4, 4, 2))
	t.set_stylebox("selected_focus", "ItemList", _sb(sel, 4, 4, 2))
	t.set_color("font_color", "ItemList", ink)
	t.set_color("font_selected_color", "ItemList", ink)
	t.set_color("font_hovered_color", "ItemList", ink)
	t.set_stylebox("panel", "PopupMenu", field)
	t.set_stylebox("hover", "PopupMenu", _sb(sel, 4, 4, 2))
	t.set_color("font_color", "PopupMenu", ink)
	t.set_color("font_hover_color", "PopupMenu", ink)
	return t


## Dark look: only buttons are restyled (clear hover, strong accent fill when pressed / toggled on).
func _make_dark_theme() -> Theme:
	var t := Theme.new()
	var accent := Color("2f6df6")
	var edge := Color(1, 1, 1, 0.16)
	var n := _sb(Color(1, 1, 1, 0.07), 6, 8, 4)
	n.border_color = edge
	n.set_border_width_all(1)
	t.set_stylebox("normal", "Button", n)
	t.set_stylebox("hover", "Button", _sb(Color(1, 1, 1, 0.16), 6, 8, 4))
	t.set_stylebox("pressed", "Button", _sb(accent, 6, 8, 4))
	t.set_stylebox("hover_pressed", "Button", _sb(Color("5287ff"), 6, 8, 4))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for col in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(col, "Button", Color.WHITE)
	return t


func _icon(n: String) -> Texture2D:
	if n == "":
		return null
	var th := EditorInterface.get_editor_theme()
	if th != null and th.has_icon(n, "EditorIcons"):
		return th.get_icon(n, "EditorIcons")
	return null


## Flat button; uses the editor icon when there is one, the short text otherwise.
func _ibtn(text: String, tip: String, cb: Callable, icon_name: String = "") -> Button:
	var b := _btn(text, cb, tip)
	b.flat = true
	var ic := _icon(icon_name)
	if ic != null:
		b.icon = ic
		b.text = ""
	return b


func _update_tab() -> void:
	if _tab_label == null:
		return
	_tab_label.text = _path.get_file().get_basename() + ".pdf" + ("   ●" if _dirty else "")


func _mark() -> void:
	if not _dirty:
		_dirty = true
		_update_tab()


func _clean() -> void:
	_dirty = false
	_update_tab()


func _refresh_nav() -> void:
	if _page_edit == null:
		return
	_page_edit.text = str(_page + 1)
	_page_count.text = str(_pages.size())
	_zoom_label.text = "%d%%" % roundi(_zoom * 100.0)


func _show_about() -> void:
	_info_dialog.title = "About Zia"
	_info_dialog.dialog_text = "Zia (Zetra Blue)\nPage layout and PDF export, written from scratch.\nText, rectangles, lines and images; Helvetica, Times and Courier.\nThe PDF viewer look is only a window layout: Godot cannot draw PDF pages, so existing PDFs can be inspected (page count, title) but not shown or edited."
	_info_dialog.popup_centered(Vector2i(520, 220))


func _show_shortcuts() -> void:
	_info_dialog.title = "Shortcuts"
	_info_dialog.dialog_text = "Ctrl+K: search tools and commands\nDelete: delete the selected item\nCtrl + mouse wheel: zoom\nHand tool: drag to scroll\nText tool: click the page and type (double-click text to edit it)\nCtrl+F: find and replace\nBox / Line tool: drag on the page"
	_info_dialog.popup_centered(Vector2i(420, 220))


func _new_doc() -> void:
	_props = {"title": "", "author": "", "subject": "", "keywords": ""}
	_hf = {"header": "", "footer": ""}
	_pages = [_new_page()]
	_page = 0
	_sel = -1
	_path = DEFAULT_PATH
	_path_edit.text = _path
	_textures.clear()
	_refresh_all()
	_clean()


func _ask_signature() -> void:
	_sign_edit.text = ""
	_sign_dialog.popup_centered()
	_sign_edit.grab_focus()


func _add_signature(who: String) -> void:
	if who.strip_edges() == "":
		return
	var h := float(_pages[_page]["h"])
	_add_item("text")
	var it: Dictionary = _items()[_sel]
	it["text"] = who
	it["font"] = "Times-Roman"
	it["size"] = 28.0
	it["x"] = 72.0
	it["y"] = h - 150.0
	_add_item("line")
	var ln: Dictionary = _items()[_sel]
	ln["x1"] = 72.0
	ln["x2"] = 72.0 + maxf(200.0, who.length() * 16.0)
	ln["y1"] = h - 110.0
	ln["y2"] = h - 110.0
	_refresh_items()


func _add_date() -> void:
	var h := float(_pages[_page]["h"])
	_add_item("text")
	var it: Dictionary = _items()[_sel]
	it["text"] = Time.get_date_string_from_system()
	it["size"] = 12.0
	it["x"] = 72.0
	it["y"] = h - 96.0
	_refresh_items()


func _set_size_named(k: String) -> void:
	_size_option.select(PAGE_SIZES.keys().find(k))
	_apply_size()


func _rotate_page() -> void:
	_landscape.button_pressed = not _landscape.button_pressed   # fires _apply_size


func _set_zoom(z: float) -> void:
	_end_text_edit()
	_zoom = clampf(z, 0.25, 4.0)
	_resize_canvas()
	_refresh_nav()


func _fit_page() -> void:
	if _page >= _pages.size():
		return
	var p: Dictionary = _pages[_page]
	var avail := _scroll.size - Vector2(40, 40)
	if avail.x < 50.0 or avail.y < 50.0:
		return
	_set_zoom(minf(avail.x / float(p["w"]), avail.y / float(p["h"])))


func _origin() -> Vector2:
	if _page >= _pages.size():
		return Vector2(10, 10)
	var w := float((_pages[_page] as Dictionary)["w"]) * _zoom
	return Vector2(maxf(10.0, (_canvas.size.x - w) * 0.5), 10.0)



func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _lbl(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _set_status(text: String) -> void:
	_status.text = text


# --- Pages -----------------------------------------------------------------------------------

func _new_page() -> Dictionary:
	return {"w": 595.0, "h": 842.0, "items": []}


func _items() -> Array:
	if _page < 0 or _page >= _pages.size():
		return []
	return _pages[_page]["items"]


func _refresh_all() -> void:
	_page_list.clear()
	for i in _pages.size():
		_page_list.add_item("Page %d  (%d items)" % [i + 1, (_pages[i]["items"] as Array).size()])
	if _page < _pages.size():
		_page_list.select(_page)
		_sync_size_controls()
	_refresh_items()
	_resize_canvas()
	_refresh_nav()


func _refresh_items() -> void:
	_item_list.clear()
	for it in _items():
		_item_list.add_item(_summary(it))
	if _sel >= 0 and _sel < _item_list.item_count:
		_item_list.select(_sel)
	else:
		_sel = -1
	_build_inspector()
	_canvas.queue_redraw()


func _summary(it: Dictionary) -> String:
	match String(it["type"]):
		"text":
			return "Text: " + String(it["text"]).replace("\n", " ").left(28)
		"rect":
			return "Rectangle"
		"line":
			return "Line"
		"image":
			return "Image: " + String(it["path"]).get_file()
		"table":
			return "Table %d x %d" % [int(it["rows"]), int(it["cols"])]
	return "?"


func _resize_canvas() -> void:
	var p: Dictionary = _pages[_page]
	_canvas.custom_minimum_size = Vector2(float(p["w"]), float(p["h"])) * _zoom + Vector2(20, 20)
	_canvas.queue_redraw()


func _zoom_by(f: float) -> void:
	_end_text_edit()
	_zoom = clampf(_zoom * f, 0.25, 4.0)
	_resize_canvas()
	_refresh_nav()


func _on_page_selected(i: int) -> void:
	_end_text_edit()
	_page = i
	_refresh_nav()
	_sel = -1
	_refresh_items()
	_sync_size_controls()
	_resize_canvas()


func _add_page() -> void:
	_mark()
	var p := _new_page()
	p["w"] = _pages[_page]["w"]
	p["h"] = _pages[_page]["h"]
	_pages.insert(_page + 1, p)
	_page += 1
	_sel = -1
	_refresh_all()


func _duplicate_page() -> void:
	_mark()
	_pages.insert(_page + 1, (_pages[_page] as Dictionary).duplicate(true))
	_page += 1
	_sel = -1
	_refresh_all()


func _move_page(d: int) -> void:
	_mark()
	var t := _page + d
	if t < 0 or t >= _pages.size():
		return
	var moved = _pages[_page]
	_pages[_page] = _pages[t]
	_pages[t] = moved
	_page = t
	_refresh_all()


func _delete_page() -> void:
	_mark()
	if _pages.size() <= 1:
		_set_status("A PDF needs at least one page.")
		return
	_pages.remove_at(_page)
	_page = clampi(_page, 0, _pages.size() - 1)
	_sel = -1
	_refresh_all()


func _sync_size_controls() -> void:
	var p: Dictionary = _pages[_page]
	var w := minf(float(p["w"]), float(p["h"]))
	var h := maxf(float(p["w"]), float(p["h"]))
	var keys := PAGE_SIZES.keys()
	for i in keys.size():
		var s: Vector2 = PAGE_SIZES[keys[i]]
		if is_equal_approx(s.x, w) and is_equal_approx(s.y, h):
			_size_option.select(i)
	_landscape.set_pressed_no_signal(float(p["w"]) > float(p["h"]))


func _apply_size() -> void:
	_mark()
	var s: Vector2 = PAGE_SIZES[PAGE_SIZES.keys()[_size_option.selected]]
	if _landscape.button_pressed:
		s = Vector2(s.y, s.x)
	_pages[_page]["w"] = s.x
	_pages[_page]["h"] = s.y
	_resize_canvas()


# --- Items -----------------------------------------------------------------------------------

func _add_item(type: String, path: String = "") -> void:
	_mark()
	var it := {}
	match type:
		"text":
			it = {"type": "text", "x": 72.0, "y": 72.0, "size": 18.0, "text": "New text", "font": "Helvetica", "color": "#000000"}
		"rect":
			it = {"type": "rect", "x": 72.0, "y": 120.0, "w": 200.0, "h": 100.0, "fill": "#dde6ff", "stroke": "#202840", "width": 1.0}
		"line":
			it = {"type": "line", "x1": 72.0, "y1": 240.0, "x2": 300.0, "y2": 240.0, "stroke": "#000000", "width": 1.0}
		"image":
			var tex := _texture(path)
			var sz := Vector2(200, 150) if tex == null else tex.get_size()
			var fit := minf(1.0, 400.0 / maxf(1.0, sz.x))
			it = {"type": "image", "x": 72.0, "y": 260.0, "w": sz.x * fit, "h": sz.y * fit, "path": path}
	_items().append(it)
	_sel = _items().size() - 1
	_refresh_items()
	_page_list.set_item_text(_page, "Page %d  (%d items)" % [_page + 1, _items().size()])


func _on_item_selected(i: int) -> void:
	_sel = i
	_build_inspector()
	_canvas.queue_redraw()


func _duplicate_item() -> void:
	_mark()
	if _sel < 0:
		return
	var copy: Dictionary = (_items()[_sel] as Dictionary).duplicate(true)
	if copy.has("x"):
		copy["x"] += 12.0
		copy["y"] += 12.0
	_items().append(copy)
	_sel = _items().size() - 1
	_refresh_items()


func _move_item(d: int) -> void:
	_mark()
	var t := _sel + d
	var items := _items()
	if _sel < 0 or t < 0 or t >= items.size():
		return
	var moved = items[_sel]
	items[_sel] = items[t]
	items[t] = moved
	_sel = t
	_refresh_items()


func _delete_item() -> void:
	_end_text_edit()
	_mark()
	if _sel < 0:
		return
	_items().remove_at(_sel)
	_sel = -1
	_refresh_items()


# --- Inspector -------------------------------------------------------------------------------

func _build_inspector() -> void:
	for c in _inspector.get_children():
		c.queue_free()
	if _sel < 0 or _sel >= _items().size():
		return
	var it: Dictionary = _items()[_sel]
	match String(it["type"]):
		"text":
			_num("X", it, "x")
			_num("Y", it, "y")
			_inspector.add_child(_lbl("Style"))
			var so := OptionButton.new()
			for k in STYLE_KEYS:
				so.add_item(String(STYLE_LABELS[k]))
			so.select(maxi(0, STYLE_KEYS.find(String(it.get("style", "body")))))
			so.item_selected.connect(func(i: int) -> void:
				_apply_style_to(it, STYLE_KEYS[i])
				_mark()
				_canvas.queue_redraw()
				call_deferred("_build_inspector"))
			_inspector.add_child(so)
			_num("Size (pt)", it, "size")
			_inspector.add_child(_lbl("Text"))
			var te := TextEdit.new()
			te.custom_minimum_size.y = 90
			te.text = String(it["text"])
			te.text_changed.connect(func() -> void:
				it["text"] = te.text
				_mark()
				_item_list.set_item_text(_sel, _summary(it))
				_canvas.queue_redraw())
			_inspector.add_child(te)
			_inspector.add_child(_lbl("Font"))
			var fo := OptionButton.new()
			for f in FONTS:
				fo.add_item(f)
			fo.select(maxi(0, FONTS.find(String(it["font"]))))
			fo.item_selected.connect(func(i: int) -> void:
				it["font"] = FONTS[i]
				_mark())
			_inspector.add_child(fo)
			_color("Colour", it, "color", false)
		"table":
			_num("X", it, "x")
			_num("Y", it, "y")
			_inspector.add_child(_lbl("Rows / columns"))
			var rc := HBoxContainer.new()
			for key in ["rows", "cols"]:
				var spin := SpinBox.new()
				spin.min_value = 1
				spin.max_value = 30
				spin.value = int(it[key])
				spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				spin.value_changed.connect(func(v: float) -> void:
					it[key] = int(v)
					_table_fit(it)
					_mark()
					_canvas.queue_redraw()
					call_deferred("_build_inspector"))
				rc.add_child(spin)
			_inspector.add_child(rc)
			_num("Cell width", it, "cw")
			_num("Cell height", it, "rh")
			_num("Text size", it, "size")
			_inspector.add_child(_lbl("Cells (Tab between columns, new line between rows)"))
			var cells := TextEdit.new()
			cells.custom_minimum_size.y = 140
			cells.text = _table_text(it)
			cells.text_changed.connect(func() -> void:
				_table_from_text(it, cells.text)
				_mark()
				_canvas.queue_redraw())
			_inspector.add_child(cells)
		"rect":
			_num("X", it, "x")
			_num("Y", it, "y")
			_num("Width", it, "w")
			_num("Height", it, "h")
			_color("Fill", it, "fill", true)
			_color("Stroke", it, "stroke", true)
			_num("Stroke width", it, "width")
		"line":
			_num("X1", it, "x1")
			_num("Y1", it, "y1")
			_num("X2", it, "x2")
			_num("Y2", it, "y2")
			_color("Colour", it, "stroke", false)
			_num("Width", it, "width")
		"image":
			_num("X", it, "x")
			_num("Y", it, "y")
			_num("Width", it, "w")
			_num("Height", it, "h")
			var l := Label.new()
			l.text = String(it["path"])
			l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			_inspector.add_child(l)


func _num(label: String, it: Dictionary, key: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 90
	row.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = -5000.0
	sb.max_value = 5000.0
	sb.step = 0.5
	sb.value = float(it[key])
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.value_changed.connect(func(v: float) -> void:
		it[key] = v
		_mark()
		_canvas.queue_redraw())
	row.add_child(sb)
	_inspector.add_child(row)


func _color(label: String, it: Dictionary, key: String, allow_none: bool) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 90
	row.add_child(l)
	var cp := ColorPickerButton.new()
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp.color = Color(String(it[key])) if String(it[key]) != "" else Color.WHITE
	cp.color_changed.connect(func(c: Color) -> void:
		it[key] = "#" + c.to_html(false)
		_mark()
		_canvas.queue_redraw())
	row.add_child(cp)
	if allow_none:
		var cb := Button.new()
		cb.toggle_mode = true
		cb.text = "on"
		cb.button_pressed = String(it[key]) != ""
		cb.toggled.connect(func(on: bool) -> void:
			it[key] = ("#" + cp.color.to_html(false)) if on else ""
			_mark()
			_canvas.queue_redraw())
		row.add_child(cb)
	_inspector.add_child(row)


# --- Page preview and mouse -------------------------------------------------------------------------

func _texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _textures.has(path):
		var img := Image.load_from_file(path)
		_textures[path] = ImageTexture.create_from_image(img) if img != null and not img.is_empty() else null
	return _textures[path]


func _draw_page() -> void:
	if _page >= _pages.size():
		return
	var p: Dictionary = _pages[_page]
	_canvas.draw_set_transform(_origin(), 0.0, Vector2(_zoom, _zoom))
	_canvas.draw_rect(Rect2(Vector2(4, 4), Vector2(float(p["w"]), float(p["h"]))), Color(0, 0, 0, 0.25))
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(float(p["w"]), float(p["h"]))), Color.WHITE)
	var font := ThemeDB.fallback_font
	for i in _items().size():
		var it: Dictionary = _items()[i]
		match String(it["type"]):
			"text":
				if i == _edit_idx and _edit_box != null:
					continue
				var size := int(float(it["size"]))
				var lines := String(it["text"]).split("\n")
				for n in lines.size():
					_canvas.draw_string(font, Vector2(float(it["x"]), float(it["y"]) + float(it["size"]) * (1.0 + 1.2 * n)),
						lines[n], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(String(it["color"])))
			"table":
				_draw_table(it, font)
			"rect":
				var r := Rect2(float(it["x"]), float(it["y"]), float(it["w"]), float(it["h"]))
				if String(it["fill"]) != "":
					_canvas.draw_rect(r, Color(String(it["fill"])))
				if String(it["stroke"]) != "":
					_canvas.draw_rect(r, Color(String(it["stroke"])), false, float(it["width"]))
			"line":
				_canvas.draw_line(Vector2(float(it["x1"]), float(it["y1"])), Vector2(float(it["x2"]), float(it["y2"])), Color(String(it["stroke"])), float(it["width"]))
			"image":
				var tex := _texture(String(it["path"]))
				var rr := Rect2(float(it["x"]), float(it["y"]), float(it["w"]), float(it["h"]))
				if tex != null:
					_canvas.draw_texture_rect(tex, rr, false)
				else:
					_canvas.draw_rect(rr, Color(0.8, 0.3, 0.3, 0.4))
		if i == _sel:
			_canvas.draw_rect(_bounds(it).grow(3.0), Color(0.2, 0.6, 1.0), false, 1.5 / _zoom)
	var hs := float(p["h"])
	if String(_hf["header"]) != "":
		_canvas.draw_string(font, Vector2(72.0, 36.0), _hf_text(String(_hf["header"]), _page, _pages.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.4, 0.4, 0.45))
	if String(_hf["footer"]) != "":
		_canvas.draw_string(font, Vector2(72.0, hs - 28.0), _hf_text(String(_hf["footer"]), _page, _pages.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.4, 0.4, 0.45))
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _bounds(it: Dictionary) -> Rect2:
	match String(it["type"]):
		"text":
			var lines := String(it["text"]).split("\n")
			var longest := 0
			for l in lines:
				longest = maxi(longest, l.length())
			return Rect2(float(it["x"]), float(it["y"]), maxf(10.0, longest * float(it["size"]) * 0.55), float(it["size"]) * 1.2 * lines.size())
		"table":
			return Rect2(float(it["x"]), float(it["y"]), float(it["cols"]) * float(it["cw"]), float(it["rows"]) * float(it["rh"]))
		"line":
			var a := Vector2(float(it["x1"]), float(it["y1"]))
			return Rect2(a, Vector2.ZERO).expand(Vector2(float(it["x2"]), float(it["y2"])))
	return Rect2(float(it["x"]), float(it["y"]), float(it["w"]), float(it["h"]))


func _on_canvas_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.ctrl_pressed and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_zoom_by(1.1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1)
			_canvas.accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var p := (mb.position - _origin()) / _zoom
			if mb.pressed:
				_canvas.grab_focus()
				_dbl = mb.double_click
				_press(p)
			else:
				_drag = false
				_hand_drag = false
				if _creating:
					_creating = false
					_set_tool("select")
				if _sel >= 0:
					_build_inspector()
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		if _hand_drag:
			_scroll.scroll_horizontal -= int(mm.screen_relative.x)
			_scroll.scroll_vertical -= int(mm.screen_relative.y)
			return
		var q := (mm.position - _origin()) / _zoom
		if _creating and _sel >= 0:
			var it: Dictionary = _items()[_sel]
			if it["type"] == "line":
				it["x2"] = q.x
				it["y2"] = q.y
			else:
				var r := Rect2(_create_origin, Vector2.ZERO).expand(q)
				it["x"] = r.position.x
				it["y"] = r.position.y
				it["w"] = r.size.x
				it["h"] = r.size.y
			_canvas.queue_redraw()
		elif _drag and _sel >= 0:
			var d := q - _drag_last
			_drag_last = q
			var it2: Dictionary = _items()[_sel]
			_mark()
			if it2["type"] == "line":
				it2["x1"] += d.x
				it2["x2"] += d.x
				it2["y1"] += d.y
				it2["y2"] += d.y
			else:
				it2["x"] += d.x
				it2["y"] += d.y
			_canvas.queue_redraw()
		return
	var key := event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_DELETE:
		_delete_item()


## Left mouse button went down on the page at page coordinates p, with the current tool.
func _press(p: Vector2) -> void:
	match _tool:
		"hand":
			_hand_drag = true
		"text":
			_add_item("text")
			var t: Dictionary = _items()[_sel]
			t["x"] = p.x
			t["y"] = p.y
			_refresh_items()
			_set_tool("select")
			_edit_new = true
			call_deferred("_begin_text_edit", _sel)
		"rect", "line":
			_add_item(_tool)
			var it: Dictionary = _items()[_sel]
			_create_origin = p
			if _tool == "line":
				it["x1"] = p.x
				it["y1"] = p.y
				it["x2"] = p.x
				it["y2"] = p.y
			else:
				it["x"] = p.x
				it["y"] = p.y
				it["w"] = 0.0
				it["h"] = 0.0
				it["fill"] = "#fff3a3"
				it["stroke"] = ""
			_creating = true
			_canvas.queue_redraw()
		_:
			_sel = -1
			for i in range(_items().size() - 1, -1, -1):
				if _bounds(_items()[i]).grow(4.0).has_point(p):
					_sel = i
					break
			_drag = _sel >= 0
			_drag_last = p
			_item_list.deselect_all()
			if _sel >= 0:
				_item_list.select(_sel)
			_build_inspector()
			_canvas.queue_redraw()
			if _dbl and _sel >= 0 and String(_items()[_sel]["type"]) == "text":
				_edit_new = false
				call_deferred("_begin_text_edit", _sel)


# --- Inline text editing -------------------------------------------------------------------------

## Opens a text box right on the page over text item idx. Enter adds a line, Esc or clicking elsewhere finishes.
func _begin_text_edit(idx: int) -> void:
	_end_text_edit()
	if idx < 0 or idx >= _items().size() or String(_items()[idx]["type"]) != "text":
		return
	var it: Dictionary = _items()[idx]
	_edit_idx = idx
	var box := TextEdit.new()
	box.text = "" if _edit_new and String(it["text"]) == "New text" else String(it["text"])
	box.scroll_fit_content_height = true
	box.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	box.scroll_horizontal = 0
	var fs := maxi(8, int(float(it["size"]) * _zoom))
	box.add_theme_font_size_override("font_size", fs)
	var ink := Color(String(it["color"]))
	box.add_theme_color_override("font_color", ink)
	box.add_theme_color_override("caret_color", Color("2f6df6"))
	box.add_theme_color_override("font_selected_color", Color.WHITE)
	box.add_theme_color_override("selection_color", Color("2f6df6"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.92)
	sb.border_color = Color("2f6df6")
	sb.set_border_width_all(1)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	for st in ["normal", "focus", "read_only"]:
		box.add_theme_stylebox_override(st, sb)
	box.position = _origin() + Vector2(float(it["x"]), float(it["y"])) * _zoom - Vector2(4, 2)
	box.custom_minimum_size = Vector2(maxf(180.0, 12.0 * fs), fs * 1.5)
	box.size = box.custom_minimum_size
	box.gui_input.connect(_on_edit_box_input)
	box.focus_exited.connect(_end_text_edit)
	box.text_changed.connect(_on_edit_text_changed)
	_canvas.add_child(box)
	_edit_box = box
	box.grab_focus()
	box.select_all()
	_canvas.queue_redraw()


func _on_edit_text_changed() -> void:
	if _edit_box == null or _edit_idx < 0 or _edit_idx >= _items().size():
		return
	var it: Dictionary = _items()[_edit_idx]
	it["text"] = _edit_box.text
	_mark()
	_canvas.queue_redraw()


func _on_edit_box_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		_end_text_edit()
		_canvas.accept_event()


## Writes the box back to the item and removes it. Safe to call when nothing is being edited.
func _end_text_edit() -> void:
	if _edit_box == null:
		return
	var box := _edit_box
	var idx := _edit_idx
	_edit_box = null
	_edit_idx = -1
	if idx >= 0 and idx < _items().size():
		var it: Dictionary = _items()[idx]
		var txt := box.text
		if txt.strip_edges() == "":
			_items().remove_at(idx)       # an empty text item is not kept
			_sel = -1
		else:
			it["text"] = txt
			_mark()
	_edit_new = false
	if is_instance_valid(box):
		box.queue_free()
	_refresh_items()
	_build_inspector()
	_canvas.queue_redraw()


# --- Dialogs -------------------------------------------------------------------------------------------

func _pick(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	match mode:
		"export":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.pdf", "PDF")
		"saveas":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.zia, *.pdfcraft", "Zia project")
		"info":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.add_filter("*.pdf", "PDF")
		"extract_out":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.pdf", "PDF")
		"split_dir":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
		"docx":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.docx", "Word document")
		"combine":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.add_filter("*.zia, *.pdfcraft", "Zia project")
		"image":
			_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Images")
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_picked(path: String) -> void:
	match _dialog_mode:
		"export":
			var out := path if path.get_extension() != "" else path + ".pdf"
			var f := FileAccess.open(out, FileAccess.WRITE)
			if f == null:
				_set_status("Could not write %s (error %d)" % [out, FileAccess.get_open_error()])
				return
			f.store_buffer(build_pdf())
			f.close()
			_set_status("Exported %s (%d pages)" % [out, _pages.size()])
			_clean()
			if out.begins_with("res://"):
				EditorInterface.get_resource_filesystem().scan()
		"saveas":
			_path = path if path.get_extension() != "" else path + ".zia"
			_path_edit.text = _path
			_save_project()
		"info":
			_info_dialog.title = "PDF Info"
			_info_dialog.dialog_text = pdf_info(path)
			_info_dialog.popup_centered(Vector2i(460, 200))
		"image":
			_add_item("image", path)
		"extract_out":
			var out2 := path if path.get_extension() != "" else path + ".pdf"
			_write_file(out2, build_pdf(_extract_pages))
			_set_status("Extracted %d page(s) to %s" % [_extract_pages.size(), out2])
		"split_dir":
			_split_to(path)
		"docx":
			var out3 := path if path.get_extension() != "" else path + ".docx"
			var derr := _write_docx(out3)
			_set_status("Exported %s" % out3 if derr == OK else "Could not write %s (error %d)" % [out3, derr])
			if derr == OK and out3.begins_with("res://"):
				EditorInterface.get_resource_filesystem().scan()
		"combine":
			_combine_from(path)


# --- PDF writer -----------------------------------------------------------------------------------------

static func _latin1(s: String) -> PackedByteArray:
	var out := PackedByteArray()
	for i in s.length():
		var c := s.unicode_at(i)
		match c:
			0x2022: c = 0x95
			0x2013: c = 0x96
			0x2014: c = 0x97
			0x2018: c = 0x91
			0x2019: c = 0x92
			0x201C: c = 0x93
			0x201D: c = 0x94
		out.append(c if c < 256 else 63)
	return out


static func _escape(s: String) -> PackedByteArray:
	var out := PackedByteArray()
	for b in _latin1(s):
		if b == 40 or b == 41 or b == 92:
			out.append(92)
		out.append(b)
	return out


static func _num_str(v: float) -> String:
	return String.num(v, 3)


static func _rgb(html: String) -> String:
	var c := Color(html)
	return "%s %s %s" % [_num_str(c.r), _num_str(c.g), _num_str(c.b)]


## Builds the whole PDF file in memory.
func build_pdf(only: Array = []) -> PackedByteArray:
	_end_text_edit()
	var chosen: Array = only.duplicate()
	if chosen.is_empty():
		for i in _pages.size():
			chosen.append(i)
	# Object numbering: 1 catalog, 2 pages, 3..6 fonts, then per page: page, content, images...
	var objects: Array[PackedByteArray] = []   # index 0 = object 1
	objects.resize(6)
	var page_ids: Array[int] = []
	for i in FONTS.size():
		objects[2 + i] = _latin1("<< /Type /Font /Subtype /Type1 /BaseFont /%s /Encoding /WinAnsiEncoding >>" % FONTS[i])
	for pi in chosen:
		var page: Dictionary = _pages[int(pi)]
		var pw := float(page["w"])
		var ph := float(page["h"])
		var content := PackedByteArray()
		var xobjects := ""
		var img_n := 0
		for it in page["items"]:
			match String(it["type"]):
				"text":
					var size := float(it["size"])
					var font_i := maxi(0, FONTS.find(String(it["font"])))
					content.append_array(_latin1("BT /F%d %s Tf %s rg %s TL %s %s Td\n" % [font_i + 1, _num_str(size), _rgb(String(it["color"])), _num_str(size * 1.2), _num_str(float(it["x"])), _num_str(ph - float(it["y"]) - size)]))
					var lines := String(it["text"]).split("\n")
					for n in lines.size():
						if n > 0:
							content.append_array(_latin1("T*\n"))
						content.append_array(_latin1("("))
						content.append_array(_escape(lines[n]))
						content.append_array(_latin1(") Tj\n"))
					content.append_array(_latin1("ET\n"))
				"rect":
					var fill := String(it["fill"])
					var stroke := String(it["stroke"])
					var op := "n"
					var setup := ""
					if fill != "":
						setup += "%s rg " % _rgb(fill)
					if stroke != "":
						setup += "%s RG %s w " % [_rgb(stroke), _num_str(float(it["width"]))]
					if fill != "" and stroke != "":
						op = "B"
					elif fill != "":
						op = "f"
					elif stroke != "":
						op = "S"
					content.append_array(_latin1("%s%s %s %s %s re %s\n" % [setup, _num_str(float(it["x"])), _num_str(ph - float(it["y"]) - float(it["h"])), _num_str(float(it["w"])), _num_str(float(it["h"])), op]))
				"line":
					content.append_array(_latin1("%s RG %s w %s %s m %s %s l S\n" % [_rgb(String(it["stroke"])), _num_str(float(it["width"])), _num_str(float(it["x1"])), _num_str(ph - float(it["y1"])), _num_str(float(it["x2"])), _num_str(ph - float(it["y2"]))]))
				"table":
					content.append_array(_latin1(_table_pdf(it, ph)))
				"image":
					var ids := _add_image(objects, String(it["path"]))
					if ids > 0:
						img_n += 1
						xobjects += "/Im%d %d 0 R " % [img_n, ids]
						content.append_array(_latin1("q %s 0 0 %s %s %s cm /Im%d Do Q\n" % [_num_str(float(it["w"])), _num_str(float(it["h"])), _num_str(float(it["x"])), _num_str(ph - float(it["y"]) - float(it["h"])), img_n]))
		var pos := chosen.find(pi) + 1
		for hf in [["header", ph - 36.0], ["footer", 28.0]]:
			var raw := String(_hf[hf[0]])
			if raw != "":
				content.append_array(_latin1("BT /F1 9 Tf 0.4 0.4 0.45 rg 72 %s Td (" % _num_str(float(hf[1]))))
				content.append_array(_escape(_hf_text(raw, pos - 1, chosen.size())))
				content.append_array(_latin1(") Tj ET\n"))
		var content_id := objects.size() + 2
		var page_id := objects.size() + 1
		# page object first (id page_id), content second (content_id); images were already appended before them
		var fonts := "/F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R"
		objects.append(_latin1("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %s %s] /Resources << /Font << %s >> /XObject << %s>> >> /Contents %d 0 R >>" % [_num_str(pw), _num_str(ph), fonts, xobjects, content_id]))
		var stream := _latin1("<< /Length %d >>\nstream\n" % content.size())
		stream.append_array(content)
		stream.append_array(_latin1("\nendstream"))
		objects.append(stream)
		page_ids.append(page_id)
	var kids := ""
	for id in page_ids:
		kids += "%d 0 R " % id
	var info := _latin1("<< /Producer (Zia, Zetra Blue)")
	for k in {"title": "Title", "author": "Author", "subject": "Subject", "keywords": "Keywords"}:
		if String(_props[k]) != "":
			info.append_array(_latin1(" /%s (" % {"title": "Title", "author": "Author", "subject": "Subject", "keywords": "Keywords"}[k]))
			info.append_array(_escape(String(_props[k])))
			info.append_array(_latin1(")"))
	info.append_array(_latin1(" >>"))
	objects.append(info)
	var info_id := objects.size()
	objects[0] = _latin1("<< /Type /Catalog /Pages 2 0 R >>")
	objects[1] = _latin1("<< /Type /Pages /Kids [%s] /Count %d >>" % [kids, page_ids.size()])

	var pdf := _latin1("%PDF-1.4\n")
	var offsets: Array[int] = []
	for i in objects.size():
		offsets.append(pdf.size())
		pdf.append_array(_latin1("%d 0 obj\n" % (i + 1)))
		pdf.append_array(objects[i])
		pdf.append_array(_latin1("\nendobj\n"))
	var xref_at := pdf.size()
	var xref := "xref\n0 %d\n0000000000 65535 f \n" % (objects.size() + 1)
	for off in offsets:
		xref += "%010d 00000 n \n" % off
	xref += "trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % [objects.size() + 1, info_id, xref_at]
	pdf.append_array(_latin1(xref))
	return pdf


## Adds an image XObject (and a soft mask for transparency) and returns its object number, or 0.
func _add_image(objects: Array[PackedByteArray], path: String) -> int:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return 0
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var rgba := img.get_data()
	var rgb := PackedByteArray()
	var alpha := PackedByteArray()
	rgb.resize(w * h * 3)
	alpha.resize(w * h)
	var has_alpha := false
	for i in w * h:
		rgb[i * 3] = rgba[i * 4]
		rgb[i * 3 + 1] = rgba[i * 4 + 1]
		rgb[i * 3 + 2] = rgba[i * 4 + 2]
		alpha[i] = rgba[i * 4 + 3]
		if rgba[i * 4 + 3] != 255:
			has_alpha = true
	var mask_ref := ""
	if has_alpha:
		objects.append(_image_object(alpha, w, h, "/DeviceGray", ""))
		mask_ref = "/SMask %d 0 R " % objects.size()
	objects.append(_image_object(rgb, w, h, "/DeviceRGB", mask_ref))
	return objects.size()


func _image_object(data: PackedByteArray, w: int, h: int, space: String, extra: String) -> PackedByteArray:
	var body := data
	var filter := ""
	if COMPRESS_IMAGES:
		body = data.compress(FileAccess.COMPRESSION_DEFLATE)
		filter = "/Filter /FlateDecode "
	var out := _latin1("<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace %s /BitsPerComponent 8 %s%s/Length %d >>\nstream\n" % [w, h, space, extra, filter, body.size()])
	out.append_array(body)
	out.append_array(_latin1("\nendstream"))
	return out


## Reads the page count, version and title of an existing PDF (simple files; PDFs that pack their page tree
## into compressed object streams may be undercounted).
func pdf_info(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "Could not read %s" % path
	var text := bytes.get_string_from_utf8()
	var head := text.left(8)
	var rx := RegEx.create_from_string("/Type\\s*/Page(?![A-Za-z])")
	var pages := rx.search_all(text).size()
	var count_rx := RegEx.create_from_string("/Count\\s+(\\d+)")
	var best := 0
	for m in count_rx.search_all(text):
		best = maxi(best, m.get_string(1).to_int())
	var title_m := RegEx.create_from_string("/Title\\s*\\(([^)]*)\\)").search(text)
	var lines := PackedStringArray()
	lines.append(path.get_file())
	lines.append("Version: %s" % head.strip_edges())
	lines.append("Size: %d KB" % int(bytes.size() / 1024.0))
	lines.append("Pages: %d" % (best if best > 0 else pages))
	if title_m != null:
		lines.append("Title: %s" % title_m.get_string(1))
	lines.append("Encrypted: %s" % ("yes" if text.find("/Encrypt") >= 0 else "no"))
	return "\n".join(lines)


# --- Project files -------------------------------------------------------------------------------------

func _save_project() -> void:
	_end_text_edit()
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not save %s (error %d)" % [_path, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify({"format": 2, "pages": _pages, "props": _props, "hf": _hf}, "\t"))
	f.close()
	_set_status("Saved %s" % _path)
	_clean()
	if _path.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


func _open_project() -> void:
	if not FileAccess.file_exists(_path):
		_set_status("File not found: %s" % _path)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (data is Dictionary) or not (data.get("pages") is Array) or (data["pages"] as Array).is_empty():
		_set_status("%s is not a Zia project." % _path)
		return
	_pages = data["pages"]
	_props = {"title": "", "author": "", "subject": "", "keywords": ""}
	_hf = {"header": "", "footer": ""}
	if data.get("props") is Dictionary:
		for k in _props:
			_props[k] = String((data["props"] as Dictionary).get(k, ""))
	if data.get("hf") is Dictionary:
		for k in _hf:
			_hf[k] = String((data["hf"] as Dictionary).get(k, ""))
	_page = 0
	_sel = -1
	_textures.clear()
	_refresh_all()
	_clean()
	_set_status("Opened %s" % _path)


# --- Writing tools (Word-style), documents (extract / split / combine), .docx -------------------------------------

func _build_writing_dialogs() -> void:
	_find_edit = LineEdit.new()
	_repl_edit = LineEdit.new()
	_find_dialog = _form_dialog("Find and replace", [["Find", _find_edit], ["Replace with", _repl_edit]], _replace_all)
	_find_dialog.ok_button_text = "Replace all"
	_find_dialog.add_button("Find next", false, "find")
	_find_dialog.custom_action.connect(func(a: StringName) -> void:
		if a == &"find":
			_find_next())
	_find_edit.text_submitted.connect(func(_t: String) -> void: _find_next())

	_hf_head_edit = LineEdit.new()
	_hf_foot_edit = LineEdit.new()
	_hf_dialog = _form_dialog("Header and footer", [["Header (use {page} and {pages})", _hf_head_edit], ["Footer (use {page} and {pages})", _hf_foot_edit]], func() -> void:
		_hf = {"header": _hf_head_edit.text, "footer": _hf_foot_edit.text}
		_mark()
		_canvas.queue_redraw())

	var fields: Array = []
	for k in ["title", "author", "subject", "keywords"]:
		var le := LineEdit.new()
		_prop_edits[k] = le
		fields.append([String(k).capitalize(), le])
	_props_dialog = _form_dialog("Document properties", fields, func() -> void:
		for k in _prop_edits:
			_props[k] = (_prop_edits[k] as LineEdit).text
		_mark())

	_range_edit = LineEdit.new()
	_range_dialog = _form_dialog("Pages", [["", _range_edit]], _range_confirmed)
	_range_label = _range_dialog.get_child(0).get_child(0) as Label


func _form_dialog(title: String, fields: Array, on_ok: Callable) -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.title = title
	var v := VBoxContainer.new()
	for f in fields:
		v.add_child(_lbl(String(f[0])))
		var e: LineEdit = f[1]
		e.custom_minimum_size.x = 340
		v.add_child(e)
	d.add_child(v)
	d.confirmed.connect(on_ok)
	add_child(d)
	return d


func _hf_text(raw: String, page_index: int, total: int) -> String:
	return raw.replace("{page}", str(page_index + 1)).replace("{pages}", str(total))


func _ask_header_footer() -> void:
	_hf_head_edit.text = String(_hf["header"])
	_hf_foot_edit.text = String(_hf["footer"])
	_hf_dialog.popup_centered()


func _add_page_numbers() -> void:
	_mark()
	_hf["footer"] = "Page {page} of {pages}"
	_canvas.queue_redraw()
	_set_status("Page numbers added to the footer (Header and footer... changes them).")


func _ask_props() -> void:
	for k in _prop_edits:
		(_prop_edits[k] as LineEdit).text = String(_props[k])
	_props_dialog.popup_centered()


# Styles ------------------------------------------------------------------------------------------

func _apply_style_to(it: Dictionary, key: String) -> void:
	var st: Array = STYLES[key]
	it["style"] = key
	it["size"] = float(st[0])
	it["font"] = String(st[1])


## Y just below the last text / table on the current page.
func _next_y() -> float:
	var y := 72.0
	for it in _items():
		var t := String(it["type"])
		if t == "text" or t == "table":
			y = maxf(y, _bounds(it).end.y + 10.0)
	var ph := float((_pages[_page] as Dictionary)["h"])
	return minf(y, ph - 96.0)


func _apply_style(key: String) -> void:
	if _sel >= 0 and _sel < _items().size() and String(_items()[_sel]["type"]) == "text":
		_mark()
		_apply_style_to(_items()[_sel], key)
		_refresh_items()
		return
	var y := _next_y()
	_add_item("text")
	var it: Dictionary = _items()[_sel]
	_apply_style_to(it, key)
	it["y"] = y
	_refresh_items()
	_edit_new = true
	call_deferred("_begin_text_edit", _sel)


func _make_list(numbered: bool) -> void:
	if _sel < 0 or _sel >= _items().size() or String(_items()[_sel]["type"]) != "text":
		var y := _next_y()
		_add_item("text")
		var nt: Dictionary = _items()[_sel]
		nt["y"] = y
		nt["text"] = "1. First item\n2. Second item" if numbered else "\u2022 First item\n\u2022 Second item"
		_refresh_items()
		return
	_mark()
	var it: Dictionary = _items()[_sel]
	var rx := RegEx.create_from_string("^(\u2022\\s|\\d+\\.\\s)")
	var out := PackedStringArray()
	var n := 0
	for line in String(it["text"]).split("\n"):
		var clean := rx.sub(line, "")
		if clean.strip_edges() == "":
			out.append(clean)
			continue
		n += 1
		out.append(("%d. " % n if numbered else "\u2022 ") + clean)
	it["text"] = "\n".join(out)
	_refresh_items()


func _make_toc() -> void:
	var lines := PackedStringArray()
	for pi in _pages.size():
		for it in (_pages[pi] as Dictionary)["items"]:
			if String(it["type"]) != "text":
				continue
			var st := String(it.get("style", "body"))
			if st in ["title", "h1", "h2"]:
				var label := String(it["text"]).split("\n")[0]
				lines.append("%s%s ........ %d" % ["    " if st == "h2" else "", label, pi + 1])
	if lines.is_empty():
		_set_status("No headings yet. Give some text a Title, Heading 1 or Heading 2 style first.")
		return
	var y := _next_y()
	_add_item("text")
	var t: Dictionary = _items()[_sel]
	t["y"] = y
	t["text"] = "Contents\n\n" + "\n".join(lines)
	_refresh_items()
	_set_status("Contents added (a snapshot: make it again after changing headings).")


# Tables ------------------------------------------------------------------------------------------

func _add_table() -> void:
	_mark()
	var y := _next_y()
	var cells: Array = []
	for r in 3:
		for c in 3:
			cells.append("Column %d" % (c + 1) if r == 0 else "")
	_items().append({"type": "table", "x": 72.0, "y": y, "rows": 3, "cols": 3, "cw": 120.0, "rh": 26.0, "size": 11.0, "cells": cells, "_oc": 3, "stroke": "#303030", "width": 1.0})
	_sel = _items().size() - 1
	_refresh_items()


func _table_fit(it: Dictionary) -> void:
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var old_cols := int(it.get("_oc", cols))
	var old: Array = it["cells"]
	var cells: Array = []
	for r in rows:
		for c in cols:
			var idx := r * old_cols + c
			cells.append(String(old[idx]) if c < old_cols and idx < old.size() else "")
	it["cells"] = cells
	it["_oc"] = cols


func _table_text(it: Dictionary) -> String:
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var cells: Array = it["cells"]
	var lines := PackedStringArray()
	for r in rows:
		var row := PackedStringArray()
		for c in cols:
			var i := r * cols + c
			row.append(String(cells[i]) if i < cells.size() else "")
		lines.append("\t".join(row))
	return "\n".join(lines)


func _table_from_text(it: Dictionary, text: String) -> void:
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var cells: Array = []
	cells.resize(rows * cols)
	cells.fill("")
	var lines := text.split("\n")
	for r in mini(rows, lines.size()):
		var parts := lines[r].split("\t")
		for c in mini(cols, parts.size()):
			cells[r * cols + c] = parts[c]
	it["cells"] = cells
	it["_oc"] = cols


func _draw_table(it: Dictionary, font: Font) -> void:
	var x := float(it["x"])
	var y := float(it["y"])
	var cw := float(it["cw"])
	var rh := float(it["rh"])
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var size := int(float(it["size"]))
	var cells: Array = it["cells"]
	var ink := Color(String(it["stroke"]))
	for r in rows:
		for c in cols:
			var rect := Rect2(x + c * cw, y + r * rh, cw, rh)
			if r == 0:
				_canvas.draw_rect(rect, Color("e8ecf4"))
			_canvas.draw_rect(rect, ink, false, float(it["width"]))
			var i := r * cols + c
			if i < cells.size() and String(cells[i]) != "":
				_canvas.draw_string(font, Vector2(rect.position.x + 4.0, rect.position.y + rh * 0.5 + size * 0.35), String(cells[i]), HORIZONTAL_ALIGNMENT_LEFT, cw - 8.0, size, Color.BLACK)


func _table_pdf(it: Dictionary, ph: float) -> String:
	var x := float(it["x"])
	var y := float(it["y"])
	var cw := float(it["cw"])
	var rh := float(it["rh"])
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var size := float(it["size"])
	var cells: Array = it["cells"]
	var out := ""
	# header row shading, then the grid, then the cell text
	out += "0.91 0.925 0.957 rg %s %s %s %s re f\n" % [_num_str(x), _num_str(ph - y - rh), _num_str(cw * cols), _num_str(rh)]
	out += "%s RG %s w\n" % [_rgb(String(it["stroke"])), _num_str(float(it["width"]))]
	for r in rows:
		for c in cols:
			out += "%s %s %s %s re S\n" % [_num_str(x + c * cw), _num_str(ph - y - (r + 1) * rh), _num_str(cw), _num_str(rh)]
	for r in rows:
		for c in cols:
			var i := r * cols + c
			if i < cells.size() and String(cells[i]) != "":
				out += "BT /F1 %s Tf 0 0 0 rg %s %s Td (%s) Tj ET\n" % [_num_str(size), _num_str(x + c * cw + 4.0), _num_str(ph - (y + r * rh + rh * 0.5 + size * 0.35)), _escape_str(String(cells[i]))]
	return out


## PDF string escape returned as text (for building content strings).
static func _escape_str(s: String) -> String:
	return _bytes_to_latin1_string(_escape(s))


static func _bytes_to_latin1_string(b: PackedByteArray) -> String:
	var out := ""
	for v in b:
		out += char(v)
	return out


# Find, replace, count ----------------------------------------------------------------------------

func _ask_find() -> void:
	_end_text_edit()
	_find_pos = -1
	_find_dialog.popup_centered()
	_find_edit.grab_focus()
	_find_edit.select_all()


func _collect_hits(q: String) -> Array:
	var hits: Array = []
	var low := q.to_lower()
	for pi in _pages.size():
		var items: Array = (_pages[pi] as Dictionary)["items"]
		for ii in items.size():
			var it: Dictionary = items[ii]
			match String(it["type"]):
				"text":
					if String(it["text"]).to_lower().contains(low):
						hits.append([pi, ii])
				"table":
					for cell in it["cells"]:
						if String(cell).to_lower().contains(low):
							hits.append([pi, ii])
							break
	return hits


func _find_next() -> void:
	var q := _find_edit.text
	if q == "":
		return
	_find_hits = _collect_hits(q)
	if _find_hits.is_empty():
		_set_status("'%s' not found." % q)
		return
	_find_pos = (_find_pos + 1) % _find_hits.size()
	var h: Array = _find_hits[_find_pos]
	_goto(int(h[0]), int(h[1]))
	_set_status("Match %d of %d" % [_find_pos + 1, _find_hits.size()])


func _replace_all() -> void:
	var q := _find_edit.text
	if q == "":
		return
	_mark()
	var n := 0
	for page in _pages:
		for it in (page as Dictionary)["items"]:
			if String(it["type"]) == "text":
				n += String(it["text"]).to_lower().count(q.to_lower())
				it["text"] = String(it["text"]).replacen(q, _repl_edit.text)
			elif String(it["type"]) == "table":
				var cells: Array = it["cells"]
				for i in cells.size():
					n += String(cells[i]).to_lower().count(q.to_lower())
					cells[i] = String(cells[i]).replacen(q, _repl_edit.text)
	_refresh_all()
	_set_status("Replaced %d occurrence(s)." % n)


func _word_count() -> void:
	var words := 0
	var chars := 0
	for page in _pages:
		for it in (page as Dictionary)["items"]:
			var texts: Array = []
			if String(it["type"]) == "text":
				texts.append(String(it["text"]))
			elif String(it["type"]) == "table":
				texts.append_array(it["cells"])
			for t in texts:
				var s := String(t)
				chars += s.length()
				words += s.replace("\n", " ").replace("\t", " ").split(" ", false).size()
	_set_status("%d words, %d characters, %d page(s)." % [words, chars, _pages.size()])


# Extract / split / combine -----------------------------------------------------------------------

func _ask_range(mode: String) -> void:
	_range_mode = mode
	if mode == "extract":
		_range_dialog.title = "Extract pages"
		_range_label.text = "Pages to extract, e.g. 1,3,5-8 (of %d)" % _pages.size()
		_range_edit.text = "1"
	else:
		_range_dialog.title = "Split document"
		_range_label.text = "Pages per file (document has %d pages)" % _pages.size()
		_range_edit.text = "1"
	_range_dialog.popup_centered()


func _range_confirmed() -> void:
	if _range_mode == "extract":
		_extract_pages = _parse_range(_range_edit.text)
		if _extract_pages.is_empty():
			_set_status("No valid pages in '%s'." % _range_edit.text)
			return
		_pick("extract_out")
	else:
		_split_every = maxi(1, _range_edit.text.to_int())
		_pick("split_dir")


func _parse_range(text: String) -> Array:
	var out: Array = []
	for part in text.split(",", false):
		var bits := part.strip_edges().split("-", false)
		if bits.is_empty():
			continue
		var a := bits[0].to_int()
		var b := bits[bits.size() - 1].to_int()
		for n in range(mini(a, b), maxi(a, b) + 1):
			if n >= 1 and n <= _pages.size() and not out.has(n - 1):
				out.append(n - 1)
	return out


func _write_file(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not write %s (error %d)" % [path, FileAccess.get_open_error()])
		return false
	f.store_buffer(bytes)
	f.close()
	if path.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()
	return true


func _split_to(dir: String) -> void:
	var base := _path.get_file().get_basename()
	if base == "":
		base = "zia"
	var part := 0
	var i := 0
	while i < _pages.size():
		var chunk: Array = []
		for j in range(i, mini(i + _split_every, _pages.size())):
			chunk.append(j)
		part += 1
		if not _write_file(dir.path_join("%s_part%02d.pdf" % [base, part]), build_pdf(chunk)):
			return
		i += _split_every
	_set_status("Split into %d file(s) in %s" % [part, dir])


func _combine_from(path: String) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or not (data.get("pages") is Array):
		_set_status("%s is not a Zia project." % path)
		return
	_mark()
	var added := 0
	for pg in data["pages"]:
		_pages.append(pg)
		added += 1
	_refresh_all()
	_set_status("Added %d page(s) from %s" % [added, path.get_file()])


# Word (.docx) export -----------------------------------------------------------------------------

func _zip_text(z: ZIPPacker, name: String, text: String) -> void:
	z.start_file(name)
	z.write_file(text.to_utf8_buffer())
	z.close_file()


func _write_docx(path: String) -> Error:
	_end_text_edit()
	var z := ZIPPacker.new()
	var err := z.open(path)
	if err != OK:
		return err
	var head := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
	_zip_text(z, "[Content_Types].xml", head + '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>')
	_zip_text(z, "_rels/.rels", head + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
	_zip_text(z, "word/_rels/document.xml.rels", head + '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>')
	var styles := head + '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
	for sd in [["Title", "Title", 60], ["Heading1", "heading 1", 44], ["Heading2", "heading 2", 32]]:
		styles += '<w:style w:type="paragraph" w:styleId="%s"><w:name w:val="%s"/><w:basedOn w:val="Normal"/><w:rPr><w:b/><w:sz w:val="%d"/></w:rPr></w:style>' % sd
	styles += '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>'
	_zip_text(z, "word/styles.xml", styles)
	var body := ""
	for pi in _pages.size():
		var items: Array = ((_pages[pi] as Dictionary)["items"] as Array).duplicate()
		items = items.filter(func(it): return String(it["type"]) in ["text", "table"])
		items.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
		for it in items:
			if String(it["type"]) == "text":
				body += _docx_paragraphs(it)
			else:
				body += _docx_table(it)
		if pi < _pages.size() - 1:
			body += '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'
	_zip_text(z, "word/document.xml", head + '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' + body + '</w:body></w:document>')
	z.close()
	return OK


func _docx_run(text: String, size: float, bold: bool, color: String) -> String:
	var c := Color(color)
	return '<w:r><w:rPr>%s<w:color w:val="%s"/><w:sz w:val="%d"/></w:rPr><w:t xml:space="preserve">%s</w:t></w:r>' % ["<w:b/>" if bold else "", c.to_html(false).to_upper(), int(size * 2.0), text.xml_escape()]


func _docx_paragraphs(it: Dictionary) -> String:
	var style := String(it.get("style", "body"))
	var ppr := ""
	match style:
		"title": ppr = '<w:pPr><w:pStyle w:val="Title"/></w:pPr>'
		"h1": ppr = '<w:pPr><w:pStyle w:val="Heading1"/></w:pPr>'
		"h2": ppr = '<w:pPr><w:pStyle w:val="Heading2"/></w:pPr>'
	var bold := String(it["font"]).ends_with("Bold")
	var out := ""
	for line in String(it["text"]).split("\n"):
		out += "<w:p>%s%s</w:p>" % [ppr, _docx_run(line, float(it["size"]), bold, String(it["color"]))]
	return out


func _docx_table(it: Dictionary) -> String:
	var rows := int(it["rows"])
	var cols := int(it["cols"])
	var cells: Array = it["cells"]
	var out := '<w:tbl><w:tblPr><w:tblBorders>'
	for side in ["top", "left", "bottom", "right", "insideH", "insideV"]:
		out += '<w:%s w:val="single" w:sz="4" w:color="303030"/>' % side
	out += '</w:tblBorders></w:tblPr>'
	for r in rows:
		out += "<w:tr>"
		for c in cols:
			var i := r * cols + c
			var t := String(cells[i]) if i < cells.size() else ""
			out += '<w:tc><w:tcPr><w:tcW w:w="%d" w:type="dxa"/></w:tcPr><w:p>%s</w:p></w:tc>' % [int(float(it["cw"]) * 20.0), _docx_run(t, float(it["size"]), r == 0, "#000000")]
		out += "</w:tr>"
	return out + "</w:tbl><w:p/>"
