@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## FilmCraft: a video editor in the style of Premiere Pro (written from scratch).
##
## Source and Program monitors, Project panel, tools, a multi-track timeline, Effect Controls, Properties,
## Audio Clip Mixer and a loudness meter. Projects are `.fcproj` (JSON). Pictures and audio are read by Godot;
## video, proxies, waveforms and export use ffmpeg / ffprobe when they are installed (see docs/filmcraft.md).
##
## The code is in filmcraft/: fc_doc (project data), fc_media (decoding, proxies, audio), fc_timeline,
## fc_monitor, fc_panels, fc_forms (the panels), fc_export (ffmpeg command), fc_demo, fc_ui, fc_widgets.

const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")
const W := preload("res://addons/zetra_blue/filmcraft/fc_widgets.gd")
const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const MediaLib := preload("res://addons/zetra_blue/filmcraft/fc_media.gd")
const Mon := preload("res://addons/zetra_blue/filmcraft/fc_monitor.gd")
const TimelineScript := preload("res://addons/zetra_blue/filmcraft/fc_timeline.gd")
const Panels := preload("res://addons/zetra_blue/filmcraft/fc_panels.gd")
const Forms := preload("res://addons/zetra_blue/filmcraft/fc_forms.gd")
const Exporter := preload("res://addons/zetra_blue/filmcraft/fc_export.gd")
const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")
const Demo := preload("res://addons/zetra_blue/filmcraft/fc_demo.gd")
const Intros := preload("res://addons/zetra_blue/filmcraft/fc_intros.gd")
const Openings := preload("res://addons/zetra_blue/filmcraft/fc_openings.gd")

const CFG := "user://zetra_filmcraft.cfg"
const MAX_UNDO := 80
const SEQ_PRESETS := [
	["HD 1080p, 30 fps", 1920, 1080, 30.0], ["HD 1080p, 24 fps", 1920, 1080, 24.0], ["HD 1080p, 60 fps", 1920, 1080, 60.0],
	["HD 720p, 30 fps", 1280, 720, 30.0], ["4K UHD, 30 fps", 3840, 2160, 30.0],
	["Vertical 1080 x 1920, 30 fps", 1080, 1920, 30.0], ["Square 1080 x 1080, 30 fps", 1080, 1080, 30.0],
]
## [menu title, [[label, action, accelerator] or "-"]]
const MENUS := [
	["File", [
		["New Project", "new_project", KEY_N | KEY_MASK_CTRL], ["Open Project...", "open_project", KEY_O | KEY_MASK_CTRL], "-",
		["Save", "save", KEY_S | KEY_MASK_CTRL], ["Save As...", "save_as", KEY_S | KEY_MASK_CTRL | KEY_MASK_SHIFT], "-",
		["Import Media...", "import", KEY_I | KEY_MASK_CTRL], ["Export Media...", "export", KEY_M | KEY_MASK_CTRL],
		["Export Frame...", "export_frame", KEY_E | KEY_MASK_SHIFT | KEY_MASK_CTRL]]],
	["Edit", [
		["Undo", "undo", KEY_Z | KEY_MASK_CTRL], ["Redo", "redo", KEY_Z | KEY_MASK_CTRL | KEY_MASK_SHIFT], "-",
		["Cut", "cut", KEY_X | KEY_MASK_CTRL], ["Copy", "copy", KEY_C | KEY_MASK_CTRL], ["Paste", "paste", KEY_V | KEY_MASK_CTRL], "-",
		["Delete", "delete", KEY_DELETE], ["Ripple Delete", "ripple_delete", KEY_DELETE | KEY_MASK_SHIFT], "-",
		["Select All", "select_all", KEY_A | KEY_MASK_CTRL], ["Deselect All", "deselect", KEY_A | KEY_MASK_CTRL | KEY_MASK_SHIFT]]],
	["Clip", [
		["Add Edit at Playhead", "split", KEY_K | KEY_MASK_CTRL], ["Link / Unlink", "link", KEY_L | KEY_MASK_CTRL],
		["Enable / Disable", "enable", 0], "-",
		["Speed 50%", "speed_50", 0], ["Speed 100%", "speed_100", 0], ["Speed 200%", "speed_200", 0], "-",
		["Fade In 1s", "fade_in", 0], ["Fade Out 1s", "fade_out", 0], ["Reset Effects", "reset_fx", 0]]],
	["Sequence", [
		["New Sequence...", "new_sequence", 0], ["Sequence Settings...", "seq_settings", 0], "-",
		["Add Video Track", "add_vtrack", 0], ["Add Audio Track", "add_atrack", 0], ["Delete Empty Tracks", "del_tracks", 0], "-",
		["Lift (keep the gap)", "lift", KEY_SEMICOLON], ["Extract (close the gap)", "extract", KEY_APOSTROPHE], "-",
		["Go to Next Edit", "next_edit", KEY_DOWN], ["Go to Previous Edit", "prev_edit", KEY_UP], "-",
		["Snap", "snap", KEY_S]]],
	["Markers", [
		["Mark In", "mark_in", KEY_I], ["Mark Out", "mark_out", KEY_O], ["Clear In and Out", "clear_marks", KEY_X | KEY_MASK_CTRL | KEY_MASK_SHIFT],
		["Go to In", "go_in", KEY_I | KEY_MASK_SHIFT], ["Go to Out", "go_out", KEY_O | KEY_MASK_SHIFT], "-",
		["Add Marker", "marker", KEY_M], ["Go to Next Marker", "next_marker", KEY_M | KEY_MASK_SHIFT],
		["Go to Previous Marker", "prev_marker", KEY_M | KEY_MASK_CTRL | KEY_MASK_SHIFT], ["Clear All Markers", "clear_markers", 0]]],
	["Graphics and Titles", [
		["New Title", "new_title", KEY_T | KEY_MASK_CTRL], ["New Lower Third", "new_lower", 0], ["New Color Matte", "new_matte", 0]]],
	["View", [
		["Zoom In", "zoom_in", KEY_EQUAL], ["Zoom Out", "zoom_out", KEY_MINUS], ["Zoom to Fit Sequence", "zoom_fit", KEY_BACKSLASH], "-",
		["Safe Margins", "safe", 0], ["Focus Program + Timeline", "focus", 0]]],
	["Window", [
		["Source / Effect Controls", "win_source", 0], ["Program Monitor", "win_program", 0], ["Properties", "win_props", 0],
		["Project", "win_project", 0], "-", ["Reset Layout", "reset_layout", 0]]],
	["Help", [["Keyboard Shortcuts", "help_keys", 0], ["About FilmCraft", "help_about", 0]]],
]

signal selection_changed

var doc: Doc
var seq: Dictionary = {}
var media: MediaLib
var time := 0.0
var sel: Array = []
var tool := "select"
var snap_on := true
var playing := false
var rate := 1.0
var project_path := ""
var dirty := false

var timeline
var program
var source
var project_panel
var props_form
var effect_form
var text_form
var graphics_form
var mixer_form
var meta_form
var meter
var _src_tabs
var _prop_tabs
var _tl_tabs
var _title_label: Label
var _status: Label
var _tool_btns: Dictionary = {}
var _snap_btn
var _page_btns: Dictionary = {}
var _hs1: HSplitContainer
var _hs2: HSplitContainer
var _hs3: HSplitContainer
var _vs: VSplitContainer
var _upper_panels: Dictionary = {}
var _focus_mode := false
var _menus: Dictionary = {}
var _undo: Array[String] = []
var _redo: Array[String] = []
var _last_key := ""
var _last_msec := 0
var _clipboard: Array = []
var _players: Dictionary = {}
var _src_player: AudioStreamPlayer
var _audio_restart := false
var _master_mute := false
var _src_id := 0
var _src_t := 0.0
var _src_in := -1.0
var _src_out := -1.0
var _src_playing := false
var _last_decode_msec := 0
var _refresh_pending := false
var _meter_hist: Array = []        # recent mean-square values while playing
var _meter_int_sum := 0.0
var _meter_int_n := 0
var _meter_tp := -INF
var _file_dialog
var _file_mode := ""
var _msg: AcceptDialog
var _seq_dialog: ConfirmationDialog
var _seq_fields: Dictionary = {}
var _seq_edit_mode := false
var _exp_dialog: ConfirmationDialog
var _exp_fields: Dictionary = {}
var _prog_dialog: AcceptDialog
var _prog_bar: ProgressBar
var _prog_label: Label
var _exp: Dictionary = {}
var _split_done := false
var _recent: Array = []


func _get_id() -> String:
	return "filmcraft"


func _get_title() -> String:
	return "FilmCraft"


func _get_icon_name() -> String:
	return "Play"


func _register() -> void:
	var font: Font = null
	if Engine.is_editor_hint():
		var et := EditorInterface.get_editor_theme()
		if et != null:
			font = et.get_font("main", "EditorFonts")
	theme = UI.make_theme(font)
	add_theme_constant_override("separation", 0)
	doc = Doc.new()
	media = MediaLib.new()
	media.detect()
	_load_config()
	_build_ui()
	_make_dialogs()
	set_process(true)
	_hook_os_drops()
	_src_player = AudioStreamPlayer.new()
	add_child(_src_player)
	if _recent.size() > 0 and FileAccess.file_exists(String(_recent[0])):
		open_project(String(_recent[0]), true)
	refresh_all()
	if not media.ffmpeg:
		status("ffmpeg was not found: pictures, titles and audio work, video files need ffmpeg (see Help > About).")


func _hook_os_drops() -> void:
	var w := get_window()
	if w != null and not w.files_dropped.is_connected(_on_os_files_dropped):
		w.files_dropped.connect(_on_os_files_dropped)


func _open(_extra = null) -> void:
	_hook_os_drops()
	_apply_layout_once.call_deferred()
	refresh_all()


func _close() -> void:
	if playing:
		toggle_play()
	_stop_src()


func _save_changes() -> void:
	if project_path != "" and dirty:
		save_project(project_path)
	_save_config()


func _exit_tree() -> void:
	for id in _players:
		var p: AudioStreamPlayer = _players[id]
		if is_instance_valid(p):
			p.stop()
	if media != null:
		media.shutdown()


# ======================================================================================================================
# UI
# ======================================================================================================================

func _build_ui() -> void:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI.sb(UI.GAP))
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(bg)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 3)
	bg.add_child(root)
	root.add_child(_build_top_bar())

	_vs = VSplitContainer.new()
	_vs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_vs)
	# upper row: Source | Program | Properties
	_hs1 = HSplitContainer.new()
	_hs1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hs1.size_flags_stretch_ratio = 58.0
	_vs.add_child(_hs1)
	var src_panel := UI.panel()
	src_panel.size_flags_stretch_ratio = 36.0
	src_panel.add_child(_build_source_group())
	_hs1.add_child(src_panel)
	_hs2 = HSplitContainer.new()
	_hs2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hs2.size_flags_stretch_ratio = 64.0
	_hs1.add_child(_hs2)
	var prog_panel := UI.panel()
	prog_panel.size_flags_stretch_ratio = 36.0
	prog_panel.add_child(_build_program())
	_hs2.add_child(prog_panel)
	var props_panel := UI.panel()
	props_panel.size_flags_stretch_ratio = 28.0
	props_panel.add_child(_build_props_group())
	_hs2.add_child(props_panel)
	_upper_panels = {"source": src_panel, "program": prog_panel, "props": props_panel}

	# lower row: Project | tools + Timeline + meter
	_hs3 = HSplitContainer.new()
	_hs3.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hs3.size_flags_stretch_ratio = 42.0
	_vs.add_child(_hs3)
	var proj_panel := UI.panel()
	proj_panel.size_flags_stretch_ratio = 29.0
	project_panel = Panels.ProjectPanel.new()
	project_panel.setup(self)
	proj_panel.add_child(project_panel)
	_hs3.add_child(proj_panel)
	_upper_panels["project"] = proj_panel
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 71.0
	right.add_theme_constant_override("separation", 3)
	_hs3.add_child(right)
	right.add_child(_build_toolbar())
	var tl_panel := UI.panel()
	_tl_tabs = W.TabGroup.new()
	timeline = TimelineScript.new()
	timeline.ed = self
	_tl_tabs.add_tab("Timeline: (no sequences)", timeline)
	tl_panel.add_child(_tl_tabs)
	right.add_child(tl_panel)
	var meter_panel := UI.panel(Color("#1b1b1b"))
	meter = Panels.Meter.new()
	meter_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	meter_panel.custom_minimum_size.x = 92
	meter_panel.add_child(meter)
	right.add_child(meter_panel)

	_status = UI.label("Click to select, or click in empty space and drag to marquee select. Use Shift, Opt, and Cmd for other options.", Color("#9a9a9a"), 11)
	_status.clip_text = true
	root.add_child(_status)


