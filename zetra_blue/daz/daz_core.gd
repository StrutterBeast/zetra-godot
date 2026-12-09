@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## DazCraft core: the window frame (quick-access bar, ribbon tabs, rulers, page area, navigation and comment panes,
## status bar), the File backstage, widget helpers for the ribbon, files (.dazcraft, .docx, .txt, .md, .html, .pdf),
## AutoSave, zoom and the command search. daz_editor.gd extends this and fills the ribbon tabs.
## Original code; it follows what word processors commonly do and uses nothing from any commercial program.

const Doc := preload("res://addons/zetra_blue/daz/daz_doc.gd")
const Page := preload("res://addons/zetra_blue/daz/daz_page.gd")
const Export := preload("res://addons/zetra_blue/daz/daz_export.gd")
const Tools := preload("res://addons/zetra_blue/dotcraft/dc_tools.gd")

const ACCENT := Color("2b579a")
const RIBBON_TABS: Array[String] = ["File", "Home", "Insert", "Draw", "Design", "Layout", "References", "Mailings", "Review", "View", "Developer", "Help"]
const CFG := "user://zetra_dazcraft.cfg"

var doc: Doc
var page: Page
var scroll: ScrollContainer
var path := ""
var dirty := false
var author := "Author"
var autosave_on := false
var autosave_min := 1.0
var recent: Array = []

var _layer: Control
var _main: VBoxContainer
var _quick: HBoxContainer
var _tabbar: HBoxContainer
var _ribbon_panel: PanelContainer
var _ribbon_stack: Control
var _pages: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _body: HBoxContainer
var _nav: VBoxContainer
var _nav_list: ItemList
var _comment_box: VBoxContainer
var _comment_list: ItemList
var _ruler_h: Control
var _ruler_v: Control
var _rulers_box: VBoxContainer
var _status: HBoxContainer
var _lbl_page: Label
var _lbl_words: Label
var _lbl_msg: Label
var _lbl_lang: Label
var _lbl_zoom: Label
var _zoom_slider: HSlider
var _title_lbl: Label
var _search: LineEdit
var _autosave_chk: CheckButton
var _mode_opt: OptionButton
var _backstage: PanelContainer
var _bs_content: VBoxContainer
var _fd: EditorFileDialog
var _fd_cb: Callable
var _timer: Timer
var _stat_timer: Timer
var _tog: Dictionary = {}
var _palette: Array = []
var _focus_mode := false
var _ribbon_visible := true
var _words_cache := {}


# ================================================================= identity
func _get_id() -> String:
	return "dazcraft"


func _get_title() -> String:
	return "DazCraft"


func _get_icon_name() -> String:
	return "Edit"


func _fill_ribbon() -> void:
	pass


func _register() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_cfg()
	doc = Doc.new()
	doc.props["author"] = author
	_build_frame()
	_fill_ribbon()
	_show_ribbon("Home")
	call_deferred("_fit_ribbon_height")
	page.set_doc(doc)
	_after_doc_change()
	_timer = Timer.new()
	_timer.wait_time = 60.0 * autosave_min
	_timer.timeout.connect(_autosave_tick)
	add_child(_timer)
	_timer.start()


func _open(_extra = null) -> void:
	if page != null:
		page.grab_focus()


func _save_changes() -> void:
	_save_cfg()


# ================================================================= settings
func _load_cfg() -> void:
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		author = String(c.get_value("daz", "author", "Author"))
		autosave_on = bool(c.get_value("daz", "autosave", false))
		autosave_min = float(c.get_value("daz", "autosave_min", 1.0))
		recent = c.get_value("daz", "recent", [])


func _save_cfg() -> void:
	var c := ConfigFile.new()
	c.set_value("daz", "author", author)
	c.set_value("daz", "autosave", autosave_on)
	c.set_value("daz", "autosave_min", autosave_min)
	c.set_value("daz", "recent", recent)
	c.save(CFG)


func _add_recent(p: String) -> void:
	recent.erase(p)
	recent.push_front(p)
	while recent.size() > 12:
		recent.pop_back()
	_save_cfg()


# ================================================================= frame
func _build_frame() -> void:
	_layer = Control.new()
	_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_layer)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 0)
	_layer.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_quick()
	_build_tabbar()
	_ribbon_panel = PanelContainer.new()
	_ribbon_panel.custom_minimum_size.y = 112
	_main.add_child(_ribbon_panel)
	_ribbon_stack = Control.new()
	_ribbon_panel.add_child(_ribbon_stack)
	_body = HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 0)
	_main.add_child(_body)
	_build_nav()
	_build_center()
	_build_comments()
	_build_status()
	_build_backstage()
	_fd = EditorFileDialog.new()
	_fd.access = EditorFileDialog.ACCESS_FILESYSTEM
	_fd.file_selected.connect(_on_fd)
	add_child(_fd)
	_stat_timer = Timer.new()
	_stat_timer.one_shot = true
	_stat_timer.wait_time = 0.25
	_stat_timer.timeout.connect(_refresh_counts)
	add_child(_stat_timer)


