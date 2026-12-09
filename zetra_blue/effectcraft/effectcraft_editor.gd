@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## EffectCraft: motion graphics and compositing, in the style of After Effects (written from scratch).
##
## Project panel (compositions, folders, footage), composition viewer, Preview / Info / Audio, Properties,
## and a timeline with layers, keyframes, a work area and a Render Queue. Layers are solids, text, shapes,
## null objects, images, audio and nested compositions; every property can be keyframed with the stopwatch.
## Layer effects, text animators, trim paths and parenting are built in.
##
## Shader work (stacking shader effects, exporting .gdshader files, animating shader parameters) lives in
## the FexCraft tab. EffectCraft does not read or write FexCraft shaders.
##
## The code is in effectcraft/: ec_doc (the document), ec_render (draws a composition with real nodes),
## ec_fx (the built-in layer effects), ec_text / ec_shapes (layer content), ec_viewer, ec_timeline,
## ec_project, ec_preview, ec_properties (the panels), ec_ui (theme, icons, controls).

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")
const Geo := preload("res://addons/zetra_blue/effectcraft/ec_geom.gd")
const Render := preload("res://addons/zetra_blue/effectcraft/ec_render.gd")
const Sample := preload("res://addons/zetra_blue/effectcraft/ec_sample.gd")
const Txt := preload("res://addons/zetra_blue/effectcraft/ec_text.gd")
const ViewerScript := preload("res://addons/zetra_blue/effectcraft/ec_viewer.gd")
const TimelineScript := preload("res://addons/zetra_blue/effectcraft/ec_timeline.gd")
const ProjectScript := preload("res://addons/zetra_blue/effectcraft/ec_project.gd")
const PreviewScript := preload("res://addons/zetra_blue/effectcraft/ec_preview.gd")
const PropertiesScript := preload("res://addons/zetra_blue/effectcraft/ec_properties.gd")
const QueueScript := preload("res://addons/zetra_blue/effectcraft/ec_queue.gd")

const DEFAULT_PATH := "res://effectcraft/untitled.effectcraft"
const MAX_UNDO := 60
const CACHE_BYTES := 700 * 1024 * 1024

signal time_changed
signal doc_changed(kind: String)
signal selection_changed
signal comp_changed
signal tool_changed
signal project_changed
signal playing_changed
signal cache_changed
signal pointer_changed

var doc: RefCounted
var comp_id := 0
var open_comps: Array = []
var sel: Array = []
var time := 0.0
var tool := "select"
var shape_kind := "rect"
var snap_on := true
var playing := false
var loop := true
var play_range := 2
var play_from_start := false
var res_mode := "auto"
var pointer := Vector2.ZERO
var cache: Dictionary = {}          # frame number -> ImageTexture (RAM preview)
var queue: Array = []               # render queue items

var viewer
var timeline
var project_panel
var preview_panel
var properties_panel
var queue_panel
var view: Render.CompView
var _theme: Theme
var _undo: Array[String] = []
var _redo: Array[String] = []
var _last_undo_key := ""
var _last_undo_msec := 0
var _dirty := 0
var _auto_res := 1.0
var _render_count := 0
var _img: Image = null
var _img_stamp := -1
var _cache_version := -1
var _play_t := 0.0
var _pr0 := 0.0
var _pr1 := 1.0
var _render_t0 := 0
var _status: Label
var _tool_btns: Dictionary = {}
var _snap_chk: CheckBox
var _bottom_stack: Control
var _bottom_btns: Array = []
var _vsplit: VSplitContainer
var _hs1: HSplitContainer
var _hs2: HSplitContainer
var _rsplit: VSplitContainer
var _splits_done := false
var _file_dialog
var _dialog_mode := ""
var _text_dialog: ConfirmationDialog
var _text_edit: LineEdit
var _text_cb: Callable
var _msg: AcceptDialog
var _comp_dialog: ConfirmationDialog
var _comp_fields: Dictionary = {}
var _comp_dialog_target := 0
var _shape_menu: PopupMenu
var _menus: Dictionary = {}
var _clipboard: Array = []
var _audio: Dictionary = {}
var _rendering := false
var _cancel_render := false
var _ffmpeg := -1
var _panels: Dictionary = {}


func _get_id() -> String:
	return "effectcraft"


func _get_title() -> String:
	return "EffectCraft"


func _get_icon_name() -> String:
	return "Animation"


func _register() -> void:
	var font: Font = null
	if Engine.is_editor_hint():
		var et := EditorInterface.get_editor_theme()
		if et != null:
			font = et.get_font("main", "EditorFonts")
	_theme = UI.make_theme(font)
	theme = _theme
	add_theme_constant_override("separation", 0)
	doc = Sample.build()
	_load_last_project()
	view = Render.CompView.new()
	add_child(view)
	_build_ui()
	var first := _first_comp()
	_open_comp_internal(first)
	set_process(false)


func _first_comp() -> int:
	for c in doc.comps():
		if String(c["name"]) == "EffectCraft Intro":
			return int(c["id"])
	var cs: Array = doc.comps()
	return int(cs[0]["id"]) if not cs.is_empty() else 0


func _open(_extra = null) -> void:
	set_process(true)
	if not _splits_done:
		_splits_done = true
		call_deferred("_init_splits")
	mark_dirty()


func _close() -> void:
	if playing:
		toggle_play()
	set_process(false)


func _save_changes() -> void:
	if doc != null and doc.path != "" and not _rendering:
		doc.save_to(doc.path)


func _init_splits() -> void:
	if _hs1 == null:
		return
	_hs1.split_offset = 300
	_hs2.split_offset = int(_hs2.size.x - 360.0 - 300.0) if false else 0
	_apply_workspace("default")
	if timeline != null:
		timeline.fit_view()
		timeline.rebuild()
	if viewer != null:
		viewer.canvas.fit()
	mark_dirty()


# --- layout -------------------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.LINE))
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(bg)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	bg.add_child(col)
	col.add_child(_build_menu_bar())
	col.add_child(_build_toolbar())
	_vsplit = VSplitContainer.new()
	_vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_vsplit)
	_hs1 = HSplitContainer.new()
	_hs1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vsplit.add_child(_hs1)
	project_panel = ProjectScript.new()
	project_panel.custom_minimum_size.x = 240
	_hs1.add_child(project_panel)
	_hs2 = HSplitContainer.new()
	_hs2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hs1.add_child(_hs2)
	viewer = ViewerScript.new()
	viewer.custom_minimum_size.x = 360
	_hs2.add_child(viewer)
	_rsplit = VSplitContainer.new()
	_rsplit.custom_minimum_size.x = 300
	_hs2.add_child(_rsplit)
	preview_panel = PreviewScript.new()
	preview_panel.custom_minimum_size.y = 250
	_rsplit.add_child(preview_panel)
	properties_panel = PropertiesScript.new()
	_rsplit.add_child(properties_panel)
	var bottom := VBoxContainer.new()
	bottom.custom_minimum_size.y = 330
	bottom.add_theme_constant_override("separation", 0)
	_vsplit.add_child(bottom)
	var tabs := PanelContainer.new()
	tabs.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 4))
	bottom.add_child(tabs)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 18)
	tabs.add_child(th)
	for i in 2:
		var b := Button.new()
		b.flat = true
		b.toggle_mode = true
		b.text = "Timeline" if i == 0 else "Render Queue"
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover_pressed", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", UI.MUTED)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		var idx := i
		b.pressed.connect(func() -> void: _show_bottom(idx))
		th.add_child(b)
		_bottom_btns.append(b)
	_bottom_stack = Control.new()
	_bottom_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bottom_stack.clip_contents = true
	bottom.add_child(_bottom_stack)
	timeline = TimelineScript.new()
	timeline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bottom_stack.add_child(timeline)
	queue_panel = QueueScript.new()
	queue_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bottom_stack.add_child(queue_panel)
	_status = Label.new()
	_status.add_theme_color_override("font_color", UI.MUTED)
	_status.add_theme_font_size_override("font_size", 11)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 10, 2))
	sp.add_child(_status)
	col.add_child(sp)
	_panels = {"project": project_panel, "viewer": viewer, "preview": preview_panel, "properties": properties_panel, "timeline": bottom}
	project_panel.setup(self)
	viewer.setup(self)
	preview_panel.setup(self)
	properties_panel.setup(self)
	timeline.setup(self)
	queue_panel.setup(self)
	_show_bottom(0)
	_make_dialogs()
	_nofocus(self)


