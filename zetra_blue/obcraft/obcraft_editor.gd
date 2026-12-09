@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## ObCraft (Zetra Red > StreamingCraft): an OBS-style scene designer.
##
## Works the way OBS Studio does: a scene is a stack of sources (image, text, colour, video, audio input,
## audio output, or another scene), each with a position, size, visibility and volume. Scenes can hold other
## scenes. The canvas size, frame rate and output plan (record or stream, encoder, bitrate, container,
## service) are kept with the scenes.
##
## The top-bar Build button writes:
##   res://obcraft/obcraft.json              the scenes and the output plan (what ObCraft reopens)
##   res://obcraft/obs_scene_collection.json a scene collection you can import in OBS Studio
##                                           (OBS: Scene Collection > Import). Experimental.

const OUT := "res://obcraft"
const DATA_PATH := "res://obcraft/obcraft.json"
const OBS_PATH := "res://obcraft/obs_scene_collection.json"
const TYPES := ["image", "text", "color", "video", "audio_input", "audio_output", "scene"]
const TYPE_NAMES := ["Image", "Text", "Colour", "Video", "Audio input", "Audio output", "Scene"]
const TYPE_COLORS := {
	"image": Color("5aa9ff"), "text": Color("ffd479"), "color": Color("888888"), "video": Color("b07cff"),
	"audio_input": Color("43c463"), "audio_output": Color("43c4a8"), "scene": Color("ff8c5a"),
}
const ENCODERS := ["x264", "NVENC", "QuickSync", "AMF", "Apple VT"]
const CONTAINERS := ["mkv", "mp4", "mov", "flv"]
const MODES := ["Record", "Stream", "Record and stream", "None"]

var _data: Dictionary = {}
var _scene_i := 0
var _item_i := -1
var _dirty := false
var _busy := false

var _status: Label
var _scene_list: ItemList
var _item_tree: Tree
var _scene_name: LineEdit
var _canvas: Canvas
var _mixer: HBoxContainer
var _log: TextEdit
var _f_name: LineEdit
var _f_value: LineEdit
var _f_x: SpinBox
var _f_y: SpinBox
var _f_w: SpinBox
var _f_h: SpinBox
var _f_visible: CheckBox
var _f_volume: HSlider
var _o: Dictionary = {}   # output controls
var _building := false
var _studio := false
var _program_i := 0
var _name_mode := "add"
var _docks: Dictionary = {}
var _checks: Dictionary = {}   # menu command -> [popup, index] for the tick marks
var _hint: Label
var _prev_head: Label
var _trans_col: VBoxContainer
var _prog_box: VBoxContainer
var _prog_canvas: Canvas
var _lbl_zoom: Label
var _lbl_sel: Label
var _lbl_info: Label
var _status_bar: HBoxContainer
var _trans_type: OptionButton
var _trans_dur: SpinBox
var _btn_stream: Button
var _btn_record: Button
var _btn_vcam: Button
var _btn_studio: Button
var _name_dialog: ConfirmationDialog
var _settings: AcceptDialog
var _props: AcceptDialog
var _problems: AcceptDialog
var _about: AcceptDialog
var _add_menu: PopupMenu
var _ctx_menu: PopupMenu


func _get_id() -> String:
	return "obcraft"


func _get_title() -> String:
	return "ObCraft"


func _get_icon_name() -> String:
	return "Camera3D"


# --- data -------------------------------------------------------------------------------------------

func _default_data() -> Dictionary:
	return {
		"version": 1,
		"canvas": {"width": 1920, "height": 1080, "fps": 60},
		"output": {"mode": "Record", "encoder": "x264", "bitrate": 6000, "container": "mkv", "service": "", "server": "", "record_path": "", "virtual_camera": false},
		"transition": {"type": "Fade", "duration": 300},
		"scenes": [{"name": "Scene", "items": [
			{"name": "Background", "type": "color", "x": 0, "y": 0, "w": 1920, "h": 1080, "visible": true, "volume": 1.0, "value": "#141824"},
			{"name": "Title", "type": "text", "x": 80, "y": 60, "w": 800, "h": 120, "visible": true, "volume": 1.0, "value": "Aoi's stream"},
			{"name": "Mic", "type": "audio_input", "x": 0, "y": 0, "w": 0, "h": 0, "visible": true, "volume": 1.0, "value": "default"},
		]}],
	}