func _build_top_bar() -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.sb(Color("#1b1b1b"), UI.GAP, 0, 0, 8, 3))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	pc.add_child(h)
	var home := W.IconButton.new("home", "Home: open the demo project")
	home.pressed.connect(open_demo)
	h.add_child(home)
	for p in [["Import", "import"], ["Edit", ""], ["Export", "export"]]:
		var b := Button.new()
		b.theme_type_variation = "Flat"
		b.focus_mode = Control.FOCUS_NONE
		b.text = String(p[0])
		var act := String(p[1])
		b.pressed.connect(func() -> void:
			if act != "":
				do_action(act))
		h.add_child(b)
		_page_btns[String(p[0])] = b
	var eb: Button = _page_btns["Edit"]
	eb.add_theme_color_override("font_color", Color.WHITE)
	eb.add_theme_stylebox_override("normal", UI.sb(Color(0, 0, 0, 0), Color.WHITE, 0, 0, 8, 3))
	(eb.get_theme_stylebox("normal") as StyleBoxFlat).border_width_bottom = 2
	h.add_child(VSeparator.new())
	for m in MENUS:
		var md: Array = m
		var mb := MenuButton.new()
		mb.text = String(md[0])
		mb.focus_mode = Control.FOCUS_NONE
		mb.flat = true
		mb.add_theme_stylebox_override("normal", UI.sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, 0, 7, 3))
		var pop := mb.get_popup()
		pop.add_theme_constant_override("v_separation", 5)
		for e in md[1]:
			if typeof(e) == TYPE_STRING:
				pop.add_separator()
			else:
				var ea: Array = e
				pop.add_item(String(ea[0]), pop.item_count, int(ea[2]) as Key)
				pop.set_item_metadata(pop.item_count - 1, String(ea[1]))
		pop.index_pressed.connect(func(i: int) -> void: do_action(String(pop.get_item_metadata(i))))
		h.add_child(mb)
		_menus[String(md[0])] = pop
	h.add_child(UI.spacer())
	_title_label = UI.label("Untitled", Color.WHITE, 14)
	h.add_child(_title_label)
	h.add_child(UI.spacer())
	var lay := Button.new()
	lay.theme_type_variation = "Flat"
	lay.text = "EDITING"
	lay.focus_mode = Control.FOCUS_NONE
	lay.tooltip_text = "Reset the panel layout"
	lay.pressed.connect(func() -> void: do_action("reset_layout"))
	h.add_child(lay)
	for e2 in [["share", "Export Media (Ctrl+M)", "export"], ["bell", "Notifications", "bell"], ["search", "Find in Project", "find"], ["volume", "Mute / unmute playback", "mute_all"], ["fullscreen", "Focus Program + Timeline", "focus"]]:
		var ib := W.IconButton.new(String(e2[0]), String(e2[1]), String(e2[2]) == "mute_all")
		var act2 := String(e2[2])
		ib.pressed.connect(func() -> void: do_action(act2))
		h.add_child(ib)
	return pc


func _build_source_group() -> Control:
	_src_tabs = W.TabGroup.new()
	source = Mon.Monitor.new()
	source.setup([["insert", "insert", "Insert (,)"], ["overwrite", "overwrite", "Overwrite (.)"]])
	source.stage.empty_text = "(no clips)"
	source.seek.connect(func(t: float) -> void:
		_src_t = t
		_refresh_source())
	source.action.connect(_source_action)
	_src_tabs.add_tab("Source", source)
	effect_form = Forms.EffectForm.new().setup(self, "Select a clip in the timeline to see its effects")
	_src_tabs.add_tab("Effect Controls", effect_form)
	mixer_form = Forms.MixerForm.new().setup(self, "(no sequences)")
	_src_tabs.add_tab("Audio Clip Mixer", mixer_form)
	meta_form = Forms.MetaForm.new().setup(self, "")
	_src_tabs.add_tab("Metadata", meta_form)
	return _src_tabs


func _build_program() -> Control:
	var tabs := W.TabGroup.new()
	program = Mon.Monitor.new()
	program.setup([["camera", "export_frame", "Export Frame"]])
	program.stage.empty_text = "(no sequences)"
	program.seek.connect(func(t: float) -> void: set_time(t))
	program.action.connect(_program_action)
	tabs.add_tab("Program", program)
	return tabs


func _build_props_group() -> Control:
	_prop_tabs = W.TabGroup.new()
	props_form = Forms.PropsForm.new().setup(self, "Select a clip to see its properties")
	_prop_tabs.add_tab("Properties", props_form)
	graphics_form = Forms.GraphicsForm.new().setup(self, "")
	_prop_tabs.add_tab("Essential Graphics", graphics_form)
	text_form = Forms.TextForm.new().setup(self, "")
	_prop_tabs.add_tab("Text", text_form)
	return _prop_tabs


func _build_toolbar() -> Control:
	var pc := UI.panel(Color("#1b1b1b"))
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	pc.add_child(UI.margin(v, 4))
	for t in [["select", "Selection Tool (V)"], ["trackfwd", "Track Select Forward Tool (A)"], ["ripple", "Ripple Edit Tool (B)"], ["razor", "Razor Tool (C)"], ["slip", "Slip Tool (Y)"], ["pen", "Pen Tool: adds markers (P)"], ["hand", "Hand Tool (H)"], ["type", "Type Tool (T)"]]:
		var b := W.IconButton.new(String(t[0]), String(t[1]), true)
		b.custom_minimum_size = Vector2(34, 32)
		var id := String(t[0])
		b.pressed.connect(func() -> void: set_tool(id))
		v.add_child(b)
		_tool_btns[id] = b
	v.add_child(HSeparator.new())
	_snap_btn = W.IconButton.new("snap", "Snap (S)", true)
	_snap_btn.button_pressed = true
	_snap_btn.custom_minimum_size = Vector2(34, 30)
	_snap_btn.pressed.connect(func() -> void:
		snap_on = _snap_btn.button_pressed)
	v.add_child(_snap_btn)
	var zi := W.IconButton.new("plus", "Zoom in (=)")
	zi.pressed.connect(func() -> void: timeline.zoom_by(1.4))
	var zo := W.IconButton.new("minus", "Zoom out (-)")
	zo.pressed.connect(func() -> void: timeline.zoom_by(1.0 / 1.4))
	var zf := W.IconButton.new("sequence", "Zoom to fit (\\)")
	zf.pressed.connect(func() -> void: timeline.zoom_fit())
	for b2 in [zi, zo, zf]:
		(b2 as Control).custom_minimum_size = Vector2(34, 26)
		v.add_child(b2)
	set_tool("select")
	return pc


func _apply_layout_once() -> void:
	if _split_done or size.x < 200.0:
		return
	_split_done = true
	_apply_layout()


func _apply_layout() -> void:
	# the splitters follow the stretch ratios until the user drags them; reset by clearing the offsets
	for s in [_hs1, _hs2, _hs3]:
		(s as SplitContainer).split_offset = 0
	_vs.split_offset = 0
	for k in _upper_panels:
		(_upper_panels[k] as Control).visible = true
	_focus_mode = false


func _make_dialogs() -> void:
	_file_dialog = EditorFileDialog.new() if Engine.is_editor_hint() else FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_picked)
	_file_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: _on_files_picked(paths))
	_file_dialog.dir_selected.connect(_on_file_picked)
	add_child(_file_dialog)
	_msg = AcceptDialog.new()
	_msg.title = "FilmCraft"
	add_child(_msg)
	_make_seq_dialog()
	_make_export_dialog()
	_prog_dialog = AcceptDialog.new()
	_prog_dialog.title = "Exporting"
	_prog_dialog.ok_button_text = "Cancel"
	var pv := VBoxContainer.new()
	pv.custom_minimum_size = Vector2(380, 0)
	_prog_label = UI.label("Starting...", UI.TEXT)
	_prog_bar = ProgressBar.new()
	pv.add_child(_prog_label)
	pv.add_child(_prog_bar)
	_prog_dialog.add_child(pv)
	_prog_dialog.confirmed.connect(_cancel_export)
	add_child(_prog_dialog)


func _make_seq_dialog() -> void:
	_seq_dialog = ConfirmationDialog.new()
	_seq_dialog.title = "New Sequence"
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 6)
	_seq_dialog.add_child(g)
	var name_edit := LineEdit.new()
	name_edit.custom_minimum_size.x = 260
	var preset := OptionButton.new()
	for p in SEQ_PRESETS:
		preset.add_item(String((p as Array)[0]))
	var wsp := W.spin(16, 16000, 1)
	var hsp := W.spin(16, 16000, 1)
	var fsp := W.spin(1, 240, 0.001)
	preset.item_selected.connect(func(i: int) -> void:
		var pr: Array = SEQ_PRESETS[i]
		wsp.value = int(pr[1])
		hsp.value = int(pr[2])
		fsp.value = float(pr[3]))
	for e in [["Name", name_edit], ["Preset", preset], ["Width", wsp], ["Height", hsp], ["Frame rate", fsp]]:
		g.add_child(UI.label(String(e[0]), UI.TEXT))
		g.add_child(e[1] as Control)
	_seq_fields = {"name": name_edit, "w": wsp, "h": hsp, "fps": fsp, "preset": preset}
	_seq_dialog.confirmed.connect(_seq_dialog_ok)
	add_child(_seq_dialog)


func _make_export_dialog() -> void:
	_exp_dialog = ConfirmationDialog.new()
	_exp_dialog.title = "Export Settings"
	_exp_dialog.ok_button_text = "Export"
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 6)
	_exp_dialog.add_child(g)
	var fmt := OptionButton.new()
	for f in Exporter.FORMATS:
		fmt.add_item(String((f as Dictionary)["label"]))
	var size_opt := OptionButton.new()
	for s in Exporter.SIZES:
		size_opt.add_item(String((s as Dictionary)["label"]))
	var rng := OptionButton.new()
	rng.add_item("Entire sequence")
	rng.add_item("Work area (In to Out)")
	var crf := HSlider.new()
	crf.min_value = 14
	crf.max_value = 34
	crf.value = 20
	crf.step = 1
	crf.custom_minimum_size.x = 200
	var crf_label := UI.label("20 (lower = better, bigger)", Color("#9a9a9a"), 11)
	crf.value_changed.connect(func(v: float) -> void: crf_label.text = "%d (lower = better, bigger)" % int(v))
	var qbox := VBoxContainer.new()
	qbox.add_child(crf)
	qbox.add_child(crf_label)
	var aud := CheckBox.new()
	aud.text = "Export audio"
	aud.button_pressed = true
	var out := LineEdit.new()
	out.custom_minimum_size.x = 300
	var browse := Button.new()
	browse.text = "Browse..."
	browse.pressed.connect(func() -> void:
		var fi := Exporter.format_info(String((Exporter.FORMATS[fmt.selected] as Dictionary)["id"]))
		_file_mode = "export_dir" if String(fi["id"]) == "png" else "export_out"
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR if String(fi["id"]) == "png" else FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.clear_filters()
		if String(fi["ext"]) != "":
			_file_dialog.add_filter("*.%s" % String(fi["ext"]))
		_file_dialog.title = "Export to"
		_file_dialog.popup_centered_ratio(0.6))
	var obox := HBoxContainer.new()
	obox.add_child(out)
	obox.add_child(browse)
	var note := UI.label("", Color("#9a9a9a"), 11)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 380
	for e in [["Format", fmt], ["Size", size_opt], ["Range", rng], ["Quality", qbox], ["", aud], ["Output", obox]]:
		g.add_child(UI.label(String(e[0]), UI.TEXT))
		g.add_child(e[1] as Control)
	g.add_child(UI.label("", UI.TEXT))
	g.add_child(note)
	fmt.item_selected.connect(func(i: int) -> void:
		_fix_export_path(out, String((Exporter.FORMATS[i] as Dictionary)["id"])))
	_exp_fields = {"format": fmt, "size": size_opt, "range": rng, "crf": crf, "audio": aud, "out": out, "note": note}
	_exp_dialog.confirmed.connect(_start_export)
	add_child(_exp_dialog)