func _build_quick() -> void:
	_quick = HBoxContainer.new()
	_quick.add_theme_constant_override("separation", 6)
	_main.add_child(_quick)
	_autosave_chk = CheckButton.new()
	_autosave_chk.text = "AutoSave"
	_autosave_chk.button_pressed = autosave_on
	_autosave_chk.toggled.connect(func(on: bool): _run("autosave", on))
	_quick.add_child(_autosave_chk)
	_quick_btn("Save", "save", "Save", "Save (Ctrl+S)")
	_quick_btn("Undo", "undo", "Undo", "Undo (Ctrl+Z)")
	_quick_btn("Redo", "redo", "Redo", "Redo (Ctrl+Y)")
	_title_lbl = Label.new()
	_title_lbl.text = "Document1 - Not saved"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quick.add_child(_title_lbl)
	_search = LineEdit.new()
	_search.placeholder_text = "Search commands and help"
	_search.custom_minimum_size.x = 230
	_search.clear_button_enabled = true
	_search.text_submitted.connect(_search_commands)
	_quick.add_child(_search)
	var cb := Button.new()
	cb.text = "Comments"
	cb.flat = true
	cb.pressed.connect(func(): _run("show_comments_pane"))
	_quick.add_child(cb)
	_mode_opt = OptionButton.new()
	for m in ["Editing", "Reviewing", "Viewing"]:
		_mode_opt.add_item(m)
	_mode_opt.item_selected.connect(func(i: int): _run("editing_mode", i))
	_quick.add_child(_mode_opt)
	var sh := Button.new()
	sh.text = "Share"
	sh.pressed.connect(func(): _run("share"))
	_quick.add_child(sh)


func _quick_btn(label: String, id: String, icon_name: String, tip: String) -> void:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = tip
	if has_theme_icon(icon_name, "EditorIcons"):
		b.icon = get_theme_icon(icon_name, "EditorIcons")
	else:
		b.text = label
	b.pressed.connect(func(): _run(id))
	_quick.add_child(b)
	_palette.append([label, id])


func _build_tabbar() -> void:
	_tabbar = HBoxContainer.new()
	_tabbar.add_theme_constant_override("separation", 2)
	_main.add_child(_tabbar)
	for t in RIBBON_TABS:
		var b := Button.new()
		b.text = t
		b.flat = true
		b.toggle_mode = true
		b.pressed.connect(_tab_pressed.bind(t))
		_tabbar.add_child(b)
		_tab_buttons[t] = b
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabbar.add_child(sp)
	var hide_b := Button.new()
	hide_b.text = "Hide ribbon"
	hide_b.flat = true
	hide_b.pressed.connect(func(): _run("toggle_ribbon"))
	_tabbar.add_child(hide_b)


func _tab_pressed(t: String) -> void:
	if t == "File":
		_tab_buttons["File"].button_pressed = false
		_bs_show("home")
		_backstage.show()
		return
	_show_ribbon(t)


func _show_ribbon(t: String) -> void:
	for k in _pages:
		(_pages[k] as Control).visible = k == t
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == t)
	_fit_ribbon_height()
	_ribbon_panel.visible = _ribbon_visible and not _focus_mode


## The ribbon panel used to be a fixed 112 px, which clipped every tab whose groups are taller
## (Insert, Review, Mailings...). Size it to the tallest tab so nothing is cut off and the
## ribbon does not jump when you switch tabs.
func _fit_ribbon_height() -> void:
	var h := 112.0
	for k in _pages:
		h = maxf(h, (_pages[k] as Control).get_combined_minimum_size().y)
	var sb := _ribbon_panel.get_theme_stylebox("panel")
	if sb != null:
		h += sb.get_minimum_size().y
	_ribbon_panel.custom_minimum_size.y = h


func _build_nav() -> void:
	_nav = VBoxContainer.new()
	_nav.custom_minimum_size.x = 220
	_nav.visible = false
	_body.add_child(_nav)
	var l := Label.new()
	l.text = "Navigation"
	_nav.add_child(l)
	_nav_list = ItemList.new()
	_nav_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_nav_list.item_selected.connect(func(i: int): page.goto_para(int(_nav_list.get_item_metadata(i))); page.grab_focus())
	_nav.add_child(_nav_list)


func _build_comments() -> void:
	_comment_box = VBoxContainer.new()
	_comment_box.custom_minimum_size.x = 250
	_comment_box.visible = false
	_body.add_child(_comment_box)
	var l := Label.new()
	l.text = "Comments"
	_comment_box.add_child(l)
	_comment_list = ItemList.new()
	_comment_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comment_list.item_selected.connect(func(i: int): page.goto_para(int(_comment_list.get_item_metadata(i))); page.grab_focus())
	_comment_box.add_child(_comment_list)


