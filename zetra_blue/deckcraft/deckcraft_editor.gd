@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## DeckCraft (Zetra Red > BitCraft): a PowerPoint-style presentation editor.
##
## A home screen with themes, a ribbon (File, Home, Insert, Design, Transitions, Animations, Slide Show, View),
## a slide panel, the slide with title / subtitle placeholders, speaker notes and a slide show with slide
## transitions and object animations. Decks are saved as `.deckcraft` files (JSON, pictures embedded).

const Themes := preload("res://addons/zetra_blue/deckcraft/deck_themes.gd")
const Canvas := preload("res://addons/zetra_blue/deckcraft/deck_canvas.gd")
const Exporter := preload("res://addons/zetra_blue/deckcraft/deck_export.gd")
const RECENT_PATH := "user://deckcraft_recent.json"
const ACCENT := Color("e0591a")
const TABS := ["File", "Home", "Insert", "Draw", "Design", "Transitions", "Animations", "Slide Show", "Record", "Review", "View"]
const BUILDERS := {"File": "_build_file_page", "Home": "_build_home_page", "Insert": "_build_insert_page", "Draw": "_build_draw_page", "Design": "_build_design_page",
		"Transitions": "_build_transitions_page", "Animations": "_build_animations_page", "Slide Show": "_build_show_page", "Record": "_build_record_page",
		"Review": "_build_review_page", "View": "_build_view_page"}
const PENS := {"Black Pen": ["#000000", 3.0, 1.0], "Red Pen": ["#e02020", 3.0, 1.0], "Blue Pen": ["#2050e0", 3.0, 1.0], "Pencil": ["#555555", 2.0, 0.9], "Highlighter": ["#ffe100", 18.0, 0.4]}

var _deck: Dictionary = {}
var _path := ""
var _cur := 0
var _undo: Array = []
var _redo: Array = []
var _dirty := false
var _sync := false
var _editing := -1
var _recent: Array = []

var _home: Control
var _work: Control
var _recent_box: VBoxContainer
var _title: Label
var _ribbon_tabs: TabBar
var _pages: Array = []
var _format_bar: HBoxContainer
var _thumbs: VBoxContainer
var _canvas
var _canvas_holder: Control
var _edit_box: TextEdit
var _notes: TextEdit
var _sorter: ScrollContainer
var _sorter_grid: GridContainer
var _center_normal: VBoxContainer
var _status: Label
var _dialog: FileDialog
var _dialog_action := ""
var _show_win: Window
var _rehearsing := false
var _comments_view: TextEdit
var _a11y_dialog: AcceptDialog
var _w := {}   # ribbon widgets by name


func _get_id() -> String:
	return "deckcraft"


func _get_title() -> String:
	return "DeckCraft"


func _get_icon_name() -> String:
	return "Play"


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _save_changes() -> void:
	if _dirty and _path != "" and not _deck.is_empty():
		_write(_path)


# --- helpers ----------------------------------------------------------------------------------------

func _slides() -> Array:
	return _deck["slides"]


func _slide() -> Dictionary:
	return _slides()[clampi(_cur, 0, _slides().size() - 1)]


func _items() -> Array:
	return _slide()["items"]


func _sel() -> int:
	return int(_canvas.selected) if _canvas != null else -1


func _item() -> Dictionary:
	var i := _sel()
	if i < 0 or i >= _items().size():
		return {}
	return _items()[i]


func _size() -> Array:
	return _deck["size"]


func _snapshot() -> void:
	if _deck.is_empty():
		return
	_undo.append(JSON.stringify(_deck))
	if _undo.size() > 60:
		_undo.pop_front()
	_redo.clear()
	_dirty = true


func _restore(json: String) -> void:
	var d = JSON.parse_string(json)
	if d is Dictionary:
		_deck = d
		_cur = clampi(_cur, 0, _slides().size() - 1)
		_bind_deck()


func _undo_cmd() -> void:
	if _undo.is_empty():
		return
	_redo.append(JSON.stringify(_deck))
	_restore(String(_undo.pop_back()))


func _redo_cmd() -> void:
	if _redo.is_empty():
		return
	_undo.append(JSON.stringify(_deck))
	_restore(String(_redo.pop_back()))


func _changed() -> void:
	_dirty = true
	_refresh_view()


# --- building the UI --------------------------------------------------------------------------------

func _btn(parent: Control, text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _register() -> void:
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.file_selected.connect(_on_file_selected)
	add_child(_dialog)
	_load_recent()
	_build_home()
	_build_work()
	_show_home()


func _build_home() -> void:
	_home = HBoxContainer.new()
	_home.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_home)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 150
	_home.add_child(nav)
	_btn(nav, "Home", _show_home)
	_btn(nav, "New", func(): _new_deck("deckcraft"))
	_btn(nav, "Open", _open_pressed)
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 12)
	_home.add_child(main)
	var h := Label.new()
	h.text = "DeckCraft"
	h.add_theme_font_size_override("font_size", 28)
	main.add_child(h)
	var n := Label.new()
	n.text = "New"
	n.add_theme_font_size_override("font_size", 16)
	main.add_child(n)
	var tiles := HFlowContainer.new()
	main.add_child(tiles)
	var blank := Button.new()
	blank.text = "Blank Presentation"
	blank.custom_minimum_size = Vector2(160, 90)
	blank.pressed.connect(_new_deck.bind("deckcraft"))
	tiles.add_child(blank)
	for id in Themes.THEME_ORDER:
		var th: Dictionary = Themes.THEMES[id]
		var b := Button.new()
		b.text = "Aa\n%s" % th["name"]
		b.custom_minimum_size = Vector2(160, 90)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.from_string(String(th["bg"]), Color.WHITE)
		sb.border_color = Color.from_string(Themes.accent(String(id)), Color.BLUE)
		sb.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color.from_string(String(th["text"]), Color.BLACK))
		b.add_theme_color_override("font_hover_color", Color.from_string(String(th["text"]), Color.BLACK))
		b.pressed.connect(_new_deck.bind(String(id)))
		tiles.add_child(b)
	var r := Label.new()
	r.text = "Recent"
	r.add_theme_font_size_override("font_size", 16)
	main.add_child(r)
	_recent_box = VBoxContainer.new()
	main.add_child(_recent_box)
	_fill_recent()