func _nofocus(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton or c is OptionButton or c is MenuButton:
			(c as Control).focus_mode = Control.FOCUS_NONE
		_nofocus(c)


func _show_bottom(i: int) -> void:
	timeline.visible = i == 0
	queue_panel.visible = i == 1
	for k in _bottom_btns.size():
		(_bottom_btns[k] as Button).set_pressed_no_signal(k == i)
	_update_bottom_titles()


func _update_bottom_titles() -> void:
	if _bottom_btns.is_empty():
		return
	(_bottom_btns[0] as Button).text = "%s  ≡" % String(comp().get("name", "Timeline"))


func _build_menu_bar() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 6, 2))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	bg.add_child(h)
	var defs: Array = [
		["File", [["New Project", "new_project", "Ctrl+Alt+N"], ["Open Project...", "open_project", "Ctrl+O"], ["Save", "save", "Ctrl+S"], ["Save As...", "save_as", "Ctrl+Shift+S"], null,
			["Import File...", "import", "Ctrl+I"], ["Save Frame As PNG...", "save_frame", ""], null, ["Add to Render Queue", "add_queue", "Ctrl+M"]]],
		["Edit", [["Undo", "undo", "Ctrl+Z"], ["Redo", "redo", "Ctrl+Shift+Z"], null, ["Copy", "copy", "Ctrl+C"], ["Paste", "paste", "Ctrl+V"], ["Duplicate", "duplicate", "Ctrl+D"],
			["Delete", "delete", "Del"], null, ["Select All", "select_all", "Ctrl+A"], ["Deselect All", "deselect", ""], ["Rename Layer...", "rename", "Enter"]]],
		["Composition", [["New Composition...", "new_comp", "Ctrl+N"], ["Composition Settings...", "comp_settings", "Ctrl+K"], null, ["RAM Preview", "ram_preview", "Ctrl+0"], ["Clear Cache", "clear_cache", ""],
			null, ["Set Work Area Start", "work_in", "B"], ["Set Work Area End", "work_out", "N"], ["Trim Composition to Work Area", "trim_comp", ""]]],
		["Layer", [["New Text", "new_text", "Ctrl+Alt+T"], ["New Solid...", "new_solid", "Ctrl+Y"], ["New Null Object", "new_null", "Ctrl+Alt+Shift+Y"], ["New Shape Layer", "new_shape", ""], null,
			["Split Layer", "split", "Ctrl+Shift+D"], ["Pre-compose...", "precompose", "Ctrl+Shift+C"], null, ["Bring Layer to Front", "front", "Ctrl+Shift+]"], ["Bring Layer Forward", "forward", "Ctrl+]"],
			["Send Layer Backward", "backward", "Ctrl+["], ["Send Layer to Back", "back", "Ctrl+Shift+["], null, ["Move Layer In Point to Current Time", "move_in", "["], ["Move Layer Out Point to Current Time", "move_out", "]"],
			["Trim Layer In Point", "trim_in", "Alt+["], ["Trim Layer Out Point", "trim_out", "Alt+]"], null, ["Solo", "solo", ""], ["Lock", "lock", ""]]],
		["Effect", []],
		["Animation", [["Add Keyframe", "add_key", ""], ["Toggle Hold Keyframe", "key_hold", ""], ["Linear Keyframe", "key_lin", ""], ["Easy Ease", "key_ease", "F9"], ["Easy Ease In", "key_ein", "Shift+F9"],
			["Easy Ease Out", "key_eout", "Ctrl+Shift+F9"], null, ["Reveal Animated Properties", "reveal_anim", "U"], ["Reveal Position", "reveal_p", "P"], ["Reveal Scale", "reveal_s", "S"],
			["Reveal Rotation", "reveal_r", "R"], ["Reveal Opacity", "reveal_t", "T"], ["Reveal Anchor Point", "reveal_a", "A"], ["Show All Properties", "reveal_all", ""]]],
		["View", [["Zoom In", "zoom_in", "."], ["Zoom Out", "zoom_out", ","], ["Fit in View", "zoom_fit", "Shift+/"], ["100%", "zoom_100", "Ctrl+/"], null, ["Snapping", "toggle_snap", ""], ["Show Grid", "grid", "Ctrl+'"],
			["Show Safe Margins", "safe", "'"], ["Transparency Grid", "checker", ""]]],
		["Window", [["Workspace: Default", "ws_default", ""], ["Workspace: Animation", "ws_animation", ""], ["Workspace: Standard", "ws_standard", ""], ["Workspace: Small Screen", "ws_small", ""], null,
			["Project", "win_project", ""], ["Preview and Properties", "win_right", ""], ["Timeline", "win_timeline", ""]]],
		["Help", [["Keyboard Shortcuts", "help_keys", ""], ["About EffectCraft", "help_about", ""]]],
	]
	for d in defs:
		var mb := MenuButton.new()
		mb.text = String(d[0])
		mb.flat = true
		mb.switch_on_hover = true
		mb.add_theme_stylebox_override("normal", UI._sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, 0, 9, 3))
		mb.add_theme_stylebox_override("hover", UI._sb(UI.BG3, Color(0, 0, 0, 0), 3, 0, 9, 3))
		mb.add_theme_stylebox_override("pressed", UI._sb(UI.BG3, Color(0, 0, 0, 0), 3, 0, 9, 3))
		mb.add_theme_stylebox_override("hover_pressed", UI._sb(UI.BG3, Color(0, 0, 0, 0), 3, 0, 9, 3))
		var pop := mb.get_popup()
		_menus[String(d[0])] = pop
		var actions: Array = []
		if String(d[0]) == "Effect":
			pop.add_item("Remove All Effects", 0)
			actions.append("fx_clear")
			for cat in Fx.MENU:
				var sub := PopupMenu.new()
				sub.name = String(cat[0]).replace(" ", "").replace("&", "")
				for id in cat[1]:
					actions.append("fx:" + String(id))
					sub.add_item(String((Fx.REG[String(id)] as Dictionary)["title"]), actions.size() - 1)
				sub.id_pressed.connect(func(i: int) -> void: _do(String(actions[i])))
				pop.add_child(sub)
				pop.add_submenu_item(String(cat[0]), sub.name)
			pop.id_pressed.connect(func(i: int) -> void: _do(String(actions[i])))
		else:
			for it in d[1]:
				if it == null:
					pop.add_separator()
					continue
				actions.append(String(it[1]))
				pop.add_item(String(it[0]), actions.size() - 1)
				if String(it[2]) != "":
					pop.set_item_metadata(pop.item_count - 1, it[2])
			pop.id_pressed.connect(func(i: int) -> void: _do(String(actions[i])))
		h.add_child(mb)
	return bg


func _build_toolbar() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 10, 4))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	bg.add_child(h)
	var logo := UI.IcoBtn.new("key", "EffectCraft", Vector2(30, 30))
	logo.on = true
	logo.on_color = UI.ACCENT
	logo.corner = 8
	logo.pad = 6.0
	h.add_child(logo)
	var home := UI.IcoBtn.new("home", "Zetra Blue overview", Vector2(30, 30))
	home.pressed.connect(func() -> void:
		if studio != null:
			studio.open_editor("overview"))
	h.add_child(home)
	var tools: Array = [["select", "select", "Selection tool (V)"], ["hand", "hand", "Hand tool (H). Space also pans."], ["zoom", "zoom", "Zoom tool (Z). Alt-click zooms out."],
		["rotate", "rotate", "Rotation tool (W)"], ["anchor", "anchor", "Pan Behind tool: moves the anchor point (Y)"], ["shape", "rect", "Shape tool (Q). Right-click to choose the shape."],
		["pen", "pen", "Pen tool (G): click points, click the first point to close, Enter to finish an open path"], ["text", "text", "Text tool (Ctrl+T)"]]
	for t in tools:
		var b := UI.IcoBtn.new(String(t[1]), String(t[2]), Vector2(30, 30))
		b.toggle = false
		var tid := String(t[0])
		b.pressed.connect(func() -> void: set_tool(tid))
		if tid == "shape":
			b.right_pressed.connect(func() -> void:
				_shape_menu.position = Vector2i(DisplayServer.mouse_get_position())
				_shape_menu.popup())
		h.add_child(b)
		_tool_btns[tid] = b
		if tid in ["zoom", "anchor", "pen"]:
			var sep := VSeparator.new()
			h.add_child(sep)
	_snap_chk = CheckBox.new()
	_snap_chk.text = "Snapping"
	_snap_chk.button_pressed = true
	_snap_chk.toggled.connect(func(on: bool) -> void: snap_on = on)
	h.add_child(_snap_chk)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	for w in [["Default", "default"], ["Animation", "animation"], ["Standard", "standard"], ["Small Screen", "small"]]:
		var b := Button.new()
		b.text = String(w[0])
		b.flat = true
		b.add_theme_color_override("font_color", UI.MUTED)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		var wid := String(w[1])
		b.pressed.connect(func() -> void: _apply_workspace(wid))
		h.add_child(b)
	_shape_menu = PopupMenu.new()
	for k in Doc.SHAPE_KINDS:
		if k == "path":
			continue
		_shape_menu.add_item(String(Doc.SHAPE_NAMES[k]))
		_shape_menu.set_item_metadata(_shape_menu.item_count - 1, k)
	_shape_menu.id_pressed.connect(func(i: int) -> void:
		shape_kind = String(_shape_menu.get_item_metadata(i))
		(_tool_btns["shape"] as UI.IcoBtn).kind = {"rect": "rect", "ellipse": "ellipse", "polygon": "star", "star": "star_fill", "line": "pen", "ticks": "anchor"}.get(shape_kind, "rect") as String
		set_tool("shape"))
	add_child(_shape_menu)
	set_tool("select")
	return bg