func _fix_export_path(out: LineEdit, fmt_id: String) -> void:
	var fi := Exporter.format_info(fmt_id)
	if fmt_id == "png":
		out.text = out.text.get_basename() if out.text.get_extension() != "" else out.text
	elif out.text != "":
		out.text = out.text.get_basename() + "." + String(fi["ext"])


# ======================================================================================================================
# Small helpers used by the panels
# ======================================================================================================================

func status(text: String) -> void:
	if _status != null:
		_status.text = text


func fps() -> float:
	return float(seq["fps"]) if not seq.is_empty() else 30.0


func get_theme_icon_safe(icon_name: String) -> Texture2D:
	if Engine.is_editor_hint():
		var et := EditorInterface.get_editor_theme()
		if et != null and et.has_icon(icon_name, "EditorIcons"):
			return et.get_icon(icon_name, "EditorIcons")
	return null


func message(text: String) -> void:
	_msg.dialog_text = text
	_msg.popup_centered()


func _sync_seq() -> void:
	seq = doc.seq() if doc.current_seq != 0 else {}


func selected_clips() -> Array:
	var out: Array = []
	if seq.is_empty():
		return out
	for id in sel:
		var c := doc.find_clip(seq, int(id))
		if not c.is_empty():
			out.append(c)
	return out


func project_media_selection() -> Array:
	return project_panel.selected_media_ids() if project_panel != null else []


func project_selection_changed() -> void:
	project_panel.update_info()
	meta_form.refresh()


func set_tool(t: String) -> void:
	tool = t
	for k in _tool_btns:
		(_tool_btns[k] as Button).set_pressed_no_signal(k == t)
	var names := {"select": "Selection", "trackfwd": "Track Select Forward", "ripple": "Ripple Edit", "razor": "Razor", "slip": "Slip", "pen": "Pen (markers)", "hand": "Hand", "type": "Type"}
	status("%s tool" % String(names.get(t, t)))
	if timeline != null:
		timeline.queue_redraw()


# ======================================================================================================================
# Refreshing
# ======================================================================================================================

func refresh_all() -> void:
	if timeline == null:
		return
	_sync_seq()
	var title := String(doc.name) if project_path != "" or not doc.media.is_empty() else "Untitled"
	_title_label.text = title + (" *" if dirty else "")
	_tl_tabs.set_title(0, "Timeline: %s" % (String(seq["name"]) if not seq.is_empty() else "(no sequences)"))
	project_panel.refresh()
	project_panel.update_info()
	timeline.refresh()
	for f in [props_form, effect_form, text_form, graphics_form, mixer_form, meta_form]:
		(f as Forms.Form).refresh()
	_refresh_program()
	_refresh_source()
	if seq.is_empty():
		meter.reset()


func changed(kind: String = "clips") -> void:
	dirty = true
	_title_label.text = String(doc.name if project_path != "" or not doc.media.is_empty() else "Untitled") + " *"
	_sync_seq()
	timeline.refresh()
	_refresh_program()
	for f in [props_form, effect_form, text_form, mixer_form]:
		(f as Forms.Form).refresh()
	if kind == "project":
		project_panel.refresh()
		project_panel.update_info()
	_audio_restart = true
	_update_meter()


func _refresh_program() -> void:
	if program == null:
		return
	program.fps = fps()
	if seq.is_empty():
		program.stage.set_canvas(Vector2(1920, 1080))
		program.stage.render([])
		program.set_time(0.0, 0.0)
		program.set_marks(-1.0, -1.0)
		return
	program.stage.set_canvas(Vector2(float(seq["w"]), float(seq["h"])))
	program.stage.render(compose(time, playing))
	program.set_time(time, doc.seq_duration(seq))
	program.set_marks(float(seq["mark_in"]), float(seq["mark_out"]))
	program.scrub.dur = maxf(doc.seq_duration(seq), 0.001)


func _refresh_source() -> void:
	if source == null:
		return
	var m := doc.find_media(_src_id)
	if m.is_empty():
		source.stage.empty_text = "(no clips)"
		source.stage.render([])
		source.set_time(0.0, 0.0)
		source.set_marks(-1.0, -1.0)
		return
	source.fps = maxf(1.0, float(m.get("fps", 30.0)))
	var items: Array = []
	if String(m["kind"]) == "audio":
		source.stage.empty_text = "Audio: %s" % String(m["name"])
		source.stage.set_canvas(Vector2(1280, 720))
	else:
		source.stage.empty_text = ""
		source.stage.set_canvas(Vector2(maxf(16.0, float(m["w"])), maxf(9.0, float(m["h"]))))
		var tex: Texture2D = media.frame(m, _src_t, _src_playing)
		if tex != null:
			items.append({"type": "tex", "tex": tex, "x": 0.0, "y": 0.0, "scale": 1.0, "rot": 0.0, "opacity": 1.0})
	source.stage.render(items)
	source.set_time(_src_t, float(m["dur"]))
	source.set_marks(_src_in, _src_out)


# ======================================================================================================================
# Composing a frame
# ======================================================================================================================

static func fade_factor(c: Dictionary, t: float) -> float:
	var f := 1.0
	var fi := float(c["fade_in"])
	var fo := float(c["fade_out"])
	if fi > 0.0 and t - float(c["start"]) < fi:
		f *= clampf((t - float(c["start"])) / fi, 0.0, 1.0)
	if fo > 0.0 and Doc.clip_end(c) - t < fo:
		f *= clampf((Doc.clip_end(c) - t) / fo, 0.0, 1.0)
	return f


## The render items for time `t`, bottom layer first. `full` decodes video at full size (frame export).
func compose(t: float, playing_now: bool, full: bool = false) -> Array:
	var items: Array = []
	if seq.is_empty():
		return items
	var now := Time.get_ticks_msec()
	var allow_decode := full or playing_now or now - _last_decode_msec > 70
	for i in range(1, int(seq["vtracks"]) + 1):
		var track := "V%d" % i
		if bool(Doc.track_state(seq, track)["hidden"]):
			continue
		var c := doc.clip_at(seq, track, t)
		if c.is_empty() or not bool(c["enabled"]):
			continue
		var it := {"x": float(c["x"]), "y": float(c["y"]), "scale": float(c["scale"]), "rot": float(c["rot"]),
			"opacity": float(c["opacity"]) * fade_factor(c, t), "bright": float(c["bright"]), "contrast": float(c["contrast"]), "sat": float(c["sat"]),
			"fx": c.get("fx", []), "t": t - float(c["start"])}
		match String(c["kind"]):
			"video", "image":
				var m := doc.find_media(int(c["media"]))
				if m.is_empty() or bool(m.get("offline", false)):
					items.append(_offline_item(it))
					continue
				var tex: Texture2D = null
				if String(c["kind"]) == "image":
					tex = media.image_texture(m)
				elif full:
					tex = media.frame_full(m, Doc.source_time(c, t))
				elif allow_decode:
					tex = media.frame(m, Doc.source_time(c, t), playing_now)
					if not playing_now:
						_last_decode_msec = Time.get_ticks_msec()
				else:
					tex = media.frame(m, Doc.source_time(c, t), true)
					_refresh_pending = true
				if tex == null:
					continue
				it["type"] = "tex"
				it["tex"] = tex
			"matte":
				it["type"] = "matte"
				it["color"] = String(c["color"])
			"title":
				it["type"] = "title"
				it["text"] = String(c["text"])
				it["size"] = int(c["size"])
				it["color"] = String(c["color"])
				var odef := _opening_def_of(c)
				var idef := _intro_def_of(c)
				if not odef.is_empty():
					it["opening_def"] = odef
					it["sub"] = String(c.get("sub", ""))
				elif not idef.is_empty():
					it["intro_def"] = idef
					it["sub"] = String(c.get("sub", ""))
			_:
				continue
		items.append(it)
	return items


func _offline_item(base: Dictionary) -> Dictionary:
	var it := base.duplicate()
	it["type"] = "title"
	it["text"] = "Media Offline"
	it["size"] = 64
	it["color"] = "#e0534a"
	return it


# ======================================================================================================================
# Playback
# ======================================================================================================================

func set_time(t: float, keep_play: bool = true) -> void:
	var f := fps()
	t = maxf(0.0, t)
	if not playing:
		t = Doc.snap_time(t, f)
	time = t
	_audio_restart = true
	_refresh_program()
	timeline.queue_redraw()
	_update_meter()
	if not keep_play and playing:
		toggle_play()


func toggle_play() -> void:
	if seq.is_empty():
		return
	playing = not playing
	rate = 1.0
	if playing:
		if time >= doc.seq_duration(seq) - 0.001:
			time = 0.0
		_meter_hist.clear()
		_meter_int_sum = 0.0
		_meter_int_n = 0
		_meter_tp = -INF
		_audio_restart = true
	else:
		_stop_players()
	program.set_playing(playing)
	_refresh_program()


func shuttle(dir: int) -> void:
	if seq.is_empty():
		return
	if not playing:
		playing = true
		rate = float(dir)
		program.set_playing(true)
		_audio_restart = true
	elif signi(int(rate)) == dir:
		rate = minf(8.0, absf(rate) * 2.0) * float(dir)
	else:
		rate = float(dir)
	_audio_restart = true


func _stop_players() -> void:
	for id in _players:
		var p: AudioStreamPlayer = _players[id]
		if is_instance_valid(p) and p.playing:
			p.stop()


func _sync_audio() -> void:
	if not playing or rate <= 0.0 or _master_mute:
		_stop_players()
		_audio_restart = false
		return
	var any_solo := false
	for i in range(1, int(seq["atracks"]) + 1):
		if bool(Doc.track_state(seq, "A%d" % i)["solo"]):
			any_solo = true
	var active: Dictionary = {}
	for i2 in range(1, int(seq["atracks"]) + 1):
		var track := "A%d" % i2
		var st := Doc.track_state(seq, track)
		if bool(st["mute"]) or (any_solo and not bool(st["solo"])):
			continue
		var c := doc.clip_at(seq, track, time)
		if c.is_empty() or not bool(c["enabled"]):
			continue
		var stream := media.audio_stream(int(c["media"]))
		if stream == null:
			continue
		var id := int(c["id"])
		active[id] = true
		var p: AudioStreamPlayer = _players.get(id)
		if p == null or not is_instance_valid(p):
			p = AudioStreamPlayer.new()
			add_child(p)
			_players[id] = p
		p.stream = stream
		p.volume_db = linear_to_db(maxf(float(c["volume"]) * float(st["gain"]) * fade_factor(c, time), 0.00001))
		p.pitch_scale = clampf(float(c["speed"]), 0.05, 8.0)
		if _audio_restart or not p.playing:
			p.play(Doc.source_time(c, time))
	for id2 in _players.keys():
		if not active.has(id2):
			var p2: AudioStreamPlayer = _players[id2]
			if is_instance_valid(p2) and p2.playing:
				p2.stop()
	_audio_restart = false


func _process(dt: float) -> void:
	if media == null:
		return
	for mid in media.poll():
		project_panel.refresh()
		timeline.queue_redraw()
		_refresh_pending = true
	if not is_visible_in_tree():
		return
	if playing:
		time += dt * rate
		var end := doc.seq_duration(seq)
		var out_t := float(seq["mark_out"]) if float(seq["mark_out"]) > 0.0 else end
		if time >= out_t or time < 0.0:
			time = clampf(time, 0.0, out_t)
			toggle_play()
		else:
			_sync_audio()
			_refresh_program()
			timeline.follow(time)
			timeline.queue_redraw()
			_update_meter(dt)
	elif meter != null and (meter.level_l > -89.0 or meter.hold_l > -89.0):
		meter.set_levels(maxf(meter.level_l - 60.0 * dt, -90.0), maxf(meter.level_r - 60.0 * dt, -90.0))
	if _src_playing:
		var m := doc.find_media(_src_id)
		_src_t += dt
		if m.is_empty() or _src_t >= float(m["dur"]):
			_stop_src()
		_refresh_source()
	if _refresh_pending and not playing and Time.get_ticks_msec() - _last_decode_msec > 80:
		_refresh_pending = false
		_refresh_program()
		_refresh_source()
	if not _exp.is_empty():
		_poll_export()