func _load_data() -> void:
	_data = _default_data()
	if not FileAccess.file_exists(DATA_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary and (parsed as Dictionary).get("scenes") is Array and not ((parsed as Dictionary)["scenes"] as Array).is_empty():
		_data = parsed
		var d := _default_data()
		for k in ["canvas", "output", "transition"]:
			if not _data.has(k) or not (_data[k] is Dictionary):
				_data[k] = d[k]


func _write_data() -> bool:
	_read_output()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(DATA_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % DATA_PATH)
		return false
	f.store_string(JSON.stringify(_data, "\t"))
	f.close()
	_dirty = false
	return true


func _save_changes() -> void:
	if _dirty and _canvas != null:
		_write_data()


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _scenes() -> Array:
	return _data["scenes"]


func _scene() -> Dictionary:
	return _scenes()[clampi(_scene_i, 0, _scenes().size() - 1)]


func _items() -> Array:
	return _scene()["items"]


func _item() -> Dictionary:
	var items := _items()
	if _item_i < 0 or _item_i >= items.size():
		return {}
	return items[_item_i]


func _touch() -> void:
	_dirty = true
	if _canvas != null:
		_canvas.queue_redraw()


# --- UI ---------------------------------------------------------------------------------------------
# The window is laid out like OBS Studio: a menu bar, then docks (Scenes and Sources on the left, the
# preview in the middle, Audio Mixer / Scene Transitions / Controls along the bottom) and a status bar.

const PANEL_BG := Color(0.15, 0.16, 0.19)
const HEAD_BG := Color(0.21, 0.22, 0.27)
const EDGE := Color(0.32, 0.33, 0.40)
const TRANSITIONS := ["Fade", "Cut", "Swipe", "Slide", "Fade to Color", "Luma Wipe"]
const TRANSITION_IDS := {"Fade": "fade_transition", "Cut": "cut_transition", "Swipe": "swipe_transition", "Slide": "slide_transition",
		"Fade to Color": "fade_to_color_transition", "Luma Wipe": "wipe_transition"}


func _spin(min_v: float, max_v: float, cb: Callable, step: float = 1.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.allow_greater = true
	s.value_changed.connect(cb)
	return s


func _label_row(parent: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 90
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)


func _icon(icon_name: String) -> Texture2D:
	if Engine.is_editor_hint():
		var th := EditorInterface.get_editor_theme()
		if th != null and th.has_icon(icon_name, "EditorIcons"):
			return th.get_icon(icon_name, "EditorIcons")
	return null


## A small flat button for a dock toolbar (editor icon when there is one, else the fallback text).
func _tool_btn(parent: Control, icon_name: String, fallback: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = tip
	var ic := _icon(icon_name)
	if ic != null:
		b.icon = ic
	else:
		b.text = fallback
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 15)
	return l


## A bordered panel with a title bar, like an OBS dock.
func _dock(title: String, body: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = EDGE
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var head := PanelContainer.new()
	var hs := StyleBoxFlat.new()
	hs.bg_color = HEAD_BG
	hs.content_margin_left = 8
	hs.content_margin_right = 8
	hs.content_margin_top = 3
	hs.content_margin_bottom = 3
	head.add_theme_stylebox_override("panel", hs)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 13)
	head.add_child(l)
	v.add_child(head)
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 4)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(body)
	v.add_child(m)
	_docks[title] = p
	return p


func _popup_under(menu: PopupMenu, anchor: Control) -> void:
	menu.popup(Rect2i(Vector2i(anchor.get_screen_position()) + Vector2i(0, int(anchor.size.y)), Vector2i(0, 0)))


func _register() -> void:
	_load_data()
	_build_dialogs()

	var menu_row := HBoxContainer.new()
	add_child(menu_row)
	_build_menus(menu_row)

	# Scenes dock (left, top)
	var scenes_body := VBoxContainer.new()
	_scene_list = ItemList.new()
	_scene_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene_list.item_selected.connect(_on_scene_selected)
	_scene_list.item_activated.connect(func(_i): _ask_scene_name(true))
	scenes_body.add_child(_scene_list)
	var scene_tb := HBoxContainer.new()
	scenes_body.add_child(scene_tb)
	_tool_btn(scene_tb, "Add", "+", "Add a scene", func(): _ask_scene_name(false))
	_tool_btn(scene_tb, "Remove", "-", "Remove the selected scene", _delete_scene)
	_tool_btn(scene_tb, "Edit", "Rename", "Rename the selected scene", func(): _ask_scene_name(true))
	_tool_btn(scene_tb, "MoveUp", "Up", "Move the scene up", func(): _move_scene(-1))
	_tool_btn(scene_tb, "MoveDown", "Down", "Move the scene down", func(): _move_scene(1))

	# Sources dock (left, bottom)
	var src_body := VBoxContainer.new()
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.custom_minimum_size.y = 90
	src_body.add_child(stack)
	_item_tree = Tree.new()
	_item_tree.hide_root = true
	_item_tree.columns = 2
	_item_tree.set_column_expand(1, false)
	_item_tree.set_column_custom_minimum_width(1, 36)
	_item_tree.select_mode = Tree.SELECT_SINGLE
	_item_tree.item_selected.connect(_on_tree_selected)
	_item_tree.item_edited.connect(_on_tree_edited)
	_item_tree.item_activated.connect(_open_props)
	_item_tree.item_mouse_selected.connect(func(_p: Vector2, b: int): if b == MOUSE_BUTTON_RIGHT: _ctx_menu.popup(Rect2i(Vector2i(DisplayServer.mouse_get_position()), Vector2i.ZERO)))
	_item_tree.empty_clicked.connect(func(_p: Vector2, b: int): if b == MOUSE_BUTTON_RIGHT: _add_menu.popup(Rect2i(Vector2i(DisplayServer.mouse_get_position()), Vector2i.ZERO)))
	stack.add_child(_item_tree)
	_item_tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint = Label.new()
	_hint.text = "You don't have any sources.\nClick the + button below,\nor right click here to add one."
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.modulate = Color(1, 1, 1, 0.65)
	stack.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var src_tb := HBoxContainer.new()
	src_body.add_child(src_tb)
	var add_btn := _tool_btn(src_tb, "Add", "+", "Add a source", func(): _popup_under(_add_menu, src_tb))
	_tool_btn(src_tb, "Remove", "-", "Remove the selected source", _delete_item)
	_tool_btn(src_tb, "Tools", "Props", "Properties of the selected source", _open_props)
	_tool_btn(src_tb, "MoveUp", "Up", "Move the source up (the top of the list is drawn on top)", _move_up)
	_tool_btn(src_tb, "MoveDown", "Down", "Move the source down", _move_down)
	add_btn.name = "AddSource"

	var left := VSplitContainer.new()
	left.custom_minimum_size.x = 230
	var scenes_dock := _dock("Scenes", scenes_body)
	scenes_dock.custom_minimum_size.y = 130
	left.add_child(scenes_dock)
	left.add_child(_dock("Sources", src_body))

	# Preview (middle, top)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var views := HBoxContainer.new()
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(views)
	var prev_box := VBoxContainer.new()
	prev_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	views.add_child(prev_box)
	_prev_head = _title("Preview")
	_prev_head.hide()
	prev_box.add_child(_prev_head)
	_canvas = Canvas.new()
	_canvas.ed = self
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(300, 180)
	_canvas.clip_contents = true
	_canvas.resized.connect(_update_zoom_label)
	prev_box.add_child(_canvas)
	_trans_col = VBoxContainer.new()
	_trans_col.alignment = BoxContainer.ALIGNMENT_CENTER
	var go := Button.new()
	go.text = "Transition"
	go.tooltip_text = "Send the preview scene to the program"
	go.pressed.connect(_do_transition)
	_trans_col.add_child(go)
	_trans_col.hide()
	views.add_child(_trans_col)
	_prog_box = VBoxContainer.new()
	_prog_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ph := _title("Program")
	_prog_box.add_child(ph)
	_prog_canvas = Canvas.new()
	_prog_canvas.ed = self
	_prog_canvas.program = true
	_prog_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prog_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prog_canvas.custom_minimum_size = Vector2(300, 180)
	_prog_canvas.clip_contents = true
	_prog_box.add_child(_prog_canvas)
	_prog_box.hide()
	views.add_child(_prog_box)
	var zoom_bar := HBoxContainer.new()
	mid.add_child(zoom_bar)
	_tool_btn(zoom_bar, "ZoomLess", "-", "Zoom out", func(): _zoom(0.8))
	_lbl_zoom = Label.new()
	_lbl_zoom.custom_minimum_size.x = 46
	_lbl_zoom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_bar.add_child(_lbl_zoom)
	_tool_btn(zoom_bar, "ZoomMore", "+", "Zoom in", func(): _zoom(1.25))
	var fit := Button.new()
	fit.text = "Scale to Window"
	fit.flat = true
	fit.pressed.connect(func(): _canvas.zoom = 1.0; _canvas.queue_redraw(); _update_zoom_label())
	zoom_bar.add_child(fit)
	var sel_bar := HBoxContainer.new()
	mid.add_child(sel_bar)
	_lbl_sel = Label.new()
	_lbl_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sel_bar.add_child(_lbl_sel)
	var pb := Button.new()
	pb.text = "Properties"
	pb.icon = _icon("Tools")
	pb.pressed.connect(_open_props)
	sel_bar.add_child(pb)
	var mid_panel := PanelContainer.new()
	var mps := StyleBoxFlat.new()
	mps.bg_color = Color(0.12, 0.13, 0.16)
	mps.set_content_margin_all(4)
	mid_panel.add_theme_stylebox_override("panel", mps)
	mid_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_panel.add_child(mid)

	# Audio Mixer, Scene Transitions, Controls (bottom)
	var mixer_sc := ScrollContainer.new()
	mixer_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mixer = HBoxContainer.new()
	_mixer.add_theme_constant_override("separation", 8)
	mixer_sc.add_child(_mixer)
	var mixer_dock := _dock("Audio Mixer", mixer_sc)
	mixer_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mixer_dock.custom_minimum_size.x = 260

	var tr_body := VBoxContainer.new()
	_trans_type = OptionButton.new()
	for n in TRANSITIONS:
		_trans_type.add_item(n)
	_trans_type.item_selected.connect(func(_i): _read_transition())
	tr_body.add_child(_trans_type)
	_trans_dur = _spin(50, 20000, func(_v): _read_transition(), 50.0)
	_trans_dur.suffix = "ms"
	_label_row(tr_body, "Duration", _trans_dur)
	var trans_dock := _dock("Scene Transitions", tr_body)
	trans_dock.custom_minimum_size.x = 210

	var ctl := VBoxContainer.new()
	_btn_stream = _ctl_button(ctl, "Start Streaming", true, "Add or remove streaming in the output plan. ObCraft does not stream by itself.")
	_btn_stream.toggled.connect(func(_on: bool): _plan_changed())
	_btn_record = _ctl_button(ctl, "Start Recording", true, "Add or remove recording in the output plan. ObCraft does not record by itself.")
	_btn_record.toggled.connect(func(_on: bool): _plan_changed())
	var vrow := HBoxContainer.new()
	ctl.add_child(vrow)
	_btn_vcam = _ctl_button(vrow, "Start Virtual Camera", true, "Mark the virtual camera as part of the plan.")
	_btn_vcam.toggled.connect(func(on: bool): (_data["output"] as Dictionary)["virtual_camera"] = on; _dirty = true; _sync_controls())
	_tool_btn(vrow, "Tools", "...", "Output settings", _open_settings)
	_btn_studio = _ctl_button(ctl, "Studio Mode", true, "Edit the preview while the program stays on another scene.")
	_btn_studio.toggled.connect(func(on: bool): _set_studio(on))
	var set_b := _ctl_button(ctl, "Settings", false, "Canvas size, frame rate and output plan")
	set_b.pressed.connect(_open_settings)
	var ctl_dock := _dock("Controls", ctl)
	ctl_dock.custom_minimum_size.x = 220

	var bottom_right := HSplitContainer.new()
	bottom_right.add_child(trans_dock)
	bottom_right.add_child(ctl_dock)
	var bottom := HSplitContainer.new()
	bottom.custom_minimum_size.y = 190
	bottom.add_child(mixer_dock)
	bottom.add_child(bottom_right)

	var right := VSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(mid_panel)
	right.add_child(bottom)

	var main := HSplitContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(left)
	main.add_child(right)
	add_child(main)

	# Status bar
	_status_bar = HBoxContainer.new()
	add_child(_status_bar)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.modulate = Color(1, 1, 1, 0.8)
	_status_bar.add_child(_status)
	_lbl_info = Label.new()
	_lbl_info.modulate = Color(1, 1, 1, 0.8)
	_status_bar.add_child(_lbl_info)
	var tick := Timer.new()
	tick.wait_time = 0.5
	tick.autostart = true
	tick.timeout.connect(_update_info)
	add_child(tick)

	_load_transition()
	_refresh_all()
	_sync_controls()
	_update_zoom_label()
	_update_info()


func _ctl_button(parent: Control, text: String, toggle: bool, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.tooltip_text = tip
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b


# --- menus and dialogs ------------------------------------------------------------------------------

func _menu(row: HBoxContainer, title: String, items: Array) -> void:
	var mb := MenuButton.new()
	mb.text = title
	mb.flat = true
	mb.switch_on_hover = true
	var pm := mb.get_popup()
	for entry in items:
		if entry is String:
			pm.add_separator()
			continue
		var cmd := String(entry[1])
		var check: bool = entry.size() > 2 and bool(entry[2])
		if check:
			pm.add_check_item(String(entry[0]))
		else:
			pm.add_item(String(entry[0]))
		var idx := pm.item_count - 1
		pm.set_item_metadata(idx, cmd)
		if check:
			pm.set_item_checked(idx, entry.size() > 3 and bool(entry[3]))
			_checks[cmd] = [pm, idx]
	pm.index_pressed.connect(func(i: int): _do(String(pm.get_item_metadata(i))))
	row.add_child(mb)


func _build_menus(row: HBoxContainer) -> void:
	_menu(row, "File", [["Save", "save"], ["Check for problems", "check"], ["Build (obcraft.json and OBS collection)", "build"], "-", ["Settings", "settings"]])
	_menu(row, "Edit", [["Rename scene", "rename_scene"], ["Remove scene", "delete_scene"], "-", ["Source properties", "props"], ["Remove source", "remove_source"],
			["Move source up", "up"], ["Move source down", "down"]])
	_menu(row, "View", [["Studio Mode", "studio", true, false], ["Status bar", "statusbar", true, true], "-", ["Scale to window", "fit"]])
	var docks: Array = []
	for n in ["Scenes", "Sources", "Audio Mixer", "Scene Transitions", "Controls"]:
		docks.append([n, "dock:" + n, true, true])
	_menu(row, "Docks", docks)
	_menu(row, "Profile", [["Output settings", "settings"]])
	_menu(row, "Scene Collection", [["Build OBS scene collection", "build"]])
	_menu(row, "Tools", [["Check for problems", "check"]])
	_menu(row, "Help", [["About ObCraft", "about"]])


func _set_check(cmd: String, on: bool) -> void:
	if _checks.has(cmd):
		((_checks[cmd] as Array)[0] as PopupMenu).set_item_checked(int((_checks[cmd] as Array)[1]), on)


func _do(cmd: String) -> void:
	match cmd:
		"save": _save_pressed()
		"check": _show_problems()
		"build": _make_all()
		"settings": _open_settings()
		"rename_scene": _ask_scene_name(true)
		"delete_scene": _delete_scene()
		"props": _open_props()
		"remove_source": _delete_item()
		"up": _move_up()
		"down": _move_down()
		"studio": _set_studio(not _studio)
		"fit":
			_canvas.zoom = 1.0
			_canvas.queue_redraw()
			_update_zoom_label()
		"statusbar":
			_status_bar.visible = not _status_bar.visible
			_set_check("statusbar", _status_bar.visible)
		"about": _about.popup_centered(Vector2i(420, 200))
		_:
			if cmd.begins_with("dock:"):
				var d: Control = _docks[cmd.substr(5)]
				d.visible = not d.visible
				_set_check(cmd, d.visible)


func _build_dialogs() -> void:
	_name_dialog = ConfirmationDialog.new()
	_scene_name = LineEdit.new()
	_scene_name.custom_minimum_size.x = 260
	var nb := VBoxContainer.new()
	nb.add_child(_scene_name)
	_name_dialog.add_child(nb)
	_name_dialog.confirmed.connect(_on_name_confirmed)
	_scene_name.text_submitted.connect(func(_t: String): _name_dialog.hide(); _on_name_confirmed())
	add_child(_name_dialog)

	_settings = AcceptDialog.new()
	_settings.title = "Settings"
	_settings.ok_button_text = "Close"
	var sb := VBoxContainer.new()
	sb.custom_minimum_size = Vector2(420, 380)
	_build_output_tab(sb)
	_settings.add_child(sb)
	add_child(_settings)

	_props = AcceptDialog.new()
	_props.title = "Properties"
	_props.ok_button_text = "Close"
	var pv := VBoxContainer.new()
	pv.custom_minimum_size = Vector2(360, 0)
	_f_name = LineEdit.new()
	_f_name.text_changed.connect(func(_t): _apply_props())
	_label_row(pv, "Name", _f_name)
	_f_value = LineEdit.new()
	_f_value.text_changed.connect(func(_t): _apply_props())
	_label_row(pv, "Value", _f_value)
	_f_x = _spin(-10000, 10000, func(_v): _apply_props())
	_f_y = _spin(-10000, 10000, func(_v): _apply_props())
	_f_w = _spin(0, 10000, func(_v): _apply_props())
	_f_h = _spin(0, 10000, func(_v): _apply_props())
	_label_row(pv, "X", _f_x)
	_label_row(pv, "Y", _f_y)
	_label_row(pv, "Width", _f_w)
	_label_row(pv, "Height", _f_h)
	_f_visible = CheckBox.new()
	_f_visible.text = "Visible"
	_f_visible.toggled.connect(func(_b): _apply_props())
	pv.add_child(_f_visible)
	_f_volume = HSlider.new()
	_f_volume.min_value = 0.0
	_f_volume.max_value = 1.0
	_f_volume.step = 0.01
	_f_volume.value_changed.connect(func(_v): _apply_props())
	_label_row(pv, "Volume", _f_volume)
	_props.add_child(pv)
	add_child(_props)

	_problems = AcceptDialog.new()
	_problems.title = "Problems"
	_problems.ok_button_text = "Close"
	_log = TextEdit.new()
	_log.editable = false
	_log.custom_minimum_size = Vector2(520, 240)
	_problems.add_child(_log)
	add_child(_problems)

	_about = AcceptDialog.new()
	_about.title = "About ObCraft"
	var al := Label.new()
	al.text = "ObCraft designs OBS-style scenes. It does not record or stream by itself.\nBuild writes obcraft.json and an OBS scene collection you can import in OBS Studio (Scene Collection > Import)."
	al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	al.custom_minimum_size.x = 380
	_about.add_child(al)
	add_child(_about)

	_add_menu = PopupMenu.new()
	for i in TYPE_NAMES.size():
		_add_menu.add_item(TYPE_NAMES[i], i)
	_add_menu.id_pressed.connect(func(id: int): _add_item(id))
	add_child(_add_menu)

	_ctx_menu = PopupMenu.new()
	for spec in [["Properties", "props"], ["Remove", "remove_source"], ["Move up", "up"], ["Move down", "down"]]:
		_ctx_menu.add_item(spec[0])
		_ctx_menu.set_item_metadata(_ctx_menu.item_count - 1, spec[1])
	_ctx_menu.index_pressed.connect(func(i: int): _do(String(_ctx_menu.get_item_metadata(i))))
	add_child(_ctx_menu)


func _ask_scene_name(rename: bool) -> void:
	_name_mode = "rename" if rename else "add"
	_name_dialog.title = "Rename scene" if rename else "Add scene"
	_scene_name.text = String(_scene()["name"]) if rename else "Scene %d" % (_scenes().size() + 1)
	_name_dialog.popup_centered(Vector2i(320, 110))
	_scene_name.grab_focus()
	_scene_name.select_all()


func _on_name_confirmed() -> void:
	if _name_mode == "add":
		_add_scene()
	else:
		_rename_scene()


func _open_settings() -> void:
	_settings.popup_centered()


func _open_props() -> void:
	if _item_i < 0 or _item().is_empty():
		_say("Select a source first.")
		return
	_props.title = "Properties for '%s'" % String(_item()["name"])
	_props.popup_centered()


func _show_problems() -> void:
	_check()
	_problems.popup_centered()


func _build_output_tab(box: VBoxContainer) -> void:
	var out: Dictionary = _data["output"]
	var canvas: Dictionary = _data["canvas"]
	_building = true
	var w := _spin(160, 7680, func(_v): _on_output_changed())
	w.value = float(canvas.get("width", 1920))
	var h := _spin(90, 4320, func(_v): _on_output_changed())
	h.value = float(canvas.get("height", 1080))
	var fps := _spin(1, 240, func(_v): _on_output_changed())
	fps.value = float(canvas.get("fps", 60))
	var bitrate := _spin(100, 100000, func(_v): _on_output_changed())
	bitrate.value = float(out.get("bitrate", 6000))
	_o = {"width": w, "height": h, "fps": fps, "bitrate": bitrate}
	_label_row(box, "Canvas W", w)
	_label_row(box, "Canvas H", h)
	_label_row(box, "FPS", fps)
	for spec in [["mode", "Mode", MODES], ["encoder", "Encoder", ENCODERS], ["container", "Container", CONTAINERS]]:
		var ob := OptionButton.new()
		for v in spec[2]:
			ob.add_item(v)
		var at: int = (spec[2] as Array).find(String(out.get(spec[0], spec[2][0])))
		ob.select(maxi(at, 0))
		ob.item_selected.connect(func(_i): _on_output_changed())
		_o[spec[0]] = ob
		_label_row(box, spec[1], ob)
	_label_row(box, "Bitrate kbps", bitrate)
	for spec in [["service", "Service", "Twitch, YouTube, ..."], ["server", "Server URL", "rtmp://..."], ["record_path", "Record to", "folder for recordings"]]:
		var le := LineEdit.new()
		le.text = String(out.get(spec[0], ""))
		le.placeholder_text = spec[2]
		le.text_changed.connect(func(_t): _on_output_changed())
		_o[spec[0]] = le
		_label_row(box, spec[1], le)
	_building = false


func _on_output_changed() -> void:
	if _building:
		return
	_dirty = true
	_read_output()
	_sync_controls()
	if _canvas != null:
		_canvas.queue_redraw()
		_prog_canvas.queue_redraw()
		_update_zoom_label()
	_update_info()


func _read_output() -> void:
	if _o.is_empty():
		return
	var canvas: Dictionary = _data["canvas"]
	canvas["width"] = int((_o["width"] as SpinBox).value)
	canvas["height"] = int((_o["height"] as SpinBox).value)
	canvas["fps"] = int((_o["fps"] as SpinBox).value)
	var out: Dictionary = _data["output"]
	out["bitrate"] = int((_o["bitrate"] as SpinBox).value)
	for k in ["mode", "encoder", "container"]:
		var ob := _o[k] as OptionButton
		out[k] = ob.get_item_text(ob.selected)
	for k in ["service", "server", "record_path"]:
		out[k] = (_o[k] as LineEdit).text.strip_edges()


# --- controls, transitions, studio mode -------------------------------------------------------------

## The Start / Stop buttons edit the output plan (the Mode in Settings); ObCraft itself never records or streams.
func _plan_changed() -> void:
	if _building:
		return
	var s := _btn_stream.button_pressed
	var r := _btn_record.button_pressed
	var mode := "Record and stream" if (s and r) else ("Stream" if s else ("Record" if r else "None"))
	var ob := _o["mode"] as OptionButton
	ob.select(maxi(MODES.find(mode), 0))
	(_data["output"] as Dictionary)["mode"] = mode
	_dirty = true
	_say("Output plan: %s. ObCraft does not record or stream by itself; Build writes the plan." % mode)
	_sync_controls()
	_update_info()


func _sync_controls() -> void:
	if _btn_stream == null:
		return
	_building = true
	var mode := String((_data["output"] as Dictionary).get("mode", "Record"))
	_btn_stream.button_pressed = mode.to_lower().contains("stream")
	_btn_record.button_pressed = mode.to_lower().contains("record")
	_btn_vcam.button_pressed = bool((_data["output"] as Dictionary).get("virtual_camera", false))
	_btn_stream.text = "Stop Streaming" if _btn_stream.button_pressed else "Start Streaming"
	_btn_record.text = "Stop Recording" if _btn_record.button_pressed else "Start Recording"
	_btn_vcam.text = "Stop Virtual Camera" if _btn_vcam.button_pressed else "Start Virtual Camera"
	_building = false


func _load_transition() -> void:
	var t: Dictionary = _data["transition"]
	_building = true
	_trans_type.select(maxi(TRANSITIONS.find(String(t.get("type", "Fade"))), 0))
	_trans_dur.value = float(t.get("duration", 300))
	_building = false


func _read_transition() -> void:
	if _building:
		return
	var t: Dictionary = _data["transition"]
	t["type"] = _trans_type.get_item_text(_trans_type.selected)
	t["duration"] = int(_trans_dur.value)
	_dirty = true


func _set_studio(on: bool) -> void:
	_studio = on
	_prev_head.visible = on
	_prog_box.visible = on
	_trans_col.visible = on
	if on:
		_program_i = _scene_i
	_btn_studio.set_pressed_no_signal(on)
	_set_check("studio", on)
	_canvas.queue_redraw()
	_prog_canvas.queue_redraw()
	_update_zoom_label()


func _do_transition() -> void:
	_program_i = _scene_i
	_prog_canvas.queue_redraw()
	_say("Program is now '%s' (%s, %d ms)." % [String(_scene()["name"]), String((_data["transition"] as Dictionary)["type"]), int((_data["transition"] as Dictionary)["duration"])])


func _program_items() -> Array:
	return (_scenes()[clampi(_program_i, 0, _scenes().size() - 1)] as Dictionary)["items"]


func _zoom(factor: float) -> void:
	_canvas.zoom = clampf(_canvas.zoom * factor, 0.2, 5.0)
	_canvas.queue_redraw()
	_update_zoom_label()


func _update_zoom_label() -> void:
	if _lbl_zoom != null and _canvas != null and not _data.is_empty():
		_lbl_zoom.text = "%d%%" % int(round(_canvas.percent()))


func _update_info() -> void:
	if _lbl_info == null:
		return
	var c: Dictionary = _data["canvas"]
	_lbl_info.text = "%s    %dx%d  %d FPS    Plan: %s" % ["Unsaved" if _dirty else "Saved", int(c["width"]), int(c["height"]), int(c["fps"]),
			String((_data["output"] as Dictionary).get("mode", "Record"))]


# --- refresh ----------------------------------------------------------------------------------------

func _refresh_all() -> void:
	_scene_list.clear()
	for s in _scenes():
		_scene_list.add_item(String(s["name"]))
	_scene_i = clampi(_scene_i, 0, _scenes().size() - 1)
	_scene_list.select(_scene_i)
	_scene_name.text = String(_scene()["name"])
	if not _studio:
		_program_i = _scene_i
	_refresh_items()


func _refresh_items() -> void:
	_busy = true
	_item_tree.clear()
	var root := _item_tree.create_item()
	var items := _items()
	for i in items.size():
		var it: Dictionary = items[i]
		var t := String(it["type"])
		var row := _item_tree.create_item(root)
		row.set_metadata(0, i)
		row.set_text(0, String(it["name"]))
		row.set_custom_color(0, TYPE_COLORS.get(t, Color.WHITE))
		row.set_tooltip_text(0, TYPE_NAMES[maxi(TYPES.find(t), 0)])
		row.set_cell_mode(1, TreeItem.CELL_MODE_CHECK)
		row.set_editable(1, true)
		row.set_checked(1, bool(it.get("visible", true)))
		row.set_tooltip_text(1, "Visible")
	if _item_i >= items.size():
		_item_i = items.size() - 1
	if _item_i >= 0:
		root.get_child(_item_i).select(0)
	_busy = false
	_hint.visible = items.is_empty()
	_load_props()
	_rebuild_mixer()
	_update_sel_label()
	if _canvas != null:
		_canvas.queue_redraw()
		_prog_canvas.queue_redraw()


func _update_sel_label() -> void:
	var it := _item()
	_lbl_sel.text = "No source selected" if it.is_empty() else String(it["name"])


func _on_tree_selected() -> void:
	if _busy:
		return
	var s := _item_tree.get_selected()
	if s == null:
		return
	_item_i = int(s.get_metadata(0))
	_load_props()
	_update_sel_label()
	_canvas.queue_redraw()


func _on_tree_edited() -> void:
	if _busy:
		return
	var s := _item_tree.get_edited()
	if s == null:
		return
	var i := int(s.get_metadata(0))
	if i < 0 or i >= _items().size():
		return
	(_items()[i] as Dictionary)["visible"] = s.is_checked(1)
	_dirty = true
	if i == _item_i:
		_load_props()
	_canvas.queue_redraw()
	_prog_canvas.queue_redraw()


## Called by the preview when you click a source in it.
func _select_row(i: int) -> void:
	_item_i = i
	_busy = true
	var root := _item_tree.get_root()
	if root != null and i >= 0 and i < root.get_child_count():
		root.get_child(i).select(0)
	_busy = false
	_load_props()
	_update_sel_label()


func _load_props() -> void:
	_busy = true
	var it := _item()
	var has := not it.is_empty()
	_f_name.editable = has
	_f_value.editable = has
	_f_x.editable = has
	_f_y.editable = has
	_f_w.editable = has
	_f_h.editable = has
	_f_visible.disabled = not has
	_f_volume.editable = has
	if has:
		_f_name.text = String(it["name"])
		_f_value.text = String(it.get("value", ""))
		_f_x.value = float(it["x"])
		_f_y.value = float(it["y"])
		_f_w.value = float(it["w"])
		_f_h.value = float(it["h"])
		_f_visible.button_pressed = bool(it.get("visible", true))
		_f_volume.value = float(it.get("volume", 1.0))
	_busy = false


func _apply_props() -> void:
	if _busy:
		return
	var it := _item()
	if it.is_empty():
		return
	it["name"] = _f_name.text
	it["value"] = _f_value.text
	it["x"] = int(_f_x.value)
	it["y"] = int(_f_y.value)
	it["w"] = int(_f_w.value)
	it["h"] = int(_f_h.value)
	it["visible"] = _f_visible.button_pressed
	it["volume"] = _f_volume.value
	_dirty = true
	var root := _item_tree.get_root()
	if root != null and _item_i >= 0 and _item_i < root.get_child_count():
		var row := root.get_child(_item_i)
		row.set_text(0, String(it["name"]))
		row.set_checked(1, bool(it["visible"]))
	_update_sel_label()
	_rebuild_mixer()
	_canvas.queue_redraw()
	_prog_canvas.queue_redraw()


func _db_text(v: float) -> String:
	return "-inf dB" if v <= 0.0001 else "%.1f dB" % linear_to_db(v)


## One strip per audio / video source: name, dB, a fader and a mute button, side by side like OBS.
func _rebuild_mixer() -> void:
	for c in _mixer.get_children():
		_mixer.remove_child(c)
		c.queue_free()
	var any := false
	for i in _items().size():
		var it: Dictionary = _items()[i]
		if not String(it["type"]).begins_with("audio") and String(it["type"]) != "video":
			continue
		any = true
		var strip := VBoxContainer.new()
		strip.custom_minimum_size.x = 84
		strip.add_theme_constant_override("separation", 2)
		var l := Label.new()
		l.text = String(it["name"])
		l.tooltip_text = String(it["name"])
		l.clip_text = true
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_child(l)
		var dbl := Label.new()
		dbl.text = _db_text(float(it.get("volume", 1.0)))
		dbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dbl.modulate = Color(1, 1, 1, 0.75)
		strip.add_child(dbl)
		var s := VSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.01
		s.value = float(it.get("volume", 1.0))
		s.custom_minimum_size.y = 80
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
		s.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(v: float): _on_mixer_volume(v, i); dbl.text = _db_text(v))
		strip.add_child(s)
		var m := Button.new()
		m.text = "Mute"
		m.toggle_mode = true
		m.button_pressed = bool(it.get("muted", false))
		m.toggled.connect(func(on: bool): it["muted"] = on; _dirty = true)
		strip.add_child(m)
		_mixer.add_child(strip)
	if not any:
		var l2 := Label.new()
		l2.text = "No audio sources in this scene. Use + in Sources to add an Audio input, Audio output or Video source."
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l2.custom_minimum_size.x = 300
		l2.modulate = Color(1, 1, 1, 0.65)
		_mixer.add_child(l2)


func _on_mixer_volume(v: float, index: int) -> void:
	if index < 0 or index >= _items().size():
		return
	(_items()[index] as Dictionary)["volume"] = v
	_dirty = true
	if index == _item_i:
		_load_props()


# --- scenes and sources -----------------------------------------------------------------------------

func _move_scene(dir: int) -> void:
	var to := _scene_i + dir
	if to < 0 or to >= _scenes().size():
		return
	var s = _scenes()[_scene_i]
	_scenes().remove_at(_scene_i)
	_scenes().insert(to, s)
	_scene_i = to
	_dirty = true
	_refresh_all()


func _on_scene_selected(i: int) -> void:
	_scene_i = i
	_item_i = -1
	if not _studio:
		_program_i = i
	_scene_name.text = String(_scene()["name"])
	_refresh_items()


func _add_scene() -> void:
	var n := _scene_name.text.strip_edges()
	if n == "" or _scene_index(n) >= 0:
		n = "Scene %d" % (_scenes().size() + 1)
	_scenes().append({"name": n, "items": []})
	_scene_i = _scenes().size() - 1
	_item_i = -1
	_dirty = true
	_refresh_all()


func _scene_index(n: String) -> int:
	for i in _scenes().size():
		if String(_scenes()[i]["name"]) == n:
			return i
	return -1


func _rename_scene() -> void:
	var n := _scene_name.text.strip_edges()
	if n == "":
		return
	var at := _scene_index(n)
	if at >= 0 and at != _scene_i:
		_say("A scene called '%s' already exists." % n)
		return
	var old := String(_scene()["name"])
	_scene()["name"] = n
	for s in _scenes():
		for it in (s["items"] as Array):
			if String(it["type"]) == "scene" and String(it.get("value", "")) == old:
				it["value"] = n
	_dirty = true
	_refresh_all()


func _delete_scene() -> void:
	if _scenes().size() <= 1:
		_say("Keep at least one scene.")
		return
	_scenes().remove_at(_scene_i)
	_scene_i = 0
	_item_i = -1
	_dirty = true
	_refresh_all()


func _add_item(type_index: int = 0) -> void:
	var ti := clampi(type_index, 0, TYPES.size() - 1)
	var type: String = TYPES[ti]
	var cw := int((_data["canvas"] as Dictionary).get("width", 1920))
	var ch := int((_data["canvas"] as Dictionary).get("height", 1080))
	var it := {"name": "%s %d" % [TYPE_NAMES[ti], _items().size() + 1], "type": type, "x": 0, "y": 0,
			"w": cw / 2, "h": ch / 2, "visible": true, "volume": 1.0, "value": ""}
	match type:
		"text":
			it["value"] = "Text"
			it["h"] = 120
		"color":
			it["value"] = "#3355aa"
		"audio_input", "audio_output":
			it["w"] = 0
			it["h"] = 0
			it["value"] = "default"
		"scene":
			it["value"] = String(_scene()["name"])
	_items().insert(0, it)
	_item_i = 0
	_dirty = true
	_refresh_items()


func _delete_item() -> void:
	if _item_i < 0:
		return
	_items().remove_at(_item_i)
	_item_i = -1
	_dirty = true
	_refresh_items()


func _move_up() -> void:
	if _item_i <= 0:
		return
	var it = _items()[_item_i]
	_items().remove_at(_item_i)
	_item_i -= 1
	_items().insert(_item_i, it)
	_dirty = true
	_refresh_items()


func _move_down() -> void:
	if _item_i < 0 or _item_i >= _items().size() - 1:
		return
	var it = _items()[_item_i]
	_items().remove_at(_item_i)
	_item_i += 1
	_items().insert(_item_i, it)
	_dirty = true
	_refresh_items()


# --- check ------------------------------------------------------------------------------------------

func _check() -> int:
	_read_output()
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	var names := {}
	for s in _scenes():
		names[String(s["name"])] = true
	var cw := int((_data["canvas"] as Dictionary)["width"])
	var ch := int((_data["canvas"] as Dictionary)["height"])
	for s in _scenes():
		var seen := {}
		for it in (s["items"] as Array):
			var n := String(it["name"])
			var at := "[%s / %s]" % [s["name"], n]
			if n.strip_edges() == "":
				errors.append("[%s] a source has no name" % s["name"])
			if seen.has(n):
				errors.append("%s two sources have the same name" % at)
			seen[n] = true
			var t := String(it["type"])
			if t == "scene":
				var target := String(it.get("value", ""))
				if not names.has(target):
					errors.append("%s points at scene '%s', which does not exist" % [at, target])
				elif target == String(s["name"]):
					errors.append("%s contains its own scene" % at)
			elif (t == "image" or t == "video") and String(it.get("value", "")) == "":
				warnings.append("%s has no file" % at)
			elif (t == "image" or t == "video") and String(it["value"]).begins_with("res://") and not FileAccess.file_exists(String(it["value"])):
				warnings.append("%s file not found: %s" % [at, it["value"]])
			if t != "audio_input" and t != "audio_output" and (int(it["x"]) + int(it["w"]) < 0 or int(it["y"]) + int(it["h"]) < 0 or int(it["x"]) > cw or int(it["y"]) > ch):
				warnings.append("%s is outside the canvas" % at)
	var lines: PackedStringArray = []
	for e in errors:
		lines.append("error: " + e)
	for w in warnings:
		lines.append("warning: " + w)
	_log.text = "No problems found." if lines.is_empty() else "\n".join(lines)
	_say("%d error(s), %d warning(s)." % [errors.size(), warnings.size()])
	return errors.size()


# --- save / build -----------------------------------------------------------------------------------

func _save_pressed() -> void:
	if _write_data():
		_say("Saved %s" % DATA_PATH)


func _make_all() -> void:
	if _check() > 0:
		_say("Fix the error(s) listed under Problems first.")
		_problems.popup_centered()
		return
	if not _write_data():
		return
	var f := FileAccess.open(OBS_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % OBS_PATH)
		return
	f.store_string(JSON.stringify(_obs_collection(), "\t"))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Done: %s and %s are written. In OBS use Scene Collection > Import and pick the second file." % [DATA_PATH, OBS_PATH])


## ABGR integer, as OBS stores colours.
func _abgr(hex: String) -> int:
	var c := Color.from_string(hex, Color.WHITE)
	return (int(round(c.a * 255)) << 24) | (int(round(c.b * 255)) << 16) | (int(round(c.g * 255)) << 8) | int(round(c.r * 255))


func _obs_audio_id(output: bool) -> String:
	match OS.get_name():
		"Windows":
			return "wasapi_output_capture" if output else "wasapi_input_capture"
		"macOS":
			return "coreaudio_output_capture" if output else "coreaudio_input_capture"
	return "pulse_output_capture" if output else "pulse_input_capture"


## Builds an OBS scene collection: each ObCraft scene becomes an OBS scene, each source an OBS source.
func _obs_collection() -> Dictionary:
	var sources: Array = []
	var order: Array = []
	for s in _scenes():
		var scene_items: Array = []
		var counter := 0
		# ObCraft lists the top source first; OBS lists the bottom first.
		var items: Array = (s["items"] as Array).duplicate()
		items.reverse()
		for it in items:
			counter += 1
			var t := String(it["type"])
			var src_name := "%s / %s" % [s["name"], it["name"]]
			var w := maxi(int(it["w"]), 1)
			var h := maxi(int(it["h"]), 1)
			var entry := {"name": src_name, "id": counter, "visible": bool(it.get("visible", true)), "locked": false,
					"pos": {"x": float(it["x"]), "y": float(it["y"])}, "scale": {"x": 1.0, "y": 1.0}, "rot": 0.0,
					"align": 5, "bounds_type": 1, "bounds_align": 0, "bounds": {"x": float(w), "y": float(h)}}
			scene_items.append(entry)
			var src := {"name": src_name, "volume": float(it.get("volume", 1.0)), "muted": bool(it.get("muted", false)), "enabled": true, "versioned_id": ""}
			match t:
				"image":
					src["id"] = "image_source"
					src["settings"] = {"file": ProjectSettings.globalize_path(String(it.get("value", ""))) if String(it.get("value", "")).begins_with("res://") else String(it.get("value", ""))}
				"text":
					src["id"] = "text_ft2_source_v2"
					src["settings"] = {"text": String(it.get("value", "")), "font": {"face": "Sans Serif", "size": 48, "style": "Regular", "flags": 0}}
				"color":
					src["id"] = "color_source_v3"
					src["settings"] = {"color": _abgr(String(it.get("value", "#ffffff"))), "width": w, "height": h}
				"video":
					var p := String(it.get("value", ""))
					src["id"] = "ffmpeg_source"
					src["settings"] = {"is_local_file": true, "local_file": ProjectSettings.globalize_path(p) if p.begins_with("res://") else p, "looping": false}
				"audio_input", "audio_output":
					src["id"] = _obs_audio_id(t == "audio_output")
					src["settings"] = {"device_id": String(it.get("value", "default"))}
				"scene":
					# A scene inside a scene: the item points at the other scene's own source.
					src = {}
					entry["name"] = String(it.get("value", ""))
			if not src.is_empty():
				sources.append(src)
		sources.append({"name": String(s["name"]), "id": "scene", "versioned_id": "scene", "volume": 1.0, "muted": false, "enabled": true,
				"settings": {"items": scene_items, "id_counter": counter}})
		order.append({"name": String(s["name"])})
	var first := String((_scenes()[0] as Dictionary)["name"])
	var tr: Dictionary = _data.get("transition", {"type": "Fade", "duration": 300})
	var tname := String(tr.get("type", "Fade"))
	return {"name": "ObCraft", "current_scene": first, "current_program_scene": first, "scene_order": order, "sources": sources,
			"current_transition": tname, "transition_duration": int(tr.get("duration", 300)),
			"groups": [], "quick_transitions": [], "transitions": [{"name": tname, "id": String(TRANSITION_IDS.get(tname, "fade_transition")), "settings": {}}], "saved_projectors": [], "modules": {}, "version": 2}


# --- preview canvas ---------------------------------------------------------------------------------

class Canvas extends Control:
	var ed
	var program := false   # the Program view of Studio Mode: shows the live scene, read only
	var zoom := 1.0        # 1.0 = scale to window
	var _drag := -1
	var _grab := Vector2.ZERO

	func _frame() -> Rect2:
		var c: Dictionary = ed._data["canvas"]
		var cw := float(c["width"])
		var ch := float(c["height"])
		var k := minf(size.x / cw, size.y / ch) * zoom
		var sz := Vector2(cw, ch) * k
		return Rect2((size - sz) * 0.5, sz)

	func percent() -> float:
		return _k() * 100.0

	func _list() -> Array:
		return ed._program_items() if program else ed._items()

	func _k() -> float:
		var c: Dictionary = ed._data["canvas"]
		return _frame().size.x / float(c["width"])

	func _item_rect(it: Dictionary) -> Rect2:
		var f := _frame()
		var k := _k()
		return Rect2(f.position + Vector2(float(it["x"]), float(it["y"])) * k, Vector2(float(it["w"]), float(it["h"])) * k)

	func _draw() -> void:
		var f := _frame()
		draw_rect(f, Color(0.05, 0.05, 0.07))
		var items: Array = _list()
		for i in range(items.size() - 1, -1, -1):
			var it: Dictionary = items[i]
			var t := String(it["type"])
			if t == "audio_input" or t == "audio_output" or not bool(it.get("visible", true)):
				continue
			var r := _item_rect(it)
			var col: Color = ed.TYPE_COLORS.get(t, Color.WHITE)
			if t == "color":
				col = Color.from_string(String(it.get("value", "")), col)
			draw_rect(r, Color(col, 0.55))
			draw_rect(r, col, false, 1.0)
			var font := ThemeDB.fallback_font
			draw_string(font, r.position + Vector2(4, 16), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6, 14, Color.WHITE)
			if i == ed._item_i and not program:
				draw_rect(r, Color("ffffff"), false, 2.0)
		draw_rect(f, Color(1, 1, 1, 0.35), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (event as InputEventMouseButton).pressed:
				var pos: Vector2 = (event as InputEventMouseButton).position
				_drag = -1
				var items: Array = ed._items()
				for i in items.size():
					var it: Dictionary = items[i]
					var t := String(it["type"])
					if t == "audio_input" or t == "audio_output" or not bool(it.get("visible", true)):
						continue
					if _item_rect(it).has_point(pos):
						_drag = i
						_grab = pos - _item_rect(it).position
						ed._select_row(i)
						queue_redraw()
						break
			else:
				_drag = -1
		elif event is InputEventMouseMotion and _drag >= 0:
			var it: Dictionary = ed._items()[_drag]
			var f := _frame()
			var k := _k()
			var p: Vector2 = ((event as InputEventMouseMotion).position - _grab - f.position) / k
			it["x"] = int(round(p.x))
			it["y"] = int(round(p.y))
			ed._dirty = true
			ed._load_props()
			queue_redraw()