func _build_work() -> void:
	_work = VBoxContainer.new()
	_work.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_work)
	var quick := HBoxContainer.new()
	_work.add_child(quick)
	_btn(quick, "Home", _show_home, "Back to the home screen")
	_btn(quick, "Save", _save_pressed)
	_btn(quick, "Undo", _undo_cmd)
	_btn(quick, "Redo", _redo_cmd)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quick.add_child(_title)
	var present := _btn(quick, "Present", func(): _play(0), "Play the slide show from the start")
	present.add_theme_color_override("font_color", ACCENT)

	_ribbon_tabs = TabBar.new()
	for t in TABS:
		_ribbon_tabs.add_tab(t)
	_ribbon_tabs.current_tab = 1
	_ribbon_tabs.tab_changed.connect(_on_ribbon_tab)
	_work.add_child(_ribbon_tabs)
	var ribbon_panel := PanelContainer.new()
	_work.add_child(ribbon_panel)
	var stack := VBoxContainer.new()
	ribbon_panel.add_child(stack)
	for i in TABS.size():
		var page := HFlowContainer.new()
		page.add_theme_constant_override("h_separation", 8)
		stack.add_child(page)
		_pages.append(page)
	for i in TABS.size():
		call(String(BUILDERS[TABS[i]]), _pages[i])
	_on_ribbon_tab(1)

	_format_bar = HBoxContainer.new()
	_work.add_child(_format_bar)
	var fl := Label.new()
	fl.text = "Selected:"
	_format_bar.add_child(fl)
	for k in ["x", "y", "w", "h"]:
		var l := Label.new()
		l.text = k.to_upper()
		_format_bar.add_child(l)
		var s := SpinBox.new()
		s.min_value = -5000
		s.max_value = 5000
		s.step = 1
		s.custom_minimum_size.x = 90
		s.value_changed.connect(_item_set.bind(k))
		_format_bar.add_child(s)
		_w["f_" + k] = s
	var fill := ColorPickerButton.new()
	fill.custom_minimum_size = Vector2(60, 24)
	fill.edit_alpha = true
	fill.tooltip_text = "Fill colour (shapes)"
	fill.color_changed.connect(func(c: Color): _item_set("#" + c.to_html(true), "fill"))
	_format_bar.add_child(fill)
	_w["f_fill"] = fill
	var ct := OptionButton.new()
	for k in ["bar", "line", "pie"]:
		ct.add_item(k)
	ct.tooltip_text = "Chart type"
	ct.item_selected.connect(func(i: int): _item_set(["bar", "line", "pie"][i], "shape"))
	_format_bar.add_child(ct)
	_w["f_chart"] = ct
	_btn(_format_bar, "Delete item", _delete_item)

	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_work.add_child(body)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = 210
	body.add_child(sc)
	_thumbs = VBoxContainer.new()
	_thumbs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_thumbs)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(center)
	_center_normal = VBoxContainer.new()
	_center_normal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(_center_normal)
	_canvas_holder = Control.new()
	_canvas_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_holder.custom_minimum_size.y = 280
	_center_normal.add_child(_canvas_holder)
	_canvas = Canvas.new()
	_canvas.mode = "edit"
	_canvas_holder.add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.about_to_change.connect(_snapshot)
	_canvas.changed.connect(_on_canvas_changed)
	_canvas.selection_changed.connect(_sync_ribbon)
	_canvas.edit_requested.connect(_start_edit)
	_edit_box = TextEdit.new()
	_edit_box.hide()
	_edit_box.focus_exited.connect(_commit_edit)
	_canvas_holder.add_child(_edit_box)
	_notes = TextEdit.new()
	_notes.placeholder_text = "Click to add notes"
	_notes.custom_minimum_size.y = 80
	_notes.text_changed.connect(_on_notes_changed)
	_center_normal.add_child(_notes)
	_comments_view = TextEdit.new()
	_comments_view.editable = false
	_comments_view.custom_minimum_size.y = 70
	_comments_view.hide()
	_center_normal.add_child(_comments_view)
	_a11y_dialog = AcceptDialog.new()
	_a11y_dialog.title = "Check Accessibility"
	add_child(_a11y_dialog)
	_sorter = ScrollContainer.new()
	_sorter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sorter.hide()
	center.add_child(_sorter)
	_sorter_grid = GridContainer.new()
	_sorter_grid.columns = 3
	_sorter_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sorter.add_child(_sorter_grid)
	_status = Label.new()
	_work.add_child(_status)


func _on_notes_changed() -> void:
	if _sync:
		return
	_slide()["notes"] = _notes.text
	_dirty = true


func _set_background(c: Color) -> void:
	_snapshot()
	_slide()["bg"] = "#" + c.to_html(false)
	_changed()


func _reset_background() -> void:
	_snapshot()
	_slide()["bg"] = ""
	_changed()