func _update_meter(dt: float = 0.0) -> void:
	if meter == null or seq.is_empty():
		return
	var l := 0.0
	var r := 0.0
	var any_solo := false
	for i in range(1, int(seq["atracks"]) + 1):
		if bool(Doc.track_state(seq, "A%d" % i)["solo"]):
			any_solo = true
	for i2 in range(1, int(seq["atracks"]) + 1):
		var track := "A%d" % i2
		var st := Doc.track_state(seq, track)
		if bool(st["mute"]) or (any_solo and not bool(st["solo"])):
			continue
		var c := doc.clip_at(seq, track, time)
		if c.is_empty() or not bool(c["enabled"]):
			continue
		var pk := media.peaks(int(c["media"]))
		if pk.is_empty():
			continue
		var idx := int(Doc.source_time(c, time) * MediaLib.PEAK_RATE)
		var pl: PackedFloat32Array = pk["l"]
		var pr: PackedFloat32Array = pk["r"]
		if idx >= 0 and idx < pl.size():
			var g := float(c["volume"]) * float(st["gain"]) * fade_factor(c, time)
			l += pl[idx] * g
			r += pr[idx] * g
	var ldb := 20.0 * log(maxf(l, 0.00003)) / log(10.0)
	var rdb := 20.0 * log(maxf(r, 0.00003)) / log(10.0)
	if not playing:
		# a parked playhead shows the level there, then falls
		meter.set_levels(ldb, rdb)
		return
	meter.set_levels(ldb, rdb)
	var ms := ((l * l + r * r) * 0.5) * 0.25
	_meter_hist.append([ms, dt])
	var win_m := 0.0
	var span_m := 0.0
	var win_s := 0.0
	var span_s := 0.0
	for i3 in range(_meter_hist.size() - 1, -1, -1):
		var e: Array = _meter_hist[i3]
		if span_s < 3.0:
			win_s += float(e[0]) * float(e[1])
			span_s += float(e[1])
		if span_m < 0.4:
			win_m += float(e[0]) * float(e[1])
			span_m += float(e[1])
		if span_s >= 3.0:
			break
	while _meter_hist.size() > 400:
		_meter_hist.pop_front()
	var to_lufs := func(p: float) -> float: return -0.691 + 10.0 * log(maxf(p, 1e-10)) / log(10.0)
	meter.lufs_m = to_lufs.call(win_m / maxf(span_m, 0.001)) as float
	meter.lufs_s = to_lufs.call(win_s / maxf(span_s, 0.001)) as float
	if to_lufs.call(ms) as float > -70.0:
		_meter_int_sum += ms
		_meter_int_n += 1
	if _meter_int_n > 0:
		meter.lufs_i = to_lufs.call(_meter_int_sum / _meter_int_n) as float
	_meter_tp = maxf(_meter_tp, maxf(ldb, rdb))
	meter.tp = _meter_tp


# --- source monitor ----------------------------------------------------------------------------------------------------------------------------

func open_source(id: int) -> void:
	var m := doc.find_media(id)
	if m.is_empty():
		return
	_stop_src()
	_src_id = id
	_src_t = 0.0
	_src_in = -1.0
	_src_out = -1.0
	_src_tabs.select(0)
	_refresh_source()
	status("Source: %s" % String(m["name"]))


func _stop_src() -> void:
	_src_playing = false
	if _src_player != null:
		_src_player.stop()
	if source != null:
		source.set_playing(false)


func _source_action(act: String) -> void:
	var m := doc.find_media(_src_id)
	if m.is_empty():
		return
	var f := maxf(1.0, float(m.get("fps", 30.0)))
	match act:
		"play":
			if _src_playing:
				_stop_src()
			else:
				_src_playing = true
				source.set_playing(true)
				if _src_t >= float(m["dur"]) - 0.05:
					_src_t = maxf(_src_in, 0.0)
				var st := media.audio_stream(_src_id)
				if st != null and not _master_mute:
					_src_player.stream = st
					_src_player.play(_src_t)
		"mark_in":
			_src_in = Doc.snap_time(_src_t, f)
			if _src_out >= 0.0 and _src_out <= _src_in:
				_src_out = -1.0
		"mark_out":
			_src_out = Doc.snap_time(_src_t, f)
			if _src_in >= 0.0 and _src_in >= _src_out:
				_src_in = -1.0
		"go_start":
			_src_t = maxf(_src_in, 0.0)
		"go_end":
			_src_t = _src_out if _src_out >= 0.0 else float(m["dur"])
		"step_back":
			_src_t = maxf(0.0, _src_t - 1.0 / f)
		"step_fwd":
			_src_t = minf(float(m["dur"]), _src_t + 1.0 / f)
		"insert", "overwrite":
			var a := maxf(_src_in, 0.0)
			var b := _src_out if _src_out > a else float(m["dur"])
			place_media(_src_id, "V1", time, a, b, act == "insert")
	_refresh_source()


func _program_action(act: String) -> void:
	match act:
		"play":
			toggle_play()
		"mark_in":
			do_action("mark_in")
		"mark_out":
			do_action("mark_out")
		"go_start":
			do_action("go_in")
		"go_end":
			do_action("go_out")
		"step_back":
			set_time(time - 1.0 / fps())
		"step_fwd":
			set_time(time + 1.0 / fps())
		"export_frame":
			do_action("export_frame")


# ======================================================================================================================
# Undo
# ======================================================================================================================

func begin_edit() -> void:
	_undo.append(doc.to_json())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()
	_last_key = ""
	dirty = true


func _coalesce(key: String) -> void:
	var now := Time.get_ticks_msec()
	if key != _last_key or now - _last_msec > 700:
		begin_edit()
		_last_key = key
	_last_msec = now


func undo() -> void:
	if _undo.is_empty():
		status("Nothing to undo")
		return
	_redo.append(doc.to_json())
	_restore(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		status("Nothing to redo")
		return
	_undo.append(doc.to_json())
	_restore(_redo.pop_back())


func _restore(json: String) -> void:
	doc.from_json(json)
	_sync_seq()
	var keep: Array = []
	for id in sel:
		if not seq.is_empty() and not doc.find_clip(seq, int(id)).is_empty():
			keep.append(id)
	sel = keep
	_last_key = ""
	dirty = true
	_audio_restart = true
	refresh_all()


# ======================================================================================================================
# Selection
# ======================================================================================================================

func select_ids(ids: Array, add: bool) -> void:
	if not add:
		sel = []
	for id in ids:
		if not sel.has(int(id)):
			sel.append(int(id))
	_on_selection()


func select_clip(c: Dictionary, add: bool, with_link: bool) -> void:
	var ids: Array = [int(c["id"])]
	if with_link and int(c["link"]) != 0 and not doc.find_clip(seq, int(c["link"])).is_empty():
		ids.append(int(c["link"]))
	if add and sel.has(int(c["id"])):
		for id in ids:
			sel.erase(id)
	else:
		if not add:
			sel = []
		for id2 in ids:
			if not sel.has(id2):
				sel.append(id2)
	_on_selection()


func select_forward(c: Dictionary, all_tracks: bool) -> void:
	var ids: Array = []
	for o in seq["clips"]:
		var d: Dictionary = o
		if float(d["start"]) >= float(c["start"]) - 0.000001 and (all_tracks or String(d["track"]) == String(c["track"])):
			ids.append(int(d["id"]))
	select_ids(ids, false)


func _on_selection() -> void:
	timeline.queue_redraw()
	for f in [props_form, effect_form, text_form, graphics_form]:
		(f as Forms.Form).refresh()
	meta_form.refresh()
	selection_changed.emit()
	var cs := selected_clips()
	if cs.size() == 1:
		var c: Dictionary = cs[0]
		status("%s on %s, %s long" % [String(c["name"]), String(c["track"]), Doc.timecode(float(c["dur"]), fps())])


# ======================================================================================================================
# Editing
# ======================================================================================================================

func set_prop(key: String, val: Variant) -> void:
	var clips := selected_clips()
	if clips.is_empty():
		return
	_coalesce("prop:" + key)
	for c in clips:
		var d: Dictionary = c
		match key:
			"speed":
				_apply_speed(d, float(val))
				var lk := doc.find_clip(seq, int(d["link"]))
				if not lk.is_empty():
					_apply_speed(lk, float(val))
			"size":
				d[key] = int(val)
			"enabled":
				d[key] = bool(val)
				var lk2 := doc.find_clip(seq, int(d["link"]))
				if not lk2.is_empty():
					lk2[key] = bool(val)
			"fade_in", "fade_out":
				d[key] = clampf(float(val), 0.0, float(d["dur"]))
			_:
				d[key] = val
	changed("clips")


func _apply_speed(c: Dictionary, v: float) -> void:
	v = clampf(v, 0.05, 10.0)
	if String(c["kind"]) in ["video", "audio"]:
		var m := doc.find_media(int(c["media"]))
		var src_len := float(c["dur"]) * float(c["speed"])
		var nd := src_len / v
		if not m.is_empty():
			nd = minf(nd, (float(m["dur"]) - float(c["in"])) / v)
		c["dur"] = maxf(1.0 / fps(), Doc.snap_time(nd, fps()))
	c["speed"] = v


func reset_props(keys: Array) -> void:
	var clips := selected_clips()
	if clips.is_empty():
		return
	begin_edit()
	var defaults := {"x": 0.0, "y": 0.0, "scale": 1.0, "rot": 0.0, "opacity": 1.0, "volume": 1.0, "fade_in": 0.0, "fade_out": 0.0, "bright": 0.0, "contrast": 1.0, "sat": 1.0}
	for c in clips:
		for k in keys:
			if defaults.has(k):
				(c as Dictionary)[k] = defaults[k]
	changed("clips")
	effect_form._sig = "?"
	effect_form.refresh()


func set_track_prop(track: String, key: String, val: Variant) -> void:
	if seq.is_empty():
		return
	_coalesce("track:%s:%s" % [track, key])
	Doc.track_state(seq, track)[key] = val
	changed("tracks")


## Adds a Sci-Fi / Horror / Psychological effect to a clip (or clears them all).
func _fx_apply_to_clip(d: Dictionary, id: String) -> void:
	if not Fx.kind_supported(String(d["kind"])):
		status("Effects work on video, picture and colour matte clips.")
		return
	if not d.has("fx"):
		d["fx"] = []
	var list: Array = d["fx"]
	if id == "fx_clear":
		list.clear()
		return
	var eid := id.substr(3)
	for inst in list:
		if String((inst as Dictionary)["id"]) == eid:
			(inst as Dictionary)["on"] = true
			return
	list.append(Fx.new_instance(eid))


func _fx_instances(id: String) -> Array:
	var out: Array = []
	for c in selected_clips():
		for inst in ((c as Dictionary).get("fx", []) as Array):
			if String((inst as Dictionary)["id"]) == id:
				out.append(inst)
	return out


func set_fx_param(id: String, k: int, val: float) -> void:
	if selected_clips().is_empty():
		return
	_coalesce("fx:%s:%d" % [id, k])
	for inst in _fx_instances(id):
		var p: Array = (inst as Dictionary)["p"]
		while p.size() <= k:
			p.append(0.0)
		p[k] = val
	changed("clips")


func set_fx_on(id: String, on: bool) -> void:
	begin_edit()
	for inst in _fx_instances(id):
		(inst as Dictionary)["on"] = on
	changed("clips")


func remove_fx(id: String) -> void:
	begin_edit()
	for c in selected_clips():
		var list: Array = (c as Dictionary).get("fx", [])
		for i in range(list.size() - 1, -1, -1):
			if String((list[i] as Dictionary)["id"]) == id:
				list.remove_at(i)
	changed("clips")
	effect_form._sig = "?"
	effect_form.refresh()


## An effect dragged from the Effects tab and dropped on a clip. If that clip is part of the selection the effect goes
## to every selected clip that can take it, otherwise only to the clip it was dropped on (which becomes selected).
func drop_effect(fx_id: String, clip_id: int) -> void:
	var c := doc.find_clip(seq, clip_id)
	if c.is_empty():
		return
	var targets: Array = []
	if sel.has(clip_id):
		targets = selected_clips()
	else:
		select_clip(c, false, false)
		targets = [c]
	begin_edit()
	var n := 0
	for t in targets:
		var d: Dictionary = t
		if Fx.kind_supported(String(d["kind"])):
			_fx_apply_to_clip(d, "fx:" + fx_id)
			n += 1
	changed("clips")
	effect_form._sig = "?"
	effect_form.refresh()
	var nm := String(Fx.def(fx_id).get("name", fx_id))
	status("Added %s to %d clip%s" % [nm, n, "" if n == 1 else "s"])


## A basic effect box (Brightness, Black & White, fades, gain...) dropped on a clip: select it, then apply.
func drop_basic_effect(id: String, clip_id: int) -> void:
	var c := doc.find_clip(seq, clip_id)
	if c.is_empty():
		return
	if not sel.has(clip_id):
		select_clip(c, false, false)
	apply_effect(id)


func apply_effect(id: String) -> void:
	var clips := selected_clips()
	if clips.is_empty():
		status("Select a clip on the timeline first.")
		return
	begin_edit()
	for c in clips:
		var d: Dictionary = c
		var visual := String(d["kind"]) != "audio"
		if id.begins_with("fx:") or id == "fx_clear":
			_fx_apply_to_clip(d, id)
			continue
		match id:
			"bright_up":
				if visual:
					d["bright"] = clampf(float(d["bright"]) + 0.2, -1.0, 1.0)
			"bright_down":
				if visual:
					d["bright"] = clampf(float(d["bright"]) - 0.2, -1.0, 1.0)
			"contrast_up":
				if visual:
					d["contrast"] = clampf(float(d["contrast"]) + 0.25, 0.0, 3.0)
			"contrast_down":
				if visual:
					d["contrast"] = clampf(float(d["contrast"]) - 0.25, 0.0, 3.0)
			"bw":
				if visual:
					d["sat"] = 0.0
			"sat_up":
				if visual:
					d["sat"] = clampf(float(d["sat"]) + 0.5, 0.0, 3.0)
			"clear_color":
				d["bright"] = 0.0
				d["contrast"] = 1.0
				d["sat"] = 1.0
			"fade_in":
				d["fade_in"] = minf(1.0, float(d["dur"]))
			"fade_out":
				d["fade_out"] = minf(1.0, float(d["dur"]))
			"fade_both":
				d["fade_in"] = minf(1.0, float(d["dur"]) * 0.5)
				d["fade_out"] = minf(1.0, float(d["dur"]) * 0.5)
			"gain_up":
				if String(d["kind"]) == "audio":
					d["volume"] = float(d["volume"]) * 1.9953
			"gain_down":
				if String(d["kind"]) == "audio":
					d["volume"] = float(d["volume"]) * 0.5012
			"gain_mute":
				if String(d["kind"]) == "audio":
					d["volume"] = 0.0
			"gain_reset":
				if String(d["kind"]) == "audio":
					d["volume"] = 1.0
	changed("clips")
	effect_form._sig = "?"
	effect_form.refresh()
	status("Applied")


func delete_selection(ripple: bool) -> void:
	var clips := selected_clips()
	if clips.is_empty():
		return
	begin_edit()
	var ids: Array = []
	for c in clips:
		ids.append(int((c as Dictionary)["id"]))
	_remove_clips(ids, ripple)
	sel = []
	changed("clips")
	_on_selection()


func _remove_clips(ids: Array, ripple: bool) -> void:
	var list: Array = []
	for id in ids:
		var c := doc.find_clip(seq, int(id))
		if not c.is_empty():
			list.append(c)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["start"]) > float(b["start"]))
	for c2 in list:
		var d: Dictionary = c2
		seq["clips"].erase(d)
		var lk := doc.find_clip(seq, int(d["link"]))
		if not lk.is_empty() and not ids.has(int(lk["id"])):
			lk["link"] = 0
		if ripple:
			doc.shift_after(seq, [String(d["track"])], Doc.clip_end(d) - 0.000001, -float(d["dur"]))


