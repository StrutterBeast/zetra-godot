@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## DotCraft editor core: the window frame (quick-access bar, ribbon tabs, formula bar, grid, sheet bar, status bar,
## File backstage), widget helpers, the command language (shared by the Command Palette, Macros, Agent Control and the
## Action Journal), undo / redo, AutoSave and files. dotcraft_editor.gd extends this and fills the ribbon tabs.
## Original code; it follows what spreadsheet programs commonly do and uses nothing from any commercial program.

const Model := preload("res://addons/zetra_blue/dotcraft/dc_model.gd")
const Grid := preload("res://addons/zetra_blue/dotcraft/dc_grid.gd")
const Ops := preload("res://addons/zetra_blue/dotcraft/dc_ops.gd")
const An := preload("res://addons/zetra_blue/dotcraft/dc_analysis.gd")
const Tools := preload("res://addons/zetra_blue/dotcraft/dc_tools.gd")
const Pdf := preload("res://addons/zetra_blue/dotcraft/dc_pdf.gd")
const F := preload("res://addons/zetra_blue/dotcraft/dc_formula.gd")

const ACCENT := Color("ff5a5a")
const RIBBON_TABS := [["file", "File"], ["home", "Home"], ["insert", "Insert"], ["draw", "Draw"], ["layout", "Page Layout"], ["formulas", "Formulas"], ["data", "Data"], ["review", "Review"], ["view", "View"], ["automate", "Automate"]]
const UNDO_LIMIT := 100
const FONTS: Array[String] = ["Default", "Arial", "Calibri", "Cambria", "Consolas", "Courier New", "Georgia", "Helvetica", "Segoe UI", "Tahoma", "Times New Roman", "Trebuchet MS", "Verdana"]
const SIZES: Array[int] = [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 36, 48, 72]
const DISPLAY_THEMES: Dictionary = {
	"Light": {"bg": "#ffffff", "grid": "#dcdcdc", "head_bg": "#f2f2f5", "head_fg": "#4c4c54", "ink": "#1a1a1f", "line": "#c7c7cc"},
	"Dark": {"bg": "#1f2128", "grid": "#343743", "head_bg": "#2a2d37", "head_fg": "#a9adbb", "ink": "#e6e8ef", "line": "#454859"},
	"Sepia": {"bg": "#f6efdd", "grid": "#e0d5b8", "head_bg": "#eadfc3", "head_fg": "#6b5a3a", "ink": "#3b3020", "line": "#cdbf9a"},
	"Contrast": {"bg": "#ffffff", "grid": "#7a7a7a", "head_bg": "#000000", "head_fg": "#ffffff", "ink": "#000000", "line": "#000000"},
	"Mint": {"bg": "#f3fbf6", "grid": "#cfe8d7", "head_bg": "#e1f4e8", "head_fg": "#2f6b45", "ink": "#16301f", "line": "#b7d9c3"},
}
const COMMAND_HELP := """DotCraft script commands (one per line, # starts a comment):
  select A1:C5            go to a cell or range (also: goto)
  set A1 "text or =formula"
  clear [all|contents|formats|notes]
  bold|italic|underline|strike [on|off]
  fill #ffeb9c            font-color #c00000      font Arial      size 14
  align left|center|right   valign top|middle|bottom   wrap on|off   indent 1
  format general|number|currency|percent|comma|date|datelong|time|scientific|text
  decimals 2              border all|outside|inside|top|bottom|left|right|none
  merge                   unmerge                 width B 120     height 3 40
  insert row|col [n]      delete row|col [n]      hide row|col    unhide row|col
  sort asc|desc [col]     filter on|off           freeze rows N | cols N | both | off
  group rows|cols         ungroup rows|cols       autosum         fillseries down|right
  name define Total Sheet1!A1:A9                 name delete Total
  cf gt|lt|eq|between|contains|dup|top|bottom|above|below  [value] [#fill]
  validate list "a,b,c"   validate whole 1 10     validate clear
  note "text"             comment "text"          chart column|line|pie|bar|area|scatter
  sheet new Name | rename New | goto Name | delete | copy | move left|right
  zoom 120                calc auto|manual        calculate       theme Ocean
  flash                   text2cols ,             dedupe          find text    replace old new
  save [path]             export csv|pdf [path]   undo   redo     run MacroName   print "message"
"""

var _book
var _grid
var _main: VBoxContainer
var _backstage: Control
var _back_body: VBoxContainer
var _file_label: Label
var _status: Label
var _stats: Label
var _name_box: LineEdit
var _formula: TextEdit
var _formula_row: HBoxContainer
var _ribbon_pages: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _tab_group := ButtonGroup.new()
var _tab_row: PanelContainer
var _ribbon_panel: PanelContainer
var _sheet_bar: HBoxContainer
var _sheet_group := ButtonGroup.new()
var _undo_btn: Button
var _redo_btn: Button
var _autosave_check: CheckButton
var _autosave_timer: Timer
var _zoom_slider: HSlider
var _zoom_label: Label
var _view_buttons: Dictionary = {}
var _fmt_box: OptionButton
var _font_box: OptionButton
var _size_box: OptionButton
var _undo: Array[String] = []
var _redo: Array[String] = []
var _path := ""
var _dirty := false
var _dialog: EditorFileDialog
var _dialog_mode := ""
var _dialog_extra: Variant = null
var _syncing := false
var _ctx := ""
var _palette: Array = []       # [[label, Callable]]
var _journal: Array = []       # [{"t", "what"}]
var _recording := false
var _macro_lines: PackedStringArray = PackedStringArray()
var _last_rec_sel := ""
var _scripting := false
var _theme_scale := "Normal"
var _display_theme := "Light"
var _copy_style_src: Dictionary = {}
var _watch: Array = []         # [[sheet, c, r]]
var _watch_dialog: Window
var _watch_tree: Tree
var _recent: Array = []


func _get_id() -> String:
	return "dotcraft"


func _get_title() -> String:
	return "DotCraft"


func _get_icon_name() -> String:
	return "GridContainer"


# --- Studio hooks ----------------------------------------------------------------------------

func _register() -> void:
	_book = Model.new()
	_build_frame()
	_build_pages()
	_register_palette_extras()
	_refresh_all()
	_set_status("Ready")


## Subclasses build the ribbon pages here.
func _build_pages() -> void:
	pass


func _register_palette_extras() -> void:
	pass


func _open(_extra = null) -> void:
	if _grid != null:
		_grid.grab_focus.call_deferred()


func _save_changes() -> void:
	if _dirty and _path != "" and _path.ends_with(".dotcraft"):
		_save_to(_path)


# --- Frame -----------------------------------------------------------------------------------