func _make_dialogs() -> void:
	_file_dialog = EditorFileDialog.new() if Engine.is_editor_hint() else FileDialog.new()
	_file_dialog.file_selected.connect(_on_file_picked)
	_file_dialog.dir_selected.connect(_on_dir_picked)
	add_child(_file_dialog)
	_text_dialog = ConfirmationDialog.new()
	_text_edit = LineEdit.new()
	_text_edit.custom_minimum_size.x = 320
	_text_dialog.add_child(_text_edit)
	_text_dialog.register_text_enter(_text_edit)
	_text_dialog.confirmed.connect(func() -> void:
		if _text_cb.is_valid():
			_text_cb.call(_text_edit.text))
	add_child(_text_dialog)
	_msg = AcceptDialog.new()
	add_child(_msg)
	_comp_dialog = ConfirmationDialog.new()
	_comp_dialog.title = "Composition Settings"
	var g := GridContainer.new()
	g.columns = 2
	_comp_dialog.add_child(g)
	for f in [["name", "Name", "line"], ["w", "Width", "int"], ["h", "Height", "int"], ["fps", "Frame Rate", "float"], ["dur", "Duration (seconds)", "float"], ["bg", "Background", "color"]]:
		var l := Label.new()
		l.text = String(f[1])
		g.add_child(l)
		var w: Control
		match String(f[2]):
			"line":
				w = LineEdit.new()
			"color":
				w = ColorPickerButton.new()
				(w as ColorPickerButton).custom_minimum_size = Vector2(80, 24)
				(w as ColorPickerButton).edit_alpha = true
			_:
				var sb := SpinBox.new()
				sb.min_value = 1
				sb.max_value = 16000 if String(f[0]) in ["w", "h"] else 3600
				sb.step = 1 if String(f[2]) == "int" else 0.01
				sb.allow_greater = true
				w = sb
		w.custom_minimum_size.x = 180
		g.add_child(w)
		_comp_fields[String(f[0])] = w
	_comp_dialog.confirmed.connect(_comp_dialog_ok)
	add_child(_comp_dialog)


func _apply_workspace(name: String) -> void:
	var proj: Control = _panels["project"]
	var right: Control = _rsplit
	match name:
		"animation":
			proj.visible = true
			right.visible = true
			_vsplit.split_offset = -120
		"standard":
			proj.visible = false
			right.visible = true
			_vsplit.split_offset = 0
		"small":
			proj.visible = false
			right.visible = false
			_vsplit.split_offset = 0
		_:
			proj.visible = true
			right.visible = true
			_vsplit.split_offset = 0
	if viewer != null:
		viewer.canvas.fit()


# --- tools ------------------------------------------------------------------------------------------------------------------

func set_tool(t: String) -> void:
	tool = t
	for k in _tool_btns.keys():
		(_tool_btns[k] as UI.IcoBtn).set_on(k == t)
	if viewer != null:
		viewer.canvas.cancel_pen()
		viewer.canvas.mouse_default_cursor_shape = {"hand": Control.CURSOR_DRAG, "zoom": Control.CURSOR_CROSS, "select": Control.CURSOR_ARROW, "text": Control.CURSOR_IBEAM}.get(t, Control.CURSOR_CROSS) as int
	tool_changed.emit()


func status(text: String) -> void:
	if _status != null:
		_status.text = text


# --- document access ----------------------------------------------------------------------------------------------------------

func comp() -> Dictionary:
	return doc.item(comp_id) if comp_id != 0 else {}


func fps() -> float:
	var c := comp()
	return float(c["fps"]) if not c.is_empty() else 30.0


func frame_count() -> int:
	var c := comp()
	return int(round(float(c["dur"]) * float(c["fps"]))) if not c.is_empty() else 0


func layer(lid: int) -> Dictionary:
	return doc.find_layer(comp(), lid)


# --- undo --------------------------------------------------------------------------------------------------------------------------