func _split_clip(c: Dictionary, t: float) -> int:
	var rid := doc.split(seq, int(c["id"]), t)
	if rid == 0:
		return 0
	var partner := doc.find_clip(seq, int(c["link"]))
	if not partner.is_empty():
		var pr := doc.split(seq, int(partner["id"]), t)
		if pr != 0:
			doc.find_clip(seq, rid)["link"] = pr
			doc.find_clip(seq, pr)["link"] = rid
	return rid


func razor_at(t: float, id: int, all_tracks: bool) -> void:
	begin_edit()
	var n := 0
	if all_tracks:
		for o in (seq["clips"] as Array).duplicate():
			var d: Dictionary = o
			if not bool(Doc.track_state(seq, String(d["track"]))["lock"]) and t > float(d["start"]) and t < Doc.clip_end(d):
				if _split_clip(d, t) != 0:
					n += 1
	else:
		var c := doc.find_clip(seq, id)
		if not c.is_empty() and _split_clip(c, t) != 0:
			n = 1
	if n == 0:
		_undo.pop_back()
	changed("clips")


func split_at_playhead() -> void:
	if seq.is_empty():
		return
	begin_edit()
	var targets := selected_clips()
	if targets.is_empty():
		for o in seq["clips"]:
			var d: Dictionary = o
			if time > float(d["start"]) and time < Doc.clip_end(d) and not bool(Doc.track_state(seq, String(d["track"]))["lock"]):
				targets.append(d)
	var n := 0
	var ids: Array = []
	for c in targets:
		ids.append(int((c as Dictionary)["id"]))
	for id in ids:
		var c2 := doc.find_clip(seq, int(id))
		if not c2.is_empty() and _split_clip(c2, time) != 0:
			n += 1
	if n == 0:
		_undo.pop_back()
		status("The playhead is not over a clip.")
	changed("clips")


func _insert_gap(at: float, dur: float) -> void:
	for o in (seq["clips"] as Array).duplicate():
		var d: Dictionary = o
		if at > float(d["start"]) and at < Doc.clip_end(d):
			_split_clip(d, at)
	var tracks: Array = Doc.track_names(seq)
	doc.shift_after(seq, tracks, at - 0.000001, dur)


func _remove_range(a: float, b: float, ripple: bool) -> void:
	for o in (seq["clips"] as Array).duplicate():
		var d: Dictionary = o
		if bool(Doc.track_state(seq, String(d["track"]))["lock"]):
			continue
		if a > float(d["start"]) and a < Doc.clip_end(d):
			_split_clip(d, a)
	for o2 in (seq["clips"] as Array).duplicate():
		var d2: Dictionary = o2
		if b > float(d2["start"]) and b < Doc.clip_end(d2) and not bool(Doc.track_state(seq, String(d2["track"]))["lock"]):
			_split_clip(d2, b)
	var kill: Array = []
	for o3 in seq["clips"]:
		var d3: Dictionary = o3
		if float(d3["start"]) >= a - 0.000001 and Doc.clip_end(d3) <= b + 0.000001 and not bool(Doc.track_state(seq, String(d3["track"]))["lock"]):
			kill.append(d3)
	for k in kill:
		seq["clips"].erase(k)
	if ripple:
		doc.shift_after(seq, Doc.track_names(seq), b - 0.000001, -(b - a))


func add_marker(t: float) -> void:
	if seq.is_empty():
		return
	begin_edit()
	seq["markers"].append({"t": t, "name": "Marker"})
	changed("markers")
	status("Marker added at %s" % Doc.timecode(t, fps()))


func link_toggle() -> void:
	var cs := selected_clips()
	if cs.is_empty():
		return
	begin_edit()
	var any_linked := false
	for c in cs:
		if int((c as Dictionary)["link"]) != 0:
			any_linked = true
	if any_linked:
		for c2 in cs:
			var d: Dictionary = c2
			var lk := doc.find_clip(seq, int(d["link"]))
			if not lk.is_empty():
				lk["link"] = 0
			d["link"] = 0
		status("Unlinked")
	elif cs.size() == 2:
		(cs[0] as Dictionary)["link"] = int((cs[1] as Dictionary)["id"])
		(cs[1] as Dictionary)["link"] = int((cs[0] as Dictionary)["id"])
		status("Linked")
	else:
		_undo.pop_back()
		status("Select exactly two clips to link them.")
	changed("clips")


func copy_selection(cut: bool) -> void:
	var cs := selected_clips()
	if cs.is_empty():
		return
	var origin := 1e9
	for c in cs:
		origin = minf(origin, float((c as Dictionary)["start"]))
	_clipboard = []
	for c2 in cs:
		var cp := (c2 as Dictionary).duplicate(true)
		cp["start"] = float(cp["start"]) - origin
		_clipboard.append(cp)
	status("%d clip%s copied" % [cs.size(), "" if cs.size() == 1 else "s"])
	if cut:
		delete_selection(false)


func paste() -> void:
	if _clipboard.is_empty() or seq.is_empty():
		return
	begin_edit()
	var remap: Dictionary = {}
	var fresh: Array = []
	for c in _clipboard:
		var n := (c as Dictionary).duplicate(true)
		remap[int(n["id"])] = doc.new_id()
		n["id"] = remap[int(n["id"])]
		fresh.append(n)
	sel = []
	for n2 in fresh:
		var d: Dictionary = n2
		d["link"] = int(remap.get(int(d["link"]), 0))
		d["start"] = float(d["start"]) + time
		doc.place(seq, d)
		sel.append(int(d["id"]))
	changed("clips")
	_on_selection()


func do_speed(pct: int) -> void:
	var cs := selected_clips()
	if cs.is_empty():
		return
	set_prop("speed", float(pct) / 100.0)


# --- placing media -------------------------------------------------------------------------------------------------------------------------------

func _new_sequence_for(m: Dictionary) -> void:
	var w := 1920
	var h := 1080
	var f := 30.0
	if String(m["kind"]) in ["video", "image"] and int(m["w"]) > 0:
		w = int(m["w"]) - int(m["w"]) % 2
		h = int(m["h"]) - int(m["h"]) % 2
		if String(m["kind"]) == "video" and float(m.get("fps", 0.0)) > 0.0:
			f = float(m["fps"])
	doc.new_sequence(String(m["name"]).get_basename(), w, h, f)
	_sync_seq()
	timeline.pps = 60.0


var _placed_v := ""
var _placed_a := ""


func drop_media(ids: Array, track: String, start: float) -> void:
	if ids.is_empty():
		return
	begin_edit()
	_placed_v = ""
	_placed_a = ""
	var t := start
	var first := true
	for id in ids:
		var m := doc.find_media(int(id))
		if m.is_empty():
			continue
		if seq.is_empty():
			_new_sequence_for(m)
		var tr := track
		if tr.begins_with("+") and not first:
			if String(m["kind"]) != "audio":
				tr = _placed_v if _placed_v != "" else "+top"
			else:
				tr = _placed_a if _placed_a != "" else "+bottom"
		var span := _place(int(id), tr, t, 0.0, float(m["dur"]) if String(m["kind"]) != "image" else Doc.STILL_LENGTH, false, not first)
		t += span
		first = false
	changed("clips")
	if doc.seq_duration(seq) * timeline.pps > timeline.size.x - 160.0:
		timeline.zoom_fit()
	refresh_all()


func place_media(id: int, track: String, start: float, a: float, b: float, insert: bool) -> void:
	var m := doc.find_media(id)
	if m.is_empty():
		return
	begin_edit()
	if seq.is_empty():
		_new_sequence_for(m)
	_place(id, track, start, a, b, insert, false)
	changed("clips")
	refresh_all()


## Returns the length that was placed.
func _place(id: int, track: String, start: float, a: float, b: float, insert: bool, keep_sel: bool) -> float:
	var m := doc.find_media(id)
	var kind := String(m["kind"])
	var dur := maxf(1.0 / fps(), b - a)
	start = Doc.snap_time(start, fps())
	dur = Doc.snap_time(dur, fps())
	var wants_v := kind != "audio"
	var vt := ""
	var at := ""
	if wants_v:
		vt = resolve_track(track if (track.begins_with("+") or Doc.is_video_track(track)) else "V1", true)
		if bool(m.get("audio", false)) and kind == "video":
			at = "A" + vt.substr(1)
			if int(vt.substr(1)) > int(seq["atracks"]):
				at = "A1"
			at = resolve_track(at, false)
	else:
		at = resolve_track(track if (track.begins_with("+") or not Doc.is_video_track(track)) else ("A1" if int(seq["atracks"]) > 0 else "+bottom"), false)
	if insert:
		_insert_gap(start, dur)
	if vt != "":
		_placed_v = vt
	if at != "":
		_placed_a = at
	var new_ids: Array = []
	var cv: Dictionary = {}
	if kind == "video" or kind == "image":
		cv = doc.make_clip(seq, kind, vt, start, dur, id)
		cv["in"] = a if kind == "video" else 0.0
		doc.place(seq, cv)
		new_ids.append(int(cv["id"]))
	if kind == "audio" or (kind == "video" and bool(m.get("audio", false))):
		var ca := doc.make_clip(seq, "audio", at, start, dur, id)
		ca["in"] = a
		doc.place(seq, ca)
		new_ids.append(int(ca["id"]))
		if not cv.is_empty():
			cv["link"] = int(ca["id"])
			ca["link"] = int(cv["id"])
	if not keep_sel:
		sel = new_ids
	else:
		sel.append_array(new_ids)
	media.request_audio(m)
	media.request_proxy(m)
	return dur