func _on_grid(on: bool) -> void:
	_canvas.show_grid = on
	_canvas.refresh()


func _on_ribbon_tab(i: int) -> void:
	for p in _pages.size():
		(_pages[p] as Control).visible = p == i


func _label(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	parent.add_child(l)


func _opt(parent: Control, items: Array, cb: Callable, tip: String = "") -> OptionButton:
	var o := OptionButton.new()
	for i in items:
		o.add_item(String(i))
	o.tooltip_text = tip
	o.item_selected.connect(cb)
	parent.add_child(o)
	return o


func _spin(parent: Control, lo: float, hi: float, step: float, val: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = val
	s.custom_minimum_size.x = 80
	s.value_changed.connect(cb)
	parent.add_child(s)
	return s


func _build_file_page(p: Control) -> void:
	_btn(p, "New", _show_home)
	_btn(p, "Open", _open_pressed)
	_btn(p, "Save", _save_pressed)
	_btn(p, "Save As", _save_as_pressed)
	p.add_child(VSeparator.new())
	_btn(p, "Export PDF", func(): _export_pressed("pdf"), "One picture per slide")
	_btn(p, "Export PowerPoint (.pptx)", func(): _export_pressed("pptx"), "Text, shapes, tables and pictures are real PowerPoint objects")


func _build_home_page(p: Control) -> void:
	_label(p, "Slide")
	_w["new_layout"] = _opt(p, Themes.LAYOUT_NAMES, func(_i): pass, "Layout for the next new slide")
	_btn(p, "New Slide", _new_slide)
	_w["layout"] = _opt(p, Themes.LAYOUT_NAMES, _on_layout, "Layout of this slide")
	_btn(p, "Reset", _reset_slide, "Put the placeholders back")
	_btn(p, "Duplicate", _duplicate_slide)
	_btn(p, "Delete slide", _delete_slide)
	p.add_child(VSeparator.new())
	_label(p, "Text")
	_w["size"] = _spin(p, 8, 200, 1, 28, func(v): _item_set(v, "size"))
	_w["bold"] = _toggle(p, "B", "bold")
	_w["italic"] = _toggle(p, "I", "italic")
	_w["underline"] = _toggle(p, "U", "underline")
	var col := ColorPickerButton.new()
	col.custom_minimum_size = Vector2(50, 24)
	col.color_changed.connect(func(c: Color): _item_set("#" + c.to_html(false), "color"))
	col.tooltip_text = "Text colour"
	p.add_child(col)
	_w["color"] = col
	_btn(p, "Left", func(): _item_set(0, "align"))
	_btn(p, "Center", func(): _item_set(1, "align"))
	_btn(p, "Right", func(): _item_set(2, "align"))
	p.add_child(VSeparator.new())
	_insert_buttons(p)
	p.add_child(VSeparator.new())
	_btn(p, "Forward", func(): _arrange(1))
	_btn(p, "Back", func(): _arrange(-1))


func _toggle(p: Control, text: String, key: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.toggled.connect(func(on: bool): _item_set(on, key))
	p.add_child(b)
	return b


func _insert_buttons(p: Control) -> void:
	_btn(p, "Text Box", _insert_text)
	var shapes := _opt(p, ["Shapes"] + Themes.SHAPES, _insert_shape, "Insert a shape")
	shapes.select(0)
	_w["shapes_" + str(p.get_instance_id())] = shapes
	_btn(p, "Picture", _insert_picture)


func _build_insert_page(p: Control) -> void:
	_insert_buttons(p)
	p.add_child(VSeparator.new())
	_label(p, "Rows")
	_w["t_rows"] = _spin(p, 1, 20, 1, 3, func(_v): pass)
	_label(p, "Columns")
	_w["t_cols"] = _spin(p, 1, 10, 1, 3, func(_v): pass)
	_btn(p, "Table", _insert_table, "Double-click a table to edit it as lines of comma-separated cells")
	var charts := _opt(p, ["Chart", "bar", "line", "pie"], _insert_chart, "Insert a chart")
	charts.select(0)
	_w["charts_pick"] = charts
	_btn(p, "Audio", func(): _insert_media("audio"), ".ogg or .mp3")
	_btn(p, "Video", func(): _insert_media("video"), ".ogv (Ogg Theora)")


func _build_design_page(p: Control) -> void:
	_label(p, "Themes")
	for id in Themes.THEME_ORDER:
		var th: Dictionary = Themes.THEMES[id]
		var b := Button.new()
		b.text = String(th["name"])
		b.custom_minimum_size = Vector2(90, 30)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.from_string(String(th["bg"]), Color.WHITE)
		sb.border_color = Color.from_string(Themes.accent(String(id)), Color.BLUE)
		sb.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color.from_string(String(th["text"]), Color.BLACK))
		b.add_theme_color_override("font_hover_color", Color.from_string(String(th["text"]), Color.BLACK))
		b.pressed.connect(_set_theme.bind(String(id)))
		p.add_child(b)
	p.add_child(VSeparator.new())
	_label(p, "Slide Size")
	_w["slide_size"] = _opt(p, Themes.SIZES.keys(), _on_size)
	p.add_child(VSeparator.new())
	_label(p, "Background")
	var bg := ColorPickerButton.new()
	bg.custom_minimum_size = Vector2(50, 24)
	bg.color_changed.connect(_set_background)
	p.add_child(bg)
	_btn(p, "Reset background", _reset_background)


func _build_transitions_page(p: Control) -> void:
	_label(p, "Transition to this slide")
	_w["trans"] = _opt(p, Themes.TRANSITIONS, _on_transition)
	_label(p, "Duration (s)")
	_w["trans_dur"] = _spin(p, 0.1, 10, 0.1, 0.6, _on_transition_duration)
	_btn(p, "Apply To All", _apply_transition_all)
	_btn(p, "Preview", func(): _play(maxi(_cur - 1, 0)), "Plays from the slide before this one")


func _build_animations_page(p: Control) -> void:
	_label(p, "Animation of the selected item")
	_w["anim"] = _opt(p, Themes.ANIMATIONS, func(i): _anim_set("type", Themes.ANIMATIONS[i]))
	_label(p, "Start")
	_w["anim_start"] = _opt(p, ["On click", "With previous", "After previous"], func(i): _anim_set("start", Themes.STARTS[i]))
	_label(p, "Duration")
	_w["anim_dur"] = _spin(p, 0.1, 10, 0.1, 0.5, func(v): _anim_set("duration", v))
	_label(p, "Delay")
	_w["anim_delay"] = _spin(p, 0.0, 20, 0.1, 0.0, func(v): _anim_set("delay", v))
	_btn(p, "Preview", func(): _play(_cur), "Plays this slide")


func _build_draw_page(p: Control) -> void:
	var group := ButtonGroup.new()
	var sel := Button.new()
	sel.text = "Select"
	sel.toggle_mode = true
	sel.button_group = group
	sel.button_pressed = true
	sel.pressed.connect(func(): _canvas.ink_tool = {})
	p.add_child(sel)
	var er := Button.new()
	er.text = "Eraser"
	er.toggle_mode = true
	er.button_group = group
	er.pressed.connect(func(): _canvas.ink_tool = {"eraser": true})
	p.add_child(er)
	for pen in PENS:
		var b := Button.new()
		b.text = String(pen)
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(_pick_pen.bind(String(pen)))
		p.add_child(b)
	_label(p, "Width")
	_w["pen_width"] = _spin(p, 1, 40, 1, 3, _on_pen_width)
	_btn(p, "Clear ink on this slide", _clear_ink)
	_label(p, "Draw on the slide with a pen. Pick Select to go back to moving items.")


func _build_record_page(p: Control) -> void:
	_btn(p, "Rehearse Timings", func(): _play(0, true), "Play the show and click through at your own pace; the time on each slide is saved")
	_btn(p, "Clear Timings", _clear_timings)
	_label(p, "Turn on Use Timings on the Slide Show tab to play with them. Narration and camera recording are not built.")


func _build_review_page(p: Control) -> void:
	_label(p, "Alt text of the selected item")
	var alt := LineEdit.new()
	alt.custom_minimum_size.x = 220
	alt.placeholder_text = "Describe a picture or chart"
	alt.text_changed.connect(func(t: String): _item_set(t, "alt"))
	p.add_child(alt)
	_w["alt"] = alt
	_btn(p, "Check Accessibility", _check_accessibility)
	p.add_child(VSeparator.new())
	var c := LineEdit.new()
	c.custom_minimum_size.x = 220
	c.placeholder_text = "Comment on this slide"
	p.add_child(c)
	_w["comment_text"] = c
	_btn(p, "New Comment", _new_comment)
	_btn(p, "Delete", _delete_comment, "Deletes the last comment on this slide")
	var sc := CheckButton.new()
	sc.text = "Show Comments"
	sc.toggled.connect(_on_show_comments)
	p.add_child(sc)
	_label(p, "Spelling and translation are not built.")


func _build_show_page(p: Control) -> void:
	_btn(p, "Play from Start", func(): _play(0))
	_btn(p, "Play from Current Slide", func(): _play(_cur))
	var ut := CheckButton.new()
	ut.text = "Use Timings"
	ut.toggled.connect(_on_use_timings)
	p.add_child(ut)
	_w["use_timings"] = ut
	_label(p, "In the show: click, Space or Right = next. Right-click, Backspace or Left = back. Esc = end.")


func _build_view_page(p: Control) -> void:
	_btn(p, "Normal", func(): _set_sorter(false))
	_btn(p, "Slide Sorter", func(): _set_sorter(true))
	var n := CheckButton.new()
	n.text = "Notes"
	n.button_pressed = true
	n.toggled.connect(func(on: bool): _notes.visible = on)
	p.add_child(n)
	var g := CheckButton.new()
	g.text = "Gridlines"
	g.toggled.connect(_on_grid)
	p.add_child(g)


# --- deck lifecycle ---------------------------------------------------------------------------------

func _show_home() -> void:
	_commit_edit()
	_home.show()
	_work.hide()
	_fill_recent()


func _new_deck(theme_id: String) -> void:
	_deck = Themes.new_deck(theme_id)
	_path = ""
	_cur = 0
	_undo.clear()
	_redo.clear()
	_dirty = false
	_bind_deck()
	_home.hide()
	_work.show()


func _bind_deck() -> void:
	_canvas.deck = _deck
	_canvas.selected = -1
	_title.text = "%s%s" % [_path.get_file() if _path != "" else "Presentation1", " - Edited" if _dirty else ""]
	_refresh_view()
	_sync_ribbon()


func _refresh_view() -> void:
	_cur = clampi(_cur, 0, _slides().size() - 1)
	_canvas.index = _cur
	_canvas.refresh()
	_title.text = "%s%s" % [_path.get_file() if _path != "" else "Presentation1", " - Edited" if _dirty else ""]
	_rebuild_thumbs()
	_sync_ribbon()


func _rebuild_thumbs() -> void:
	for box in [_thumbs, _sorter_grid]:
		for c in box.get_children():
			c.queue_free()
	var s: Array = _size()
	var h := 170.0 * float(s[1]) / float(s[0])
	for i in _slides().size():
		for target in [_thumbs, _sorter_grid]:
			if target == _sorter_grid and not _sorter.visible:
				continue
			var row := HBoxContainer.new()
			var n := Label.new()
			n.text = str(i + 1)
			n.custom_minimum_size.x = 18
			row.add_child(n)
			var t := Canvas.new()
			t.mode = "thumb"
			t.deck = _deck
			t.index = i
			t.highlight = i == _cur
			t.custom_minimum_size = Vector2(170, h)
			t.clicked.connect(_select_slide.bind(i))
			row.add_child(t)
			target.add_child(row)


func _select_slide(i: int) -> void:
	_commit_edit()
	_cur = i
	_canvas.selected = -1
	_refresh_view()


func _set_sorter(on: bool) -> void:
	_sorter.visible = on
	_center_normal.visible = not on
	_rebuild_thumbs()


func _on_canvas_changed() -> void:
	_dirty = true
	_rebuild_thumbs()
	_sync_ribbon()


# --- syncing ribbon widgets with the selection ------------------------------------------------------

func _sync_ribbon() -> void:
	if _deck.is_empty() or _w.is_empty():
		return
	_sync = true
	var sl := _slide()
	(_w["layout"] as OptionButton).select(maxi(Themes.LAYOUTS.find(String(sl.get("layout", "title"))), 0))
	(_w["slide_size"] as OptionButton).select(maxi(Themes.SIZES.keys().find(_size_key()), 0))
	(_w["trans"] as OptionButton).select(maxi(Themes.TRANSITIONS.find(String((sl["transition"] as Dictionary).get("type", "none"))), 0))
	(_w["trans_dur"] as SpinBox).value = float((sl["transition"] as Dictionary).get("duration", 0.6))
	_notes.text = String(sl.get("notes", ""))
	(_w["use_timings"] as CheckButton).button_pressed = bool(_deck.get("use_timings", false))
	var it := _item()
	_format_bar.visible = not it.is_empty()
	(_w["f_chart"] as OptionButton).visible = not it.is_empty() and String(it.get("type", "")) == "chart"
	(_w["alt"] as LineEdit).text = String(it.get("alt", "")) if not it.is_empty() else ""
	_refresh_comments()
	if not it.is_empty():
		for k in ["x", "y", "w", "h"]:
			(_w["f_" + k] as SpinBox).value = float(it[k])
		(_w["size"] as SpinBox).value = float(it.get("size", 28))
		if String(it.get("type", "")) == "chart":
			(_w["f_chart"] as OptionButton).select(maxi(["bar", "line", "pie"].find(String(it.get("shape", "bar"))), 0))
		(_w["bold"] as Button).button_pressed = bool(it.get("bold", false))
		(_w["italic"] as Button).button_pressed = bool(it.get("italic", false))
		(_w["underline"] as Button).button_pressed = bool(it.get("underline", false))
		var a: Dictionary = it.get("anim", {})
		(_w["anim"] as OptionButton).select(maxi(Themes.ANIMATIONS.find(String(a.get("type", "none"))), 0))
		(_w["anim_start"] as OptionButton).select(maxi(Themes.STARTS.find(String(a.get("start", "click"))), 0))
		(_w["anim_dur"] as SpinBox).value = float(a.get("duration", 0.5))
		(_w["anim_delay"] as SpinBox).value = float(a.get("delay", 0.0))
	_sync = false


func _size_key() -> String:
	var s: Array = _size()
	for k in Themes.SIZES:
		if int(Themes.SIZES[k][0]) == int(s[0]) and int(Themes.SIZES[k][1]) == int(s[1]):
			return String(k)
	return "16:9"


# --- editing commands -------------------------------------------------------------------------------

func _item_set(value, key: String) -> void:
	if _sync:
		return
	var it := _item()
	if it.is_empty():
		return
	_snapshot()
	it[key] = value
	_changed()


func _anim_set(key: String, value) -> void:
	if _sync:
		return
	var it := _item()
	if it.is_empty():
		_say("Select an item first.")
		return
	_snapshot()
	(it["anim"] as Dictionary)[key] = value
	_dirty = true


func _new_slide() -> void:
	_commit_edit()
	_snapshot()
	var layout: String = Themes.LAYOUTS[(_w["new_layout"] as OptionButton).selected]
	_slides().insert(_cur + 1, Themes.new_slide(layout, _size()))
	_cur += 1
	_canvas.selected = -1
	_changed()


func _on_layout(i: int) -> void:
	if _sync:
		return
	_snapshot()
	_slide()["layout"] = Themes.LAYOUTS[i]
	Themes.reset_slide(_slide(), _size())
	_canvas.selected = -1
	_changed()


func _reset_slide() -> void:
	_snapshot()
	Themes.reset_slide(_slide(), _size())
	_changed()


func _duplicate_slide() -> void:
	_snapshot()
	var copy = JSON.parse_string(JSON.stringify(_slide()))
	for it in (copy["items"] as Array):
		it["uid"] = randi()
	_slides().insert(_cur + 1, copy)
	_cur += 1
	_changed()


func _delete_slide() -> void:
	if _slides().size() <= 1:
		_say("A presentation needs at least one slide.")
		return
	_snapshot()
	_slides().remove_at(_cur)
	_cur = maxi(_cur - 1, 0)
	_canvas.selected = -1
	_changed()


func _delete_item() -> void:
	var i := _sel()
	if i < 0:
		return
	_snapshot()
	_items().remove_at(i)
	_canvas.selected = -1
	_changed()


func _arrange(dir: int) -> void:
	var i := _sel()
	var j := i + dir
	if i < 0 or j < 0 or j >= _items().size():
		return
	_snapshot()
	var it = _items()[i]
	_items().remove_at(i)
	_items().insert(j, it)
	_canvas.selected = j
	_changed()


func _insert_text() -> void:
	_snapshot()
	var s: Array = _size()
	var it := Themes.new_item("text", float(s[0]) * 0.25, float(s[1]) * 0.4, float(s[0]) * 0.4, float(s[1]) * 0.14)
	it["text"] = "Text"
	_items().append(it)
	_canvas.selected = _items().size() - 1
	_changed()


func _insert_shape(i: int) -> void:
	if i <= 0:
		return
	_snapshot()
	var s: Array = _size()
	var it := Themes.new_item("shape", float(s[0]) * 0.35, float(s[1]) * 0.35, float(s[0]) * 0.22, float(s[1]) * 0.25)
	it["shape"] = Themes.SHAPES[i - 1]
	_items().append(it)
	_canvas.selected = _items().size() - 1
	for k in _w:
		if String(k).begins_with("shapes_"):
			(_w[k] as OptionButton).select(0)
	_changed()


func _insert_picture() -> void:
	_dialog_action = "picture"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Pictures")
	_dialog.popup_centered(Vector2i(800, 500))


func _set_theme(id: String) -> void:
	_snapshot()
	_deck["theme"] = id
	_changed()


func _on_size(i: int) -> void:
	if _sync:
		return
	var key := String(Themes.SIZES.keys()[i])
	var ns: Array = Themes.SIZES[key]
	var os: Array = _size()
	var fx := float(ns[0]) / float(os[0])
	var fy := float(ns[1]) / float(os[1])
	_snapshot()
	for sl in _slides():
		for it in (sl["items"] as Array):
			it["x"] = roundf(float(it["x"]) * fx)
			it["w"] = roundf(float(it["w"]) * fx)
			it["y"] = roundf(float(it["y"]) * fy)
			it["h"] = roundf(float(it["h"]) * fy)
	_deck["size"] = ns.duplicate()
	_changed()


func _on_transition(i: int) -> void:
	if _sync:
		return
	_snapshot()
	(_slide()["transition"] as Dictionary)["type"] = Themes.TRANSITIONS[i]
	_dirty = true


func _on_transition_duration(v: float) -> void:
	if _sync:
		return
	(_slide()["transition"] as Dictionary)["duration"] = v
	_dirty = true


func _apply_transition_all() -> void:
	_snapshot()
	var t: Dictionary = (_slide()["transition"] as Dictionary).duplicate()
	for sl in _slides():
		sl["transition"] = t.duplicate()
	_dirty = true
	_say("Transition applied to all slides.")


# --- text editing on the slide ----------------------------------------------------------------------

func _start_edit(i: int) -> void:
	_commit_edit()
	var it: Dictionary = _items()[i]
	if String(it["type"]) in ["image", "media"]:
		return
	_canvas.selected = i
	_editing = i
	var r: Rect2 = _canvas.slide_rect_to_canvas(Rect2(float(it["x"]), float(it["y"]), float(it["w"]), float(it["h"])))
	_edit_box.position = r.position
	_edit_box.size = r.size.max(Vector2(80, 40))
	_edit_box.text = String(it.get("text", ""))
	_edit_box.show()
	_edit_box.grab_focus()


func _commit_edit() -> void:
	if _editing < 0 or _edit_box == null:
		return
	var i := _editing
	_editing = -1
	_edit_box.hide()
	if i >= _items().size():
		return
	var it: Dictionary = _items()[i]
	if String(it.get("text", "")) != _edit_box.text:
		_snapshot()
		it["text"] = _edit_box.text
		_changed()


# --- slide show -------------------------------------------------------------------------------------

func _play(start: int, rehearse: bool = false) -> void:
	_commit_edit()
	_end_show()
	_rehearsing = rehearse
	_show_win = Window.new()
	_show_win.title = "DeckCraft slide show"
	_show_win.size = Vector2i(1280, 720)
	_show_win.close_requested.connect(_end_show)
	add_child(_show_win)
	var c := Canvas.new()
	c.deck = _deck
	c.mode = "show"
	c.use_timings = bool(_deck.get("use_timings", false))
	c.rehearse = rehearse
	_show_win.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.finished.connect(_end_show)
	_show_win.popup_centered()
	c.show_begin(start)


func _end_show() -> void:
	if _show_win != null and is_instance_valid(_show_win):
		_show_win.queue_free()
	_show_win = null
	if _rehearsing:
		_rehearsing = false
		_dirty = true
		_say("Timings saved. Turn on Use Timings (Slide Show tab) to play with them.")


# --- files ------------------------------------------------------------------------------------------

func _open_pressed() -> void:
	_dialog_action = "open"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	_dialog.add_filter("*.deckcraft", "DeckCraft presentation")
	_dialog.popup_centered(Vector2i(800, 500))


func _save_pressed() -> void:
	if _deck.is_empty():
		return
	if _path == "":
		_save_as_pressed()
		return
	_write(_path)


func _save_as_pressed() -> void:
	if _deck.is_empty():
		return
	_dialog_action = "save"
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dialog.clear_filters()
	_dialog.add_filter("*.deckcraft", "DeckCraft presentation")
	_dialog.popup_centered(Vector2i(800, 500))


func _on_file_selected(path: String) -> void:
	match _dialog_action:
		"open":
			_load_file(path)
		"save":
			_write(path if path.ends_with(".deckcraft") else path + ".deckcraft")
		"picture":
			_add_picture(path)
		"audio", "video":
			_add_media(_dialog_action, path)
		"export_pdf":
			_export_pdf(path if path.ends_with(".pdf") else path + ".pdf")
		"export_pptx":
			_export_pptx(path if path.ends_with(".pptx") else path + ".pptx")


func _write(path: String) -> void:
	_commit_edit()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % path)
		return
	f.store_string(JSON.stringify(_deck))
	f.close()
	_path = path
	_dirty = false
	_remember(path)
	_title.text = path.get_file()
	_say("Saved %s" % path)


func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		_say("File not found: %s" % path)
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary) or not (d.get("slides") is Array) or (d["slides"] as Array).is_empty():
		_say("That is not a DeckCraft presentation.")
		return
	_deck = d
	if not _deck.has("size"):
		_deck["size"] = [1280, 720]
	for sl in _slides():
		if not sl.has("transition"):
			sl["transition"] = {"type": "none", "duration": 0.6}
		if not sl.has("items"):
			sl["items"] = []
	_path = path
	_cur = 0
	_undo.clear()
	_redo.clear()
	_dirty = false
	_remember(path)
	_bind_deck()
	_home.hide()
	_work.show()