func _build_frame() -> void:
	add_theme_constant_override("separation", 0)
	_main = VBoxContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_theme_constant_override("separation", 0)
	add_child(_main)

	# quick access bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	_main.add_child(top)
	var file_btn := Button.new()
	file_btn.text = "  File  "
	file_btn.focus_mode = Control.FOCUS_NONE
	var fs := StyleBoxFlat.new()
	fs.bg_color = ACCENT
	fs.set_corner_radius_all(4)
	fs.content_margin_left = 12
	fs.content_margin_right = 12
	fs.content_margin_top = 3
	fs.content_margin_bottom = 3
	file_btn.add_theme_stylebox_override("normal", fs)
	var fh := fs.duplicate() as StyleBoxFlat
	fh.bg_color = ACCENT.lightened(0.15)
	file_btn.add_theme_stylebox_override("hover", fh)
	file_btn.add_theme_stylebox_override("pressed", fh)
	file_btn.add_theme_color_override("font_color", Color.WHITE)
	file_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	file_btn.pressed.connect(func(): _show_backstage("info"))
	top.add_child(file_btn)
	top.add_child(_btn("Save", func(): _save_pressed(), "Save the workbook (Ctrl+S)"))
	_undo_btn = _btn("Undo", func(): _undo_pressed(), "Undo (Ctrl+Z)")
	_redo_btn = _btn("Redo", func(): _redo_pressed(), "Redo (Ctrl+Y)")
	top.add_child(_undo_btn)
	top.add_child(_redo_btn)
	_autosave_check = CheckButton.new()
	_autosave_check.text = "AutoSave"
	_autosave_check.focus_mode = Control.FOCUS_NONE
	_autosave_check.tooltip_text = "Save the file automatically every 30 seconds (needs a saved .dotcraft file)"
	_autosave_check.toggled.connect(_on_autosave_toggled)
	top.add_child(_autosave_check)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_file_label = Label.new()
	_file_label.add_theme_font_size_override("font_size", 15)
	top.add_child(_file_label)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer2)
	top.add_child(_btn("Search commands…", func(): _open_palette(), "Command Palette (Ctrl+Shift+P)"))

	_autosave_timer = Timer.new()
	_autosave_timer.wait_time = 30.0
	_autosave_timer.timeout.connect(_on_autosave_tick)
	add_child(_autosave_timer)

	# ribbon tab row
	_tab_row = PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0, 0, 0, 0.22)
	ps.content_margin_left = 6
	ps.content_margin_right = 6
	ps.content_margin_top = 2
	_tab_row.add_theme_stylebox_override("panel", ps)
	_main.add_child(_tab_row)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	_tab_row.add_child(tabs)
	for t in RIBBON_TABS:
		var b := Button.new()
		b.text = String(t[1])
		b.toggle_mode = true
		b.button_group = _tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 32)
		_style_tab(b)
		if String(t[0]) == "file":
			b.pressed.connect(func():
				_show_backstage("info")
				b.set_pressed_no_signal(false))
		else:
			b.pressed.connect(_show_ribbon.bind(String(t[0])))
		tabs.add_child(b)
		_tab_buttons[String(t[0])] = b

	# ribbon body
	_ribbon_panel = PanelContainer.new()
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(1, 1, 1, 0.05)
	rs.content_margin_left = 8
	rs.content_margin_right = 8
	rs.content_margin_top = 4
	rs.content_margin_bottom = 2
	_ribbon_panel.add_theme_stylebox_override("panel", rs)
	_ribbon_panel.custom_minimum_size.y = 132
	_main.add_child(_ribbon_panel)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_ribbon_panel.add_child(scroll)
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(1700, 100)
	scroll.add_child(stack)
	for t in RIBBON_TABS:
		if String(t[0]) == "file":
			continue
		var page := HBoxContainer.new()
		page.add_theme_constant_override("separation", 4)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.visible = false
		stack.add_child(page)
		_ribbon_pages[String(t[0])] = page

	# name box + formula bar
	_formula_row = HBoxContainer.new()
	_main.add_child(_formula_row)
	_name_box = LineEdit.new()
	_name_box.custom_minimum_size.x = 100
	_name_box.text_submitted.connect(_on_name_submitted)
	_formula_row.add_child(_name_box)
	var fx := Button.new()
	fx.text = " fx "
	fx.flat = true
	fx.focus_mode = Control.FOCUS_NONE
	fx.tooltip_text = "Insert Function"
	fx.pressed.connect(func(): _insert_function_dialog())
	_formula_row.add_child(fx)
	_formula = TextEdit.new()
	_formula.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formula.custom_minimum_size.y = 30
	_formula.scroll_fit_content_height = true
	_formula.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_formula.placeholder_text = "Type a value, or a formula such as =SUM(A1:A5)"
	_formula.text_changed.connect(_on_formula_changed)
	_formula.gui_input.connect(_on_formula_gui_input)
	_formula_row.add_child(_formula)

	# grid
	_grid = Grid.new()
	_grid.accent = ACCENT
	_main.add_child(_grid)
	_grid.setup(_book)
	_grid.selection_changed.connect(_on_selection_changed)
	_grid.changed.connect(_on_grid_changed)
	_grid.before_change.connect(_push_undo)
	_grid.zoom_wanted.connect(_set_zoom)
	_grid.filter_requested.connect(_on_filter_requested)
	_grid.dropdown_requested.connect(_on_dropdown_requested)
	_grid.context_requested.connect(_on_context_requested)
	_grid.blocked.connect(func(msg: String): Tools.info(self, "Protected sheet", msg))
	_grid.invalid_entry.connect(func(msg: String): Tools.info(self, "Invalid entry", msg))
	_grid.cell_entered.connect(_on_cell_entered)
	_grid.painter_done.connect(func(): _set_status("Format painted."))
	_grid.tool_finished.connect(_on_tool_finished)
	_grid.object_selected.connect(_on_selection_changed)

	# sheet bar + view controls
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 4)
	_main.add_child(bottom)
	var list_btn := MenuButton.new()
	list_btn.text = "☰"
	list_btn.flat = true
	list_btn.focus_mode = Control.FOCUS_NONE
	list_btn.tooltip_text = "All sheets"
	list_btn.about_to_popup.connect(func(): _fill_sheet_list(list_btn.get_popup()))
	list_btn.get_popup().id_pressed.connect(func(id: int): _switch_sheet(id))
	bottom.add_child(list_btn)
	_sheet_bar = HBoxContainer.new()
	_sheet_bar.add_theme_constant_override("separation", 2)
	bottom.add_child(_sheet_bar)
	var spacer3 := Control.new()
	spacer3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer3)
	_stats = Label.new()
	_stats.modulate = Color(1, 1, 1, 0.8)
	bottom.add_child(_stats)
	for vm in [["normal", "▦", "Normal view"], ["layout", "▭", "Page Layout view"], ["pagebreak", "▤", "Page Break Preview"]]:
		var vb := Button.new()
		vb.text = String(vm[1])
		vb.tooltip_text = String(vm[2])
		vb.toggle_mode = true
		vb.flat = true
		vb.focus_mode = Control.FOCUS_NONE
		vb.pressed.connect(_set_view.bind(String(vm[0])))
		bottom.add_child(vb)
		_view_buttons[String(vm[0])] = vb
	(_view_buttons["normal"] as Button).set_pressed_no_signal(true)
	var zm := Button.new()
	zm.text = "−"
	zm.flat = true
	zm.focus_mode = Control.FOCUS_NONE
	zm.pressed.connect(func(): _set_zoom(maxf(0.25, _grid.zoom - 0.1)))
	bottom.add_child(zm)
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 25
	_zoom_slider.max_value = 400
	_zoom_slider.step = 5
	_zoom_slider.value = 100
	_zoom_slider.custom_minimum_size = Vector2(120, 18)
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.focus_mode = Control.FOCUS_NONE
	_zoom_slider.value_changed.connect(func(v: float): _set_zoom(v / 100.0))
	bottom.add_child(_zoom_slider)
	var zp := Button.new()
	zp.text = "+"
	zp.flat = true
	zp.focus_mode = Control.FOCUS_NONE
	zp.pressed.connect(func(): _set_zoom(minf(4.0, _grid.zoom + 0.1)))
	bottom.add_child(zp)
	_zoom_label = Label.new()
	_zoom_label.text = "100%"
	_zoom_label.custom_minimum_size.x = 44
	bottom.add_child(_zoom_label)
	var status_row := HBoxContainer.new()
	_main.add_child(status_row)
	_status = Label.new()
	_status.modulate = Color(1, 1, 1, 0.7)
	status_row.add_child(_status)

	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.file_selected.connect(_on_file_picked)
	add_child(_dialog)

	# File backstage
	_backstage = _build_backstage()
	_backstage.visible = false
	_backstage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main.add_child(_backstage)
	_show_ribbon("home")


func _style_tab(b: Button) -> void:
	var blank := StyleBoxFlat.new()
	blank.bg_color = Color(0, 0, 0, 0)
	blank.border_width_bottom = 3
	blank.border_color = Color(0, 0, 0, 0)
	blank.content_margin_left = 12
	blank.content_margin_right = 12
	blank.content_margin_top = 4
	blank.content_margin_bottom = 4
	var hover := blank.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1, 1, 1, 0.06)
	var active := blank.duplicate() as StyleBoxFlat
	active.bg_color = Color(1, 1, 1, 0.09)
	active.border_color = ACCENT
	b.add_theme_stylebox_override("normal", blank)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("hover_pressed", active)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _show_ribbon(id: String) -> void:
	for k in _ribbon_pages.keys():
		(_ribbon_pages[k] as Control).visible = (k == id)
	for k in _tab_buttons.keys():
		if k != "file":
			(_tab_buttons[k] as Button).set_pressed_no_signal(k == id)


# --- Widget helpers --------------------------------------------------------------------------

func _label_of(text: String) -> String:
	return "%s: %s" % [_ctx, text.replace("\n", " ").strip_edges()] if _ctx != "" else text.replace("\n", " ")


func _reg(label: String, cb: Callable) -> void:
	for e in _palette:
		if String(e[0]) == label:
			return
	_palette.append([label, cb])


func _log(what: String) -> void:
	_journal.append({"t": Time.get_time_string_from_system(), "what": what})
	if _journal.size() > 500:
		_journal.pop_front()


func _wrapcb(label: String, cb: Callable) -> Callable:
	return func():
		_log(label)
		cb.call()


func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip if tip != "" else text
	b.focus_mode = Control.FOCUS_NONE
	var label := _label_of(text)
	_reg(label, cb)
	b.pressed.connect(_wrapcb(label, cb))
	return b