func add_preset(preset_name: String) -> void:
	var pd: Dictionary = {}
	for p in Panels.PRESETS:
		if String((p as Dictionary)["name"]) == preset_name:
			pd = p
	if pd.is_empty():
		return
	if seq.is_empty():
		doc.new_sequence("Sequence 01", 1920, 1080, 30.0)
		_sync_seq()
	var track := "V%d" % int(seq["vtracks"])
	_add_generated(pd, track, time)


# --- intros, presets and dropped files: dragging onto the timeline adds the clip ----------------------------------------------------------

func _intro_def_of(c: Dictionary) -> Dictionary:
	var id := String(c.get("intro", ""))
	if id == "":
		return {}
	var d := Intros.find(id)
	if d.is_empty():
		d = c.get("intro_def", {})
	return d


func _opening_def_of(c: Dictionary) -> Dictionary:
	var id := String(c.get("opening", ""))
	if id == "":
		return {}
	var d := Openings.find(id)
	if d.is_empty():
		d = c.get("opening_def", {})
	return d


## Adds a video opening (Effects > Intros) as a clip: it fills the picture for its length and reveals the title.
func add_opening(id: String, track: String, t: float, text: String = "", sub_text: String = "") -> void:
	var d := Openings.find(id)
	if d.is_empty():
		return
	_ensure_sequence()
	begin_edit()
	track = resolve_track(track)
	var c := doc.make_clip(seq, "title", track, Doc.snap_time(t, fps()), Openings.duration(d))
	c["name"] = String(d["name"])
	c["opening"] = id
	c["text"] = "" if bool(d.get("notext", false)) else (text if text != "" else String(d.get("text", "Your Title")))
	c["sub"] = sub_text if sub_text != "" else String(d.get("sub", ""))
	c["size"] = int(d.get("size", 170))
	c["color"] = String(d.get("tc", "#ffffff"))
	c["fade_in"] = 0.0
	c["fade_out"] = 0.0
	doc.place(seq, c)
	sel = [int(c["id"])]
	changed("clips")
	_on_selection()
	_prop_tabs.select(2)
	status("Added intro \"%s\" at %s" % [String(d["name"]), Doc.timecode(float(c["start"]), fps())])


## Turns a drop target into a real track name. "+top" / "+bottom" make a new track of the item's kind at that edge of
## its group (this is how the timeline grows: drag onto the top or bottom edge); a name that does not exist yet
## (an empty timeline has no tracks) is created too.
func resolve_track(track: String, video: bool = true) -> String:
	if seq.is_empty():
		return track
	if track == "+top":
		return doc.insert_track(seq, video, true)
	if track == "+bottom":
		return doc.insert_track(seq, video, false)
	var is_v := Doc.is_video_track(track)
	var n := maxi(1, int(track.substr(1))) if track.length() > 1 else 1
	var key := "vtracks" if is_v else "atracks"
	while int(seq[key]) < n:
		doc.insert_track(seq, is_v, is_v)
	return "%s%d" % [track.substr(0, 1), n]


func _ensure_sequence() -> void:
	if seq.is_empty():
		doc.new_sequence("Sequence 01", 1920, 1080, 30.0)
		_sync_seq()


func add_intro(id: String, track: String, t: float, text: String = "", sub_text: String = "") -> void:
	var d := Intros.find(id)
	if d.is_empty():
		return
	_ensure_sequence()
	begin_edit()
	track = resolve_track(track)
	var c := doc.make_clip(seq, "title", track, Doc.snap_time(t, fps()), 5.0)
	c["name"] = String(d["name"])
	c["intro"] = id
	c["text"] = text if text != "" else String(d.get("text", "Your Title"))
	c["sub"] = sub_text if sub_text != "" else String(d.get("sub", ""))
	c["size"] = int(d.get("size", 150))
	c["color"] = String(d["c1"])
	c["fade_in"] = 0.0
	c["fade_out"] = 0.4
	doc.place(seq, c)
	sel = [int(c["id"])]
	changed("clips")
	_on_selection()
	_prop_tabs.select(2)
	status("Added animated text \"%s\" at %s" % [String(d["name"]), Doc.timecode(float(c["start"]), fps())])


## A box from the Effects / Libraries tabs dropped on the timeline: it is added right there.
func drop_generated(kind: String, id: String, track: String, start: float) -> void:
	_ensure_sequence()
	if kind == "text":
		add_intro(id, track, start)
	elif kind == "opening":
		add_opening(id, track, start)
	elif kind == "preset":
		for p in Panels.PRESETS:
			if String((p as Dictionary)["name"]) == id:
				_add_generated(p, track, start)
				status("Added %s" % id)


func _add_text_file(path: String, track: String, t: float) -> void:
	var raw := FileAccess.get_file_as_string(path).strip_edges()
	if raw == "":
		return
	_ensure_sequence()
	begin_edit()
	track = resolve_track(track)
	var c := doc.make_clip(seq, "title", track, Doc.snap_time(t, fps()), 5.0)
	c["name"] = path.get_file().get_basename()
	c["text"] = raw.substr(0, 400)
	c["size"] = 72 if raw.length() > 60 else 110
	c["fade_in"] = 0.3
	c["fade_out"] = 0.3
	doc.place(seq, c)
	sel = [int(c["id"])]
	changed("clips")
	_on_selection()


## Files dragged in from the computer. Over the timeline they are added where you let go (text files become titles);
## anywhere else they are only imported into the project.
func _on_os_files_dropped(files: PackedStringArray) -> void:
	if not is_visible_in_tree() or timeline == null:
		return
	var mp: Vector2 = timeline.get_local_mouse_position()
	var over := Rect2(Vector2.ZERO, timeline.size).has_point(mp)
	var media_paths := PackedStringArray()
	var text_paths := PackedStringArray()
	for f in files:
		if Doc.kind_for_path(f) != "":
			media_paths.append(f)
		elif f.get_extension().to_lower() in ["txt", "md", "srt"]:
			text_paths.append(f)
	if not media_paths.is_empty():
		import_paths(media_paths)
	if not over:
		return
	var ids: Array = []
	var first_video := true
	for f2 in media_paths:
		var lp := ProjectSettings.localize_path(f2) if Engine.is_editor_hint() else f2
		var m := doc.media_for_path(lp)
		if not m.is_empty():
			if ids.is_empty():
				first_video = String(m["kind"]) != "audio"
			ids.append(int(m["id"]))
	var target: Dictionary = timeline.target_at(mp, first_video)
	var track := String(target.get("track", "+top"))
	var t := float(target.get("start", 0.0))
	if not ids.is_empty():
		drop_media(ids, track, t)
		t = doc.seq_duration(seq)
	for f3 in text_paths:
		_add_text_file(f3, "V%d" % int(seq["vtracks"]) if not seq.is_empty() else "V1", t)
		t += 5.0


func add_title_at(track: String, t: float) -> void:
	for p in Panels.PRESETS:
		if String((p as Dictionary)["name"]) == "Title - Center":
			_add_generated(p, track, t)


func _add_generated(pd: Dictionary, track: String, t: float) -> void:
	begin_edit()
	var kind := String(pd["kind"])
	track = resolve_track(track)
	var c := doc.make_clip(seq, kind, track, Doc.snap_time(t, fps()), 5.0)
	c["name"] = String(pd["name"]).get_slice(" - ", 1) if kind == "title" else "Color Matte"
	if kind == "title":
		c["text"] = String(pd["text"])
		c["size"] = int(pd["size"])
		c["color"] = String(pd["color"])
		c["y"] = float(pd["y"])
		c["fade_in"] = 0.3
		c["fade_out"] = 0.3
	else:
		c["color"] = String(pd["color"])
	doc.place(seq, c)
	sel = [int(c["id"])]
	changed("clips")
	_on_selection()
	if kind == "title":
		_prop_tabs.select(2)


# --- markers, in / out, navigation ---------------------------------------------------------------------------------------------------------

func _go_marker(forward: bool) -> void:
	if seq.is_empty():
		return
	var best := -1.0
	for m in seq["markers"]:
		var mt := float((m as Dictionary)["t"])
		if forward and mt > time + 0.0001 and (best < 0.0 or mt < best):
			best = mt
		elif not forward and mt < time - 0.0001 and mt > best:
			best = mt
	if best >= 0.0:
		set_time(best)
		timeline.follow(best)


func _go_edit(forward: bool) -> void:
	if seq.is_empty():
		return
	var pts := doc.edit_points(seq)
	var best := time
	if forward:
		for p in pts:
			if float(p) > time + 0.0001:
				best = float(p)
				break
	else:
		for i in range(pts.size() - 1, -1, -1):
			if float(pts[i]) < time - 0.0001:
				best = float(pts[i])
				break
	set_time(best)
	timeline.follow(best)


# ======================================================================================================================
# Project
# ======================================================================================================================

func import_paths(paths: PackedStringArray) -> void:
	var added := 0
	var skipped := 0
	begin_edit()
	for p in paths:
		var path := ProjectSettings.localize_path(p) if Engine.is_editor_hint() else p
		if not doc.media_for_path(path).is_empty():
			continue
		var item := media.probe(path)
		if item.is_empty():
			skipped += 1
			continue
		var id := doc.add_media(item)
		var m := doc.find_media(id)
		media.request_proxy(m)
		media.request_audio(m)
		added += 1
	if added == 0:
		_undo.pop_back()
	changed("project")
	status("Imported %d file%s%s" % [added, "" if added == 1 else "s", (", skipped %d unsupported" % skipped) if skipped > 0 else ""])
	if not media.ffmpeg:
		for p2 in paths:
			if Doc.kind_for_path(p2) == "video":
				status("Imported, but ffmpeg was not found: video shows as offline until ffmpeg is installed.")
				break


func delete_project_selection() -> void:
	var mids: Array = project_panel.selected_media_ids()
	var sids: Array = project_panel.selected_seq_ids()
	if mids.is_empty() and sids.is_empty():
		return
	begin_edit()
	for id in mids:
		doc.remove_media(int(id))
		media.forget(int(id))
		if _src_id == int(id):
			_src_id = 0
	for sid in sids:
		doc.remove_sequence(int(sid))
	_sync_seq()
	sel = []
	refresh_all()


func open_sequence(id: int) -> void:
	doc.current_seq = id
	_sync_seq()
	sel = []
	time = 0.0
	refresh_all()
	timeline.zoom_fit()


func open_demo() -> void:
	if not doc.media.is_empty() or not doc.seqs.is_empty():
		begin_edit()
	doc = Doc.new() if doc.seqs.is_empty() and doc.media.is_empty() else doc
	Demo.build(doc, media)
	for m in doc.media:
		media.request_audio(m)
		media.request_proxy(m)
	_sync_seq()
	time = 0.0
	sel = []
	dirty = true
	refresh_all()
	timeline.zoom_fit()
	status("Demo project loaded. Try the razor (C), drag clips, and File > Export Media.")


func new_project() -> void:
	_save_changes()
	_stop_all()
	doc = Doc.new()
	project_path = ""
	dirty = false
	_undo.clear()
	_redo.clear()
	sel = []
	time = 0.0
	_src_id = 0
	media.clear_frames()
	refresh_all()


func _stop_all() -> void:
	if playing:
		toggle_play()
	_stop_src()


func save_project(path: String) -> void:
	doc.name = path.get_file().get_basename()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		message("Could not write %s" % path)
		return
	f.store_string(doc.to_json())
	f.close()
	project_path = path
	dirty = false
	_remember(path)
	_title_label.text = doc.name
	status("Saved %s" % path)
	if path.begins_with("res://") and Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


func open_project(path: String, quiet: bool = false) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		if not quiet:
			message("Could not open %s" % path)
		return
	var fresh := Doc.new()
	if not fresh.from_json(f.get_as_text()):
		if not quiet:
			message("%s is not a FilmCraft project." % path)
		return
	_stop_all()
	doc = fresh
	project_path = path
	dirty = false
	_undo.clear()
	_redo.clear()
	sel = []
	time = 0.0
	_src_id = 0
	media.clear_frames()
	var missing := 0
	for m in doc.media:
		var md: Dictionary = m
		if not FileAccess.file_exists(MediaLib.abs_path(String(md["path"]))):
			md["offline"] = true
			missing += 1
		else:
			md.erase("offline")
			media.request_audio(md)
			media.request_proxy(md)
	_remember(path)
	_sync_seq()
	refresh_all()
	timeline.zoom_fit()
	status("Opened %s%s" % [path.get_file(), (" (%d media file%s offline)" % [missing, "" if missing == 1 else "s"]) if missing > 0 else ""])