func _add_picture(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		_say("Could not read %s" % path)
		return
	var ext := path.get_extension().to_lower()
	var mime := "image/png" if ext == "png" else ("image/webp" if ext == "webp" else "image/jpeg")
	var img := Image.new()
	var err := img.load_png_from_buffer(bytes) if ext == "png" else (img.load_webp_from_buffer(bytes) if ext == "webp" else img.load_jpg_from_buffer(bytes))
	if err != OK:
		_say("Could not read that picture.")
		return
	var s: Array = _size()
	var w := minf(float(img.get_width()), float(s[0]) * 0.5)
	var h := w * float(img.get_height()) / float(img.get_width())
	_snapshot()
	var it := Themes.new_item("image", (float(s[0]) - w) * 0.5, (float(s[1]) - h) * 0.5, w, h)
	it["image"] = "data:%s;base64,%s" % [mime, Marshalls.raw_to_base64(bytes)]
	_items().append(it)
	_canvas.selected = _items().size() - 1
	_changed()


func _load_recent() -> void:
	_recent = []
	if FileAccess.file_exists(RECENT_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(RECENT_PATH))
		if d is Array:
			_recent = d


func _remember(path: String) -> void:
	_recent.erase(path)
	_recent.insert(0, path)
	_recent = _recent.slice(0, 8)
	var f := FileAccess.open(RECENT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_recent))
		f.close()