func _build_center() -> void:
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 0)
	_body.add_child(center)
	_ruler_h = Ruler.new()
	_ruler_h.custom_minimum_size.y = 20
	center.add_child(_ruler_h)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 0)
	center.add_child(row)
	_ruler_v = Ruler.new()
	(_ruler_v as Ruler).vertical = true
	_ruler_v.custom_minimum_size.x = 20
	row.add_child(_ruler_v)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	row.add_child(scroll)
	page = Page.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	scroll.get_v_scroll_bar().value_changed.connect(func(_v: float): page.queue_redraw(); _ruler_v.queue_redraw())
	scroll.get_h_scroll_bar().value_changed.connect(func(_v: float): _ruler_h.queue_redraw())
	page.changed.connect(_on_changed)
	page.caret_changed.connect(_on_caret)
	page.zoom_wheel.connect(func(dir: int): _set_zoom(page.zoom + 0.1 * float(dir)))
	page.request.connect(func(cmd: String): _run(cmd))
	page.block_activated.connect(func(p: int): _run("edit_block", p))
	page.resized.connect(func(): _ruler_h.queue_redraw())
	(_ruler_h as Ruler).page = page
	(_ruler_v as Ruler).page = page
	(_ruler_h as Ruler).scroll = scroll
	(_ruler_v as Ruler).scroll = scroll
	_rulers_box = center


func _build_status() -> void:
	_status = HBoxContainer.new()
	_status.add_theme_constant_override("separation", 14)
	_main.add_child(_status)
	_lbl_page = Label.new()
	_status.add_child(_lbl_page)
	_lbl_words = Label.new()
	_status.add_child(_lbl_words)
	_lbl_lang = Label.new()
	_lbl_lang.text = "English (United States)"
	_status.add_child(_lbl_lang)
	_lbl_msg = Label.new()
	_lbl_msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_msg.modulate = Color(1, 1, 1, 0.7)
	_status.add_child(_lbl_msg)
	for v in [["Focus", "focus"], ["Read", "view_read"], ["Print", "view_print"], ["Web", "view_web"]]:
		var b := Button.new()
		b.text = v[0]
		b.flat = true
		b.pressed.connect(_run.bind(String(v[1])))
		_status.add_child(b)
	var zm := Button.new()
	zm.text = "-"
	zm.flat = true
	zm.pressed.connect(func(): _run("zoom_out"))
	_status.add_child(zm)
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 25
	_zoom_slider.max_value = 400
	_zoom_slider.step = 5
	_zoom_slider.value = 100
	_zoom_slider.custom_minimum_size.x = 130
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.value_changed.connect(func(v: float): _set_zoom(v / 100.0, true))
	_status.add_child(_zoom_slider)
	var zp := Button.new()
	zp.text = "+"
	zp.flat = true
	zp.pressed.connect(func(): _run("zoom_in"))
	_status.add_child(zp)
	_lbl_zoom = Label.new()
	_lbl_zoom.text = "100%"
	_status.add_child(_lbl_zoom)


func _soon(label: String) -> void:
	_lbl_msg.text = "%s is not available in DazCraft yet." % label.replace("_", " ").capitalize()


func _say(text: String) -> void:
	if _lbl_msg != null:
		_lbl_msg.text = text