func _icon(icon_name: String) -> Texture2D:
	var theme := EditorInterface.get_editor_theme()
	if icon_name != "" and theme != null and theme.has_icon(icon_name, "EditorIcons"):
		return theme.get_icon(icon_name, "EditorIcons")
	return null


## A tall ribbon button: icon above its label.
func _rbtn(text: String, icon_name: String, cb: Callable, tip: String = "") -> Button:
	var b := _btn(text, cb, tip)
	b.flat = true
	b.custom_minimum_size = Vector2(58, 62)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = false
	b.add_theme_font_size_override("font_size", 12)
	b.icon = _icon(icon_name)
	return b


func _compact(b: Button) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.set_corner_radius_all(3)
	n.content_margin_left = 6
	n.content_margin_right = 6
	n.content_margin_top = 1
	n.content_margin_bottom = 1
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(1, 1, 1, 0.1)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", 12)


func _sbtn(text: String, icon_name: String, cb: Callable, tip: String = "") -> Button:
	var b := _btn(text, cb, tip)
	b.flat = true
	_compact(b)
	b.icon = _icon(icon_name)
	b.add_theme_font_size_override("font_size", 12)
	return b


func _tbtn(text: String, icon_name: String, cb: Callable, tip: String = "") -> Button:
	var b := _sbtn(text, icon_name, cb, tip)
	b.toggle_mode = true
	b.flat = false
	return b


## Menu entries: [label, Callable], "-" (separator), [label, [sub entries]], or [label, Callable, true] for a checked item.
func _fill_popup(pop: PopupMenu, items: Array, prefix: String) -> void:
	var calls: Array = []
	pop.clear()
	_fill_items(pop, items, prefix, calls)
	if not pop.id_pressed.is_connected(_on_popup_id.bind(calls)):
		pass
	for c in pop.id_pressed.get_connections():
		pop.id_pressed.disconnect(c["callable"])
	pop.id_pressed.connect(func(id: int):
		if id >= 0 and id < calls.size() and calls[id] is Callable:
			(calls[id] as Callable).call())


func _on_popup_id(_id: int, _calls: Array) -> void:
	pass


func _fill_items(pop: PopupMenu, items: Array, prefix: String, calls: Array) -> void:
	for it in items:
		if it is String and String(it) == "-":
			pop.add_separator()
			continue
		var label := String(it[0])
		if it[1] is Array:
			var sub := PopupMenu.new()
			sub.name = "sub%d" % pop.item_count
			pop.add_child(sub)
			_fill_items_sub(sub, it[1], prefix + label + " > ")
			pop.add_submenu_node_item(label, sub)
			calls.append(null)
			continue
		var id := calls.size()
		var full := prefix + label
		var cb: Callable = it[1]
		_reg(full, cb)
		calls.append(_wrapcb(full, cb))
		if it.size() > 2:
			pop.add_check_item(label, id)
			pop.set_item_checked(pop.get_item_index(id), bool(it[2]))
		else:
			pop.add_item(label, id)


func _fill_items_sub(sub: PopupMenu, items: Array, prefix: String) -> void:
	var calls: Array = []
	_fill_items(sub, items, prefix, calls)
	sub.id_pressed.connect(func(id: int):
		if id >= 0 and id < calls.size() and calls[id] is Callable:
			(calls[id] as Callable).call())


## A menu button whose items are rebuilt each time it opens (so check marks stay current).
func _mbtn(text: String, icon_name: String, items_fn: Variant, tip: String = "", big: bool = true) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = text + ("" if big else " ▾")
	mb.flat = true
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = tip if tip != "" else text.replace("\n", " ")
	mb.add_theme_font_size_override("font_size", 12)
	if big:
		mb.custom_minimum_size = Vector2(60, 62)
		mb.icon = _icon(icon_name)
		mb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mb.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		mb.expand_icon = false
	else:
		mb.icon = _icon(icon_name)
		_compact(mb)
	var prefix := _label_of(text) + " > "
	var pop := mb.get_popup()
	var build := func():
		var items: Array = items_fn.call() if items_fn is Callable else items_fn
		_fill_popup(pop, items, prefix)
	build.call()
	mb.about_to_popup.connect(build)
	return mb


func _group(page: Control, caption: String) -> HBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 2)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var cap := Label.new()
	cap.text = caption
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 11)
	cap.modulate = Color(1, 1, 1, 0.5)
	col.add_child(cap)
	page.add_child(col)
	var sep := VSeparator.new()
	page.add_child(sep)
	_ctx = (_ctx.split(":")[0] if _ctx.contains(":") else _ctx)
	return body