func _fill_recent() -> void:
	for c in _recent_box.get_children():
		c.queue_free()
	if _recent.is_empty():
		var l := Label.new()
		l.text = "Presentations you open show up here. Use Open to browse for one."
		_recent_box.add_child(l)
		return
	for p in _recent:
		var b := Button.new()
		b.text = String(p)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		b.pressed.connect(_load_file.bind(String(p)))
		_recent_box.add_child(b)


# --- tables, charts, media --------------------------------------------------------------------------

func _insert_table() -> void:
	_snapshot()
	var s: Array = _size()
	var rows := int((_w["t_rows"] as SpinBox).value)
	var cols := int((_w["t_cols"] as SpinBox).value)
	var it := Themes.new_item("table", float(s[0]) * 0.12, float(s[1]) * 0.3, float(s[0]) * 0.76, float(s[1]) * 0.4)
	var head: PackedStringArray = []
	for c in cols:
		head.append("Column %d" % (c + 1))
	var lines: PackedStringArray = [", ".join(head)]
	for r in rows - 1:
		var blank: PackedStringArray = []
		for c in cols:
			blank.append(" ")
		lines.append(",".join(blank))
	it["text"] = "\n".join(lines)
	it["size"] = 20
	_items().append(it)
	_canvas.selected = _items().size() - 1
	_changed()