# ================================================================= ruler
class Ruler extends Control:
	var page
	var scroll: ScrollContainer
	var vertical := false

	func _init() -> void:
		clip_contents = true  # never paint outside the ruler's own box (it used to bleed over the ribbon when scrolled)

	func _draw() -> void:
		if page == null or page.doc == null:
			return
		var bar := Color(0.82, 0.84, 0.88)
		var ink := Color(0.25, 0.25, 0.3)
		draw_rect(Rect2(Vector2.ZERO, size), bar)
		var z: float = page.zoom
		var s: Dictionary = page.doc.setup
		var f: Font = ThemeDB.fallback_font
		if not vertical:
			var ox: float = page._page_x() - float(scroll.scroll_horizontal) + 20.0  # + width of the vertical ruler column, so the ruler lines up with the paper
			var pw: float = s["w"]
			var ml: float = s["ml"]
			var mr: float = s["mr"]
			draw_rect(Rect2(ox, 3, pw * z, size.y - 6), Color.WHITE)
			draw_rect(Rect2(ox, 3, ml * z, size.y - 6), Color(0.65, 0.68, 0.74))
			draw_rect(Rect2(ox + (pw - mr) * z, 3, mr * z, size.y - 6), Color(0.65, 0.68, 0.74))
			var k := 0
			while float(k) * 12.0 <= pw - ml - mr:
				var x := ox + (ml + float(k) * 12.0) * z
				if k % 8 == 0:
					if k > 0:
						draw_string(f, Vector2(x - 3, size.y - 6), str(k / 8), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ink)
				else:
					draw_line(Vector2(x, size.y / 2.0 - (3 if k % 4 == 0 else 1)), Vector2(x, size.y / 2.0 + (3 if k % 4 == 0 else 1)), ink)
				k += 1
			var p: Dictionary = page.para_at_caret()
			var il := float(p.get("il", 0.0))
			var fi := float(p.get("fi", 0.0))
			var ir := float(p.get("ir", 0.0))
			if String(p.get("li", "")) != "":
				il += 36.0 * float(int(p.get("lv", 0)) + 1)
			var xl := ox + (ml + il) * z
			var xf := ox + (ml + il + fi) * z
			var xr := ox + (pw - mr - ir) * z
			draw_colored_polygon(PackedVector2Array([Vector2(xf - 4, 2), Vector2(xf + 4, 2), Vector2(xf, 9)]), ink)
			draw_colored_polygon(PackedVector2Array([Vector2(xl - 4, size.y - 2), Vector2(xl + 4, size.y - 2), Vector2(xl, size.y - 9)]), ink)
			draw_colored_polygon(PackedVector2Array([Vector2(xr - 4, size.y - 2), Vector2(xr + 4, size.y - 2), Vector2(xr, size.y - 9)]), ink)
		else:
			var mt: float = s["mt"]
			var mb: float = s["mb"]
			for pg in page.page_count:
				var oy: float = page.page_top(pg) - float(scroll.scroll_vertical)
				if oy > size.y or oy + page.page_h_eff * z < 0.0:
					continue
				var ph: float = page.page_h_eff
				draw_rect(Rect2(3, oy, size.x - 6, ph * z), Color.WHITE)
				draw_rect(Rect2(3, oy, size.x - 6, mt * z), Color(0.65, 0.68, 0.74))
				draw_rect(Rect2(3, oy + (ph - mb) * z, size.x - 6, mb * z), Color(0.65, 0.68, 0.74))
				var k2 := 0
				while float(k2) * 12.0 <= ph - mt - mb:
					var y := oy + (mt + float(k2) * 12.0) * z
					if k2 % 8 == 0:
						if k2 > 0:
							draw_string(f, Vector2(5, y + 3), str(k2 / 8), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ink)
					else:
						draw_line(Vector2(size.x / 2.0 - (3 if k2 % 4 == 0 else 1), y), Vector2(size.x / 2.0 + (3 if k2 % 4 == 0 else 1), y), ink)
					k2 += 1


# ================================================================= ribbon widget helpers
func _make_page(tab: String) -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.visible = false
	_ribbon_stack.add_child(sc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	sc.add_child(row)
	_pages[tab] = sc
	return row


func _group(pg: HBoxContainer, caption: String) -> HBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	pg.add_child(col)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 3)
	col.add_child(content)
	var cap := Label.new()
	cap.text = caption
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.modulate = Color(1, 1, 1, 0.6)
	cap.add_theme_font_size_override("font_size", 11)
	col.add_child(cap)
	pg.add_child(VSeparator.new())
	return content


func _icon_for(name: String) -> Texture2D:
	if name != "" and has_theme_icon(name, "EditorIcons"):
		return get_theme_icon(name, "EditorIcons")
	return null


func _reg(label: String, id: String) -> void:
	_palette.append([label, id])


func _big(row: Control, label: String, id: String, icon_name: String = "", tip: String = "") -> Button:
	var b := Button.new()
	b.text = label
	b.flat = true
	b.custom_minimum_size = Vector2(58, 70)
	b.tooltip_text = tip if tip != "" else label
	var ic := _icon_for(icon_name)
	if ic != null:
		b.icon = ic
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(_run.bind(id))
	row.add_child(b)
	_reg(label, id)
	return b


func _small(row: Control, label: String, id: String, icon_name: String = "", tip: String = "") -> Button:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = tip if tip != "" else label
	var ic := _icon_for(icon_name)
	if ic != null and label.length() > 12:
		b.icon = ic
	b.text = label
	b.pressed.connect(_run.bind(id))
	row.add_child(b)
	_reg(label, id)
	return b