func _remember(path: String) -> void:
	_recent.erase(path)
	_recent.push_front(path)
	while _recent.size() > 8:
		_recent.pop_back()
	_save_config()


func _save_config() -> void:
	var cf := ConfigFile.new()
	cf.set_value("filmcraft", "recent", _recent)
	cf.save(CFG)


func _load_config() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		_recent = cf.get_value("filmcraft", "recent", []) as Array


# ======================================================================================================================
# Dialogs
# ======================================================================================================================

func _pick_file(mode: String, title: String, filters: PackedStringArray, fmode: int) -> void:
	_file_mode = mode
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = fmode
	_file_dialog.clear_filters()
	for f in filters:
		_file_dialog.add_filter(f)
	_file_dialog.title = title
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_picked(path: String) -> void:
	match _file_mode:
		"open_project":
			open_project(path)
		"save_project":
			if path.get_extension() != "fcproj":
				path += ".fcproj"
			save_project(path)
		"export_out", "export_dir":
			(_exp_fields["out"] as LineEdit).text = path
		"export_frame":
			_export_frame(path if path.get_extension() == "png" else path + ".png")
		"import":
			import_paths(PackedStringArray([path]))


func _on_files_picked(paths: PackedStringArray) -> void:
	if _file_mode == "import":
		import_paths(paths)


func new_sequence_dialog() -> void:
	_seq_edit_mode = false
	_seq_dialog.title = "New Sequence"
	(_seq_fields["name"] as LineEdit).text = "Sequence %02d" % (doc.seqs.size() + 1)
	(_seq_fields["w"] as SpinBox).value = 1920
	(_seq_fields["h"] as SpinBox).value = 1080
	(_seq_fields["fps"] as SpinBox).value = 30
	(_seq_fields["preset"] as OptionButton).select(0)
	_seq_dialog.popup_centered()


func seq_settings_dialog() -> void:
	if seq.is_empty():
		return
	_seq_edit_mode = true
	_seq_dialog.title = "Sequence Settings"
	(_seq_fields["name"] as LineEdit).text = String(seq["name"])
	(_seq_fields["w"] as SpinBox).value = int(seq["w"])
	(_seq_fields["h"] as SpinBox).value = int(seq["h"])
	(_seq_fields["fps"] as SpinBox).value = float(seq["fps"])
	_seq_dialog.popup_centered()


func _seq_dialog_ok() -> void:
	var nm := (_seq_fields["name"] as LineEdit).text.strip_edges()
	if nm == "":
		nm = "Sequence"
	var w := int((_seq_fields["w"] as SpinBox).value)
	var h := int((_seq_fields["h"] as SpinBox).value)
	var f := float((_seq_fields["fps"] as SpinBox).value)
	begin_edit()
	if _seq_edit_mode:
		seq["name"] = nm
		seq["w"] = w
		seq["h"] = h
		seq["fps"] = f
		for c in seq["clips"]:
			var d: Dictionary = c
			d["start"] = Doc.snap_time(float(d["start"]), f)
			d["dur"] = maxf(1.0 / f, Doc.snap_time(float(d["dur"]), f))
		changed("project")
	else:
		doc.new_sequence(nm, w, h, f)
		_sync_seq()
		sel = []
		time = 0.0
		refresh_all()


func _confirm_export_dialog() -> void:
	if seq.is_empty() or doc.seq_duration(seq) <= 0.0:
		message("The timeline is empty. Drag some media onto it first (or press Open Demo Project).")
		return
	if not media.ffmpeg:
		message("Export needs ffmpeg.\n\nInstall ffmpeg and make sure it is on your PATH, then restart Godot.\nEverything else in FilmCraft works without it for pictures, titles and audio.")
		return
	var out: LineEdit = _exp_fields["out"]
	if out.text == "":
		var base := String(seq["name"]).validate_filename()
		out.text = ProjectSettings.globalize_path("res://").path_join(base + ".mp4") if Engine.is_editor_hint() else OS.get_system_dir(OS.SYSTEM_DIR_MOVIES).path_join(base + ".mp4")
	(_exp_fields["note"] as Label).text = "Sequence: %d x %d, %s fps, %s." % [int(seq["w"]), int(seq["h"]), str(snappedf(fps(), 0.01)), Doc.timecode(doc.seq_duration(seq), fps())]
	_exp_dialog.popup_centered()


# ======================================================================================================================
# Rendering to pictures (titles for export, frame export)
# ======================================================================================================================

func _render_items_to_image(items: Array, w: int, h: int, transparent: bool) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.transparent_bg = transparent
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	if not transparent:
		var bgc := ColorRect.new()
		bgc.color = Color.BLACK
		bgc.size = Vector2(w, h)
		vp.add_child(bgc)
	for it in items:
		var ly := Mon.Layer.new()
		ly.canvas = Vector2(w, h)
		ly.k = 1.0
		ly.size = Vector2(w, h)
		ly.item = it
		vp.add_child(ly)
		var b := float((it as Dictionary).get("bright", 0.0))
		var c := float((it as Dictionary).get("contrast", 1.0))
		var s := float((it as Dictionary).get("sat", 1.0))
		var fx_list: Array = (it as Dictionary).get("fx", [])
		if b != 0.0 or c != 1.0 or s != 1.0 or Fx.any_on(fx_list):
			var mat := ShaderMaterial.new()
			mat.shader = Fx.get_shader()
			mat.set_shader_parameter("bright", b)
			mat.set_shader_parameter("contrast", c)
			mat.set_shader_parameter("sat", s)
			Fx.set_params(mat, fx_list, float((it as Dictionary).get("t", 0.0)))
			ly.material = mat
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


func _export_frame(path: String) -> void:
	if seq.is_empty():
		return
	var items := compose(time, false, true)
	var img := await _render_items_to_image(items, int(seq["w"]), int(seq["h"]), false)
	if img == null or img.is_empty():
		message("Could not render the frame (no renderer available).")
		return
	img.convert(Image.FORMAT_RGB8)
	img.save_png(path)
	status("Saved frame to %s" % path)


func render_title_pngs(kx: float) -> Dictionary:
	var out: Dictionary = {}
	var dir := MediaLib.abs_path(MediaLib.CACHE).path_join("export_titles")
	DirAccess.make_dir_recursive_absolute(dir)
	var w := int(roundf(float(seq["w"]) * kx))
	var h := int(roundf(float(seq["h"]) * kx))
	for c in seq["clips"]:
		var d: Dictionary = c
		if String(d["kind"]) != "title" or not bool(d["enabled"]):
			continue
		var it := {"type": "title", "text": String(d["text"]), "size": int(roundf(float(d["size"]) * kx)), "color": String(d["color"]), "x": 0.0, "y": 0.0, "scale": 1.0, "rot": 0.0, "opacity": 1.0}
		var odef := _opening_def_of(d)
		if not odef.is_empty():
			# video opening: every frame of its length as a numbered PNG
			it["opening_def"] = odef
			it["sub"] = String(d.get("sub", ""))
			var ofr := maxi(1, int(ceilf(minf(float(d["dur"]), Openings.duration(odef)) * fps())))
			var obase := dir.path_join("opening_%d_" % int(d["id"]))
			for i in ofr:
				it["t"] = float(i) / fps()
				var oi := await _render_items_to_image([it], w, h, true)
				if oi == null or oi.is_empty():
					continue
				oi.save_png("%s%04d.png" % [obase, i])
			out[int(d["id"])] = {"pattern": obase + "%04d.png", "frames": ofr}
			continue
		var idef := _intro_def_of(d)
		if not idef.is_empty():
			# animated text: a numbered PNG for every frame of the motion, the last one is held by ffmpeg
			it["intro_def"] = idef
			it["sub"] = String(d.get("sub", ""))
			var fr := mini(int(ceilf((Intros.anim_len(idef, String(d["text"])) + 0.6) * fps())), int(ceilf(float(d["dur"]) * fps())))
			fr = maxi(fr, 1)
			var base := dir.path_join("intro_%d_" % int(d["id"]))
			for i in fr:
				it["t"] = float(i) / fps()
				var fi := await _render_items_to_image([it], w, h, true)
				if fi == null or fi.is_empty():
					continue
				fi.save_png("%s%04d.png" % [base, i])
			out[int(d["id"])] = {"pattern": base + "%04d.png", "frames": fr}
			continue
		var img := await _render_items_to_image([it], w, h, true)
		if img == null or img.is_empty():
			continue
		var p := dir.path_join("title_%d.png" % int(d["id"]))
		img.save_png(p)
		out[int(d["id"])] = p
	return out


# ======================================================================================================================
# Export
# ======================================================================================================================

func _start_export() -> void:
	var fi: Dictionary = Exporter.FORMATS[(_exp_fields["format"] as OptionButton).selected]
	var out_path := (_exp_fields["out"] as LineEdit).text.strip_edges()
	if out_path == "":
		message("Choose where to save the export.")
		return
	if String(fi["id"]) != "png" and out_path.get_extension() == "":
		out_path += "." + String(fi["ext"])
	var sz: Dictionary = Exporter.SIZES[(_exp_fields["size"] as OptionButton).selected]
	var w := int(sz["w"])
	var h := int(sz["h"])
	if w == 0:
		w = int(seq["w"])
		h = int(seq["h"])
	var kx := float(w) / float(seq["w"])
	_prog_label.text = "Preparing titles..."
	_prog_bar.value = 0
	_prog_dialog.ok_button_text = "Cancel"
	_prog_dialog.popup_centered()
	var titles := await render_title_pngs(kx)
	var dir := MediaLib.abs_path(MediaLib.CACHE)
	var prog := dir.path_join("export_progress.txt")
	var log_file := dir.path_join("export_log.txt")
	if FileAccess.file_exists(prog):
		DirAccess.remove_absolute(prog)
	if FileAccess.file_exists(log_file):
		DirAccess.remove_absolute(log_file)
	var opts := {
		"format": String(fi["id"]), "out": MediaLib.abs_path(out_path), "w": w, "h": h,
		"range": "inout" if (_exp_fields["range"] as OptionButton).selected == 1 else "all",
		"crf": int((_exp_fields["crf"] as HSlider).value), "audio": (_exp_fields["audio"] as CheckBox).button_pressed,
		"progress": prog, "titles": titles,
	}
	if String(fi["id"]) == "png":
		DirAccess.make_dir_recursive_absolute(MediaLib.abs_path(out_path))
	var built := Exporter.build(doc, seq, media, opts)
	if not bool(built["ok"]):
		_prog_dialog.hide()
		message(String(built["error"]))
		return
	OS.set_environment("FFREPORT", "file=%s:level=32" % log_file.replace(":", "\\:"))
	var pid := OS.create_process("ffmpeg", built["args"] as Array)
	if pid <= 0:
		_prog_dialog.hide()
		message("Could not start ffmpeg.")
		return
	_exp = {"pid": pid, "progress": prog, "log": log_file, "duration": float(built["duration"]), "out": opts["out"], "format": String(fi["id"]), "args": built["args"], "start": Time.get_ticks_msec()}
	_prog_label.text = "Rendering..."
	var fx_notes: Array = built.get("notes", [])
	if not fx_notes.is_empty():
		_prog_label.text = "Rendering...\n" + "\n".join(fx_notes.slice(0, 4))


func _poll_export() -> void:
	var running := OS.is_process_running(int(_exp["pid"]))
	var frac := 0.0
	if FileAccess.file_exists(String(_exp["progress"])):
		var txt := FileAccess.get_file_as_string(String(_exp["progress"]))
		var idx := txt.rfind("out_time_us=")
		if idx < 0:
			idx = txt.rfind("out_time_ms=")
		if idx >= 0:
			var line := txt.substr(idx).get_slice("\n", 0)
			var us := float(line.get_slice("=", 1))
			frac = clampf(us / 1000000.0 / maxf(0.001, float(_exp["duration"])), 0.0, 1.0)
	_prog_bar.value = frac * 100.0
	_prog_label.text = "Rendering... %d%%" % int(frac * 100.0)
	if running:
		return
	var out_path := String(_exp["out"])
	var ok := false
	if String(_exp["format"]) == "png":
		ok = DirAccess.get_files_at(out_path).size() > 0
	else:
		var f := FileAccess.open(out_path, FileAccess.READ)
		ok = f != null and f.get_length() > 0
	var secs := (Time.get_ticks_msec() - int(_exp["start"])) / 1000.0
	if ok:
		_prog_bar.value = 100
		_prog_label.text = "Done in %.1f s: %s" % [secs, out_path]
		_prog_dialog.ok_button_text = "Close"
		status("Exported %s" % out_path)
	else:
		_prog_dialog.hide()
		var log_text := FileAccess.get_file_as_string(String(_exp["log"]))
		var lines := log_text.split("\n")
		var tail := "\n".join(lines.slice(maxi(0, lines.size() - 14)))
		message("The export failed.\n\n%s" % tail)
	_exp = {}