func _insert_chart(i: int) -> void:
	if i <= 0:
		return
	_snapshot()
	var s: Array = _size()
	var it := Themes.new_item("chart", float(s[0]) * 0.15, float(s[1]) * 0.25, float(s[0]) * 0.7, float(s[1]) * 0.55)
	it["shape"] = ["bar", "line", "pie"][i - 1]
	it["text"] = "# Chart title\nA, 4\nB, 7\nC, 3\nD, 5"
	it["size"] = 20
	_items().append(it)
	_canvas.selected = _items().size() - 1
	(_w["charts_pick"] as OptionButton).select(0)
	_changed()


func _insert_media(kind: String) -> void:
	_dialog_action = kind
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	if kind == "audio":
		_dialog.add_filter("*.ogg, *.mp3", "Audio")
	else:
		_dialog.add_filter("*.ogv", "Video (Ogg Theora)")
	_dialog.popup_centered(Vector2i(800, 500))


func _add_media(kind: String, path: String) -> void:
	_snapshot()
	var s: Array = _size()
	var it := Themes.new_item("media", float(s[0]) * 0.35, float(s[1]) * 0.4, 300.0 if kind == "video" else 260.0, 170.0 if kind == "video" else 80.0)
	it["shape"] = kind
	it["image"] = path
	_items().append(it)
	_canvas.selected = _items().size() - 1
	_changed()
	_say("Plays in the slide show. The file stays where it is: keep it next to the presentation.")