func _stack(row: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(v)
	return v


func _hrow(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	parent.add_child(h)
	return h


func _tog_btn(parent: Control, text: String, key: String, tip: String, id: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.flat = true
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(28, 26)
	var cid := id if id != "" else "toggle:" + key
	b.pressed.connect(_run.bind(cid))
	parent.add_child(b)
	_tog[cid] = b
	_reg(tip, cid)
	return b


func _menu(parent: Control, label: String, items: Array, big: bool = false) -> MenuButton:
	var m := MenuButton.new()
	m.text = label
	m.flat = true
	m.tooltip_text = label
	if big:
		m.custom_minimum_size = Vector2(58, 70)
	var pm := m.get_popup()
	for it in items:
		if it is String and it == "-":
			pm.add_separator()
			continue
		pm.add_item(String(it[0]))
		pm.set_item_metadata(pm.item_count - 1, String(it[1]))
		_reg("%s: %s" % [label, String(it[0])], String(it[1]))
	pm.index_pressed.connect(func(i: int): _run(String(pm.get_item_metadata(i))))
	parent.add_child(m)
	return m


func _opt(parent: Control, items: Array, id: String, width: float) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(String(it))
	o.custom_minimum_size.x = width
	o.item_selected.connect(func(i: int): _run(id, o.get_item_text(i)))
	parent.add_child(o)
	return o


func _spin(parent: Control, label: String, id: String, lo: float, hi: float, step: float, val: float) -> SpinBox:
	var h := _hrow(parent)
	var l := Label.new()
	l.text = label
	h.add_child(l)
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.value = val
	sb.custom_minimum_size.x = 80
	sb.value_changed.connect(func(v: float): _run(id, v))
	h.add_child(sb)
	_reg(label, id)
	return sb


func _chk(parent: Control, label: String, id: String, on: bool = false) -> CheckBox:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = on
	c.toggled.connect(func(v: bool): _run(id, v))
	parent.add_child(c)
	_reg(label, id)
	return c


func _color_btn(parent: Control, id: String, init: Color, tip: String) -> ColorPickerButton:
	var c := ColorPickerButton.new()
	c.color = init
	c.edit_alpha = false
	c.custom_minimum_size = Vector2(26, 24)
	c.tooltip_text = tip
	c.color_changed.connect(func(col: Color): _run(id, col.to_html(false)))
	parent.add_child(c)
	_reg(tip, id)
	return c


# ================================================================= command dispatch
func _run(id: String, arg = null) -> void:
	var cmd := id
	var carg = arg
	if id.contains(":") and arg == null:
		var parts := id.split(":", true, 1)
		cmd = parts[0]
		carg = parts[1]
	var m := "_c_" + cmd
	if has_method(m):
		if carg == null:
			call(m)
		else:
			call(m, carg)
	else:
		_soon(cmd)


func _search_commands(text: String) -> void:
	var q := text.strip_edges().to_lower()
	if q == "":
		return
	var hits: Array = []
	var seen := {}
	for e in _palette:
		var lab := String(e[0])
		if lab.to_lower().contains(q) and not seen.has(String(e[1])):
			seen[String(e[1])] = true
			hits.append(e)
	if hits.is_empty():
		_say("No command matches '%s'." % text)
		return
	if hits.size() == 1:
		_run(String(hits[0][1]))
		return
	var labels: Array = []
	for h in hits:
		labels.append(String(h[0]))
	Tools.pick_list(self, "Commands matching '%s'" % text, labels, func(i: int, _l: String): _run(String(hits[i][1])), "Run", Vector2i(420, 380))


# ================================================================= state sync
func _on_changed() -> void:
	dirty = true
	_update_title()
	_stat_timer.start()
	_refresh_side_panes()


func _on_caret() -> void:
	_refresh_status()
	_sync_ribbon()
	_ruler_h.queue_redraw()
	_ruler_v.queue_redraw()


func _after_doc_change() -> void:
	_lbl_lang.text = doc.lang
	_update_title()
	_refresh_counts()
	_refresh_status()
	_refresh_side_panes()
	_sync_ribbon()
	page.relayout()
	page.queue_redraw()


func _update_title() -> void:
	var nm := path.get_file() if path != "" else "Document1"
	_title_lbl.text = "%s - %s" % [nm, "Not saved" if (dirty or path == "") else "Saved"]


func _refresh_counts() -> void:
	_words_cache = doc.word_count()
	_lbl_words.text = "%d words" % int(_words_cache["words"])
	_refresh_status()


func _refresh_status() -> void:
	if page == null or doc == null:
		return
	_lbl_page.text = "Page %d of %d" % [page.current_page(), page.page_count]


func _refresh_side_panes() -> void:
	if _nav.visible:
		_nav_list.clear()
		for h in page.outline():
			var i := _nav_list.add_item("  ".repeat(int(h["level"]) - 1) + String(h["text"]))
			_nav_list.set_item_metadata(i, int(h["p"]))
	if _comment_box.visible:
		_comment_list.clear()
		for c in doc.comments:
			var i2 := _comment_list.add_item("%s: %s" % [String(c["author"]), String(c["text"])])
			_comment_list.set_item_metadata(i2, int(c["p"]))


func _sync_ribbon() -> void:
	pass


# ================================================================= zoom and views
func _set_zoom(z: float, from_slider: bool = false) -> void:
	z = clampf(z, 0.25, 4.0)
	page.zoom = z
	page.relayout()
	page.queue_redraw()
	if not from_slider and _zoom_slider != null:
		_zoom_slider.set_value_no_signal(z * 100.0)
	_lbl_zoom.text = "%d%%" % int(round(z * 100.0))
	_ruler_h.queue_redraw()
	_ruler_v.queue_redraw()


func _c_zoom_in() -> void:
	_set_zoom(page.zoom + 0.1)


func _c_zoom_out() -> void:
	_set_zoom(page.zoom - 0.1)


func _c_zoom_100() -> void:
	_set_zoom(1.0)


func _c_zoom_one_page() -> void:
	var avail := scroll.size.y - 2.0 * Page.PAD
	_set_zoom(avail / float(doc.setup["h"]))


func _c_zoom_multi() -> void:
	_set_zoom(0.5)


func _c_zoom_width() -> void:
	var avail := scroll.size.x - 2.0 * Page.PAD - 12.0
	_set_zoom(avail / float(doc.setup["w"]))


func _c_zoom_dialog() -> void:
	Tools.ask(self, "Zoom", [{"id": "pct", "label": "Percent", "type": "number", "default": str(int(page.zoom * 100.0))}], func(v: Dictionary): _set_zoom(float(v["pct"]) / 100.0))


func _set_view(mode: String) -> void:
	page.view_mode = mode
	page.relayout()
	page.queue_redraw()
	_say("View: " + mode)


func _c_view_print() -> void:
	_focus_mode = false
	_ribbon_panel.visible = _ribbon_visible
	_set_view("print")


func _c_view_read() -> void:
	_ribbon_panel.visible = false
	_set_view("read")


func _c_view_web() -> void:
	_set_view("web")


func _c_view_outline() -> void:
	_set_view("outline")


func _c_view_draft() -> void:
	_set_view("draft")


func _c_focus() -> void:
	_focus_mode = not _focus_mode
	_ribbon_panel.visible = _ribbon_visible and not _focus_mode
	_tabbar.visible = not _focus_mode
	_quick.visible = not _focus_mode
	_ruler_h.visible = not _focus_mode
	_ruler_v.visible = not _focus_mode


func _c_toggle_ribbon() -> void:
	_ribbon_visible = not _ribbon_visible
	_ribbon_panel.visible = _ribbon_visible and not _focus_mode


# ================================================================= documents and files
func _confirm_discard(then: Callable) -> void:
	if not dirty:
		then.call()
		return
	var d := ConfirmationDialog.new()
	d.dialog_text = "This document has unsaved changes. Discard them?"
	d.ok_button_text = "Discard"
	d.confirmed.connect(then)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func _load_doc(d: Doc, new_path: String = "") -> void:
	doc = d
	path = new_path
	dirty = false
	page.set_doc(doc)
	_after_doc_change()
	_set_zoom(page.zoom)
	if new_path != "":
		_add_recent(new_path)
	page.grab_focus()


func _c_new(template: String = "blank") -> void:
	_confirm_discard(_do_new.bind(template))
	_backstage.hide()


func _do_new(template: String) -> void:
	var d := _template(template)
	d.props["author"] = author
	_load_doc(d)


func _c_open() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, PackedStringArray(["*.dazcraft ; DazCraft document", "*.docx ; Word document", "*.txt,*.md,*.html,*.htm ; Text, Markdown, HTML"]), "", _open_path)


func _open_path(p: String) -> void:
	_confirm_discard(_do_open.bind(p))
	_backstage.hide()


func _do_open(p: String) -> void:
	var d: Doc = null
	var ext := p.get_extension().to_lower()
	if ext == "dazcraft":
		var f := FileAccess.open(p, FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				d = Doc.new()
				d.from_data(data)
	elif ext == "docx":
		d = Export.from_docx(p)
	elif ext in ["txt", "md", "html", "htm"]:
		var f2 := FileAccess.open(p, FileAccess.READ)
		if f2 != null:
			var t := f2.get_as_text()
			if ext == "md":
				d = Export.from_markdown(t)
			elif ext == "txt":
				d = Export.from_text(t)
			else:
				d = Export.from_html(t)
	if d == null:
		Tools.info(self, "Open", "DazCraft could not read %s." % p.get_file())
		return
	_load_doc(d, p if ext == "dazcraft" else "")
	if ext != "dazcraft":
		dirty = true
		_update_title()
	_say("Opened " + p.get_file())


func _c_save() -> void:
	if path != "" and path.get_extension() == "dazcraft":
		_save_to(path)
	else:
		_c_save_as()


func _c_save_as() -> void:
	_pick(EditorFileDialog.FILE_MODE_SAVE_FILE, PackedStringArray(["*.dazcraft ; DazCraft document"]), "Document1.dazcraft", _save_to)
	_backstage.hide()


func _save_to(p: String) -> void:
	if p.get_extension() == "":
		p += ".dazcraft"
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		Tools.info(self, "Save", "Could not write " + p)
		return
	f.store_string(JSON.stringify(doc.to_data()))
	f.close()
	path = p
	dirty = false
	_add_recent(p)
	_update_title()
	_say("Saved " + p.get_file())


func _c_export(fmt: String = "pdf") -> void:
	var filters := {"pdf": "*.pdf ; PDF", "docx": "*.docx ; Word document", "txt": "*.txt ; Plain text", "md": "*.md ; Markdown", "html": "*.html ; Web page"}
	_pick(EditorFileDialog.FILE_MODE_SAVE_FILE, PackedStringArray([String(filters.get(fmt, "*.pdf ; PDF"))]), "%s.%s" % [path.get_file().get_basename() if path != "" else "Document1", fmt], _export_to)
	_backstage.hide()


func _export_to(p: String) -> void:
	var ext := p.get_extension().to_lower()
	var ok := true
	match ext:
		"docx":
			ok = Export.to_docx(doc, p) == OK
		"pdf":
			var pdf: PackedByteArray = Export.to_pdf(doc, page.lines, page.page_count)
			var f := FileAccess.open(p, FileAccess.WRITE)
			ok = f != null
			if ok:
				f.store_buffer(pdf)
		"md", "txt", "html":
			var f2 := FileAccess.open(p, FileAccess.WRITE)
			ok = f2 != null
			if ok:
				f2.store_string(Export.to_md(doc) if ext == "md" else (Export.to_txt(doc) if ext == "txt" else Export.to_html(doc)))
		_:
			ok = false
	_say(("Exported " + p.get_file()) if ok else "Export failed: " + p.get_file())


func _c_print() -> void:
	_c_export("pdf")


func _c_close() -> void:
	_c_new("blank")


func _pick(mode: int, filters: PackedStringArray, fname: String, cb: Callable) -> void:
	_fd.file_mode = mode
	_fd.filters = filters
	_fd.current_file = fname
	_fd_cb = cb
	_fd.popup_file_dialog()


func _on_fd(p: String) -> void:
	if _fd_cb.is_valid():
		_fd_cb.call(p)


func _autosave_tick() -> void:
	if not autosave_on or not dirty:
		return
	var target := path if path.get_extension() == "dazcraft" else "user://dazcraft_autosave.dazcraft"
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(doc.to_data()))
	f.close()
	if target == path:
		dirty = false
		_update_title()
	_say("AutoSaved " + target.get_file())


func _c_autosave(on = true) -> void:
	autosave_on = bool(on)
	if _autosave_chk.button_pressed != autosave_on:
		_autosave_chk.set_pressed_no_signal(autosave_on)
	_save_cfg()


func _c_undo() -> void:
	page.undo()


func _c_redo() -> void:
	page.redo()


func _c_share() -> void:
	if path == "":
		_say("Save the document first, then share the file.")
		return
	DisplayServer.clipboard_set(ProjectSettings.globalize_path(path) if path.begins_with("res://") else path)
	_say("File path copied to the clipboard.")


func _c_editing_mode(i = 0) -> void:
	page.read_only = int(i) == 2
	_say(["Editing", "Reviewing (changes are not tracked yet)", "Viewing (read-only)"][clampi(int(i), 0, 2)])


# ================================================================= templates
func _template(id: String) -> Doc:
	var d := Doc.new()
	match id:
		"handbook":
			d.paras = [
				Doc.new_para("Studio handbook", "Title"),
				Doc.new_para("A sample document written in DazCraft", "Subtitle"),
				Doc.new_para("Welcome", "Heading 1"),
				Doc.new_para("This sample shows headings, lists, tables and page layout. Click anywhere and start typing, or use the ribbon above to format text."),
				Doc.new_para("Working agreements", "Heading 2"),
				_li("Keep reviews short and kind.", "b"), _li("Write down decisions.", "b"), _li("Ship small, ship often.", "b"),
				Doc.new_para("Release steps", "Heading 2"),
				_li("Freeze the branch.", "n"), _li("Run the checks.", "n"), _li("Tag and publish.", "n"),
				{"kind": "table", "cells": [["Role", "Owner", "Backup"], ["Lead", "Alex", "Sam"], ["Build", "Jo", "Kim"]], "hdr": true},
				Doc.new_para("Press Ctrl+Enter to start a new page.")]
		"letter":
			d.paras = [Doc.new_para("Your Name"), Doc.new_para("Street address, City"), Doc.new_para(""), Doc.new_para("Date"), Doc.new_para(""),
				Doc.new_para("Recipient name"), Doc.new_para("Recipient address"), Doc.new_para(""), Doc.new_para("Dear Recipient,"),
				Doc.new_para("Write the body of your letter here."), Doc.new_para("Sincerely,"), Doc.new_para(""), Doc.new_para("Your Name")]
		"resume":
			var name_p := Doc.new_para("Your Name", "Title")
			name_p["al"] = "c"
			var contact := Doc.new_para("email@example.com  |  555-0100  |  City")
			contact["al"] = "c"
			d.paras = [name_p, contact, Doc.new_para("Experience", "Heading 1"), Doc.new_para("Job title, Company (years)", "Heading 3"),
				_li("What you achieved, with numbers.", "b"), _li("What you led or built.", "b"),
				Doc.new_para("Education", "Heading 1"), Doc.new_para("Degree, School (year)"), Doc.new_para("Skills", "Heading 1"), Doc.new_para("Skill, skill, skill")]
		_:
			d.paras = [Doc.new_para()]
	return d


func _li(text: String, kind: String) -> Dictionary:
	var p := Doc.new_para(text, "List Paragraph")
	p["li"] = kind
	return p


# ================================================================= backstage
func _build_backstage() -> void:
	_backstage = PanelContainer.new()
	_backstage.visible = false
	_layer.add_child(_backstage)
	_backstage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.17)
	_backstage.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	_backstage.add_child(h)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 170
	h.add_child(side)
	var back := Button.new()
	back.text = "<  Back"
	back.flat = true
	back.pressed.connect(func(): _backstage.hide(); page.grab_focus())
	side.add_child(back)
	for e in [["Home", "home"], ["New", "new"], ["Open", "open"], ["Info", "info"], ["Save", "save"], ["Save As", "save_as"], ["Print", "print"], ["Export", "export"], ["Close", "close"], ["Options", "options"], ["About", "about"]]:
		var b := Button.new()
		b.text = String(e[0])
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_bs_show.bind(String(e[1])))
		side.add_child(b)
	_bs_content = VBoxContainer.new()
	_bs_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bs_content.add_theme_constant_override("separation", 10)
	h.add_child(_bs_content)