func _cancel_export() -> void:
	if not _exp.is_empty():
		OS.kill(int(_exp["pid"]))
		_exp = {}
		status("Export cancelled")


# ======================================================================================================================
# Actions (menus, keys, buttons)
# ======================================================================================================================

func do_action(id: String) -> void:
	match id:
		"new_project":
			new_project()
		"open_project":
			_pick_file("open_project", "Open FilmCraft Project", PackedStringArray(["*.fcproj ; FilmCraft project"]), FileDialog.FILE_MODE_OPEN_FILE)
		"save":
			if project_path == "":
				do_action("save_as")
			else:
				save_project(project_path)
		"save_as":
			_pick_file("save_project", "Save Project", PackedStringArray(["*.fcproj ; FilmCraft project"]), FileDialog.FILE_MODE_SAVE_FILE)
		"import":
			var exts: PackedStringArray = []
			var all_exts: PackedStringArray = []
			for k in Doc.MEDIA_EXT:
				for e in Doc.MEDIA_EXT[k]:
					all_exts.append("*.%s" % String(e))
			exts.append("%s ; Media" % ",".join(all_exts))
			_pick_file("import", "Import Media", exts, FileDialog.FILE_MODE_OPEN_FILES)
		"export":
			_confirm_export_dialog()
		"export_frame":
			_pick_file("export_frame", "Export Frame", PackedStringArray(["*.png ; PNG image"]), FileDialog.FILE_MODE_SAVE_FILE)
		"undo":
			undo()
		"redo":
			redo()
		"cut":
			copy_selection(true)
		"copy":
			copy_selection(false)
		"paste":
			paste()
		"delete":
			if not project_panel.selected_ids().is_empty() and project_panel.list.has_focus():
				delete_project_selection()
			else:
				delete_selection(false)
		"ripple_delete":
			delete_selection(true)
		"select_all":
			var ids: Array = []
			for c in seq.get("clips", []):
				ids.append(int((c as Dictionary)["id"]))
			select_ids(ids, false)
		"deselect":
			select_ids([], false)
		"split":
			split_at_playhead()
		"link":
			link_toggle()
		"enable":
			var cs := selected_clips()
			if not cs.is_empty():
				set_prop("enabled", not bool((cs[0] as Dictionary)["enabled"]))
		"speed_50":
			do_speed(50)
		"speed_100":
			do_speed(100)
		"speed_200":
			do_speed(200)
		"fade_in", "fade_out":
			apply_effect(id)
		"reset_fx":
			reset_props(["x", "y", "scale", "rot", "opacity", "volume", "fade_in", "fade_out", "bright", "contrast", "sat"])
			for c in selected_clips():
				(c as Dictionary)["fx"] = []
			changed("clips")
			effect_form._sig = "?"
			effect_form.refresh()
		"new_sequence":
			new_sequence_dialog()
		"seq_settings":
			seq_settings_dialog()
		"add_vtrack", "add_atrack":
			if not seq.is_empty():
				begin_edit()
				doc.add_track(seq, id == "add_vtrack")
				changed("tracks")
				mixer_form._sig = "?"
				mixer_form.refresh()
		"del_tracks":
			_delete_empty_tracks()
		"lift", "extract":
			if not seq.is_empty():
				var a := float(seq["mark_in"])
				var b := float(seq["mark_out"])
				if a < 0.0 or b <= a:
					status("Set an In and an Out point first (I and O).")
				else:
					begin_edit()
					_remove_range(a, b, id == "extract")
					sel = []
					changed("clips")
		"next_edit":
			_go_edit(true)
		"prev_edit":
			_go_edit(false)
		"snap":
			snap_on = not snap_on
			_snap_btn.set_pressed_no_signal(snap_on)
			status("Snap %s" % ("on" if snap_on else "off"))
		"mark_in":
			if not seq.is_empty():
				seq["mark_in"] = time
				if float(seq["mark_out"]) >= 0.0 and float(seq["mark_out"]) <= time:
					seq["mark_out"] = -1.0
				dirty = true
				_refresh_program()
				timeline.queue_redraw()
		"mark_out":
			if not seq.is_empty():
				seq["mark_out"] = time
				if float(seq["mark_in"]) >= time:
					seq["mark_in"] = -1.0
				dirty = true
				_refresh_program()
				timeline.queue_redraw()
		"clear_marks":
			if not seq.is_empty():
				seq["mark_in"] = -1.0
				seq["mark_out"] = -1.0
				_refresh_program()
				timeline.queue_redraw()
		"go_in":
			if not seq.is_empty():
				set_time(maxf(0.0, float(seq["mark_in"])))
		"go_out":
			if not seq.is_empty():
				set_time(float(seq["mark_out"]) if float(seq["mark_out"]) >= 0.0 else doc.seq_duration(seq))
		"marker":
			add_marker(time)
		"next_marker":
			_go_marker(true)
		"prev_marker":
			_go_marker(false)
		"clear_markers":
			if not seq.is_empty():
				begin_edit()
				seq["markers"] = []
				changed("markers")
		"new_title":
			add_preset("Title - Center")
		"new_lower":
			add_preset("Title - Lower Third")
		"new_matte":
			add_preset("Color Matte - Black")
		"zoom_in":
			timeline.zoom_by(1.4)
		"zoom_out":
			timeline.zoom_by(1.0 / 1.4)
		"zoom_fit":
			timeline.zoom_fit()
		"safe":
			program.stage.show_safe = not program.stage.show_safe
			program.stage.queue_redraw()
		"focus":
			_focus_mode = not _focus_mode
			(_upper_panels["source"] as Control).visible = not _focus_mode
			(_upper_panels["props"] as Control).visible = not _focus_mode
			(_upper_panels["project"] as Control).visible = not _focus_mode
		"win_source":
			(_upper_panels["source"] as Control).visible = not (_upper_panels["source"] as Control).visible
		"win_program":
			(_upper_panels["program"] as Control).visible = not (_upper_panels["program"] as Control).visible
		"win_props":
			(_upper_panels["props"] as Control).visible = not (_upper_panels["props"] as Control).visible
		"win_project":
			(_upper_panels["project"] as Control).visible = not (_upper_panels["project"] as Control).visible
		"reset_layout":
			_apply_layout()
		"bell":
			status("No notifications.")
		"find":
			project_panel.show_projects()
			project_panel._search.grab_focus()
		"mute_all":
			_master_mute = not _master_mute
			_audio_restart = true
			if _master_mute:
				_stop_players()
				_stop_src_audio_only()
			status("Playback sound %s" % ("muted" if _master_mute else "on"))
		"help_keys":
			message(KEYS_HELP)
		"help_about":
			message("FilmCraft (Zetra Blue)\n\nA video editor written from scratch for Godot.\nffmpeg: %s    ffprobe: %s\n\nPictures, titles, mattes and audio work on their own.\nVideo files, proxies, waveforms of video sound and export need ffmpeg on your PATH." % ["found" if media.ffmpeg else "not found", "found" if media.ffprobe else "not found"])


func _stop_src_audio_only() -> void:
	if _src_player != null:
		_src_player.stop()


func _delete_empty_tracks() -> void:
	if seq.is_empty():
		return
	begin_edit()
	for video in [true, false]:
		var key := "vtracks" if video else "atracks"
		while int(seq[key]) > 0:
			var tn := "%s%d" % ["V" if video else "A", int(seq[key])]
			if doc.clips_on(seq, tn).is_empty():
				seq[key] = int(seq[key]) - 1
				(seq["tracks"] as Dictionary).erase(tn)
			else:
				break
	changed("tracks")
	mixer_form._sig = "?"
	mixer_form.refresh()


const KEYS_HELP := """Keyboard shortcuts

Space  play / stop        J K L  shuttle (K stops)
Left / Right  one frame   Shift + arrows  one second
Up / Down  previous / next edit     Home / End  start / end
V A B C Y P H T  tools: selection, track select forward, ripple, razor, slip, pen (markers), hand, type
I / O  mark in / out      M  marker      S  snap
Ctrl+K  add edit at the playhead         Ctrl+L  link / unlink
Delete  delete            Shift+Delete  ripple delete
Ctrl+Z / Ctrl+Shift+Z  undo / redo
Ctrl+C / X / V  copy / cut / paste at the playhead
, / .  insert / overwrite the Source clip
= / -  zoom the timeline  \\  zoom to fit
Ctrl+I  import     Ctrl+M  export     Ctrl+S  save
Mouse wheel scrolls, Alt+wheel zooms, Shift+wheel scrolls sideways, middle drag pans.
Drag a clip edge to trim, drag the clip to move. Alt ignores the audio / video link."""


# ======================================================================================================================
# Keyboard
# ======================================================================================================================

func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit or (focus is Control and focus.get_parent() is SpinBox)
	if typing:
		return
	var ctrl := k.is_command_or_control_pressed()
	var shift := k.shift_pressed
	var handled := true
	if ctrl:
		match k.keycode:
			KEY_Z:
				redo() if shift else undo()
			KEY_Y:
				redo()
			KEY_S:
				do_action("save_as" if shift else "save")
			KEY_O:
				do_action("open_project")
			KEY_N:
				do_action("new_project")
			KEY_I:
				do_action("import")
			KEY_M:
				do_action("export")
			KEY_K:
				do_action("split")
			KEY_L:
				do_action("link")
			KEY_C:
				do_action("copy")
			KEY_X:
				do_action("clear_marks" if shift else "cut")
			KEY_V:
				do_action("paste")
			KEY_A:
				do_action("deselect" if shift else "select_all")
			KEY_T:
				do_action("new_title")
			_:
				handled = false
	else:
		match k.keycode:
			KEY_SPACE:
				if _src_tabs.current == 0 and not source.get_global_rect().has_point(get_global_mouse_position()):
					toggle_play()
				elif _src_tabs.current == 0 and not doc.find_media(_src_id).is_empty() and source.get_global_rect().has_point(get_global_mouse_position()):
					_source_action("play")
				else:
					toggle_play()
			KEY_K:
				if playing:
					toggle_play()
			KEY_L:
				shuttle(1)
			KEY_J:
				shuttle(-1)
			KEY_LEFT:
				set_time(time - (1.0 if shift else 1.0 / fps()))
			KEY_RIGHT:
				set_time(time + (1.0 if shift else 1.0 / fps()))
			KEY_UP:
				_go_edit(false)
			KEY_DOWN:
				_go_edit(true)
			KEY_HOME:
				set_time(0.0)
				timeline.scroll_t = 0.0
				timeline.refresh()
			KEY_END:
				set_time(doc.seq_duration(seq))
				timeline.follow(time)
			KEY_V:
				set_tool("select")
			KEY_A:
				set_tool("trackfwd")
			KEY_B:
				set_tool("ripple")
			KEY_C:
				set_tool("razor")
			KEY_Y:
				set_tool("slip")
			KEY_P:
				set_tool("pen")
			KEY_H:
				set_tool("hand")
			KEY_T:
				set_tool("type")
			KEY_S:
				do_action("snap")
			KEY_I:
				do_action("go_in" if shift else "mark_in")
			KEY_O:
				do_action("go_out" if shift else "mark_out")
			KEY_M:
				do_action("next_marker" if shift else "marker")
			KEY_DELETE, KEY_BACKSPACE:
				do_action("ripple_delete" if shift else "delete")
			KEY_EQUAL:
				timeline.zoom_by(1.4)
			KEY_MINUS:
				timeline.zoom_by(1.0 / 1.4)
			KEY_BACKSLASH:
				timeline.zoom_fit()
			KEY_COMMA:
				_source_action("insert")
			KEY_PERIOD:
				_source_action("overwrite")
			KEY_SEMICOLON:
				do_action("lift")
			KEY_APOSTROPHE:
				do_action("extract")
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()