# --- pen, comments, accessibility, timings ----------------------------------------------------------

func _on_show_comments(on: bool) -> void:
	_comments_view.visible = on
	_refresh_comments()


func _on_use_timings(on: bool) -> void:
	if _sync or _deck.is_empty():
		return
	_deck["use_timings"] = on
	_dirty = true


func _pick_pen(pen_name: String) -> void:
	var pen: Array = PENS[pen_name]
	_sync = true
	(_w["pen_width"] as SpinBox).value = float(pen[1])
	_sync = false
	_canvas.ink_tool = {"color": String(pen[0]), "width": float(pen[1]), "alpha": float(pen[2])}


func _on_pen_width(v: float) -> void:
	if _sync or _canvas.ink_tool.is_empty() or bool(_canvas.ink_tool.get("eraser", false)):
		return
	_canvas.ink_tool["width"] = v


func _clear_ink() -> void:
	_snapshot()
	_slide()["ink"] = []
	_changed()


func _new_comment() -> void:
	var le := _w["comment_text"] as LineEdit
	if le.text.strip_edges() == "":
		return
	_snapshot()
	if not _slide().has("comments"):
		_slide()["comments"] = []
	(_slide()["comments"] as Array).append(le.text.strip_edges())
	le.text = ""
	_dirty = true
	_refresh_comments()