func _bs_clear() -> void:
	for c in _bs_content.get_children():
		c.queue_free()


func _bs_label(text: String, size: int = 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	_bs_content.add_child(l)
	return l


func _bs_templates() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_bs_content.add_child(row)
	for t in [["Blank document", "blank"], ["Studio handbook\n(sample)", "handbook"], ["Letter", "letter"], ["Resume", "resume"]]:
		var b := Button.new()
		b.text = String(t[0])
		b.custom_minimum_size = Vector2(140, 150)
		b.pressed.connect(func(): _c_new(String(t[1])))
		row.add_child(b)


func _bs_recent() -> void:
	_bs_label("Recent", 14)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for p in recent:
		list.add_item(String(p).get_file() + "    " + String(p).get_base_dir())
		list.set_item_metadata(list.item_count - 1, String(p))
	list.item_activated.connect(func(i: int): _open_path(String(list.get_item_metadata(i))))
	_bs_content.add_child(list)


func _bs_show(section: String) -> void:
	match section:
		"save":
			_c_save()
			return
		"save_as":
			_c_save_as()
			return
		"open":
			_bs_clear()
			_bs_label("Open")
			var b := Button.new()
			b.text = "Browse..."
			b.pressed.connect(_c_open)
			_bs_content.add_child(b)
			_bs_recent()
			return
		"close":
			_c_close()
			return
	_bs_clear()
	_backstage.show()
	match section:
		"home":
			var hr := Time.get_datetime_dict_from_system()["hour"] as int
			_bs_label("Good morning" if hr < 12 else ("Good afternoon" if hr < 18 else "Good evening"), 26)
			_bs_templates()
			_bs_recent()
		"new":
			_bs_label("New", 22)
			_bs_templates()
		"info":
			_bs_label(path.get_file() if path != "" else "Document1", 22)
			_bs_label("Location: %s" % (path if path != "" else "not saved yet"), 13)
			var wc := doc.word_count()
			_bs_label("%d words, %d characters, %d pages" % [int(wc["words"]), int(wc["chars"]), page.page_count], 13)
			var pb := Button.new()
			pb.text = "Properties..."
			pb.pressed.connect(func(): _run("properties"))
			_bs_content.add_child(pb)
		"print":
			_bs_label("Print", 22)
			_bs_label("DazCraft prints through PDF: export the document, then print the file with your system.", 13)
			var eb := Button.new()
			eb.text = "Export as PDF..."
			eb.pressed.connect(func(): _c_export("pdf"))
			_bs_content.add_child(eb)
		"export":
			_bs_label("Export", 22)
			for f in [["PDF document (.pdf)", "pdf"], ["Word document (.docx)", "docx"], ["Plain text (.txt)", "txt"], ["Markdown (.md)", "md"], ["Web page (.html)", "html"]]:
				var fb := Button.new()
				fb.text = String(f[0])
				fb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				fb.pressed.connect(func(): _c_export(String(f[1])))
				_bs_content.add_child(fb)
		"options":
			_bs_label("Options", 22)
			var ae := LineEdit.new()
			ae.text = author
			ae.placeholder_text = "Author name"
			ae.text_changed.connect(func(t: String): author = t; doc.props["author"] = t; _save_cfg())
			_bs_content.add_child(ae)
			var asv := SpinBox.new()
			asv.min_value = 1
			asv.max_value = 60
			asv.value = autosave_min
			asv.suffix = "min AutoSave interval"
			asv.value_changed.connect(func(v: float): autosave_min = v; _timer.wait_time = 60.0 * v; _save_cfg())
			_bs_content.add_child(asv)
		"about":
			_bs_label("DazCraft", 26)
			_bs_label("A word processor for the Zetra Red tab. Original code: it saves .dazcraft files, opens and writes .docx, and exports PDF, HTML, Markdown and text.", 13)