func push_undo(key: String = "") -> void:
	var now := Time.get_ticks_msec()
	if key != "" and key == _last_undo_key and now - _last_undo_msec < 900:
		_last_undo_msec = now
		return
	_last_undo_key = key
	_last_undo_msec = now
	_undo.append(doc.to_json())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func undo() -> void:
	if _undo.is_empty():
		status("Nothing to undo.")
		return
	_redo.append(doc.to_json())
	_restore(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(doc.to_json())
	_restore(_redo.pop_back())


func _restore(text: String) -> void:
	doc.from_json(text)
	_last_undo_key = ""
	if doc.item(comp_id).is_empty():
		comp_id = _first_comp()
	var keep: Array = []
	for id in sel:
		if not layer(int(id)).is_empty():
			keep.append(id)
	sel = keep
	var oc: Array = []
	for id in open_comps:
		if not doc.item(int(id)).is_empty():
			oc.append(id)
	open_comps = oc
	timeline.sel_keys.clear()
	clear_cache()
	project_changed.emit()
	comp_changed.emit()
	selection_changed.emit()
	mark_dirty()


# --- change notifications ------------------------------------------------------------------------------------------------------------

func layer_changed(kind: String) -> void:
	doc.touch()
	if not cache.is_empty():
		clear_cache()
	mark_dirty()
	doc_changed.emit(kind)


func commit_edit() -> void:
	layer_changed("values")


func mark_dirty() -> void:
	_dirty = 3


func set_time(t: float) -> void:
	var c := comp()
	if c.is_empty():
		return
	var f := fps()
	time = clampf(Doc.snap_time(t, f), 0.0, maxf(0.0, float(c["dur"]) - 1.0 / f))
	mark_dirty()
	time_changed.emit()


func set_pointer(p: Vector2) -> void:
	pointer = p
	pointer_changed.emit()


# --- rendering ---------------------------------------------------------------------------------------------------------------------------

func res_value() -> float:
	match res_mode:
		"full":
			return 1.0
		"half":
			return 0.5
		"third":
			return 0.333
		"quarter":
			return 0.25
	return _auto_res


func set_res_mode(m: String) -> void:
	res_mode = m
	mark_dirty()
	if viewer != null:
		viewer.canvas.queue_all()


func update_auto_res(zoom: float) -> void:
	var r := 1.0
	if zoom < 0.18:
		r = 0.25
	elif zoom < 0.3:
		r = 0.5
	var changed := not is_equal_approx(r, _auto_res)
	_auto_res = r
	if changed and res_mode == "auto":
		clear_cache()
		mark_dirty()


func _process(delta: float) -> void:
	if playing:
		_advance(delta)
	if _dirty > 0 and not _rendering:
		_dirty -= 1
		_render_now()
	if preview_panel != null:
		preview_panel.process_meters()


func _render_now() -> void:
	var c := comp()
	if c.is_empty():
		return
	var frame := Doc.frame_of(time, fps())
	if _cache_ok() and cache.has(frame):
		viewer.canvas.queue_all()
		return
	var t0 := Time.get_ticks_usec()
	view.configure(doc, comp_id, res_value(), false, [comp_id])
	view.only_layer = int(sel[0]) if (viewer.canvas.layer_mode and not sel.is_empty()) else 0
	if view.get_parent() == null:
		add_child(view)
	view.update_frame(time)
	view.request_render()
	_render_count += 1
	_render_t0 = t0
	if not RenderingServer.frame_post_draw.is_connected(_on_drawn):
		RenderingServer.frame_post_draw.connect(_on_drawn, CONNECT_ONE_SHOT)
	viewer.canvas.queue_all()


func _on_drawn() -> void:
	var ms := float(Time.get_ticks_usec() - _render_t0) / 1000.0
	if viewer != null:
		viewer.set_render_ms(ms)
		viewer.canvas.queue_all()
	if timeline != null:
		timeline.set_render_ms(ms)


func _cache_ok() -> bool:
	return _cache_version == doc.version and not cache.is_empty()


func view_texture() -> Texture2D:
	var frame := Doc.frame_of(time, fps())
	if _cache_ok() and cache.has(frame):
		return cache[frame]
	return view.get_texture() if view != null else null


func grab_frame_texture() -> Texture2D:
	var img := view_texture().get_image()
	return ImageTexture.create_from_image(img)


func pixel_at(p: Vector2) -> Color:
	var tex := view_texture()
	if tex == null:
		return Color(0, 0, 0, 0)
	if _img == null or _img_stamp != _render_count:
		_img = tex.get_image()
		_img_stamp = _render_count
	if _img == null or _img.is_empty():
		return Color(0, 0, 0, 0)
	var s := Vector2(_img.get_size()) / Vector2(float(comp()["w"]), float(comp()["h"]))
	var q := Vector2i((p * s).floor())
	if q.x < 0 or q.y < 0 or q.x >= _img.get_width() or q.y >= _img.get_height():
		return Color(0, 0, 0, 0)
	var c := _img.get_pixelv(q)
	if c.a > 0.001:
		return Color(c.r / c.a, c.g / c.a, c.b / c.a, c.a)
	return c


func clear_cache() -> void:
	cache.clear()
	_img = null
	cache_changed.emit()


func ram_preview() -> void:
	if _rendering:
		return
	var c := comp()
	if c.is_empty():
		return
	_rendering = true
	if playing:
		toggle_play()
	clear_cache()
	var f0 := Doc.frame_of(float(c["work_in"]), fps())
	var f1 := Doc.frame_of(float(c["work_out"]), fps())
	var res := minf(res_value(), 0.5)
	var bytes := int(float(c["w"]) * float(c["h"]) * 4.0 * res * res)
	var max_frames := maxi(1, CACHE_BYTES / maxi(1, bytes))
	var saved := time
	var rv := Render.CompView.new()
	add_child(rv)
	rv.configure(doc, comp_id, res, false, [comp_id])
	var n := 0
	_cache_version = doc.version
	for f in range(f0, f1):
		if n >= max_frames or _cancel_render:
			break
		rv.update_frame(float(f) / fps())
		rv.request_render()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := rv.get_texture().get_image()
		cache[f] = ImageTexture.create_from_image(img)
		n += 1
		if n % 4 == 0:
			cache_changed.emit()
			timeline.redraw_all()
			status("RAM Preview: frame %d / %d" % [f - f0 + 1, f1 - f0])
	rv.queue_free()
	_cancel_render = false
	_rendering = false
	_cache_version = doc.version
	time = saved
	cache_changed.emit()
	timeline.redraw_all()
	status("RAM Preview ready: %d frames in memory. Press Space to play them." % cache.size())
	mark_dirty()


# --- playback ------------------------------------------------------------------------------------------------------------------------------

func toggle_play() -> void:
	var c := comp()
	if c.is_empty():
		return
	playing = not playing
	if playing:
		var wi := float(c["work_in"])
		var wo := float(c["work_out"])
		match play_range:
			1:
				_pr0 = 0.0
				_pr1 = float(c["dur"])
			2:
				_pr0 = wi
				_pr1 = wo
			_:
				_pr0 = wi
				_pr1 = wo
		_play_t = _pr0 if (play_from_start or time < _pr0 or time >= _pr1 - 0.0001) else time
		if play_range == 2 and not play_from_start:
			_pr0 = minf(_play_t, wi) if false else _pr0
		_start_audio(_play_t)
	else:
		_stop_audio()
	playing_changed.emit()


func _advance(delta: float) -> void:
	_play_t += delta
	if _play_t >= _pr1:
		if loop:
			_play_t = _pr0 + fposmod(_play_t - _pr0, maxf(0.001, _pr1 - _pr0))
			_stop_audio()
			_start_audio(_play_t)
		else:
			_play_t = _pr1 - 1.0 / fps()
			toggle_play()
	var t := Doc.snap_time(floorf(_play_t * fps()) / fps(), fps())
	if absf(t - time) > 0.0001:
		set_time(t)


func go_first() -> void:
	set_time(0.0)


func go_last() -> void:
	set_time(float(comp()["dur"]))


func step_frames(n: int) -> void:
	set_time(time + float(n) / fps())


func ask_go_to_time() -> void:
	ask_text("Go to Time", Doc.timecode(time, fps()), func(t: String) -> void:
		var v := Doc.parse_timecode(t, fps())
		if v >= 0.0:
			set_time(v)
		else:
			status("Could not read that time. Try 0:00:03:00, 3:00 or a frame number."))


func _start_audio(from_t: float) -> void:
	var c := comp()
	for l in c.get("layers", []):
		if String(l["type"]) != "audio" or not bool(l["visible"]):
			continue
		var f: Dictionary = doc.item(int(l["source"]))
		if f.is_empty() or not ResourceLoader.exists(String(f["path"])):
			continue
		var st := load(String(f["path"])) as AudioStream
		if st == null:
			continue
		var at := from_t - float(l["start"])
		if at < 0.0:
			continue
		var pl := AudioStreamPlayer.new()
		pl.stream = st
		pl.volume_db = float(Doc.value_at(l["props"]["level"], from_t))
		add_child(pl)
		pl.play(at)
		_audio[int(l["id"])] = pl


func _stop_audio() -> void:
	for k in _audio.keys():
		var p: AudioStreamPlayer = _audio[k]
		if is_instance_valid(p):
			p.stop()
			p.queue_free()
	_audio.clear()


# --- selection ----------------------------------------------------------------------------------------------------------------------------------

func select_layers(ids: Array) -> void:
	sel = ids.duplicate()
	selection_changed.emit()
	mark_dirty()


func toggle_select(id: int) -> void:
	if sel.has(id):
		sel.erase(id)
	else:
		sel.append(id)
	selection_changed.emit()


# --- property editing ---------------------------------------------------------------------------------------------------------------------------

func set_prop(lid: int, path: String, value) -> void:
	push_undo("p:%d:%s" % [lid, path])
	set_prop_live(lid, path, value)


func set_prop_live(lid: int, path: String, value) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	var p := Doc.resolve(l, path)
	if p.is_empty():
		return
	Doc.set_value(p, time, value, fps())
	layer_changed("values")


func toggle_stopwatch(lid: int, path: String) -> void:
	var l := layer(lid)
	var p := Doc.resolve(l, path)
	if p.is_empty():
		return
	push_undo("")
	Doc.toggle_stopwatch(p, time, fps())
	layer_changed("values")


func reset_transform(lid: int) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("")
	var cs := comp()
	var fresh: Dictionary = doc.make_layer(String(l["type"]), cs, {"w": l.get("w", cs["w"]), "h": l.get("h", cs["h"]), "source": l.get("source", 0)})
	doc.next_id -= 1
	for n in Doc.TRANSFORM:
		l["props"][n] = fresh["props"][n]
	layer_changed("structure")


func set_layer_flag(lid: int, key: String, on: bool) -> void:
	set_layer_value(lid, key, on)


func set_layer_value(lid: int, key: String, value) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("lv:%d:%s" % [lid, key])
	l[key] = value
	layer_changed("structure" if key in ["w", "h", "fx", "blend", "visible", "solo", "locked"] else "values")


func set_layer_label(lid: int, label: int) -> void:
	set_layer_value(lid, "label", label)


func set_layer_parent(lid: int, pid: int) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	# no cycles: the new parent must not have this layer anywhere above it
	var cur := pid
	var guard := 0
	while cur != 0 and guard < 64:
		if cur == lid:
			status("A layer cannot be its own parent.")
			timeline.rebuild()
			return
		cur = int(layer(cur).get("parent", 0))
		guard += 1
	push_undo("")
	l["parent"] = pid
	layer_changed("structure")


func rename_layer(lid: int, text: String) -> void:
	set_layer_value(lid, "name", text)


func toggle_expanded(lid: int) -> void:
	var l := layer(lid)
	l["expanded"] = not bool(l["expanded"])
	l.erase("reveal")
	doc_changed.emit("structure")


func toggle_open(lid: int, key: String) -> void:
	var l := layer(lid)
	(l["open"] as Dictionary)[key] = not bool((l["open"] as Dictionary).get(key, true))
	doc_changed.emit("structure")


func set_text_value(lid: int, key: String, value) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("tx:%d:%s" % [lid, key])
	l["text"][key] = value
	layer_changed("structure" if key in ["justify", "fill_on", "stroke_on", "font", "style"] else "values")


func set_shape_kind(lid: int, kind: String) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("")
	var sh: Dictionary = l["shape"]
	sh["kind"] = kind
	if kind == "line" or kind == "ticks":
		sh["fill_on"] = false
		sh["stroke_on"] = true
	if kind == "path" and (sh["pts"] as Array).is_empty():
		sh["pts"] = [Vector2(-100, 0), Vector2(0, -80), Vector2(100, 0)]
	if kind == "ticks":
		l["props"]["points"]["v"] = 60.0
	layer_changed("structure")


func set_shape_flag(lid: int, key: String, on: bool) -> void:
	var l := layer(lid)
	push_undo("")
	l["shape"][key] = on
	layer_changed("structure")


func set_text_flag(lid: int, key: String, on: bool) -> void:
	set_text_value(lid, key, on)


func add_animator(lid: int, prop_name: String) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("")
	(l["animators"] as Array).append(doc.make_animator(l, prop_name))
	l["expanded"] = true
	layer_changed("structure")


func remove_animator(lid: int, aid: int) -> void:
	var l := layer(lid)
	push_undo("")
	var keep: Array = []
	for a in l["animators"]:
		if int(a["id"]) != aid:
			keep.append(a)
	l["animators"] = keep
	layer_changed("structure")


func add_effect(lid: int, type: String) -> void:
	var l := layer(lid)
	if l.is_empty():
		return
	push_undo("")
	var e: Dictionary = doc.make_effect(l, type)
	if type == "ramp":
		var cs := comp()
		e["props"]["p0"]["v"] = Vector2(float(cs["w"]) * 0.5, 0.0)
		e["props"]["p1"]["v"] = Vector2(float(cs["w"]) * 0.5, float(cs["h"]))
	(l["effects"] as Array).append(e)
	l["fx"] = true
	l["expanded"] = true
	layer_changed("structure")


func remove_effect(lid: int, eid: int) -> void:
	var l := layer(lid)
	push_undo("")
	var keep: Array = []
	for e in l["effects"]:
		if int(e["id"]) != eid:
			keep.append(e)
	l["effects"] = keep
	layer_changed("structure")


func set_effect_enabled(lid: int, eid: int, on: bool) -> void:
	var l := layer(lid)
	push_undo("")
	for e in l["effects"]:
		if int(e["id"]) == eid:
			e["enabled"] = on
	layer_changed("structure")


func make_effect_menu_button(lid: int) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = "+ Add Effect"
	mb.flat = false
	var pop := mb.get_popup()
	var ids: Array = []
	for cat in Fx.MENU:
		pop.add_separator(String(cat[0]))
		for id in cat[1]:
			ids.append(String(id))
			pop.add_item(String((Fx.REG[String(id)] as Dictionary)["title"]), ids.size() - 1)
	pop.id_pressed.connect(func(i: int) -> void: add_effect(lid, String(ids[i])))
	return mb


# --- layers ------------------------------------------------------------------------------------------------------------------------------------------

## Creates a layer of `type` on top of the stack (or above the selected layer) and selects it.
func add_layer(type: String, opts: Dictionary = {}, at: int = -1) -> Dictionary:
	var c := comp()
	if c.is_empty():
		return {}
	push_undo("")
	var l: Dictionary = doc.make_layer(type, c, opts)
	var idx := 0
	if at >= 0:
		idx = at
	elif not sel.is_empty():
		idx = maxi(0, doc.layer_index(c, int(sel[0])))
	doc.add_layer(c, l, idx)
	sel = [int(l["id"])]
	layer_changed("structure")
	selection_changed.emit()
	return l


func comp_uses(a: int, b: int, depth: int = 0) -> bool:
	if a == b:
		return true
	if depth > 12:
		return true
	var ca: Dictionary = doc.item(a)
	for l in ca.get("layers", []):
		if String(l["type"]) == "comp" and comp_uses(int(l["source"]), b, depth + 1):
			return true
	return false


func add_item_layer(item_id: int, pos: Vector2, at: int = -1) -> void:
	var it: Dictionary = doc.item(item_id)
	var c := comp()
	if it.is_empty() or c.is_empty():
		return
	var opts: Dictionary = {"name": String(it["name"]), "source": item_id}
	if pos.x >= 0.0:
		opts["position"] = pos
	match String(it["type"]):
		"comp":
			if comp_uses(item_id, comp_id):
				status("A composition cannot contain itself.")
				return
			add_layer("comp", opts, at)
		"footage":
			add_layer("audio" if String(it["kind"]) == "audio" else "image", opts, at)


func move_layer_to(lid: int, index: int) -> void:
	var c := comp()
	var layers: Array = c["layers"]
	var from: int = doc.layer_index(c, lid)
	if from < 0:
		return
	push_undo("")
	var l: Dictionary = layers[from]
	layers.remove_at(from)
	if index > from:
		index -= 1
	layers.insert(clampi(index, 0, layers.size()), l)
	layer_changed("structure")


func _selected_layers() -> Array:
	var out: Array = []
	for l in comp().get("layers", []):
		if sel.has(int(l["id"])):
			out.append(l)
	return out


func delete_layers() -> void:
	if sel.is_empty():
		return
	push_undo("")
	var c := comp()
	var gone: Dictionary = {}
	for id in sel:
		gone[int(id)] = true
	var keep: Array = []
	for l in c["layers"]:
		if not gone.has(int(l["id"])):
			if gone.has(int(l["parent"])):
				l["parent"] = 0
			keep.append(l)
	c["layers"] = keep
	sel = []
	layer_changed("structure")
	selection_changed.emit()


func duplicate_layers() -> void:
	var c := comp()
	if sel.is_empty():
		return
	push_undo("")
	var new_sel: Array = []
	for l in _selected_layers():
		var copy: Dictionary = Doc._dec(Doc._enc(l))
		copy["id"] = doc.new_id()
		var idx: int = doc.layer_index(c, int(l["id"]))
		(c["layers"] as Array).insert(idx, copy)
		new_sel.append(int(copy["id"]))
	sel = new_sel
	layer_changed("structure")
	selection_changed.emit()


func copy_layers() -> void:
	_clipboard = []
	for l in _selected_layers():
		_clipboard.append(Doc._dec(Doc._enc(l)))
	status("Copied %d layer(s)." % _clipboard.size())


func paste_layers() -> void:
	var c := comp()
	if _clipboard.is_empty() or c.is_empty():
		return
	push_undo("")
	var remap: Dictionary = {}
	var made: Array = []
	for l in _clipboard:
		var copy: Dictionary = Doc._dec(Doc._enc(l))
		var nid: int = doc.new_id()
		remap[int(copy["id"])] = nid
		copy["id"] = nid
		made.append(copy)
	for l in made:
		l["parent"] = int(remap.get(int(l["parent"]), 0))
		if String(l["type"]) == "comp" and comp_uses(int(l["source"]), comp_id):
			continue
		(c["layers"] as Array).insert(0, l)
	sel = []
	for l in made:
		sel.append(int(l["id"]))
	layer_changed("structure")
	selection_changed.emit()


func split_layers() -> void:
	var c := comp()
	var f := fps()
	var made: Array = []
	push_undo("")
	for l in _selected_layers():
		if time <= float(l["in"]) + 1.0 / f or time >= float(l["out"]) - 1.0 / f:
			continue
		var copy: Dictionary = Doc._dec(Doc._enc(l))
		copy["id"] = doc.new_id()
		copy["in"] = time
		l["out"] = time
		(c["layers"] as Array).insert(doc.layer_index(c, int(l["id"])), copy)
		made.append(int(copy["id"]))
	if not made.is_empty():
		sel = made
	layer_changed("structure")
	selection_changed.emit()


func precompose() -> void:
	var c := comp()
	var chosen := _selected_layers()
	if chosen.is_empty():
		status("Select the layers you want to pre-compose.")
		return
	ask_text("Pre-compose: new composition name", doc.unique_name("Pre-comp"), func(nm: String) -> void:
		push_undo("")
		var folder := 0
		for it in doc.items:
			if String(it["type"]) == "folder" and String(it["name"]) == "Precomps":
				folder = int(it["id"])
		var nid: int = doc.add_comp(nm, int(c["w"]), int(c["h"]), float(c["fps"]), float(c["dur"]), Color(0, 0, 0, 0), folder)
		var nc: Dictionary = doc.item(nid)
		var ids: Dictionary = {}
		for l in chosen:
			ids[int(l["id"])] = true
		var top := 999999
		for l in chosen:
			top = mini(top, doc.layer_index(c, int(l["id"])))
		var keep: Array = []
		for l in c["layers"]:
			if ids.has(int(l["id"])):
				if not ids.has(int(l["parent"])):
					l["parent"] = 0
				(nc["layers"] as Array).append(l)
			else:
				if ids.has(int(l["parent"])):
					l["parent"] = 0
				keep.append(l)
		c["layers"] = keep
		var pl: Dictionary = doc.make_layer("comp", c, {"name": nm, "source": nid, "out": float(c["dur"])})
		pl["props"]["position"]["v"] = Vector2(float(c["w"]), float(c["h"])) * 0.5
		(c["layers"] as Array).insert(mini(top, keep.size()), pl)
		sel = [int(pl["id"])]
		layer_changed("structure")
		project_changed.emit()
		selection_changed.emit())


func arrange(kind: String) -> void:
	var c := comp()
	var layers: Array = c["layers"]
	if sel.is_empty():
		return
	push_undo("")
	var chosen := _selected_layers()
	for l in chosen:
		layers.erase(l)
	match kind:
		"front":
			for i in chosen.size():
				layers.insert(i, chosen[i])
		"back":
			layers.append_array(chosen)
		"forward":
			var idx := 999999
			for l in chosen:
				pass
			var first: int = 0
			for l in chosen:
				first = maxi(0, mini(first if first != 0 else 999999, 999999))
			layers.clear()
			# simpler: rebuild order by moving each chosen layer one slot up
			pass
	layer_changed("structure")


func step_order(dir: int) -> void:
	var c := comp()
	if sel.size() != 1:
		return
	var i: int = doc.layer_index(c, int(sel[0]))
	var j := i + dir
	if i < 0 or j < 0 or j >= (c["layers"] as Array).size():
		return
	push_undo("")
	var layers: Array = c["layers"]
	var l: Dictionary = layers[i]
	layers.remove_at(i)
	layers.insert(j, l)
	layer_changed("structure")


func send_to_edge(front: bool) -> void:
	var c := comp()
	if sel.is_empty():
		return
	push_undo("")
	var layers: Array = c["layers"]
	var chosen := _selected_layers()
	for l in chosen:
		layers.erase(l)
	if front:
		for i in chosen.size():
			layers.insert(i, chosen[i])
	else:
		layers.append_array(chosen)
	layer_changed("structure")


func set_layer_time(kind: String, trim: bool) -> void:
	var f := fps()
	push_undo("")
	for l in _selected_layers():
		if kind == "in":
			if trim:
				l["in"] = clampf(time, 0.0, float(l["out"]) - 1.0 / f)
			else:
				var d := time - float(l["in"])
				l["start"] = float(l["start"]) + d
				l["in"] = time
				l["out"] = float(l["out"]) + d
		else:
			if trim:
				l["out"] = clampf(time, float(l["in"]) + 1.0 / f, float(comp()["dur"]))
			else:
				var d2 := time - float(l["out"])
				l["start"] = float(l["start"]) + d2
				l["in"] = float(l["in"]) + d2
				l["out"] = time
	layer_changed("time")


# --- keyframe commands ---------------------------------------------------------------------------------------------------------------------------

func _target_keys() -> Array:
	if not timeline.sel_keys.is_empty():
		return timeline.sel_keys
	var out: Array = []
	for l in _selected_layers():
		for pth in doc.all_paths(l):
			var p := Doc.resolve(l, String(pth))
			if p.is_empty():
				continue
			var i := Doc.key_at(p, time, fps())
			if i >= 0:
				out.append({"k": p["k"][i], "p": p, "t0": time})
	return out


func key_interp(kind: String) -> void:
	var keys := _target_keys()
	if keys.is_empty():
		status("Select keyframes (or put the time on one) first.")
		return
	push_undo("")
	for e in keys:
		if kind == "hold":
			e["k"]["e"] = "lin" if String(e["k"].get("e", "lin")) == "hold" else "hold"
		else:
			e["k"]["e"] = kind
	layer_changed("values")


func add_key_now() -> void:
	push_undo("")
	for l in _selected_layers():
		for pth in doc.all_paths(l):
			var p := Doc.resolve(l, String(pth))
			if not p.is_empty() and Doc.is_animated(p):
				Doc.add_key(p, time, Doc.value_at(p, time), fps())
	layer_changed("values")


func reveal(paths: Array, animated_only: bool = false) -> void:
	for l in _selected_layers():
		l["expanded"] = true
		if animated_only:
			l["reveal"] = doc.animated_paths(l)
		elif paths.is_empty():
			l.erase("reveal")
		else:
			l["reveal"] = paths.duplicate()
	doc_changed.emit("structure")


# --- project items -----------------------------------------------------------------------------------------------------------------------------------

func open_item(id: int) -> void:
	var it: Dictionary = doc.item(id)
	if it.is_empty():
		return
	match String(it["type"]):
		"comp":
			open_comp(id)
		"footage":
			add_item_layer(id, Vector2(-1, -1))


func open_comp(id: int) -> void:
	if doc.item(id).is_empty():
		return
	_open_comp_internal(id)


func _open_comp_internal(id: int) -> void:
	if playing:
		toggle_play()
	comp_id = id
	if id != 0 and not open_comps.has(id):
		open_comps.append(id)
	sel = []
	time = 0.0
	clear_cache()
	_update_bottom_titles()
	comp_changed.emit()
	selection_changed.emit()
	time_changed.emit()
	if viewer != null:
		viewer.canvas.fit()
	mark_dirty()


func new_folder() -> void:
	push_undo("")
	doc.add_folder(doc.unique_name("Folder"))
	project_changed.emit()


func move_item(id: int, parent: int) -> void:
	var it: Dictionary = doc.item(id)
	if it.is_empty() or id == parent or doc.is_inside(parent, id):
		return
	push_undo("")
	it["parent"] = parent
	doc.touch()
	project_changed.emit()


func delete_item(id: int) -> void:
	if id == 0:
		return
	push_undo("")
	doc.remove_item(id)
	open_comps = open_comps.filter(func(x) -> bool: return not doc.item(int(x)).is_empty())
	if doc.item(comp_id).is_empty():
		var cs: Array = doc.comps()
		if cs.is_empty():
			doc.add_comp("Comp 1", 1920, 1080, 30.0, 10.0, Color("#05081a"))
			cs = doc.comps()
		_open_comp_internal(int(cs[0]["id"]))
	project_changed.emit()
	layer_changed("structure")


func new_comp_dialog() -> void:
	_comp_dialog_target = 0
	_comp_dialog.title = "New Composition"
	_fill_comp_fields({"name": doc.unique_name("Comp"), "w": 1920, "h": 1080, "fps": 30.0, "dur": 10.0, "bg": Color("#05081a")})
	_comp_dialog.popup_centered()


func comp_settings_dialog() -> void:
	var c := comp()
	if c.is_empty():
		return
	_comp_dialog_target = comp_id
	_comp_dialog.title = "Composition Settings"
	_fill_comp_fields(c)
	_comp_dialog.popup_centered()


func _fill_comp_fields(c: Dictionary) -> void:
	(_comp_fields["name"] as LineEdit).text = String(c["name"])
	(_comp_fields["w"] as SpinBox).value = float(c["w"])
	(_comp_fields["h"] as SpinBox).value = float(c["h"])
	(_comp_fields["fps"] as SpinBox).value = float(c["fps"])
	(_comp_fields["dur"] as SpinBox).value = float(c["dur"])
	(_comp_fields["bg"] as ColorPickerButton).color = c["bg"]


func _comp_dialog_ok() -> void:
	push_undo("")
	var nm := (_comp_fields["name"] as LineEdit).text.strip_edges()
	var w := int((_comp_fields["w"] as SpinBox).value)
	var h := int((_comp_fields["h"] as SpinBox).value)
	var f := float((_comp_fields["fps"] as SpinBox).value)
	var d := float((_comp_fields["dur"] as SpinBox).value)
	var bg: Color = (_comp_fields["bg"] as ColorPickerButton).color
	if nm == "":
		nm = "Comp"
	if _comp_dialog_target == 0:
		var id: int = doc.add_comp(nm, w, h, f, d, bg)
		project_changed.emit()
		open_comp(id)
	else:
		var c: Dictionary = doc.item(_comp_dialog_target)
		var old_dur := float(c["dur"])
		c["name"] = nm
		c["w"] = w
		c["h"] = h
		c["fps"] = f
		c["dur"] = d
		c["bg"] = bg
		if float(c["work_out"]) >= old_dur or float(c["work_out"]) > d:
			c["work_out"] = d
		project_changed.emit()
		comp_changed.emit()
		layer_changed("structure")
		_update_bottom_titles()


func ask_text(title: String, initial: String, cb: Callable) -> void:
	_text_dialog.title = title
	_text_edit.text = initial
	_text_cb = cb
	_text_dialog.popup_centered()
	_text_edit.grab_focus()
	_text_edit.select_all()


func alert(text: String) -> void:
	_msg.dialog_text = text
	_msg.popup_centered()


# --- files -----------------------------------------------------------------------------------------------------------------------------------------------

func import_dialog() -> void:
	_dialog_mode = "import"
	_file_dialog.clear_filters()
	_file_dialog.access = FileDialog.ACCESS_RESOURCES
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga, *.wav, *.ogg, *.mp3", "Footage")
	_file_dialog.popup_centered_ratio(0.6)


func _pick_project(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	_file_dialog.access = FileDialog.ACCESS_RESOURCES
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if mode == "open" else FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.add_filter("*.effectcraft", "EffectCraft project")
	if mode == "save_as":
		_file_dialog.current_path = doc.path if doc.path != "" else DEFAULT_PATH
	_file_dialog.popup_centered_ratio(0.6)


func pick_folder(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_picked(path: String) -> void:
	match _dialog_mode:
		"import":
			push_undo("")
			var id: int = doc.add_footage(path)
			project_changed.emit()
			project_panel.select_id(id)
			status("Imported %s" % path.get_file())
		"open":
			_open_project(path)
		"save_as":
			var p := path if path.ends_with(".effectcraft") else path + ".effectcraft"
			_save_project(p)
		"save_frame":
			_save_frame(path if path.ends_with(".png") else path + ".png")


func _on_dir_picked(dir: String) -> void:
	if _dialog_mode == "queue_dir":
		queue_panel.set_output_dir(dir)


func _open_project(path: String) -> void:
	var fresh := Doc.new()
	var err: String = fresh.load_from(path)
	if err == "legacy":
		alert("This is an old EffectCraft file (shader animation).\n\nShader animation is now part of FexCraft (Zetra Green tab): build the shader there and keyframe its parameters on the timeline. Old shader-animation files are not opened any more.")
		return
	if err != "":
		alert(err)
		return
	doc.from_dict(fresh.to_dict())
	doc.path = path
	_undo.clear()
	_redo.clear()
	open_comps = []
	_remember_project()
	project_changed.emit()
	_open_comp_internal(_first_comp())
	status("Opened %s" % path)


func _save_project(path: String) -> void:
	if not doc.save_to(path):
		alert("Could not save %s" % path)
		return
	_remember_project()
	if path.begins_with("res://") and Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	status("Saved %s" % path)


func _remember_project() -> void:
	var cf := ConfigFile.new()
	cf.set_value("effectcraft", "last", doc.path)
	cf.save("user://zetra_effectcraft.cfg")


func _load_last_project() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://zetra_effectcraft.cfg") != OK:
		return
	var p := String(cf.get_value("effectcraft", "last", ""))
	if p == "" or not FileAccess.file_exists(p):
		return
	var fresh := Doc.new()
	if fresh.load_from(p) == "":
		doc.from_dict(fresh.to_dict())
		doc.path = p


func _save_frame(path: String) -> void:
	var tex := view_texture()
	if tex == null:
		return
	var img := tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.save_png(path)
	status("Saved frame to %s" % path)


# --- render queue ------------------------------------------------------------------------------------------------------------------------------------------------

func ffmpeg_available() -> bool:
	if _ffmpeg < 0:
		var out: Array = []
		_ffmpeg = 1 if OS.execute("ffmpeg", ["-version"], out) == 0 else 0
	return _ffmpeg == 1


func add_to_queue() -> void:
	var c := comp()
	if c.is_empty():
		return
	var dir: String = doc.path.get_base_dir() if doc.path != "" else "res://effectcraft"
	queue.append({"comp": comp_id, "dir": dir + "/render", "format": "png", "range": 0, "scale": 1.0, "transparent": false, "status": "Queued", "progress": 0.0})
	queue_panel.rebuild()
	_show_bottom(1)
	status("Added %s to the Render Queue." % String(c["name"]))


func cancel_render() -> void:
	_cancel_render = true


func run_queue() -> void:
	if _rendering:
		return
	_rendering = true
	_cancel_render = false
	if playing:
		toggle_play()
	for item in queue:
		if _cancel_render:
			break
		if String(item["status"]) == "Done":
			continue
		await _render_item(item)
	_rendering = false
	_cancel_render = false
	queue_panel.rebuild()
	mark_dirty()


func _render_item(item: Dictionary) -> void:
	var c: Dictionary = doc.item(int(item["comp"]))
	if c.is_empty():
		item["status"] = "Composition is gone"
		return
	var fmt := String(item["format"])
	var dir := String(item["dir"])
	var movie := fmt != "png"
	var frames_dir := dir if not movie else "user://ec_render_tmp"
	DirAccess.make_dir_recursive_absolute(frames_dir)
	if movie:
		for f in DirAccess.get_files_at(frames_dir):
			DirAccess.remove_absolute(frames_dir.path_join(f))
	var f0 := 0
	var f1 := int(round(float(c["dur"]) * float(c["fps"])))
	if int(item["range"]) == 1:
		f0 = Doc.frame_of(float(c["work_in"]), float(c["fps"]))
		f1 = Doc.frame_of(float(c["work_out"]), float(c["fps"]))
	var transparent := bool(item["transparent"])
	var sc := float(item["scale"])
	var rv := Render.CompView.new()
	add_child(rv)
	rv.configure(doc, int(item["comp"]), sc, transparent, [int(item["comp"])])
	var out_vp: SubViewport = null
	var blit: Render.Blit = null
	if transparent:
		out_vp = SubViewport.new()
		out_vp.transparent_bg = true
		out_vp.disable_3d = true
		out_vp.size = Vector2i(int(float(c["w"]) * sc), int(float(c["h"]) * sc))
		out_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		blit = Render.Blit.new()
		blit.area = Vector2(out_vp.size)
		blit.tex = rv.get_texture()
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nrender_mode blend_disabled;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(c.a > 0.0001 ? c.rgb / c.a : vec3(0.0), c.a); }\n"
		m.shader = sh
		blit.material = m
		out_vp.add_child(blit)
		out_vp.add_child(rv)
		add_child(out_vp)
	var total := maxi(1, f1 - f0)
	var base := String(c["name"]).validate_filename()
	var failed := 0
	item["status"] = "Rendering"
	for f in range(f0, f1):
		if _cancel_render:
			item["status"] = "Stopped"
			break
		rv.update_frame(float(f) / float(c["fps"]))
		rv.request_render()
		if out_vp != null:
			out_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = (out_vp.get_texture() if out_vp != null else rv.get_texture()).get_image()
		img.convert(Image.FORMAT_RGBA8)
		var fname := "%s/%s_%05d.png" % [frames_dir, base, f - f0 + 1] if not movie else "%s/frame_%05d.png" % [frames_dir, f - f0 + 1]
		if img.save_png(fname) != OK:
			failed += 1
		item["progress"] = float(f - f0 + 1) / float(total)
		queue_panel.update_progress()
	if out_vp != null:
		out_vp.queue_free()
	else:
		rv.queue_free()
	if String(item["status"]) == "Rendering":
		if movie:
			item["status"] = "Encoding"
			queue_panel.update_progress()
			await get_tree().process_frame
			var ok := _encode(item, c, frames_dir)
			item["status"] = "Done" if ok else "ffmpeg failed"
		else:
			item["status"] = "Done" if failed == 0 else "Done (%d frames failed)" % failed
		item["progress"] = 1.0
	if dir.begins_with("res://") and Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	queue_panel.update_progress()


func _encode(item: Dictionary, c: Dictionary, frames_dir: String) -> bool:
	var out_dir := String(item["dir"])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var src := ProjectSettings.globalize_path(frames_dir).path_join("frame_%05d.png")
	var base := String(c["name"]).validate_filename()
	var ext := "mp4" if String(item["format"]) == "mp4" else "gif"
	var dst := ProjectSettings.globalize_path(out_dir).path_join("%s.%s" % [base, ext])
	var args: Array = ["-y", "-framerate", str(float(c["fps"])), "-i", src]
	if ext == "mp4":
		args.append_array(["-c:v", "libx264", "-pix_fmt", "yuv420p", "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", dst])
	else:
		args.append_array(["-vf", "fps=%d,scale=640:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse" % mini(30, int(float(c["fps"]))), dst])
	var out: Array = []
	return OS.execute("ffmpeg", args, out, true) == 0


# --- menu actions ----------------------------------------------------------------------------------------------------------------------------------------------

func _do(action: String) -> void:
	if action.begins_with("fx:"):
		for l in _selected_layers():
			add_effect(int(l["id"]), action.substr(3))
		if sel.is_empty():
			status("Select a layer first.")
		return
	match action:
		"new_project":
			_new_project()
		"open_project":
			_pick_project("open")
		"save":
			if doc.path != "":
				_save_project(doc.path)
			else:
				_pick_project("save_as")
		"save_as":
			_pick_project("save_as")
		"import":
			import_dialog()
		"save_frame":
			_dialog_mode = "save_frame"
			_file_dialog.clear_filters()
			_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.png", "PNG image")
			_file_dialog.popup_centered_ratio(0.6)
		"add_queue":
			add_to_queue()
		"undo":
			undo()
		"redo":
			redo()
		"copy":
			copy_layers()
		"paste":
			paste_layers()
		"duplicate":
			duplicate_layers()
		"delete":
			if not timeline.delete_selected_keys():
				delete_layers()
		"select_all":
			select_layers((comp().get("layers", []) as Array).map(func(l) -> int: return int(l["id"])))
		"deselect":
			select_layers([])
		"rename":
			timeline.start_rename_selected()
		"new_comp":
			new_comp_dialog()
		"comp_settings":
			comp_settings_dialog()
		"ram_preview":
			ram_preview()
		"clear_cache":
			clear_cache()
		"work_in":
			var c := comp()
			push_undo("")
			c["work_in"] = minf(time, float(c["work_out"]) - 1.0 / fps())
			layer_changed("time")
		"work_out":
			var c2 := comp()
			push_undo("")
			c2["work_out"] = maxf(time + 1.0 / fps(), float(c2["work_in"]) + 1.0 / fps())
			layer_changed("time")
		"trim_comp":
			var c3 := comp()
			push_undo("")
			var wi := float(c3["work_in"])
			var wo := float(c3["work_out"])
			for l in c3["layers"]:
				l["start"] = float(l["start"]) - wi
				l["in"] = maxf(0.0, float(l["in"]) - wi)
				l["out"] = minf(wo - wi, float(l["out"]) - wi)
				for pth in doc.all_paths(l):
					var p := Doc.resolve(l, String(pth))
					for k in p.get("k", []):
						k["t"] = float(k["t"]) - wi
			c3["dur"] = wo - wi
			c3["work_in"] = 0.0
			c3["work_out"] = wo - wi
			time = 0.0
			layer_changed("structure")
			comp_changed.emit()
		"new_text":
			set_tool("text")
			var nl := add_layer("text", {"text": "Text"})
			if not nl.is_empty():
				viewer.canvas.edit_text(int(nl["id"]))
		"new_solid":
			var cs := comp()
			add_layer("solid", {"color": Color.from_hsv(randf(), 0.55, 0.85), "w": cs["w"], "h": cs["h"]})
		"new_null":
			add_layer("null")
		"new_shape":
			add_layer("shape", {"kind": shape_kind})
		"split":
			split_layers()
		"precompose":
			precompose()
		"front":
			send_to_edge(true)
		"back":
			send_to_edge(false)
		"forward":
			step_order(-1)
		"backward":
			step_order(1)
		"move_in":
			set_layer_time("in", false)
		"move_out":
			set_layer_time("out", false)
		"trim_in":
			set_layer_time("in", true)
		"trim_out":
			set_layer_time("out", true)
		"solo":
			for l in _selected_layers():
				set_layer_value(int(l["id"]), "solo", not bool(l["solo"]))
		"lock":
			for l in _selected_layers():
				set_layer_value(int(l["id"]), "locked", not bool(l["locked"]))
		"fx_clear":
			push_undo("")
			for l in _selected_layers():
				l["effects"] = []
			layer_changed("structure")
		"add_key":
			add_key_now()
		"key_hold":
			key_interp("hold")
		"key_lin":
			key_interp("lin")
		"key_ease":
			key_interp("ease")
		"key_ein":
			key_interp("ein")
		"key_eout":
			key_interp("eout")
		"reveal_anim":
			reveal([], true)
		"reveal_p":
			reveal(["position"])
		"reveal_s":
			reveal(["scale"])
		"reveal_r":
			reveal(["rotation"])
		"reveal_t":
			reveal(["opacity"])
		"reveal_a":
			reveal(["anchor"])
		"reveal_all":
			reveal([])
		"zoom_in":
			viewer.canvas.set_zoom(viewer.canvas.zoom * 1.5, viewer.canvas.size * 0.5)
		"zoom_out":
			viewer.canvas.set_zoom(viewer.canvas.zoom / 1.5, viewer.canvas.size * 0.5)
		"zoom_fit":
			viewer.canvas.fit()
		"zoom_100":
			viewer.canvas.set_zoom(1.0, viewer.canvas.size * 0.5)
		"toggle_snap":
			_snap_chk.button_pressed = not _snap_chk.button_pressed
		"grid":
			viewer._grid_btn.on = not viewer._grid_btn.on
			viewer.canvas.show_grid = viewer._grid_btn.on
			viewer.canvas.queue_all()
		"safe":
			viewer._safe_btn.on = not viewer._safe_btn.on
			viewer.canvas.show_safe = viewer._safe_btn.on
			viewer.canvas.queue_all()
		"checker":
			viewer._checker_btn.on = not viewer._checker_btn.on
			viewer.canvas.show_checker = viewer._checker_btn.on
			viewer.canvas.queue_all()
		"ws_default":
			_apply_workspace("default")
		"ws_animation":
			_apply_workspace("animation")
		"ws_standard":
			_apply_workspace("standard")
		"ws_small":
			_apply_workspace("small")
		"win_project":
			(_panels["project"] as Control).visible = not (_panels["project"] as Control).visible
		"win_right":
			_rsplit.visible = not _rsplit.visible
		"win_timeline":
			(_panels["timeline"] as Control).visible = not (_panels["timeline"] as Control).visible
		"help_keys":
			alert("V select, H hand (Space pans), Z zoom, W rotate, Y pan behind (anchor), Q shape, G pen, Ctrl+T text\n\nSpace play / pause. Home / End, Page Up / Page Down (frame), Ctrl+arrows (10 frames)\nJ / K previous / next keyframe. B / N work area start / end\n[ ] move layer in / out to the time, Alt+[ Alt+] trim\nP S R T A show Position / Scale / Rotation / Opacity / Anchor of the selected layer, U shows animated properties\nF9 Easy Ease, Shift+F9 ease in, Ctrl+Shift+F9 ease out\nCtrl+D duplicate, Ctrl+Shift+D split, Ctrl+Shift+C pre-compose, Del delete, Ctrl+Z / Ctrl+Shift+Z undo / redo, Ctrl+S save\n, and . zoom the viewer, wheel zooms, middle mouse pans")
		"help_about":
			alert("EffectCraft (Zetra Blue)\nMotion graphics and compositing, written from scratch in GDScript.\nShader effects and shader animation: see the FexCraft tab.")


func _new_project() -> void:
	push_undo("")
	var fresh := Doc.new()
	var id: int = fresh.add_comp("Comp 1", 1920, 1080, 30.0, 10.0, Color("#05081a"))
	doc.from_dict(fresh.to_dict())
	doc.path = ""
	open_comps = []
	clear_cache()
	project_changed.emit()
	_open_comp_internal(id)


# --- keyboard -----------------------------------------------------------------------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if viewer != null and k.keycode == KEY_SPACE and not k.echo:
		viewer.canvas.set_space(k.pressed and tool != "text")
	if not k.pressed or k.echo:
		return
	var ctrl := k.ctrl_pressed or k.meta_pressed
	var handled := true
	if ctrl:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				_do("save_as" if k.shift_pressed else "save")
			KEY_O:
				_do("open_project")
			KEY_I:
				_do("import")
			KEY_D:
				_do("split" if k.shift_pressed else "duplicate")
			KEY_C:
				_do("precompose" if k.shift_pressed else "copy")
			KEY_V:
				_do("paste")
			KEY_A:
				_do("select_all")
			KEY_N:
				_do("new_comp")
			KEY_K:
				_do("comp_settings")
			KEY_M:
				_do("add_queue")
			KEY_T:
				set_tool("text")
			KEY_0:
				ram_preview()
			KEY_F9:
				key_interp("eout")
			KEY_LEFT:
				step_frames(-10)
			KEY_RIGHT:
				step_frames(10)
			KEY_BRACKETRIGHT:
				_do("front" if k.shift_pressed else "forward")
			KEY_BRACKETLEFT:
				_do("back" if k.shift_pressed else "backward")
			_:
				handled = false
	else:
		match k.keycode:
			KEY_SPACE:
				toggle_play()
			KEY_HOME:
				go_first()
			KEY_END:
				go_last()
			KEY_PAGEUP, KEY_LEFT:
				step_frames(-1)
			KEY_PAGEDOWN, KEY_RIGHT:
				step_frames(1)
			KEY_DELETE, KEY_BACKSPACE:
				_do("delete")
			KEY_ENTER, KEY_KP_ENTER:
				if viewer.canvas._pen_pts.size() >= 2:
					viewer.canvas.finish_pen(false)
				else:
					_do("rename")
			KEY_ESCAPE:
				viewer.canvas.cancel_pen()
				select_layers([])
			KEY_V:
				set_tool("select")
			KEY_H:
				set_tool("hand")
			KEY_Z:
				set_tool("zoom")
			KEY_W:
				set_tool("rotate")
			KEY_Y:
				set_tool("anchor")
			KEY_Q:
				set_tool("shape")
			KEY_G:
				set_tool("pen")
			KEY_B:
				_do("work_in")
			KEY_N:
				_do("work_out")
			KEY_BRACKETLEFT:
				_do("trim_in" if k.alt_pressed else "move_in")
			KEY_BRACKETRIGHT:
				_do("trim_out" if k.alt_pressed else "move_out")
			KEY_F9:
				key_interp("ein" if k.shift_pressed else "ease")
			KEY_P:
				_do("reveal_p")
			KEY_S:
				_do("reveal_s")
			KEY_R:
				_do("reveal_r")
			KEY_T:
				_do("reveal_t")
			KEY_A:
				_do("reveal_a")
			KEY_U:
				_do("reveal_anim")
			KEY_J:
				_jump_key(-1)
			KEY_K:
				_jump_key(1)
			KEY_PERIOD:
				_do("zoom_in")
			KEY_COMMA:
				_do("zoom_out")
			KEY_EQUAL, KEY_PLUS:
				timeline.set_pps(timeline.pps * 1.4)
			KEY_MINUS:
				timeline.set_pps(timeline.pps / 1.4)
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _jump_key(dir: int) -> void:
	var best := -1.0
	for l in _selected_layers():
		for pth in doc.all_paths(l):
			var p := Doc.resolve(l, String(pth))
			for kf in p.get("k", []):
				var t := float(kf["t"])
				if dir > 0 and t > time + 0.5 / fps() and (best < 0.0 or t < best):
					best = t
				elif dir < 0 and t < time - 0.5 / fps() and (best < 0.0 or t > best):
					best = t
	if best >= 0.0:
		set_time(best)