func _delete_comment() -> void:
	var cm: Array = _slide().get("comments", [])
	if cm.is_empty():
		return
	_snapshot()
	cm.pop_back()
	_dirty = true
	_refresh_comments()


func _refresh_comments() -> void:
	if _comments_view == null or _deck.is_empty():
		return
	var lines: PackedStringArray = []
	var i := 1
	for c in (_slide().get("comments", []) as Array):
		lines.append("%d. %s" % [i, String(c)])
		i += 1
	_comments_view.text = "\n".join(lines) if not lines.is_empty() else "No comments on this slide."


func _check_accessibility() -> void:
	var issues: PackedStringArray = []
	for i in _slides().size():
		var has_title := false
		for it in (_slides()[i]["items"] as Array):
			var t := String(it["type"])
			if String(it.get("placeholder", "")) == "title" and String(it.get("text", "")).strip_edges() != "":
				has_title = true
			if (t == "image" or t == "chart") and String(it.get("alt", "")).strip_edges() == "":
				issues.append("Slide %d: a %s has no alt text." % [i + 1, t])
		if not has_title:
			issues.append("Slide %d has no title." % (i + 1))
	_a11y_dialog.dialog_text = "No problems found." if issues.is_empty() else "\n".join(issues)
	_a11y_dialog.popup_centered(Vector2i(520, 240))


func _clear_timings() -> void:
	_snapshot()
	for sl in _slides():
		sl.erase("timing")
	_dirty = true
	_say("Timings cleared.")


# --- export -----------------------------------------------------------------------------------------

func _export_pressed(kind: String) -> void:
	if _deck.is_empty():
		return
	_dialog_action = "export_" + kind
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dialog.clear_filters()
	_dialog.add_filter("*." + kind, kind.to_upper())
	_dialog.popup_centered(Vector2i(800, 500))


func _render(i: int, w: int, h: int, solo: int, transparent: bool) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.transparent_bg = transparent
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var c := Canvas.new()
	c.deck = _deck
	c.index = i
	c.mode = "thumb"
	c.solo = solo
	vp.add_child(c)
	c.size = Vector2(w, h)
	await get_tree().process_frame
	await get_tree().process_frame
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


func _export_pdf(path: String) -> void:
	_commit_edit()
	_say("Exporting PDF...")
	var s: Array = _size()
	var w := int(s[0])
	var h := int(s[1])
	var jpgs: Array = []
	for i in _slides().size():
		var img: Image = await _render(i, w, h, -1, false)
		img.convert(Image.FORMAT_RGB8)
		jpgs.append(img.save_jpg_to_buffer(0.9))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % path)
		return
	f.store_buffer(Exporter.build_pdf(jpgs, w, h))
	f.close()
	_say("Exported %s (one picture per slide)." % path)


func _decode_picture(src: String) -> Image:
	var img := Image.new()
	if not src.begins_with("data:"):
		return null
	var bytes := Marshalls.base64_to_raw(src.get_slice(",", 1))
	var kind := src.get_slice(";", 0).trim_prefix("data:")
	var err := OK
	if kind.ends_with("png"):
		err = img.load_png_from_buffer(bytes)
	elif kind.ends_with("webp"):
		err = img.load_webp_from_buffer(bytes)
	else:
		err = img.load_jpg_from_buffer(bytes)
	return img if err == OK else null


func _export_pptx(path: String) -> void:
	_commit_edit()
	_say("Exporting PowerPoint file...")
	var s: Array = _size()
	var images := {}
	for i in _slides().size():
		var its: Array = _slides()[i]["items"]
		for k in its.size():
			var it: Dictionary = its[k]
			var t := String(it["type"])
			if t == "image":
				var pic := _decode_picture(String(it.get("image", "")))
				if pic != null:
					images["item:%d" % int(it["uid"])] = pic.save_png_to_buffer()
			elif t == "chart":
				var im: Image = await _render(i, maxi(int(it["w"]), 16), maxi(int(it["h"]), 16), k, true)
				images["item:%d" % int(it["uid"])] = im.save_png_to_buffer()
		if not (_slides()[i].get("ink", []) as Array).is_empty():
			var ink: Image = await _render(i, int(s[0]), int(s[1]), -2, true)
			images["ink:%d" % i] = ink.save_png_to_buffer()
	if Exporter.build_pptx(_deck, images, path):
		_say("Exported %s. Charts and pen drawings are pictures; notes, transitions, animations, comments and audio / video are not included." % path)
	else:
		_say("Could not write %s" % path)