func _vstack(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(v)
	return v


func _hrow(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	parent.add_child(h)
	return h


func _opt(options: Array, cb: Callable, selected: int = 0, width: int = 0, tip: String = "") -> OptionButton:
	var ob := OptionButton.new()
	for o in options:
		ob.add_item(String(o))
	ob.select(selected)
	ob.focus_mode = Control.FOCUS_NONE
	ob.tooltip_text = tip
	_compact(ob)
	if width > 0:
		ob.custom_minimum_size.x = width
	ob.item_selected.connect(func(i: int):
		_log(_label_of(tip if tip != "" else "option") + " = " + String(options[i]))
		cb.call(i))
	return ob


func _color_pick(label: String, start: Color, cb: Callable, tip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	var b := _btn(label, func(): cb.call("#" + start.to_html(false)), tip)
	b.flat = true
	_compact(b)
	var pick := ColorPickerButton.new()
	pick.color = start
	pick.edit_alpha = false
	pick.custom_minimum_size = Vector2(24, 20)
	pick.focus_mode = Control.FOCUS_NONE
	pick.tooltip_text = "Choose a colour (applies at once)"
	pick.color_changed.connect(func(c: Color):
		start = c
		cb.call("#" + c.to_html(false)))
	row.add_child(b)
	row.add_child(pick)
	var none := _btn("×", func(): cb.call(""), "No colour")
	none.flat = true
	_compact(none)
	row.add_child(none)
	return row


# --- Command language ------------------------------------------------------------------------

static func tokenize(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var in_q := false
	var had := false
	var i := 0
	while i < line.length():
		var ch := line[i]
		if in_q:
			if ch == "\\" and i + 1 < line.length() and (line[i + 1] == "\"" or line[i + 1] == "\\"):
				cur += line[i + 1]
				i += 1
			elif ch == "\"":
				if i + 1 < line.length() and line[i + 1] == "\"":
					cur += "\""
					i += 1
				else:
					in_q = false
			else:
				cur += ch
		elif ch == "\"":
			in_q = true
			had = true
		elif ch == "#" and cur == "" and not had and (i == 0 or line[i - 1] == " "):
			if i + 1 < line.length() and ("0123456789abcdefABCDEF".contains(line[i + 1])):
				cur += ch
			else:
				break
		elif ch == " " or ch == "\t":
			if cur != "" or had:
				out.append(cur)
				cur = ""
				had = false
		else:
			cur += ch
		i += 1
	if cur != "" or had:
		out.append(cur)
	return out


func _parse_sel(text: String) -> Array:
	var t := text.strip_edges().to_upper()
	if t == "":
		return []
	var tgt: String = _book.name_target(text)
	if tgt != "":
		t = tgt.split("!")[tgt.split("!").size() - 1].replace("$", "").to_upper()
	var parts := t.split(":")
	if parts.size() == 2 and F.is_letters(parts[0]) and F.is_letters(parts[1]):
		var c0: int = F.parse_ref(parts[0] + "1").x
		var c1: int = F.parse_ref(parts[1] + "1").x
		return Ops.norm(c0, 0, c1, Model.MAX_ROWS - 1) if c0 >= 0 and c1 >= 0 else []
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Ops.norm(0, int(parts[0]) - 1, Model.MAX_COLS - 1, int(parts[1]) - 1)
	if parts.size() == 1 and F.is_letters(parts[0]):
		var c: int = F.parse_ref(parts[0] + "1").x
		return Ops.norm(c, 0, c, Model.MAX_ROWS - 1) if c >= 0 else []
	if parts.size() == 1 and parts[0].is_valid_int():
		return Ops.norm(0, int(parts[0]) - 1, Model.MAX_COLS - 1, int(parts[0]) - 1)
	return Ops.parse_rect(t)


func _sel_text() -> String:
	var r: Array = _grid.sel_rect()
	return Ops.ref_text(r)


func _on_off(a: Array, idx: int) -> Variant:
	if a.size() <= idx:
		return null
	var v := String(a[idx]).to_lower()
	if v in ["on", "true", "yes", "1"]:
		return true
	if v in ["off", "false", "no", "0"]:
		return false
	return null


## Records a line for the macro recorder (adds a select line when the selection moved).
func _rec(line: String) -> void:
	if not _recording or _scripting:
		return
	var sel := _sel_text()
	if sel != _last_rec_sel and not line.begins_with("select ") and not line.begins_with("sheet ") and not line.begins_with("goto "):
		_macro_lines.append("select " + sel)
		_last_rec_sel = sel
	if line.begins_with("select ") or line.begins_with("goto "):
		_last_rec_sel = line.get_slice(" ", 1)
	_macro_lines.append(line)


## Runs one command line from a ribbon button, journalling and recording it.
func _do(line: String) -> void:
	var msg := _run_line(line)
	if not line.begins_with("set "):
		_rec(line)   # "set" is recorded by the grid's cell_entered signal
	if msg != "":
		_set_status(msg)


func _run_line(line: String) -> String:
	var lead := line.strip_edges()
	if lead.to_lower().begins_with("set "):
		# set REF value: the value is the rest of the line, so formulas with quotes and spaces work unquoted.
		var rest := lead.substr(4).strip_edges()
		var sp := rest.find(" ")
		if sp > 0:
			var val := rest.substr(sp + 1).strip_edges()
			if val.length() >= 2 and val.begins_with("\"") and val.ends_with("\"") and not val.substr(1, val.length() - 2).contains("\"\"") and not val.begins_with("\"="):
				val = val.substr(1, val.length() - 2)
			elif val.length() >= 2 and val.begins_with("\"") and val.ends_with("\""):
				val = val.substr(1, val.length() - 2).replace("\"\"", "\"")
			_log(line)
			return _exec("set", [rest.substr(0, sp), val])
	var tok := tokenize(line)
	if tok.is_empty():
		return ""
	var name := String(tok[0]).to_lower()
	var args: Array = []
	for i in range(1, tok.size()):
		args.append(tok[i])
	_log(line)
	return _exec(name, args)


## Runs a whole script; returns the log lines. Stops at the first error line starting with "Error".
func run_script(text: String) -> PackedStringArray:
	var log := PackedStringArray()
	var was := _scripting
	_scripting = true
	var n := 0
	for raw_line in text.split("\n"):
		n += 1
		var line := raw_line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var msg := _run_line(line)
		log.append("%d: %s -> %s" % [n, line, msg if msg != "" else "ok"])
		if msg.begins_with("Error"):
			break
	_scripting = was
	return log


func _need_grid_edit() -> bool:
	return true


## The command interpreter. Returns a short message ("Error: ..." on failure).
func _exec(name: String, a: Array) -> String:
	var rect: Array = []
	match name:
		"select", "goto":
			if a.is_empty():
				return "Error: select needs a range such as A1:C5"
			rect = _parse_sel(String(a[0]))
			if rect.is_empty():
				return "Error: '%s' is not a range" % a[0]
			_grid.select(Vector2i(int(rect[0]), int(rect[1])), Vector2i(int(rect[2]), int(rect[3])))
			return "Selected %s" % Ops.ref_text(rect)
		"set":
			if a.size() < 2:
				return "Error: set needs a cell and a value"
			rect = _parse_sel(String(a[0]))
			if rect.is_empty():
				return "Error: '%s' is not a cell" % a[0]
			_grid.select(Vector2i(int(rect[0]), int(rect[1])))
			if not _grid.set_cell_text(int(rect[0]), int(rect[1]), String(a[1])):
				return "Error: could not set %s" % a[0]
			return "Set %s" % a[0]
		"clear":
			var what := String(a[0]).to_lower() if not a.is_empty() else "all"
			match what:
				"contents": _grid.clear_part("contents")
				"formats": _grid.clear_part("formats")
				"notes": _grid.clear_part("notes")
				_: _grid.clear_all_in_selection()
			return "Cleared " + what
		"bold", "italic", "underline", "strike":
			var key: String = {"bold": "b", "italic": "i", "underline": "u", "strike": "s"}[name]
			var on: Variant = _on_off(a, 0)
			if on == null:
				_grid.toggle_style(key)
			else:
				_grid.apply_style(key, on)
			return ""
		"fill":
			_grid.apply_style("fill", String(a[0]) if not a.is_empty() and String(a[0]) != "none" else "")
			return ""
		"font-color", "color":
			_grid.apply_style("fg", String(a[0]) if not a.is_empty() and String(a[0]) != "none" else "")
			return ""
		"font":
			_grid.apply_style("font", String(a[0]) if not a.is_empty() and String(a[0]) != "Default" else "")
			return ""
		"size":
			if a.is_empty() or not String(a[0]).is_valid_float():
				return "Error: size needs a number"
			_grid.apply_style("size", float(a[0]) if float(a[0]) != 11.0 else null)
			return ""
		"align":
			if a.is_empty():
				return "Error: align left|center|right"
			_grid.apply_style("al", String(a[0]).to_lower())
			return ""
		"valign":
			if a.is_empty():
				return "Error: valign top|middle|bottom"
			_grid.apply_style("va", String(a[0]).to_lower() if String(a[0]).to_lower() != "bottom" else "")
			return ""
		"wrap":
			var w: Variant = _on_off(a, 0)
			_grid.apply_style("wrap", (not bool(_book.cell(_grid.anchor.x, _grid.anchor.y).get("wrap", false))) if w == null else w)
			return ""
		"indent":
			var cur := int(_book.cell(_grid.anchor.x, _grid.anchor.y).get("ind", 0))
			var nv := int(a[0]) if not a.is_empty() and String(a[0]).is_valid_int() else cur + 1
			_grid.apply_style("ind", maxi(0, nv) if nv > 0 else null)
			return ""
		"format":
			var f := String(a[0]).to_lower() if not a.is_empty() else "general"
			if f != "general" and not Model.FORMATS.has(f):
				return "Error: unknown format '%s'" % f
			_grid.apply_style("fmt", "" if f == "general" else f)
			_grid.apply_style("fmtx", "")
			return "Format " + f
		"decimals":
			if a.is_empty() or not String(a[0]).is_valid_int():
				return "Error: decimals needs a number"
			_grid.apply_style("dec", clampi(int(a[0]), 0, 15))
			return ""
		"border":
			_grid.apply_border(String(a[0]).to_lower() if not a.is_empty() else "all", String(a[1]) if a.size() > 1 else "#202124")
			return ""
		"merge":
			_push_undo()
			var r: Array = _grid.sel_rect()
			Ops.merge_cells(_book, r)
			_grid.select(Vector2i(int(r[0]), int(r[1])), Vector2i(int(r[2]), int(r[3])))
			_on_grid_changed()
			return "Merged " + Ops.ref_text(r)
		"unmerge":
			_push_undo()
			var n := Ops.unmerge(_book, _grid.sel_rect())
			_on_grid_changed()
			return "Unmerged %d" % n
		"width":
			if a.size() < 2:
				return "Error: width COL PIXELS"
			var ci: int = F.parse_ref(String(a[0]).to_upper() + "1").x
			if ci < 0:
				return "Error: '%s' is not a column" % a[0]
			_push_undo()
			_book.set_col_width(ci, int(float(a[1])))
			_on_grid_changed()
			return ""
		"height":
			if a.size() < 2 or not String(a[0]).is_valid_int():
				return "Error: height ROW PIXELS"
			_push_undo()
			Ops.set_row_height(_book, int(a[0]) - 1, int(float(a[1])))
			_on_grid_changed()
			return ""
		"autofit":
			var what2 := String(a[0]).to_lower() if not a.is_empty() else "col"
			var r2: Array = _grid.sel_rect()
			for k in range(int(r2[1]) if what2.begins_with("row") else int(r2[0]), (int(r2[3]) if what2.begins_with("row") else int(r2[2])) + 1):
				if what2.begins_with("row"):
					_grid.autofit_row(k)
				else:
					_grid.autofit_col(k)
			return ""
		"hide", "unhide":
			var axis := 1 if not a.is_empty() and String(a[0]).to_lower().begins_with("row") else 0
			var r3: Array = _grid.sel_rect()
			_push_undo()
			var lo: int = int(r3[1]) if axis == 1 else int(r3[0])
			var hi: int = int(r3[3]) if axis == 1 else int(r3[2])
			if name == "unhide":
				lo = maxi(0, lo - 1)
				hi = mini((Model.MAX_ROWS if axis == 1 else Model.MAX_COLS) - 1, hi + 1)
			Ops.set_hidden(_book, axis, lo, hi, name == "hide")
			_on_grid_changed()
			return ""
		"insert", "delete":
			var is_row := a.is_empty() or String(a[0]).to_lower().begins_with("row")
			var cnt := int(a[1]) if a.size() > 1 and String(a[1]).is_valid_int() else 0
			_line_op(1 if is_row else 0, name == "insert", cnt)
			return ""
		"sort":
			var asc := a.is_empty() or String(a[0]).to_lower() != "desc"
			var col := -1
			if a.size() > 1:
				col = F.parse_ref(String(a[1]).to_upper() + "1").x
			return _sort(asc, col)
		"filter":
			var fo: Variant = _on_off(a, 0)
			var has: bool = _book.sheet().has("filter")
			if fo == null or bool(fo) != has:
				_push_undo()
				var rr: Array = _grid.sel_rect()
				if rr[0] == rr[2] and rr[1] == rr[3]:
					rr = _current_region()
				Ops.start_filter(_book, rr)
				_on_grid_changed()
			return "Filter " + ("on" if _book.sheet().has("filter") else "off")
		"freeze":
			_push_undo()
			var what3 := String(a[0]).to_lower() if not a.is_empty() else "both"
			var cur_f: Array = _book.sheet().get("freeze", [0, 0])
			var fr := int(cur_f[1])
			var fc := int(cur_f[0])
			match what3:
				"off": fr = 0; fc = 0
				"rows": fr = int(a[1]) if a.size() > 1 else _grid.anchor.y
				"cols": fc = int(a[1]) if a.size() > 1 else _grid.anchor.x
				_:
					fr = _grid.anchor.y
					fc = _grid.anchor.x
			_book.sheet()["freeze"] = [fc, fr]
			_book.invalidate()
			_grid.first_row = maxi(_grid.first_row, fr)
			_grid.first_col = maxi(_grid.first_col, fc)
			_grid.refresh()
			_on_grid_changed()
			return "Freeze panes: %d rows, %d columns" % [fr, fc]
		"group", "ungroup":
			var is_r := a.is_empty() or String(a[0]).to_lower().begins_with("row")
			var r4: Array = _grid.sel_rect()
			_push_undo()
			Ops.group(_book, 1 if is_r else 0, int(r4[1]) if is_r else int(r4[0]), int(r4[3]) if is_r else int(r4[2]), 1 if name == "group" else -1)
			_on_grid_changed()
			return ""
		"autosum":
			_autosum(String(a[0]).to_upper() if not a.is_empty() else "SUM")
			return ""
		"fillseries":
			_grid.fill_selection(a.is_empty() or String(a[0]).to_lower() != "right")
			return ""
		"name":
			if a.size() >= 3 and String(a[0]).to_lower() == "define":
				_push_undo()
				var tgt := String(a[2])
				if not tgt.contains("!"):
					tgt = _quote_sheet(String(_book.sheet()["name"])) + "!" + tgt
				if not _book.define_name(String(a[1]), tgt):
					return "Error: '%s' is not a valid name" % a[1]
				_on_grid_changed()
				return "Defined %s" % a[1]
			if a.size() >= 2 and String(a[0]).to_lower() == "delete":
				_push_undo()
				for k in _book.names.keys():
					if String(k).to_lower() == String(a[1]).to_lower():
						_book.names.erase(k)
				_on_grid_changed()
				return "Deleted name"
			return "Error: name define NAME REF | name delete NAME"
		"cf":
			return _cmd_cf(a)
		"validate":
			return _cmd_validate(a)
		"note":
			_push_undo()
			_book.set_style(_grid.anchor.x, _grid.anchor.y, "note", String(a[0]) if not a.is_empty() else "")
			_on_grid_changed()
			return "Note set"
		"comment":
			_push_undo()
			_add_comment(_grid.anchor.x, _grid.anchor.y, String(a[0]) if not a.is_empty() else "")
			_on_grid_changed()
			return "Comment added"
		"chart":
			return _insert_chart(String(a[0]).to_lower() if not a.is_empty() else "column", String(a[1]) if a.size() > 1 else "")
		"sheet":
			return _cmd_sheet(a)
		"zoom":
			if a.is_empty() or not String(a[0]).is_valid_float():
				return "Error: zoom needs a percentage"
			_set_zoom(float(a[0]) / 100.0)
			return ""
		"calc":
			_book.manual_calc = not a.is_empty() and String(a[0]).to_lower() == "manual"
			_book.calculate()
			_on_grid_changed()
			return "Calculation: " + ("manual" if _book.manual_calc else "automatic")
		"calculate":
			_book.calculate()
			_grid.refresh()
			return "Recalculated"
		"theme":
			if a.is_empty() or not Ops.THEMES.has(String(a[0])):
				return "Error: theme one of " + ", ".join(PackedStringArray(Ops.THEMES.keys()))
			_book.theme_name = String(a[0])
			_grid.refresh()
			return "Theme " + String(a[0])
		"flash":
			var r5: Array = _grid.sel_rect()
			_push_undo()
			var n5 := An.flash_fill(_book, int(r5[0]), int(r5[1]), maxi(int(r5[3]), _book.used_size().y - 1))
			_on_grid_changed()
			return "Flash Fill filled %d cells" % n5
		"text2cols":
			var r6: Array = _grid.sel_rect()
			_push_undo()
			var d := String(a[0]) if not a.is_empty() else ","
			if d == "tab":
				d = "\t"
			elif d == "space":
				d = " "
			var w6 := An.text_to_columns(_book, int(r6[0]), int(r6[1]), mini(int(r6[3]), maxi(0, _book.used_size().y - 1)), d, false)
			_on_grid_changed()
			return "Split into %d columns" % w6
		"dedupe":
			_dedupe()
			return ""
		"find":
			if a.is_empty():
				return "Error: find TEXT"
			var hits := An.find_all(_book, String(a[0]), false, false, false, false)
			if not hits.is_empty():
				_grid.select(Vector2i(int(hits[0][1]), int(hits[0][2])))
			return "%d match%s" % [hits.size(), "" if hits.size() == 1 else "es"]
		"replace":
			if a.size() < 2:
				return "Error: replace OLD NEW"
			_push_undo()
			var n6 := An.replace_all(_book, String(a[0]), String(a[1]), false, false, false)
			_on_grid_changed()
			return "Replaced in %d cells" % n6
		"save":
			if not a.is_empty():
				_save_to(String(a[0]))
			else:
				_save_pressed()
			return "Saved"
		"export":
			var kind := String(a[0]).to_lower() if not a.is_empty() else "pdf"
			var target := String(a[1]) if a.size() > 1 else ""
			if target == "":
				return "Error: export csv|pdf PATH"
			if kind == "pdf":
				return _export_pdf(target, false)
			var f := FileAccess.open(target, FileAccess.WRITE)
			if f == null:
				return "Error: cannot write " + target
			f.store_string(_book.to_csv())
			return "Exported " + target
		"undo":
			_undo_pressed()
			return ""
		"redo":
			_redo_pressed()
			return ""
		"print":
			return String(a[0]) if not a.is_empty() else ""
		"run":
			if a.is_empty() or not (_book.macros as Dictionary).has(String(a[0])):
				return "Error: no macro named '%s'" % (a[0] if not a.is_empty() else "")
			var lines := run_script(String(_book.macros[String(a[0])]))
			return "Ran macro %s (%d lines)" % [a[0], lines.size()]
	return "Error: unknown command '%s' (open Automate > Agent Control for the list)" % name


func _quote_sheet(n: String) -> String:
	return n if n.is_valid_identifier() else "'" + n.replace("'", "''") + "'"


func _cmd_cf(a: Array) -> String:
	if a.is_empty():
		return "Error: cf gt|lt|eq|between|contains|dup|top|bottom|above|below|scale|bar VALUE [#fill]"
	var r: Array = _grid.sel_rect()
	var kind := String(a[0]).to_lower()
	var rule := {"rng": r.duplicate()}
	var fill := "#ffc7ce"
	var fg := "#9c0006"
	var args := a.slice(1)
	for x in args.duplicate():
		if String(x).begins_with("#"):
			fill = String(x)
			args.erase(x)
	match kind:
		"gt", "lt", "ge", "le", "eq", "ne":
			if args.is_empty():
				return "Error: cf %s needs a value" % kind
			rule.merge({"type": "cell", "op": kind, "a": String(args[0])})
		"between":
			if args.size() < 2:
				return "Error: cf between A B"
			rule.merge({"type": "cell", "op": "between", "a": String(args[0]), "b": String(args[1])})
		"contains", "begins", "ends":
			rule.merge({"type": "text", "op": kind, "a": String(args[0]) if not args.is_empty() else ""})
		"dup", "unique":
			rule["type"] = kind
		"top", "bottom":
			rule.merge({"type": kind, "n": int(args[0]) if not args.is_empty() else 10})
		"above", "below":
			rule.merge({"type": "avg", "op": kind})
		"scale":
			rule.merge({"type": "scale", "c1": "#f8696b", "c2": "#63be7b", "c3": "#ffeb84"})
		"bar":
			rule.merge({"type": "bar", "color": fill if fill != "#ffc7ce" else "#638ec6"})
		"icons":
			rule["type"] = "icons"
		"formula":
			rule.merge({"type": "formula", "expr": String(args[0]) if not args.is_empty() else ""})
		"clear":
			_push_undo()
			var list: Array = _book.extra("cf", [])
			for k in range(list.size() - 1, -1, -1):
				if Ops.intersects(list[k]["rng"], r):
					list.remove_at(k)
			_on_grid_changed()
			return "Cleared rules"
		_:
			return "Error: unknown cf type '%s'" % kind
	if kind not in ["scale", "bar", "icons"]:
		rule["fill"] = fill
		rule["fg"] = fg
	_push_undo()
	(_book.extra("cf", []) as Array).append(rule)
	_on_grid_changed()
	return "Added %s rule" % kind


func _cmd_validate(a: Array) -> String:
	var r: Array = _grid.sel_rect()
	var kind := String(a[0]).to_lower() if not a.is_empty() else ""
	_push_undo()
	var dv: Array = _book.extra("dv", [])
	for k in range(dv.size() - 1, -1, -1):
		if Ops.intersects(dv[k]["rng"], r):
			dv.remove_at(k)
	match kind:
		"clear":
			pass
		"list":
			dv.append({"rng": r.duplicate(), "type": "list", "list": String(a[1]) if a.size() > 1 else ""})
		"whole", "decimal", "date", "length":
			if a.size() < 3:
				return "Error: validate %s MIN MAX" % kind
			dv.append({"rng": r.duplicate(), "type": kind, "op": "between", "a": String(a[1]), "b": String(a[2])})
		_:
			return "Error: validate list|whole|decimal|date|length|clear"
	_on_grid_changed()
	return "Validation " + kind


func _cmd_sheet(a: Array) -> String:
	if a.is_empty():
		return "Error: sheet new|rename|goto|delete|copy|move"
	match String(a[0]).to_lower():
		"new":
			_new_sheet(String(a[1]) if a.size() > 1 else "")
			return "New sheet"
		"rename":
			if a.size() < 2:
				return "Error: sheet rename NAME"
			_push_undo()
			if not _book.rename_sheet(_book.active, String(a[1])):
				return "Error: bad or duplicate sheet name"
			_on_grid_changed()
			_refresh_all()
			return "Renamed"
		"goto":
			var i: int = _book.find_sheet(String(a[1])) if a.size() > 1 else -1
			if i < 0:
				return "Error: no such sheet"
			_switch_sheet(i)
			return ""
		"delete":
			_delete_sheet()
			return ""
		"copy":
			_copy_sheet()
			return "Copied sheet"
		"move":
			_move_sheet(-1 if a.size() > 1 and String(a[1]).to_lower() == "left" else 1)
			return ""
	return "Error: unknown sheet command"


# --- Refresh ---------------------------------------------------------------------------------

func _refresh_all() -> void:
	_rebuild_sheet_tabs()
	_on_selection_changed()
	_update_title()
	_update_history_buttons()
	_grid.refresh()


func _update_title() -> void:
	var name := _path.get_file() if _path != "" else "Book1"
	_file_label.text = name + (" •" if _dirty else "")


func _rebuild_sheet_tabs() -> void:
	for c in _sheet_bar.get_children():
		_sheet_bar.remove_child(c)
		c.queue_free()
	for i in _book.sheets.size():
		var b := Button.new()
		b.text = String(_book.sheets[i]["name"])
		b.toggle_mode = true
		b.button_group = _sheet_group
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(i == _book.active)
		_style_tab(b)
		var tc := String(_book.sheets[i].get("color", ""))
		if tc != "":
			var sb := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.border_color = Color.html(tc)
			b.add_theme_stylebox_override("normal", sb)
		b.pressed.connect(_switch_sheet.bind(i))
		b.gui_input.connect(_on_sheet_tab_input.bind(i))
		b.tooltip_text = "Double-click to rename, right-click for more"
		_sheet_bar.add_child(b)
	var plus := _btn("+", func(): _new_sheet(""), "Add a sheet")
	plus.flat = true
	_sheet_bar.add_child(plus)


func _fill_sheet_list(pop: PopupMenu) -> void:
	pop.clear()
	for i in _book.sheets.size():
		pop.add_check_item(String(_book.sheets[i]["name"]), i)
		pop.set_item_checked(i, i == _book.active)


func _on_sheet_tab_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			_switch_sheet(index)
			_rename_sheet_dialog()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_switch_sheet(index)
			var pm := PopupMenu.new()
			add_child(pm)
			var items: Array = [["Insert Sheet", func(): _new_sheet("")], ["Rename…", func(): _rename_sheet_dialog()], ["Delete", func(): _delete_sheet()], ["Move Left", func(): _move_sheet(-1)], ["Move Right", func(): _move_sheet(1)], ["Duplicate", func(): _copy_sheet()], ["Tab Color…", func(): _tab_color_dialog()]]
			_fill_popup(pm, items, "Sheet tab > ")
			pm.popup_hide.connect(func(): pm.queue_free.call_deferred())
			pm.popup(Rect2i(Vector2i(get_global_mouse_position()), Vector2i(0, 0)))


func _on_selection_changed() -> void:
	if _syncing or _grid == null:
		return
	_syncing = true
	var a: Vector2i = _grid.anchor
	var r: Array = _grid.sel_rect()
	if int(r[0]) == int(r[2]) and int(r[1]) == int(r[3]):
		_name_box.text = Model.key(a.x, a.y)
	else:
		_name_box.text = "%s:%s" % [Model.key(int(r[0]), int(r[1])), Model.key(int(r[2]), int(r[3]))]
	var et: String = _grid.edit_text()
	if _formula.text != et:
		_formula.text = et
	var cd: Dictionary = _book.cell(a.x, a.y)
	var fmt := String(cd.get("fmt", "general"))
	if _fmt_box != null:
		_fmt_box.select(maxi(0, Model.FORMATS.find(fmt)))
	if _font_box != null:
		var fi := FONTS.find(String(cd.get("font", "Default")))
		_font_box.select(maxi(0, fi))
	if _size_box != null:
		var si := SIZES.find(int(cd.get("size", 11)))
		_size_box.select(maxi(0, si))
	var st: Dictionary = _grid.selection_stats()
	if int(st["count"]) > 1 or int(st["nums"]) > 0:
		_stats.text = "Average: %s    Count: %d    Sum: %s   " % [Model.format_number(float(st["avg"]), "general"), int(st["count"]), Model.format_number(float(st["sum"]), "general")]
	else:
		_stats.text = ""
	_syncing = false
	_update_watch()


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text


# --- Formula bar and name box ----------------------------------------------------------------

func _on_formula_changed() -> void:
	if _syncing:
		return
	_syncing = true
	_grid.set_edit_text(_formula.text)
	_syncing = false


func _on_formula_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed:
		var k := event as InputEventKey
		if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not k.shift_pressed:
			var text := _formula.text
			_formula.accept_event()
			if _grid.is_editing():
				_grid.cancel_edit()
			_grid.set_cell_text(_grid.anchor.x, _grid.anchor.y, text)
			_grid.select(Vector2i(_grid.anchor.x, _grid.anchor.y + 1))
			_grid.grab_focus()
		elif k.keycode == KEY_ESCAPE:
			_formula.accept_event()
			_grid.cancel_edit()
			_grid.grab_focus()


func _on_name_submitted(text: String) -> void:
	var rect := _parse_sel(text)
	if rect.is_empty():
		_set_status("'%s' is not a cell address or defined name (try B7, A1:C5 or a name)." % text)
		_on_selection_changed()
		return
	_grid.select(Vector2i(int(rect[0]), int(rect[1])), Vector2i(int(rect[2]), int(rect[3])))
	_grid.grab_focus()


func _on_cell_entered(c: int, r: int, text: String) -> void:
	_log("Enter %s = %s" % [Model.key(c, r), text])
	if _recording and not _scripting:
		_rec("set %s %s" % [Model.key(c, r), "\"" + text.replace("\"", "\"\"") + "\""])


# --- Grid events, undo -----------------------------------------------------------------------

func _on_grid_changed() -> void:
	_dirty = true
	_book.invalidate()
	_update_title()
	_on_selection_changed()
	_update_history_buttons()
	_grid.queue_redraw()


func _push_undo() -> void:
	var snap: String = _book.to_json()
	if not _undo.is_empty() and _undo[_undo.size() - 1] == snap:
		return
	_undo.append(snap)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_update_history_buttons()


func _update_history_buttons() -> void:
	if _undo_btn != null:
		_undo_btn.disabled = _undo.is_empty()
		_redo_btn.disabled = _redo.is_empty()


func _undo_pressed() -> void:
	if _undo.is_empty():
		return
	_redo.append(_book.to_json())
	_book.from_json(_undo.pop_back())
	_after_restore()


func _redo_pressed() -> void:
	if _redo.is_empty():
		return
	_undo.append(_book.to_json())
	_book.from_json(_redo.pop_back())
	_after_restore()


func _after_restore() -> void:
	_dirty = true
	_book.invalidate()
	_grid.chart_sel = -1
	_grid.ink_sel = -1
	_refresh_all()


func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not is_visible_in_tree():
		return
	var k := event as InputEventKey
	if not k.pressed:
		return
	if k.keycode == KEY_F9 and not _formula.has_focus():
		_do("calculate")
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_ESCAPE and _backstage != null and _backstage.visible:
		_hide_backstage()
		get_viewport().set_input_as_handled()
		return
	if not (k.ctrl_pressed or k.meta_pressed):
		return
	if k.shift_pressed and k.keycode == KEY_P:
		_open_palette()
		get_viewport().set_input_as_handled()
		return
	if _grid.is_editing() or _formula.has_focus() or _name_box.has_focus():
		return
	match k.keycode:
		KEY_Z:
			if k.shift_pressed:
				_redo_pressed()
			else:
				_undo_pressed()
			get_viewport().set_input_as_handled()
		KEY_Y:
			_redo_pressed()
			get_viewport().set_input_as_handled()
		KEY_S:
			_save_pressed()
			get_viewport().set_input_as_handled()
		KEY_F:
			_find_dialog(false)
			get_viewport().set_input_as_handled()
		KEY_H:
			_find_dialog(true)
			get_viewport().set_input_as_handled()
		KEY_G:
			_goto_dialog()
			get_viewport().set_input_as_handled()
		KEY_N:
			_new_book()
			get_viewport().set_input_as_handled()
		KEY_O:
			_open_pressed()
			get_viewport().set_input_as_handled()
		KEY_P:
			_print_pdf()
			get_viewport().set_input_as_handled()


# --- Overridable feature hooks (filled in by dotcraft_editor.gd) ------------------------------

func _open_palette() -> void:
	pass


func _insert_function_dialog() -> void:
	pass


func _find_dialog(_replace: bool) -> void:
	pass


func _goto_dialog() -> void:
	pass


func _rename_sheet_dialog() -> void:
	pass


func _tab_color_dialog() -> void:
	pass


func _on_filter_requested(_col: int, _rect: Rect2) -> void:
	pass


func _on_dropdown_requested(_c: int, _r: int, _rect: Rect2) -> void:
	pass


func _on_context_requested(_at: Vector2) -> void:
	pass


func _on_tool_finished() -> void:
	pass


func _update_watch() -> void:
	pass


func _add_comment(c: int, r: int, text: String) -> void:
	var cd: Dictionary = _book.cell(c, r)
	var thread: Array = (cd.get("cmt", []) as Array).duplicate(true)
	thread.append({"by": "You", "text": text, "t": Time.get_datetime_string_from_system()})
	_book.set_style(c, r, "cmt", thread)


func _insert_chart(_type: String, _title: String) -> String:
	return "Error: charts are not available"


func _build_backstage() -> Control:
	return Control.new()


func _show_backstage(_page: String) -> void:
	pass


func _hide_backstage() -> void:
	pass


# --- Commands: lines, sorting, sheets --------------------------------------------------------

func _current_region() -> Array:
	var a: Vector2i = _grid.anchor
	var used: Vector2i = _book.used_size()
	if used.x == 0:
		return [a.x, a.y, a.x, a.y]
	var c0 := a.x
	var c1 := a.x
	var r0 := a.y
	var r1 := a.y
	var grew := true
	while grew:
		grew = false
		for r in range(maxi(0, r0 - 1), mini(used.y - 1, r1 + 1) + 1):
			for c in range(maxi(0, c0 - 1), mini(used.x - 1, c1 + 1) + 1):
				if _book.raw(c, r) != "":
					if c < c0 or c > c1 or r < r0 or r > r1:
						c0 = mini(c0, c)
						c1 = maxi(c1, c)
						r0 = mini(r0, r)
						r1 = maxi(r1, r)
						grew = true
	return [c0, r0, c1, r1]


func _line_op(axis: int, insert: bool, count: int = 0) -> void:
	_push_undo()
	var r: Array = _grid.sel_rect()
	var lo: int = int(r[1]) if axis == 1 else int(r[0])
	var hi: int = int(r[3]) if axis == 1 else int(r[2])
	var n: int = count if count > 0 else (hi - lo + 1)
	if insert:
		for i in n:
			_book.insert_line(axis, lo)
	else:
		for i in n:
			_book.delete_line(axis, lo)
	_on_grid_changed()
	_set_status(("Inserted " if insert else "Deleted ") + ("rows" if axis == 1 else "columns") + ". Formulas were updated.")


func _sort(ascending: bool, col: int = -1) -> String:
	var r: Array = _grid.sel_rect()
	var used: Vector2i = _book.used_size()
	var fl: Dictionary = _book.sheet().get("filter", {})
	if int(r[1]) == int(r[3]) and int(r[0]) == int(r[2]):
		r = fl["rng"].duplicate() if not fl.is_empty() else _current_region()
		if not fl.is_empty():
			r[1] = int(r[1]) + 1
		elif int(r[3]) > int(r[1]):
			var first_num: bool = _book.is_number_cell(int(r[0]), int(r[1]))
			if not first_num:
				r[1] = int(r[1]) + 1
	var last_r := mini(int(r[3]), maxi(used.y - 1, int(r[1])))
	var last_c := mini(int(r[2]), maxi(used.x - 1, int(r[0])))
	if last_r <= int(r[1]):
		return "Select the rows to sort first (more than one row)."
	var by: int = col if col >= 0 else (_grid.anchor.x if _grid.anchor.x >= int(r[0]) and _grid.anchor.x <= last_c else int(r[0]))
	_push_undo()
	_book.sort_range(int(r[0]), int(r[1]), last_c, last_r, by, ascending)
	if not fl.is_empty():
		Ops.apply_filter(_book)
	_on_grid_changed()
	return "Sorted %d rows by column %s." % [last_r - int(r[1]) + 1, Model.col_name(by)]


func _dedupe() -> void:
	var r: Array = _grid.sel_rect()
	var used: Vector2i = _book.used_size()
	if int(r[0]) == int(r[2]) and int(r[1]) == int(r[3]):
		r = _current_region()
	var last_r := mini(int(r[3]), maxi(used.y - 1, int(r[1])))
	var last_c := mini(int(r[2]), maxi(used.x - 1, int(r[0])))
	_push_undo()
	var n: int = _book.remove_duplicates(int(r[0]), int(r[1]), last_c, last_r)
	_on_grid_changed()
	_set_status("Removed %d duplicate row%s." % [n, "" if n == 1 else "s"])


func _autosum(fn: String) -> void:
	var a: Vector2i = _grid.anchor
	var r: Array = _grid.sel_rect()
	if int(r[0]) != int(r[2]) or int(r[1]) != int(r[3]):
		var f := "=%s(%s:%s)" % [fn, Model.key(int(r[0]), int(r[1])), Model.key(int(r[2]), int(r[3]))]
		_grid.set_cell_text(int(r[2]), mini(int(r[3]) + 1, Model.MAX_ROWS - 1), f)
		return
	var top := a.y
	while top > 0 and _book.is_number_cell(a.x, top - 1):
		top -= 1
	if top < a.y:
		_grid.set_cell_text(a.x, a.y, "=%s(%s:%s)" % [fn, Model.key(a.x, top), Model.key(a.x, a.y - 1)])
		return
	var left := a.x
	while left > 0 and _book.is_number_cell(left - 1, a.y):
		left -= 1
	if left < a.x:
		_grid.set_cell_text(a.x, a.y, "=%s(%s:%s)" % [fn, Model.key(left, a.y), Model.key(a.x - 1, a.y)])
		return
	_grid.set_edit_text("=%s(" % fn)


func _switch_sheet(i: int) -> void:
	if _grid.is_editing():
		_grid.commit_edit(0, 0)
	_book.active = clampi(i, 0, _book.sheets.size() - 1)
	_book.invalidate()
	_grid.first_row = 0
	_grid.first_col = 0
	_grid.chart_sel = -1
	_grid.ink_sel = -1
	_grid.traces.clear()
	_grid.select(Vector2i(0, 0))
	_rebuild_sheet_tabs()
	_grid.refresh()


func _wb_locked() -> bool:
	if _book.protect_wb:
		Tools.info(self, "Workbook protected", "The workbook structure is protected, so sheets can't be added, removed, renamed or moved. Unprotect it in Review > Protect Workbook.")
		return true
	return false


func _new_sheet(name: String) -> void:
	if _wb_locked():
		return
	_push_undo()
	var n: int = _book.sheets.size() + 1
	var nm := name if name != "" else "Sheet%d" % n
	while _book.sheets.any(func(s): return String(s["name"]).to_lower() == nm.to_lower()):
		n += 1
		nm = "Sheet%d" % n
	_book.sheets.append(Model.new_sheet(nm))
	_book.active = _book.sheets.size() - 1
	_dirty = true
	_refresh_all()


func _copy_sheet() -> void:
	if _wb_locked():
		return
	_push_undo()
	var copy: Dictionary = (_book.sheet() as Dictionary).duplicate(true)
	var base := String(copy["name"])
	var n := 2
	var nm := "%s (%d)" % [base, n]
	while _book.find_sheet(nm) >= 0:
		n += 1
		nm = "%s (%d)" % [base, n]
	copy["name"] = nm
	_book.sheets.insert(_book.active + 1, copy)
	_book.active += 1
	_dirty = true
	_refresh_all()


func _move_sheet(dir: int) -> void:
	if _wb_locked():
		return
	var i: int = _book.active
	var j := clampi(i + dir, 0, _book.sheets.size() - 1)
	if i == j:
		return
	_push_undo()
	var s: Variant = _book.sheets[i]
	_book.sheets.remove_at(i)
	_book.sheets.insert(j, s)
	_book.active = j
	_book.invalidate()
	_dirty = true
	_refresh_all()


func _delete_sheet() -> void:
	if _wb_locked():
		return
	if _book.sheets.size() <= 1:
		_set_status("A workbook needs at least one sheet.")
		return
	_push_undo()
	_book.sheets.remove_at(_book.active)
	_book.active = clampi(_book.active, 0, _book.sheets.size() - 1)
	_book.invalidate()
	_dirty = true
	_refresh_all()


# --- View ------------------------------------------------------------------------------------

func _set_zoom(z: float) -> void:
	z = clampf(snappedf(z, 0.05), 0.25, 4.0)
	_grid.zoom = z
	_grid.refresh()
	if _zoom_slider != null and int(_zoom_slider.value) != int(round(z * 100.0)):
		_zoom_slider.set_value_no_signal(z * 100.0)
	if _zoom_label != null:
		_zoom_label.text = "%d%%" % int(round(z * 100.0))


func _set_view(mode: String) -> void:
	_grid.view_mode = mode
	_grid.ruler_on = _grid.ruler_on and mode == "layout"
	for k in _view_buttons.keys():
		(_view_buttons[k] as Button).set_pressed_no_signal(k == mode)
	_grid.refresh()


func _apply_display_theme(name: String) -> void:
	var t: Dictionary = DISPLAY_THEMES.get(name, DISPLAY_THEMES["Light"])
	_display_theme = name
	var c: Dictionary = {}
	for k in t.keys():
		c[k] = Color.html(String(t[k]))
	_grid.colors = c
	_grid.refresh()


func _apply_interface_size(name: String) -> void:
	_theme_scale = name
	var th := Theme.new()
	th.default_font_size = {"Small": 11, "Normal": 0, "Large": 17}.get(name, 0)
	if int(th.default_font_size) == 0:
		_main.theme = null
	else:
		_main.theme = th


# --- Files -----------------------------------------------------------------------------------

func _on_autosave_toggled(on: bool) -> void:
	if on:
		_autosave_timer.start()
		_set_status("AutoSave on: the file saves every 30 seconds." if _path.ends_with(".dotcraft") else "AutoSave is on, but it needs a saved .dotcraft file (use Save first).")
	else:
		_autosave_timer.stop()
		_set_status("AutoSave off")


func _on_autosave_tick() -> void:
	if _dirty and _path.ends_with(".dotcraft") and not _grid.is_editing():
		_save_to(_path)
		_set_status("AutoSaved %s" % Time.get_time_string_from_system())


func _new_book() -> void:
	_save_changes()
	_book.sheets = [Model.new_sheet("Sheet1")]
	_book.active = 0
	_book.names = {}
	_book.macros = {}
	_book.protect_wb = false
	_book.manual_calc = false
	_book.invalidate()
	_path = ""
	_dirty = false
	_undo.clear()
	_redo.clear()
	_grid.first_row = 0
	_grid.first_col = 0
	_grid.select(Vector2i(0, 0))
	_refresh_all()
	_set_status("New workbook")


func _open_pressed() -> void:
	_dialog_mode = "open"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.filters = PackedStringArray(["*.dotcraft ; DotCraft workbook"])
	_dialog.popup_file_dialog()


func _save_pressed() -> void:
	if _path.ends_with(".dotcraft"):
		_save_to(_path)
		return
	_save_as_pressed()


func _save_as_pressed() -> void:
	_dialog_mode = "save"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_dialog.filters = PackedStringArray(["*.dotcraft ; DotCraft workbook"])
	_dialog.current_file = "Book1.dotcraft"
	_dialog.popup_file_dialog()


func _import_csv() -> void:
	_dialog_mode = "csv_in"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.filters = PackedStringArray(["*.csv ; CSV table", "*.txt ; Text"])
	_dialog.popup_file_dialog()


func _export_csv() -> void:
	_dialog_mode = "csv_out"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_dialog.filters = PackedStringArray(["*.csv ; CSV table"])
	_dialog.current_file = "%s.csv" % String(_book.sheet()["name"])
	_dialog.popup_file_dialog()


func _export_pdf_dialog(all_sheets: bool) -> void:
	_dialog_mode = "pdf_all" if all_sheets else "pdf_sheet"
	_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_dialog.filters = PackedStringArray(["*.pdf ; PDF document"])
	_dialog.current_file = "%s.pdf" % (_path.get_file().get_basename() if _path != "" else String(_book.sheet()["name"]))
	_dialog.popup_file_dialog()


func _export_pdf(path: String, all_sheets: bool) -> String:
	var ids: Array = range(_book.sheets.size()) if all_sheets else [_book.active]
	var res: Dictionary = Pdf.build(_book, ids)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Error: cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_buffer(res["bytes"])
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	return "Exported %d page%s to %s" % [int(res["pages"]), "" if int(res["pages"]) == 1 else "s", path]


func _print_pdf() -> void:
	var tmp := OS.get_user_data_dir().path_join("dotcraft_print.pdf")
	DirAccess.make_dir_recursive_absolute(tmp.get_base_dir())
	var msg := _export_pdf(tmp, false)
	if msg.begins_with("Error"):
		_set_status(msg)
		return
	OS.shell_open(tmp)
	_set_status("Opened the print copy in your PDF viewer (%s)." % tmp)


func _on_file_picked(path: String) -> void:
	match _dialog_mode:
		"open":
			_open_path(path)
		"save":
			_save_to(path if path.ends_with(".dotcraft") else path + ".dotcraft")
		"csv_in":
			var f2 := FileAccess.open(path, FileAccess.READ)
			if f2 == null:
				_set_status("Could not read %s" % path)
				return
			_push_undo()
			var rows: int = _book.from_csv(f2.get_as_text())
			_dirty = true
			_refresh_all()
			_set_status("Imported %d rows from %s" % [rows, path.get_file()])
		"csv_out":
			var f3 := FileAccess.open(path, FileAccess.WRITE)
			if f3 == null:
				_set_status("Could not write %s" % path)
				return
			f3.store_string(_book.to_csv())
			f3.close()
			_set_status("Exported %s" % path)
		"pdf_sheet", "pdf_all":
			_set_status(_export_pdf(path if path.ends_with(".pdf") else path + ".pdf", _dialog_mode == "pdf_all"))


func _open_path(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or not _book.from_json(f.get_as_text()):
		_set_status("Could not open %s (not a DotCraft workbook)." % path)
		return
	_path = path
	_dirty = false
	_undo.clear()
	_redo.clear()
	for si in _book.sheets.size():
		var keep: int = _book.active
		_book.active = si
		if (_book.sheets[si] as Dictionary).has("filter"):
			Ops.apply_filter(_book)
		_book.active = keep
	_grid.first_row = 0
	_grid.first_col = 0
	_grid.select(Vector2i(0, 0))
	_remember_recent(path)
	_refresh_all()
	_set_status("Opened %s" % path)


func _remember_recent(path: String) -> void:
	_recent.erase(path)
	_recent.push_front(path)
	while _recent.size() > 8:
		_recent.pop_back()


func _save_to(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not save %s (error %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(_book.to_json())
	f.close()
	_path = path
	_dirty = false
	_remember_recent(path)
	_update_title()
	_set_status("Saved %s" % path)
	EditorInterface.get_resource_filesystem().scan()
