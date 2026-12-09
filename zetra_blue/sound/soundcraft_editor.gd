@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## SoundCraft (Zetra Blue tab): a tiled music workstation written from scratch (clean-room).
## Layout: Browser on the left; Channel rack and Playlist on top; Piano roll (with a velocity lane) and
## Mixer / Wave editor underneath. It opens completely blank: no channels, notes, clips or colours until you add them.
## Music side: channel rack, piano roll, playlist, mixer with insert effects, synth and drums.
## Audio side: wave editor with selection, edit and effects. Everything renders offline to a clip, then plays.

const Synth := preload("res://addons/zetra_blue/sound/sc_engine.gd")
const Plug := preload("res://addons/zetra_blue/sound/sc_plugins.gd")
const PlugUI := preload("res://addons/zetra_blue/sound/sc_plugin_ui.gd")

const ROOT := "res://soundcraft/"
const DEFAULT_PATH := "res://soundcraft/untitled.sndcraft"
const PL_BARS := 32
const PL_TRACKS := 8
const PL_HEAD := 84.0
const PL_BAR_W := 36.0
const PL_TRACK_H := 30.0
const PL_RULER := 20.0
const PITCH_TOP := 83
const ROWS := 36
const KEYS_W := 56.0
const CELL_W := 36.0
const ROW_H := 16.0
const VEL_H := 72.0
const NOTE_NAMES := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

const PLUG_ID_BASE := 1000                  # menu ids of added plugins (built-in types use 0..n)

const BG0 := Color("1d2126")
const BG1 := Color("2a2f36")
const BG2 := Color("3a424b")
const TEXT := Color("d7dce2")
const DIM := Color("8b949e")
const ACCENT := Color("ff8a1f")
const LED := Color("7cff4a")
const PATTERN_COLORS := [Color("c0583a"), Color("c99a35"), Color("4f9a5a"), Color("3f8fb8"), Color("8a64c4"), Color("b8527f")]

const BROWSER_FOLDERS := ["Current project", "Recent files", "Plugin database", "Channel presets", "Mixer presets", "Scores", "Backup", "Clipboard files", "Demo projects", "Envelopes", "Humanise", "Misc", "Packs", "Project bones", "Recorded", "Rendered", "Sliced audio", "Soundfonts", "Speech", "Templates"]
const PRESETS := [
	{"name": "Sub bass", "type": "sine", "fx": {"lp": 400.0}},
	{"name": "Saw lead", "type": "saw", "fx": {"echo": 280.0, "echo_mix": 0.35}},
	{"name": "Soft pad", "type": "triangle", "fx": {"lp": 3000.0, "echo": 400.0, "echo_mix": 0.5}},
	{"name": "Square pluck", "type": "square", "fx": {"hp": 200.0}},
	{"name": "Tight hat", "type": "hat", "fx": {"hp": 4000.0}},
	{"name": "Grand piano", "type": "piano", "fx": {}},
	{"name": "Piano with room", "type": "piano", "fx": {"echo": 90.0, "echo_mix": 0.18}},
	{"name": "Electric piano", "type": "epiano", "fx": {"lp": 7000.0}},
	{"name": "Drawbar organ", "type": "organ", "fx": {}},
	{"name": "Pluck bass", "type": "bass", "fx": {"lp": 1800.0}},
	{"name": "String ensemble", "type": "strings", "fx": {"echo": 220.0, "echo_mix": 0.25}},
	{"name": "Guitar pluck", "type": "pluck", "fx": {}},
	{"name": "Glass bell", "type": "bell", "fx": {"echo": 330.0, "echo_mix": 0.3}},
	{"name": "Synth lead", "type": "lead", "fx": {"echo": 280.0, "echo_mix": 0.3}},
	{"name": "Warm pad", "type": "pad", "fx": {"echo": 420.0, "echo_mix": 0.4}},
]
const MIXPRESETS := [
	{"name": "Clean", "fx": {}},
	{"name": "Warm (low-pass 6 kHz)", "fx": {"lp": 6000.0}},
	{"name": "Bright (high-pass 250 Hz)", "fx": {"hp": 250.0}},
	{"name": "Echoed (250 ms)", "fx": {"echo": 250.0, "echo_mix": 0.4}},
]
const MENUS := {
	"FILE": [["New project", "new"], ["Open project...", "open"], ["Save", "save"], ["Save as...", "saveas"], ["-", ""], ["Open WAV in wave editor...", "openwav"], ["Export song as WAV...", "export"], ["Export wave editor clip...", "exportclip"], ["-", ""], ["Settings...", "settings"]],
	"EDIT": [["Undo (wave editor)", "undo"], ["Cut", "cut"], ["Copy", "copy"], ["Paste", "paste"], ["Select all", "selall"], ["-", ""], ["Clear pattern", "pat_clear"], ["Clear playlist", "pl_clear"]],
	"ADD": [],
	"PATTERNS": [["New pattern", "pat_new"], ["Clone pattern", "pat_clone"], ["Clear pattern", "pat_clear"], ["-", ""], ["Next pattern", "pat_next"], ["Previous pattern", "pat_prev"]],
	"VIEW": [["Browser", "view:browser"], ["Channel rack", "view:rack"], ["Playlist", "view:playlist"], ["Piano roll", "view:roll"], ["Mixer / Wave editor", "view:mixer"], ["-", ""], ["Show all panels", "view:all"]],
	"OPTIONS": [["Computer keyboard piano (KEYS)", "kb_toggle"], ["MIDI keyboard input (MIDI)", "midi_toggle"], ["Record played notes (REC)", "rec_toggle"], ["Octave down  [", "oct_down"], ["Octave up  ]", "oct_up"], ["-", ""], ["Show MIDI keyboards", "midi_info"], ["Next audio input device", "audio_in_next"], ["Record from audio input (start / stop)", "audio_rec_toggle"], ["-", ""], ["Rendering info", "info"]],
	"TOOLS": [["Bounce song into wave editor", "bounce_song"], ["Bounce pattern into wave editor", "bounce_pat"], ["Wave clip as sample channel", "use_sample"], ["-", ""], ["Humanise: random velocity", "hum_random"], ["Humanise: flatten velocity", "hum_flat"]],
	"HELP": [["About SoundCraft", "about"]],
}

var _project: Dictionary = {}
var _samples: Dictionary = {}          # channel index -> mono floats
var _path := DEFAULT_PATH
var _pat := 0
var _sel_ch := -1
var _play_song_mode := false
var _ctx_ch := -1
var _open_folders: Dictionary = {}
var _titles: Dictionary = {}
var _panels: Dictionary = {}

var _bar: HBoxContainer
var _main: HSplitContainer
var _tree: Tree
var _rack_box: VBoxContainer
var _roll: Control
var _roll_scroll: ScrollContainer
var _vel: Control
var _playlist: Control
var _mixer_box: HBoxContainer
var _slots_box: VBoxContainer
var _bottom_tabs: TabContainer
var _pat_opt: OptionButton
var _bpm_spin: SpinBox
var _master: HSlider
var _time_label: Label
var _mode_btn: Button
var _status: Label
var _player: AudioStreamPlayer
var _preview: AudioStreamPlayer
var _keys_btn: Button
var _midi_btn: Button
var _rec_btn: Button
var _kb_on := false
var _midi_on := false
var _rec_on := false
var _kb_octave := 0
var _kb_down: Dictionary = {}                 # key code -> pitch it started
var _voices: Array[AudioStreamPlayer] = []
var _vnext := 0
var _vgen: Array[int] = []
var _held: Dictionary = {}                    # pitch -> the note that is sounding
var _sustain := false
var _pedal_pending: Array = []
var _live_cache: Dictionary = {}              # "type:pitch:sample" -> AudioStreamWAV
var _live_mutex := Mutex.new()
var _warm_for := ""
var _mic_player: AudioStreamPlayer
var _rec_effect: AudioEffectRecord
var _audio_rec_on := false
var _file_dialog: EditorFileDialog
var _dialog_mode := ""
var _ctx_menu: PopupMenu
var _rename_dialog: ConfirmationDialog
var _rename_edit: LineEdit
var _view_popup: PopupMenu
var _add_pop: PopupMenu                      # ADD menu
var _rack_add_pop: PopupMenu                 # "+ Add channel"
var _settings_win: PlugUI.SettingsWindow
var _plug_wins: Dictionary = {}              # channel index -> its open plugin window
var _drag_note = null
var _vel_drag := false
var _pl_button := 0

# wave editor
var _wave: Control
var _scroll: HScrollBar
var _clip := PackedFloat32Array()
var _clipboard := PackedFloat32Array()
var _undo: Array = []
var _sel_a := 0
var _sel_b := 0
var _view_start := 0
var _view_len := 44100
var _anchor := 0
var _selecting := false
var _param_dialog: ConfirmationDialog
var _param_label: Label
var _param_spin: SpinBox
var _param_id := -1


func _get_id() -> String:
	return "soundcraft"


func _get_title() -> String:
	return "SoundCraft"


func _get_icon_name() -> String:
	return "AudioStreamPlayer"


func _register() -> void:
	_project = _blank_project()
	_build_ui()
	_refresh_all()


func _open(_extra = null) -> void:
	_refresh_all()
	if _roll_scroll != null:
		_roll_scroll.call_deferred("set_v_scroll", 100)


func _close() -> void:
	if _player != null:
		_player.stop()


# --- Project data -----------------------------------------------------------------------------------

func _new_pattern(pname: String, channel_count: int) -> Dictionary:
	var steps: Array = []
	var notes: Array = []
	for c in channel_count:
		var row: Array = []
		for i in Synth.PATTERN_STEPS:
			row.append(false)
		steps.append(row)
		notes.append([])
	return {"name": pname, "steps": steps, "notes": notes}


## The startup project: nothing in it at all.
func _blank_project() -> Dictionary:
	return {"bpm": 120, "master": 0.8, "channels": [], "patterns": [_new_pattern("Pattern 1", 0)], "clips": []}


func _channel(ctype: String, cname: String) -> Dictionary:
	return {"name": cname, "type": ctype, "vol": 0.8, "pan": 0.0, "mute": false, "solo": false, "path": "", "fx": {}}


func _drum_kit_project() -> Dictionary:
	var p := _blank_project()
	for d in [["Kick", "kick"], ["Snare", "snare"], ["Hi-hat", "hat"], ["Clap", "clap"]]:
		(p["channels"] as Array).append(_channel(d[1], d[0]))
	p["patterns"] = [_new_pattern("Pattern 1", 4)]
	return p


func _demo_project() -> Dictionary:
	var p := _drum_kit_project()
	(p["channels"] as Array).append(_channel("saw", "Lead"))
	var pat := _new_pattern("Pattern 1", 5)
	for s in [0, 4, 8, 12]:
		pat["steps"][0][s] = true
	for s in [4, 12]:
		pat["steps"][1][s] = true
		pat["steps"][3][s] = true
	for s in [2, 6, 10, 14]:
		pat["steps"][2][s] = true
	for n in [[60, 0, 2, 100], [63, 4, 2, 100], [67, 8, 2, 100], [65, 12, 3, 100]]:
		pat["notes"][4].append(n)
	p["patterns"] = [pat]
	for b in 4:
		(p["clips"] as Array).append([0, b, 0])
	return p


func _has_channel() -> bool:
	return _sel_ch >= 0 and _sel_ch < (_project["channels"] as Array).size()


func _chan(i: int) -> Dictionary:
	return (_project["channels"] as Array)[i]


func _pattern() -> Dictionary:
	return (_project["patterns"] as Array)[_pat]


func _add_channel(ctype: String, cname: String = "") -> int:
	var chans: Array = _project["channels"]
	chans.append(_channel(ctype, cname if cname != "" else Synth.type_label(ctype)))
	Synth.ensure_shape(_project)
	_sel_ch = chans.size() - 1
	_refresh_all()
	if Plug.is_plugin(ctype) and not Plug.find(ctype).is_empty():
		_open_plugin_window(_sel_ch)           # a plugin pops up its window, like a plugin in a DAW
	return _sel_ch


func _remove_channel(ci: int) -> void:
	_close_plugin_windows()
	var chans: Array = _project["channels"]
	if ci < 0 or ci >= chans.size():
		return
	chans.remove_at(ci)
	for pat in _project["patterns"]:
		(pat["steps"] as Array).remove_at(ci)
		(pat["notes"] as Array).remove_at(ci)
	var remap := {}
	for k in _samples:
		if int(k) < ci:
			remap[int(k)] = _samples[k]
		elif int(k) > ci:
			remap[int(k) - 1] = _samples[k]
	_samples = remap
	_sel_ch = clampi(_sel_ch, -1, chans.size() - 1)
	if chans.size() > 0 and _sel_ch < 0:
		_sel_ch = 0
	_refresh_all()


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


# --- Styling ----------------------------------------------------------------------------------------

func _sb(c: Color, r: int = 4, mx: int = 8, my: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", TEXT)
	var n := _sb(BG2)
	n.border_color = Color(0, 0, 0, 0.4)
	n.set_border_width_all(1)
	for cls in ["Button", "MenuButton", "OptionButton"]:
		t.set_stylebox("normal", cls, n)
		t.set_stylebox("hover", cls, _sb(BG2.lightened(0.18)))
		t.set_stylebox("pressed", cls, _sb(ACCENT))
		t.set_stylebox("hover_pressed", cls, _sb(ACCENT.lightened(0.2)))
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		for col in ["font_color", "font_hover_color", "font_focus_color"]:
			t.set_color(col, cls, TEXT)
		for col in ["font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(col, cls, Color(0.08, 0.06, 0.04))
	t.set_stylebox("panel", "Tree", _sb(BG0, 0, 4, 4))
	t.set_stylebox("selected", "Tree", _sb(BG2, 2, 4, 2))
	t.set_stylebox("selected_focus", "Tree", _sb(BG2.lightened(0.1), 2, 4, 2))
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("font_selected_color", "Tree", Color.WHITE)
	t.set_stylebox("panel", "TabContainer", _sb(BG1, 0, 0, 0))
	t.set_stylebox("tab_selected", "TabContainer", _sb(BG2, 0, 10, 4))
	t.set_stylebox("tab_unselected", "TabContainer", _sb(BG0, 0, 10, 4))
	t.set_stylebox("tab_hovered", "TabContainer", _sb(BG2.darkened(0.1), 0, 10, 4))
	for col in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(col, "TabContainer", TEXT)
	return t


func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _toggle(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.toggled.connect(cb)
	return b


func _lbl(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


## A titled panel like the ones in a tiled workstation. The title label is kept in _titles[key].
func _panel(key: String, title: String, body: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(BG1, 0, 0, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", _sb(BG2, 0, 8, 3))
	var l := Label.new()
	l.text = title
	head.add_child(l)
	v.add_child(head)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	_titles[key] = l
	_panels[key] = p
	return p


# --- UI ----------------------------------------------------------------------------------------------

func _build_ui() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	for i in range(12):                      # a small pool, so several notes can sound at once
		var vp := AudioStreamPlayer.new()
		add_child(vp)
		_voices.append(vp)
		_vgen.append(0)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_picked)
	add_child(_file_dialog)

	_param_dialog = ConfirmationDialog.new()
	var pv := VBoxContainer.new()
	_param_label = Label.new()
	pv.add_child(_param_label)
	_param_spin = SpinBox.new()
	_param_spin.min_value = -1000.0
	_param_spin.max_value = 100000.0
	_param_spin.step = 0.1
	_param_spin.custom_minimum_size.x = 220
	pv.add_child(_param_spin)
	_param_dialog.add_child(pv)
	_param_dialog.confirmed.connect(_run_param)
	add_child(_param_dialog)

	_rename_dialog = ConfirmationDialog.new()
	_rename_dialog.title = "Rename channel"
	_rename_edit = LineEdit.new()
	_rename_edit.custom_minimum_size.x = 240
	_rename_dialog.add_child(_rename_edit)
	_rename_dialog.confirmed.connect(func() -> void:
		if _ctx_ch >= 0 and _ctx_ch < (_project["channels"] as Array).size() and _rename_edit.text.strip_edges() != "":
			_chan(_ctx_ch)["name"] = _rename_edit.text.strip_edges()
			_refresh_all())
	add_child(_rename_dialog)

	_ctx_menu = PopupMenu.new()
	_ctx_menu.add_item("Piano roll", 100)
	_ctx_menu.add_item("Rename...", 101)
	_ctx_menu.add_item("Clone", 102)
	_ctx_menu.add_item("Delete", 103)
	_ctx_menu.add_item("Plugin window...", 104)
	_ctx_menu.add_separator()
	for i in Synth.TYPES.size():
		_ctx_menu.add_item("Type: " + String(Synth.TYPE_LABELS[Synth.TYPES[i]]), i)
	_ctx_menu.id_pressed.connect(_on_ctx)
	add_child(_ctx_menu)

	var theme_holder := VBoxContainer.new()
	theme_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	theme_holder.theme = _make_theme()
	theme_holder.add_theme_constant_override("separation", 2)
	add_child(theme_holder)

	_build_toolbar(theme_holder)

	_main = HSplitContainer.new()
	_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	theme_holder.add_child(_main)

	var browser := _panel("browser", "Browser", _build_browser())
	browser.custom_minimum_size.x = 190
	_main.add_child(browser)

	var right := VSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main.add_child(right)

	var top := HSplitContainer.new()
	top.custom_minimum_size.y = 250
	right.add_child(top)
	var rack := _panel("rack", "Channel rack", _build_rack())
	rack.custom_minimum_size.x = 640
	top.add_child(rack)
	var pl := _panel("playlist", "Playlist - Arrangement", _build_playlist())
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(pl)

	var bottom := HSplitContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(bottom)
	var roll := _panel("roll", "Piano roll", _build_roll())
	roll.custom_minimum_size.x = KEYS_W + CELL_W * Synth.PATTERN_STEPS + 30.0
	bottom.add_child(roll)
	var mixer := _panel("mixer", "Mixer", _build_bottom_tabs())
	mixer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(mixer)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme = theme_holder.theme
	theme_holder.add_child(_status)
	_say("Blank project. Add a channel (ADD menu or double-click one in the Browser > Plugin database).")


func _build_toolbar(parent: Control) -> void:
	Plug.scan()
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 4)
	parent.add_child(_bar)
	for key in ["FILE", "EDIT", "ADD", "PATTERNS", "VIEW", "OPTIONS", "TOOLS", "HELP"]:
		var mb := MenuButton.new()
		mb.text = key
		mb.flat = true
		var pop := mb.get_popup()
		if key == "ADD":
			_add_pop = pop
			for i in Synth.TYPES.size():
				pop.add_item(String(Synth.TYPE_LABELS[Synth.TYPES[i]]), i)
				pop.set_item_metadata(i, "add:" + String(Synth.TYPES[i]))
		else:
			var idx := 0
			for it in MENUS[key]:
				if String(it[0]) == "-":
					pop.add_separator()
				else:
					if key == "VIEW" and String(it[1]) != "view:all":
						pop.add_check_item(String(it[0]), idx)
						pop.set_item_checked(pop.get_item_index(idx), true)
					else:
						pop.add_item(String(it[0]), idx)
					pop.set_item_metadata(pop.get_item_index(idx), String(it[1]))
				idx += 1
		if key == "VIEW":
			_view_popup = pop
		pop.id_pressed.connect(func(id: int) -> void: _do(String(pop.get_item_metadata(pop.get_item_index(id)))))
		_bar.add_child(mb)
	_bar.add_child(VSeparator.new())
	_mode_btn = _toggle("PAT", false, func(on: bool) -> void:
		_play_song_mode = on
		_mode_btn.text = "SONG" if on else "PAT")
	_mode_btn.tooltip_text = "PAT plays the selected pattern, SONG plays the playlist"
	_bar.add_child(_mode_btn)
	_bar.add_child(_btn("Play", _play, "Play / restart (Space)"))
	_bar.add_child(_btn("Stop", _stop, "Stop (Space)"))
	_keys_btn = _toggle("KEYS", false, _set_kb)
	_keys_btn.tooltip_text = "Play the selected instrument with the computer keyboard (Z S X D C V G B H N J M, Q 2 W 3 E R 5 T 6 Y 7 U). [ and ] change octave."
	_bar.add_child(_keys_btn)
	_midi_btn = _toggle("MIDI", false, _set_midi)
	_midi_btn.tooltip_text = "Play the selected instrument with a MIDI keyboard or controller"
	_bar.add_child(_midi_btn)
	_rec_btn = _toggle("REC", false, _set_rec)
	_rec_btn.tooltip_text = "Arm recording: press Play, the pattern loops with a click, and the notes you play are written into the piano roll"
	_bar.add_child(_rec_btn)
	_time_label = _lbl("0:00:00")
	_time_label.add_theme_font_size_override("font_size", 20)
	_time_label.add_theme_color_override("font_color", LED)
	_time_label.custom_minimum_size.x = 92
	_bar.add_child(_time_label)
	_bar.add_child(_lbl("BPM"))
	_bpm_spin = SpinBox.new()
	_bpm_spin.min_value = 40
	_bpm_spin.max_value = 240
	_bpm_spin.value_changed.connect(func(v: float) -> void: _project["bpm"] = int(v))
	_bar.add_child(_bpm_spin)
	_bar.add_child(_lbl("Pattern"))
	_pat_opt = OptionButton.new()
	_pat_opt.item_selected.connect(func(i: int) -> void:
		_pat = i
		_refresh_all())
	_bar.add_child(_pat_opt)
	_bar.add_child(_btn("+", _on_new_pattern, "New pattern"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.add_child(sp)
	_bar.add_child(_lbl("Master"))
	_master = HSlider.new()
	_master.min_value = 0.0
	_master.max_value = 1.0
	_master.step = 0.01
	_master.custom_minimum_size.x = 110
	_master.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_master.value_changed.connect(func(v: float) -> void: _project["master"] = v)
	_bar.add_child(_master)


func _do(action: String) -> void:
	if action.begins_with("add:"):
		_add_channel(action.substr(4))
		return
	if action.begins_with("view:"):
		_toggle_view(action.substr(5))
		return
	match action:
		"new":
			_load_dict(_blank_project(), DEFAULT_PATH)
		"open":
			_pick("open")
		"save":
			_save_project()
		"saveas":
			_pick("save")
		"openwav":
			_pick("open_wav")
		"export":
			_pick("export_song")
		"exportclip":
			_pick("export_clip")
		"settings":
			_open_settings()
		"undo":
			_do_undo()
		"cut":
			_cut()
		"copy":
			_copy()
		"paste":
			_paste()
		"selall":
			_select_all()
		"pat_clear":
			_on_clear_pattern()
		"pl_clear":
			(_project["clips"] as Array).clear()
			_playlist.queue_redraw()
		"pat_new":
			_on_new_pattern()
		"pat_clone":
			_on_clone_pattern()
		"pat_next":
			_pat = mini(_pat + 1, (_project["patterns"] as Array).size() - 1)
			_refresh_all()
		"pat_prev":
			_pat = maxi(_pat - 1, 0)
			_refresh_all()
		"bounce_song":
			_bounce(false)
		"bounce_pat":
			_bounce(true)
		"use_sample":
			_use_as_sample()
		"hum_random":
			_humanise(true)
		"hum_flat":
			_humanise(false)
		"kb_toggle":
			_keys_btn.button_pressed = not _keys_btn.button_pressed
		"midi_toggle":
			_midi_btn.button_pressed = not _midi_btn.button_pressed
		"rec_toggle":
			_rec_btn.button_pressed = not _rec_btn.button_pressed
		"oct_down":
			_shift_octave(-1)
		"oct_up":
			_shift_octave(1)
		"midi_info":
			_midi_info()
		"audio_in_next":
			_next_audio_input()
		"audio_rec_toggle":
			_toggle_audio_record()
		"info":
			_say("Songs are rendered offline to a clip, then played. Short songs take under a second; long ones a few seconds.")
		"about":
			_say("SoundCraft: channel rack, piano roll, playlist, mixer and a wave editor. Written from scratch for Zetra Blue.")


func _toggle_view(which: String) -> void:
	if which == "all":
		for k in _panels:
			(_panels[k] as Control).visible = true
		for i in _view_popup.item_count:
			if _view_popup.is_item_checkable(i):
				_view_popup.set_item_checked(i, true)
		return
	if not _panels.has(which):
		return
	var p: Control = _panels[which]
	p.visible = not p.visible
	for i in _view_popup.item_count:
		if str(_view_popup.get_item_metadata(i)) == "view:" + which:
			_view_popup.set_item_checked(i, p.visible)


# --- Browser -------------------------------------------------------------------------------------------

func _build_browser() -> Control:
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.item_activated.connect(_on_browser_activate)
	_tree.item_collapsed.connect(func(item: TreeItem) -> void:
		var m = item.get_metadata(0)
		if m is Dictionary and String(m.get("kind", "")) == "folder":
			_open_folders[item.get_text(0)] = not item.collapsed)
	return _tree


func _list_files(folder: String) -> PackedStringArray:
	var dir := ROOT if folder == "Recent files" else ROOT + folder.to_lower().replace(" ", "_") + "/"
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["wav", "sndcraft"]:
			out.append(dir + f)
	return out


func _leaf(parent: TreeItem, text: String, meta: Dictionary) -> void:
	var it := _tree.create_item(parent)
	it.set_text(0, text)
	it.set_metadata(0, meta)


func _rebuild_browser() -> void:
	_tree.clear()
	var root := _tree.create_item()
	for f in BROWSER_FOLDERS:
		var item := _tree.create_item(root)
		item.set_text(0, f)
		item.set_metadata(0, {"kind": "folder"})
		match f:
			"Current project":
				for i in (_project["patterns"] as Array).size():
					_leaf(item, "Pattern: " + String(_project["patterns"][i]["name"]), {"kind": "pattern", "i": i})
				for i in (_project["channels"] as Array).size():
					_leaf(item, "Channel: " + String(_chan(i)["name"]), {"kind": "channel", "i": i})
			"Plugin database":
				for g in Synth.GROUPS:
					var gi := _tree.create_item(item)
					gi.set_text(0, String(g))
					gi.set_metadata(0, {"kind": "group"})
					for t in (Synth.GROUPS[g] as Array):
						_leaf(gi, String(Synth.TYPE_LABELS[t]), {"kind": "plugin", "type": t})
				var added: Dictionary = {}
				for pl in Plug.all():
					var pd: Dictionary = pl
					if String(pd["kind"]) == "effect":
						continue
					var gname := String(pd["group"])
					if not added.has(gname):
						var gi2 := _tree.create_item(item)
						gi2.set_text(0, gname)
						gi2.set_metadata(0, {"kind": "group"})
						added[gname] = gi2
					if String(pd["kind"]) == "native":
						_leaf(added[gname], String(pd["name"]), {"kind": "native_info", "id": pd["id"]})
					else:
						_leaf(added[gname], String(pd["name"]), {"kind": "plugin", "type": Plug.type_of(String(pd["id"]))})
				if added.is_empty():
					_leaf(item, "(add more in File > Settings...)", {"kind": "settings"})
			"Channel presets":
				for i in PRESETS.size():
					_leaf(item, String(PRESETS[i]["name"]), {"kind": "preset", "i": i})
			"Mixer presets":
				for i in MIXPRESETS.size():
					_leaf(item, String(MIXPRESETS[i]["name"]), {"kind": "mixpreset", "i": i})
				for pl2 in Plug.effects():
					_leaf(item, String((pl2 as Dictionary)["name"]) + " (plugin)", {"kind": "plugfx", "id": (pl2 as Dictionary)["id"]})
			"Humanise":
				_leaf(item, "Random velocity", {"kind": "humanise", "random": true})
				_leaf(item, "Flatten velocity", {"kind": "humanise", "random": false})
			"Demo projects":
				_leaf(item, "Demo beat (loads a sample song)", {"kind": "demo"})
			"Templates":
				_leaf(item, "Empty project", {"kind": "template", "name": "empty"})
				_leaf(item, "Drum kit (4 empty drum channels)", {"kind": "template", "name": "kit"})
		if f in ["Recent files", "Scores", "Backup", "Clipboard files", "Demo projects", "Envelopes", "Misc", "Packs", "Project bones", "Recorded", "Rendered", "Sliced audio", "Soundfonts", "Speech", "Templates"]:
			for path in _list_files(f):
				_leaf(item, path.get_file(), {"kind": "file", "path": path})
		item.collapsed = not bool(_open_folders.get(f, false))


func _on_browser_activate() -> void:
	var item := _tree.get_selected()
	if item == null:
		return
	var m = item.get_metadata(0)
	if not (m is Dictionary):
		return
	match String(m.get("kind", "")):
		"pattern":
			_pat = int(m["i"])
			_refresh_all()
		"channel":
			_sel_ch = int(m["i"])
			_refresh_all()
		"plugin":
			_add_channel(String(m["type"]))
		"preset":
			var p: Dictionary = PRESETS[int(m["i"])]
			var ci := _add_channel(String(p["type"]), String(p["name"]))
			_chan(ci)["fx"] = (p["fx"] as Dictionary).duplicate(true)
			_refresh_all()
		"mixpreset":
			if not _has_channel():
				_say("Select a channel first.")
				return
			_chan(_sel_ch)["fx"] = (MIXPRESETS[int(m["i"])]["fx"] as Dictionary).duplicate(true)
			_refresh_all()
		"plugfx":
			if not _has_channel():
				_say("Select a channel first.")
				return
			_chan(_sel_ch)["fx"] = ((Plug.find(String(m["id"]))["fx"]) as Dictionary).duplicate(true)
			_refresh_all()
		"native_info":
			_say(Plug.NATIVE_NOTE)
		"settings":
			_open_settings()
		"humanise":
			_humanise(bool(m["random"]))
		"demo":
			_load_dict(_demo_project(), DEFAULT_PATH)
			_say("Loaded the demo beat. File > New project gives you a blank one again.")
		"template":
			_load_dict(_blank_project() if String(m["name"]) == "empty" else _drum_kit_project(), DEFAULT_PATH)
		"file":
			var path := String(m["path"])
			if path.get_extension() == "wav":
				_open_wav(path)
			else:
				_load_project(path)


# --- Channel rack --------------------------------------------------------------------------------------

func _build_rack() -> Control:
	var v := VBoxContainer.new()
	var top := HBoxContainer.new()
	v.add_child(top)
	var mb := MenuButton.new()
	mb.text = "+ Add channel"
	var pop := mb.get_popup()
	for i in Synth.TYPES.size():
		pop.add_item(String(Synth.TYPE_LABELS[Synth.TYPES[i]]), i)
	_rack_add_pop = pop
	pop.id_pressed.connect(func(id: int) -> void:
		if id >= PLUG_ID_BASE:
			var ins := Plug.instruments()
			if id - PLUG_ID_BASE < ins.size():
				_add_channel(Plug.type_of(String((ins[id - PLUG_ID_BASE] as Dictionary)["id"])))
		elif id < Synth.TYPES.size():
			_add_channel(Synth.TYPES[id]))
	top.add_child(mb)
	var hint := _lbl("Click squares to place hits. Right-click a channel name for more.")
	hint.add_theme_color_override("font_color", DIM)
	top.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_rack_box = VBoxContainer.new()
	_rack_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rack_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_rack_box)
	return v


func _step_style(bg: Color) -> StyleBoxFlat:
	var s := _sb(bg, 2, 0, 0)
	s.border_color = Color(0, 0, 0, 0.45)
	s.set_border_width_all(1)
	return s


func _rebuild_rack() -> void:
	for c in _rack_box.get_children():
		_rack_box.remove_child(c)
		c.queue_free()
	var chans: Array = _project["channels"]
	if chans.is_empty():
		var empty := _lbl("No channels. Use + Add channel.")
		empty.add_theme_color_override("font_color", DIM)
		_rack_box.add_child(empty)
		return
	var pat := _pattern()
	for ci in chans.size():
		var ch: Dictionary = chans[ci]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		var led := Button.new()
		led.toggle_mode = true
		led.custom_minimum_size = Vector2(16, 16)
		led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		led.tooltip_text = "On / off"
		led.add_theme_stylebox_override("normal", _sb(Color("20262b"), 8, 0, 0))
		led.add_theme_stylebox_override("hover", _sb(Color("2c343a"), 8, 0, 0))
		led.add_theme_stylebox_override("pressed", _sb(LED, 8, 0, 0))
		led.add_theme_stylebox_override("hover_pressed", _sb(LED.lightened(0.2), 8, 0, 0))
		led.set_pressed_no_signal(not bool(ch["mute"]))
		led.toggled.connect(func(on: bool) -> void: ch["mute"] = not on)
		row.add_child(led)
		var vol := HSlider.new()
		vol.min_value = 0.0
		vol.max_value = 1.0
		vol.step = 0.01
		vol.value = float(ch["vol"])
		vol.custom_minimum_size.x = 44
		vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		vol.tooltip_text = "Volume"
		vol.value_changed.connect(func(x: float) -> void: ch["vol"] = x)
		row.add_child(vol)
		var pan := HSlider.new()
		pan.min_value = -1.0
		pan.max_value = 1.0
		pan.step = 0.01
		pan.value = float(ch["pan"])
		pan.custom_minimum_size.x = 36
		pan.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pan.tooltip_text = "Pan"
		pan.value_changed.connect(func(x: float) -> void: ch["pan"] = x)
		row.add_child(pan)
		var name_btn := Button.new()
		name_btn.text = String(ch["name"])
		name_btn.toggle_mode = true
		name_btn.clip_text = true
		name_btn.custom_minimum_size = Vector2(96, 26)
		name_btn.add_theme_stylebox_override("normal", _sb(BG2.darkened(0.1), 3, 6, 2))
		name_btn.add_theme_stylebox_override("hover", _sb(BG2.lightened(0.1), 3, 6, 2))
		name_btn.add_theme_stylebox_override("pressed", _sb(BG2.lightened(0.3), 3, 6, 2))
		name_btn.add_theme_stylebox_override("hover_pressed", _sb(BG2.lightened(0.35), 3, 6, 2))
		name_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		name_btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		name_btn.set_pressed_no_signal(ci == _sel_ch)
		name_btn.pressed.connect(func() -> void:
			_sel_ch = ci
			_refresh_all())
		name_btn.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				_ctx_ch = ci
				_ctx_menu.popup_on_parent(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ZERO)))
		row.add_child(name_btn)
		var steps: Array = pat["steps"][ci]
		for s in Synth.PATTERN_STEPS:
			var b := Button.new()
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(22, 26)
			var base := Color(0.34, 0.35, 0.38) if int(s / 4) % 2 == 0 else Color(0.25, 0.26, 0.29)
			b.add_theme_stylebox_override("normal", _step_style(base))
			b.add_theme_stylebox_override("hover", _step_style(base.lightened(0.15)))
			b.add_theme_stylebox_override("pressed", _step_style(ACCENT))
			b.add_theme_stylebox_override("hover_pressed", _step_style(ACCENT.lightened(0.2)))
			b.set_pressed_no_signal(bool(steps[s]))
			b.toggled.connect(func(on: bool) -> void:
				steps[s] = on
				if on:
					_play_preview(ci, 60))
			row.add_child(b)
		_rack_box.add_child(row)


func _on_ctx(id: int) -> void:
	var chans: Array = _project["channels"]
	if _ctx_ch < 0 or _ctx_ch >= chans.size():
		return
	match id:
		100:
			_sel_ch = _ctx_ch
			_refresh_all()
			_roll_scroll.scroll_vertical = 100
		101:
			_rename_edit.text = String(_chan(_ctx_ch)["name"])
			_rename_dialog.popup_centered()
		102:
			var copy: Dictionary = _chan(_ctx_ch).duplicate(true)
			copy["name"] = String(copy["name"]) + " 2"
			chans.append(copy)
			var src := _ctx_ch
			for pat in _project["patterns"]:
				(pat["steps"] as Array).append((pat["steps"][src] as Array).duplicate(true))
				(pat["notes"] as Array).append((pat["notes"][src] as Array).duplicate(true))
			if _samples.has(src):
				_samples[chans.size() - 1] = _samples[src]
			_sel_ch = chans.size() - 1
			_refresh_all()
		103:
			_remove_channel(_ctx_ch)
		104:
			if Plug.is_plugin(String(_chan(_ctx_ch)["type"])):
				_open_plugin_window(_ctx_ch)
			else:
				_say("This channel uses a built-in instrument. Plugin windows are for plugins added in File > Settings.")
		_:
			if id >= PLUG_ID_BASE:
				var ins := Plug.instruments()
				if id - PLUG_ID_BASE < ins.size():
					_chan(_ctx_ch)["type"] = Plug.type_of(String((ins[id - PLUG_ID_BASE] as Dictionary)["id"]))
					_chan(_ctx_ch).erase("plug")
					_refresh_all()
			elif id >= 0 and id < Synth.TYPES.size():
				_chan(_ctx_ch)["type"] = Synth.TYPES[id]
				_refresh_all()


# --- Piano roll + velocity lane -------------------------------------------------------------------------

func _build_roll() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	_roll_scroll = ScrollContainer.new()
	_roll_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roll_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_roll_scroll)
	_roll = Control.new()
	_roll.custom_minimum_size = Vector2(KEYS_W + CELL_W * Synth.PATTERN_STEPS + 2.0, ROW_H * ROWS)
	_roll.draw.connect(_draw_roll)
	_roll.gui_input.connect(_roll_input)
	_roll_scroll.add_child(_roll)
	_vel = Control.new()
	_vel.custom_minimum_size = Vector2(KEYS_W + CELL_W * Synth.PATTERN_STEPS + 2.0, VEL_H)
	_vel.draw.connect(_draw_vel)
	_vel.gui_input.connect(_vel_input)
	v.add_child(_vel)
	return v


func _pitch_name(p: int) -> String:
	return "%s%d" % [NOTE_NAMES[p % 12], int(p / 12) - 1]


func _is_black(p: int) -> bool:
	return (p % 12) in [1, 3, 6, 8, 10]


func _note_vel(n: Array) -> int:
	return int(n[3]) if n.size() > 3 else 100


func _play_seconds() -> float:
	if _player != null and _player.playing:
		return _player.get_playback_position()
	return -1.0


func _step_seconds() -> float:
	return float(Synth.step_frames(float(_project["bpm"]))) / Synth.RATE


func _draw_roll() -> void:
	var font := ThemeDB.fallback_font
	var grid_w := CELL_W * Synth.PATTERN_STEPS
	for r in ROWS:
		var p := PITCH_TOP - r
		var y := r * ROW_H
		_roll.draw_rect(Rect2(KEYS_W, y, grid_w, ROW_H), Color(0.13, 0.145, 0.17) if _is_black(p) else Color(0.19, 0.205, 0.235))
		_roll.draw_rect(Rect2(0, y, KEYS_W - 2.0, ROW_H - 1.0), Color(0.07, 0.07, 0.08) if _is_black(p) else Color(0.88, 0.89, 0.91))
		if p % 12 == 0:
			_roll.draw_string(font, Vector2(4, y + ROW_H - 4.0), _pitch_name(p), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.1, 0.1, 0.12))
		_roll.draw_line(Vector2(KEYS_W, y), Vector2(KEYS_W + grid_w, y), Color(0, 0, 0, 0.25))
	for c in Synth.PATTERN_STEPS + 1:
		var x := KEYS_W + c * CELL_W
		_roll.draw_line(Vector2(x, 0), Vector2(x, ROW_H * ROWS), Color(1, 1, 1, 0.22) if c % 4 == 0 else Color(1, 1, 1, 0.07))
	if _has_channel():
		for n in _pattern()["notes"][_sel_ch]:
			var r := PITCH_TOP - int(n[0])
			if r < 0 or r >= ROWS:
				continue
			var rect := Rect2(KEYS_W + int(n[1]) * CELL_W + 1.0, r * ROW_H + 1.0, int(n[2]) * CELL_W - 2.0, ROW_H - 2.0)
			_roll.draw_rect(rect, ACCENT.darkened(0.35 * (1.0 - _note_vel(n) / 127.0)))
			_roll.draw_rect(rect, Color(0, 0, 0, 0.5), false, 1.0)
	var t := _play_seconds()
	if t >= 0.0:
		var x2 := KEYS_W + fmod(t / _step_seconds(), float(Synth.PATTERN_STEPS)) * CELL_W
		_roll.draw_line(Vector2(x2, 0), Vector2(x2, ROW_H * ROWS), LED, 2.0)


func _roll_cell(pos: Vector2) -> Vector2i:
	return Vector2i(int((pos.x - KEYS_W) / CELL_W) if pos.x >= KEYS_W else -1, int(pos.y / ROW_H))


func _note_at(col: int, pitch: int) -> Variant:
	for n in _pattern()["notes"][_sel_ch]:
		if int(n[0]) == pitch and col >= int(n[1]) and col < int(n[1]) + int(n[2]):
			return n
	return null


func _roll_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if not mb.pressed:
			_drag_note = null
			return
		if not _has_channel():
			_say("Add a channel first (ADD menu), then click here to draw notes.")
			return
		var cell := _roll_cell(mb.position)
		if cell.x < 0 or cell.x >= Synth.PATTERN_STEPS or cell.y < 0 or cell.y >= ROWS:
			return
		var pitch := PITCH_TOP - cell.y
		var notes: Array = _pattern()["notes"][_sel_ch]
		var hit = _note_at(cell.x, pitch)
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if hit != null:
				notes.erase(hit)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if hit != null:
				notes.erase(hit)
			else:
				var n := [pitch, cell.x, 1, 100]
				notes.append(n)
				_drag_note = n
				_play_preview(_sel_ch, pitch)
		_roll.queue_redraw()
		_vel.queue_redraw()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag_note != null:
		var cell2 := _roll_cell(mm.position)
		var start := int(_drag_note[1])
		_drag_note[2] = clampi(cell2.x - start + 1, 1, Synth.PATTERN_STEPS - start)
		_roll.queue_redraw()


func _draw_vel() -> void:
	var font := ThemeDB.fallback_font
	_vel.draw_rect(Rect2(0, 0, _vel.size.x, VEL_H), BG0)
	_vel.draw_string(font, Vector2(6, 16), "Control", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
	_vel.draw_string(font, Vector2(6, 32), "Velocity", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	for c in Synth.PATTERN_STEPS + 1:
		var x := KEYS_W + c * CELL_W
		_vel.draw_line(Vector2(x, 0), Vector2(x, VEL_H), Color(1, 1, 1, 0.14) if c % 4 == 0 else Color(1, 1, 1, 0.05))
	if _has_channel():
		for n in _pattern()["notes"][_sel_ch]:
			var h := float(_note_vel(n)) / 127.0 * (VEL_H - 10.0)
			var x2 := KEYS_W + int(n[1]) * CELL_W + CELL_W * 0.5
			_vel.draw_line(Vector2(x2, VEL_H), Vector2(x2, VEL_H - h), ACCENT, 3.0)
			_vel.draw_circle(Vector2(x2, VEL_H - h), 4.0, ACCENT.lightened(0.3))


func _vel_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_vel_drag = mb.pressed
		if mb.pressed:
			_set_vel(mb.position)
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _vel_drag:
		_set_vel(mm.position)


func _set_vel(pos: Vector2) -> void:
	if not _has_channel():
		return
	var col := int((pos.x - KEYS_W) / CELL_W)
	var v := clampi(int((VEL_H - pos.y) / (VEL_H - 10.0) * 127.0), 1, 127)
	for n in _pattern()["notes"][_sel_ch]:
		if int(n[1]) == col or (col >= int(n[1]) and col < int(n[1]) + int(n[2])):
			while (n as Array).size() < 4:
				n.append(100)
			n[3] = v
	_vel.queue_redraw()
	_roll.queue_redraw()


func _humanise(randomise: bool) -> void:
	if not _has_channel():
		_say("Select a channel first.")
		return
	var count := 0
	for n in _pattern()["notes"][_sel_ch]:
		while (n as Array).size() < 4:
			n.append(100)
		n[3] = randi_range(60, 120) if randomise else 100
		count += 1
	_roll.queue_redraw()
	_vel.queue_redraw()
	_say("%s velocity on %d note(s)." % ["Randomised" if randomise else "Flattened", count])


# --- Playlist --------------------------------------------------------------------------------------------

func _build_playlist() -> Control:
	var scroll := ScrollContainer.new()
	_playlist = Control.new()
	_playlist.custom_minimum_size = Vector2(PL_HEAD + PL_BARS * PL_BAR_W, PL_RULER + PL_TRACKS * PL_TRACK_H)
	_playlist.draw.connect(_draw_playlist)
	_playlist.gui_input.connect(_pl_input)
	scroll.add_child(_playlist)
	return scroll


func _draw_playlist() -> void:
	var font := ThemeDB.fallback_font
	var w := PL_HEAD + PL_BARS * PL_BAR_W
	var h := PL_RULER + PL_TRACKS * PL_TRACK_H
	_playlist.draw_rect(Rect2(0, 0, w, h), BG0)
	_playlist.draw_rect(Rect2(0, 0, w, PL_RULER), BG2)
	_playlist.draw_rect(Rect2(0, PL_RULER, PL_HEAD, h - PL_RULER), BG1)
	for b in PL_BARS + 1:
		var x := PL_HEAD + b * PL_BAR_W
		_playlist.draw_line(Vector2(x, PL_RULER if b % 4 != 0 else 0.0), Vector2(x, h), Color(1, 1, 1, 0.2) if b % 4 == 0 else Color(1, 1, 1, 0.07))
		if b < PL_BARS:
			_playlist.draw_string(font, Vector2(x + 4, 14), str(b + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
	for t in PL_TRACKS + 1:
		var y := PL_RULER + t * PL_TRACK_H
		_playlist.draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.45))
		if t < PL_TRACKS:
			_playlist.draw_string(font, Vector2(8, y + PL_TRACK_H * 0.62), "Track %d" % (t + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
	var pats: Array = _project["patterns"]
	for c in _project["clips"]:
		var pi := int(c[2])
		if pi < 0 or pi >= pats.size():
			continue
		var rect := Rect2(PL_HEAD + int(c[1]) * PL_BAR_W + 1.0, PL_RULER + int(c[0]) * PL_TRACK_H + 2.0, PL_BAR_W - 2.0, PL_TRACK_H - 4.0)
		_playlist.draw_rect(rect, PATTERN_COLORS[pi % PATTERN_COLORS.size()])
		_playlist.draw_rect(rect, Color(0, 0, 0, 0.5), false, 1.0)
		_playlist.draw_string(font, Vector2(rect.position.x + 3, rect.position.y + 14), str(pi + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	var t2 := _play_seconds()
	if t2 >= 0.0 and _play_song_mode:
		var x2 := PL_HEAD + t2 / (_step_seconds() * Synth.PATTERN_STEPS) * PL_BAR_W
		_playlist.draw_line(Vector2(x2, 0), Vector2(x2, h), LED, 2.0)


func _pl_cell(pos: Vector2) -> Vector2i:
	var bar := int((pos.x - PL_HEAD) / PL_BAR_W) if pos.x >= PL_HEAD else -1
	var track := int((pos.y - PL_RULER) / PL_TRACK_H) if pos.y >= PL_RULER else -1
	return Vector2i(bar, track)


func _pl_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			_pl_button = mb.button_index
			_pl_paint(_pl_cell(mb.position))
		elif not mb.pressed:
			_pl_button = 0
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _pl_button != 0:
		_pl_paint(_pl_cell(mm.position))


func _pl_paint(cell: Vector2i) -> void:
	if cell.x < 0 or cell.x >= PL_BARS or cell.y < 0 or cell.y >= PL_TRACKS:
		return
	var clips: Array = _project["clips"]
	var idx := -1
	for i in clips.size():
		if int(clips[i][0]) == cell.y and int(clips[i][1]) == cell.x:
			idx = i
	if _pl_button == MOUSE_BUTTON_RIGHT:
		if idx >= 0:
			clips.remove_at(idx)
	elif idx >= 0:
		clips[idx][2] = _pat
	else:
		clips.append([cell.y, cell.x, _pat])
	_playlist.queue_redraw()


# --- Mixer + slots ----------------------------------------------------------------------------------------

func _build_bottom_tabs() -> Control:
	_bottom_tabs = TabContainer.new()
	var mix := HBoxContainer.new()
	mix.name = "Mixer"
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mix.add_child(scroll)
	_mixer_box = HBoxContainer.new()
	_mixer_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_mixer_box)
	var slots := PanelContainer.new()
	slots.add_theme_stylebox_override("panel", _sb(BG0, 0, 8, 6))
	slots.custom_minimum_size.x = 210
	_slots_box = VBoxContainer.new()
	slots.add_child(_slots_box)
	mix.add_child(slots)
	_bottom_tabs.add_child(mix)
	_build_wave_page()
	_bottom_tabs.tab_changed.connect(func(i: int) -> void:
		(_titles["mixer"] as Label).text = "Mixer" if i == 0 else "Wave editor")
	return _bottom_tabs


func _strip(sname: String, vol: float, selected: bool, on_vol: Callable) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _sb(BG2.lightened(0.12) if selected else BG2, 3, 4, 4))
	panel.custom_minimum_size.x = 76
	var v := VBoxContainer.new()
	panel.add_child(v)
	var name_lbl := Label.new()
	name_lbl.text = sname
	name_lbl.clip_text = true
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_lbl)
	var fader := VSlider.new()
	fader.min_value = 0.0
	fader.max_value = 1.0
	fader.step = 0.01
	fader.value = vol
	fader.custom_minimum_size.y = 110
	fader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fader.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fader.value_changed.connect(on_vol)
	v.add_child(fader)
	var holder := VBoxContainer.new()
	holder.add_child(panel)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.set_meta("inner", v)
	return holder


func _rebuild_mixer() -> void:
	for c in _mixer_box.get_children():
		_mixer_box.remove_child(c)
		c.queue_free()
	var master := _strip("Master", float(_project["master"]), false, func(x: float) -> void:
		_project["master"] = x
		_master.set_value_no_signal(x))
	_mixer_box.add_child(master)
	for ci in (_project["channels"] as Array).size():
		var ch: Dictionary = _chan(ci)
		var strip := _strip(String(ch["name"]), float(ch["vol"]), ci == _sel_ch, func(x: float) -> void: ch["vol"] = x)
		var inner: VBoxContainer = (strip.get_child(0) as PanelContainer).get_meta("inner")
		var pan := HSlider.new()
		pan.min_value = -1.0
		pan.max_value = 1.0
		pan.step = 0.01
		pan.value = float(ch["pan"])
		pan.tooltip_text = "Pan"
		pan.value_changed.connect(func(x: float) -> void: ch["pan"] = x)
		inner.add_child(pan)
		inner.add_child(_toggle("Mute", bool(ch["mute"]), func(on: bool) -> void: ch["mute"] = on))
		inner.add_child(_toggle("Solo", bool(ch.get("solo", false)), func(on: bool) -> void: ch["solo"] = on))
		var pick := Button.new()
		pick.text = "Select"
		pick.pressed.connect(func() -> void:
			_sel_ch = ci
			_refresh_all())
		inner.add_child(pick)
		_mixer_box.add_child(strip)


func _fx_spin(label: String, key: String, maxv: float, step: float) -> void:
	var fx: Dictionary = _chan(_sel_ch)["fx"]
	_slots_box.add_child(_lbl(label))
	var sp := SpinBox.new()
	sp.min_value = 0.0
	sp.max_value = maxv
	sp.step = step
	sp.value = float(fx.get(key, 0.45 if key == "echo_mix" else 0.0))
	sp.value_changed.connect(func(v: float) -> void: fx[key] = v)
	_slots_box.add_child(sp)


func _rebuild_slots() -> void:
	for c in _slots_box.get_children():
		_slots_box.remove_child(c)
		c.queue_free()
	if not _has_channel():
		var l := _lbl("Slots\nNo channel selected.")
		l.add_theme_color_override("font_color", DIM)
		_slots_box.add_child(l)
		return
	var ch := _chan(_sel_ch)
	if not (ch.get("fx") is Dictionary):
		ch["fx"] = {}
	_slots_box.add_child(_lbl("Slots - " + String(ch["name"])))
	_fx_spin("Low-pass Hz (0 = off)", "lp", 20000.0, 50.0)
	_fx_spin("High-pass Hz (0 = off)", "hp", 20000.0, 50.0)
	_fx_spin("Echo ms (0 = off)", "echo", 1500.0, 10.0)
	_fx_spin("Echo level (0 to 0.9)", "echo_mix", 0.9, 0.05)


# --- Wave editor (audio side) ------------------------------------------------------------------------------

func _build_wave_page() -> void:
	var page := VBoxContainer.new()
	page.name = "Wave editor"
	_bottom_tabs.add_child(page)
	var row1 := HFlowContainer.new()
	page.add_child(row1)
	row1.add_child(_btn("Open WAV", _pick.bind("open_wav")))
	row1.add_child(_btn("Bounce song", _bounce.bind(false), "Render the playlist into the editor"))
	row1.add_child(_btn("Bounce pattern", _bounce.bind(true)))
	row1.add_child(_btn("Play", _wave_play.bind(false)))
	row1.add_child(_btn("Play selection", _wave_play.bind(true)))
	row1.add_child(_btn("Stop", _stop))
	row1.add_child(_btn("Export WAV", _pick.bind("export_clip")))
	row1.add_child(_btn("Use as sample", _use_as_sample, "Add the selection (or whole clip) as a sample channel"))
	var row2 := HFlowContainer.new()
	page.add_child(row2)
	row2.add_child(_btn("Undo", _do_undo))
	row2.add_child(_btn("Cut", _cut))
	row2.add_child(_btn("Copy", _copy))
	row2.add_child(_btn("Paste", _paste))
	row2.add_child(_btn("Delete", _delete_sel))
	row2.add_child(_btn("Trim", _trim))
	row2.add_child(_btn("Select all", _select_all))
	row2.add_child(_btn("Zoom in", _zoom.bind(0.5)))
	row2.add_child(_btn("Zoom out", _zoom.bind(2.0)))
	row2.add_child(_btn("Fit", _fit))
	var fx := MenuButton.new()
	fx.text = "Effects"
	var pop := fx.get_popup()
	for e in [["Amplify...", 0], ["Normalize", 1], ["Fade in", 2], ["Fade out", 3], ["Reverse", 4], ["Invert", 5], ["Silence", 6], ["Echo...", 7], ["Low-pass...", 8], ["High-pass...", 9], ["Speed x2", 10], ["Speed x0.5", 11], ["Change speed...", 12]]:
		pop.add_item(String(e[0]), int(e[1]))
	pop.id_pressed.connect(_effect)
	row2.add_child(fx)
	_wave = Control.new()
	_wave.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wave.custom_minimum_size.y = 120
	_wave.clip_contents = true
	_wave.draw.connect(_draw_wave)
	_wave.gui_input.connect(_wave_input)
	_wave.resized.connect(_wave.queue_redraw)
	page.add_child(_wave)
	_scroll = HScrollBar.new()
	_scroll.value_changed.connect(func(v: float) -> void:
		_view_start = int(v)
		_wave.queue_redraw())
	page.add_child(_scroll)


func _wave_changed() -> void:
	_sel_a = clampi(_sel_a, 0, _clip.size())
	_sel_b = clampi(_sel_b, 0, _clip.size())
	_view_len = clampi(_view_len, 64, maxi(64, _clip.size()))
	_view_start = clampi(_view_start, 0, maxi(0, _clip.size() - _view_len))
	if _scroll != null:
		_scroll.max_value = maxf(1.0, float(_clip.size()))
		_scroll.page = float(_view_len)
		_scroll.set_value_no_signal(float(_view_start))
	if _wave != null:
		_wave.queue_redraw()


func _frame_x(f: int) -> float:
	return float(f - _view_start) / float(_view_len) * _wave.size.x


func _x_frame(x: float) -> int:
	return clampi(_view_start + int(x / maxf(1.0, _wave.size.x) * _view_len), 0, _clip.size())


func _draw_wave() -> void:
	var sz := _wave.size
	_wave.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.1, 0.11, 0.13))
	var mid := sz.y * 0.5
	_wave.draw_line(Vector2(0, mid), Vector2(sz.x, mid), Color(1, 1, 1, 0.15))
	var font := ThemeDB.fallback_font
	if _clip.is_empty():
		_wave.draw_string(font, Vector2(16, mid), "Empty. Open a WAV, or Bounce the song here.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6))
		return
	if _sel_b > _sel_a:
		var x0 := _frame_x(_sel_a)
		var x1 := _frame_x(_sel_b)
		_wave.draw_rect(Rect2(x0, 0, x1 - x0, sz.y), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.28))
	var cols := int(sz.x)
	for x in cols:
		var a := _view_start + int(float(x) / cols * _view_len)
		var b := mini(_clip.size(), maxi(a + 1, _view_start + int(float(x + 1) / cols * _view_len)))
		if a >= _clip.size():
			break
		var lo := 1.0
		var hi := -1.0
		for i in range(a, b):
			lo = minf(lo, _clip[i])
			hi = maxf(hi, _clip[i])
		_wave.draw_line(Vector2(x, mid - hi * (mid - 4.0)), Vector2(x, mid - lo * (mid - 4.0) + 1.0), Color("6fd1ff"))
	if _sel_b <= _sel_a:
		var cx := _frame_x(_sel_a)
		_wave.draw_line(Vector2(cx, 0), Vector2(cx, sz.y), ACCENT)
	_wave.draw_string(font, Vector2(6, 14), "%.2f s" % (float(_view_start) / Synth.RATE), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.7))
	_wave.draw_string(font, Vector2(sz.x - 110, 14), "%.2f s total" % (float(_clip.size()) / Synth.RATE), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.7))


func _wave_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_selecting = true
				_anchor = _x_frame(mb.position.x)
				_sel_a = _anchor
				_sel_b = _anchor
			else:
				_selecting = false
			_wave_changed()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var f := _x_frame(mb.position.x)
			var k := 0.8 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25
			_view_len = clampi(int(_view_len * k), 64, maxi(64, _clip.size()))
			_view_start = f - int(mb.position.x / maxf(1.0, _wave.size.x) * _view_len)
			_wave_changed()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _selecting:
		var f2 := _x_frame(mm.position.x)
		_sel_a = mini(_anchor, f2)
		_sel_b = maxi(_anchor, f2)
		_wave.queue_redraw()


func _range() -> Vector2i:
	if _sel_b > _sel_a:
		return Vector2i(_sel_a, _sel_b)
	return Vector2i(0, _clip.size())


func _push_undo() -> void:
	_undo.append(_clip.duplicate())
	if _undo.size() > 20:
		_undo.pop_front()


func _do_undo() -> void:
	if _undo.is_empty():
		_say("Nothing to undo.")
		return
	_clip = _undo.pop_back()
	_wave_changed()


func _select_all() -> void:
	_sel_a = 0
	_sel_b = _clip.size()
	_wave_changed()


func _zoom(k: float) -> void:
	_view_len = clampi(int(_view_len * k), 64, maxi(64, _clip.size()))
	_wave_changed()


func _fit() -> void:
	_view_start = 0
	_view_len = maxi(64, _clip.size())
	_wave_changed()


func _cut() -> void:
	if _sel_b <= _sel_a:
		return
	_copy()
	_delete_sel()


func _copy() -> void:
	if _sel_b > _sel_a:
		_clipboard = _clip.slice(_sel_a, _sel_b)
		_say("Copied %.2f s." % (float(_clipboard.size()) / Synth.RATE))


func _paste() -> void:
	if _clipboard.is_empty():
		return
	_push_undo()
	var out := _clip.slice(0, _sel_a)
	out.append_array(_clipboard)
	out.append_array(_clip.slice(_sel_a))
	_clip = out
	_sel_b = _sel_a + _clipboard.size()
	_wave_changed()


func _delete_sel() -> void:
	if _sel_b <= _sel_a:
		return
	_push_undo()
	var out := _clip.slice(0, _sel_a)
	out.append_array(_clip.slice(_sel_b))
	_clip = out
	_sel_b = _sel_a
	_wave_changed()


func _trim() -> void:
	if _sel_b <= _sel_a:
		return
	_push_undo()
	_clip = _clip.slice(_sel_a, _sel_b)
	_sel_a = 0
	_sel_b = 0
	_fit()


func _effect(id: int) -> void:
	if _clip.is_empty():
		_say("Nothing in the wave editor yet.")
		return
	var r := _range()
	match id:
		0, 7, 8, 9, 12:
			_param_id = id
			var info: Array = {0: ["Gain in dB (negative = quieter)", 6.0], 7: ["Echo delay in milliseconds", 300.0], 8: ["Low-pass cutoff in Hz", 2000.0], 9: ["High-pass cutoff in Hz", 300.0], 12: ["Speed factor (2 = twice as fast)", 1.5]}[id]
			_param_dialog.title = "Effect"
			_param_label.text = String(info[0])
			_param_spin.value = float(info[1])
			_param_dialog.popup_centered()
			return
		1: _apply(Synth.normalize(_clip, r.x, r.y))
		2: _apply(Synth.fade(_clip, r.x, r.y, true))
		3: _apply(Synth.fade(_clip, r.x, r.y, false))
		4: _apply(Synth.reverse(_clip, r.x, r.y))
		5: _apply(Synth.invert(_clip, r.x, r.y))
		6: _apply(Synth.silence(_clip, r.x, r.y))
		10: _apply(Synth.change_speed(_clip, r.x, r.y, 2.0))
		11: _apply(Synth.change_speed(_clip, r.x, r.y, 0.5))


func _run_param() -> void:
	var r := _range()
	var v := _param_spin.value
	match _param_id:
		0: _apply(Synth.amplify(_clip, r.x, r.y, pow(10.0, v / 20.0)))
		7: _apply(Synth.echo(_clip, r.x, r.y, v / 1000.0, 0.5))
		8: _apply(Synth.lowpass(_clip, r.x, r.y, v))
		9: _apply(Synth.highpass(_clip, r.x, r.y, v))
		12: _apply(Synth.change_speed(_clip, r.x, r.y, maxf(0.1, v)))


func _apply(result: PackedFloat32Array) -> void:
	_push_undo()
	_clip = result
	_wave_changed()
	_say("Effect applied (Undo reverts it).")


func _wave_play(selection: bool) -> void:
	if _clip.is_empty():
		return
	var r := _range() if selection else Vector2i(0, _clip.size())
	_player.stream = Synth.to_stream(_clip.slice(r.x, r.y), false)
	_player.play()
	set_process(true)


func _bounce(pattern_only: bool) -> void:
	_say("Rendering...")
	var buf := Synth.render(_project, _samples, _pat if pattern_only else -1)
	if buf.is_empty():
		_say("The playlist is empty (pick a pattern in a bar), or nothing to render.")
		return
	_push_undo()
	_clip = Synth.to_mono(buf)
	_sel_a = 0
	_sel_b = 0
	_fit()
	_bottom_tabs.current_tab = 1
	_say("Bounced %.1f s into the wave editor (mono)." % (float(_clip.size()) / Synth.RATE))


func _use_as_sample() -> void:
	if _clip.is_empty():
		_say("The wave editor is empty.")
		return
	var r := _range()
	var data := _clip.slice(r.x, r.y)
	var ci := _add_channel("sample")
	var ch := _chan(ci)
	ch["name"] = "Sample %d" % (ci + 1)
	DirAccess.make_dir_recursive_absolute(ROOT + "sliced_audio")
	var path := ROOT + "sliced_audio/sample_%d_%d.wav" % [ci, Time.get_ticks_msec() % 100000]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(Synth.wav_file(data, 1))
		f.close()
		ch["path"] = path
		EditorInterface.get_resource_filesystem().scan()
	_samples[ci] = data
	_refresh_all()
	_say("Added '%s' as a sample channel (click its squares to trigger it)." % ch["name"])


# --- Playback ---------------------------------------------------------------------------------------------

func _play() -> void:
	if (_project["channels"] as Array).is_empty():
		_say("Nothing to play yet: add a channel and place some hits first.")
		return
	_say("Rendering...")
	var buf := Synth.render(_project, _samples, -1 if _play_song_mode else _pat)
	if buf.is_empty():
		_say("The playlist is empty. Paint some pattern clips into it, or switch SONG to PAT.")
		return
	if _rec_on and not _play_song_mode:
		_add_metronome(buf)
	_player.stream = Synth.to_stream(buf, true)
	if _rec_on and not _play_song_mode:       # recording: the pattern loops, so you can play along
		var st := _player.stream as AudioStreamWAV
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = Synth.PATTERN_STEPS * Synth.step_frames(float(_project["bpm"]))
	_player.play()
	set_process(true)
	_say("Playing %.1f s (%s)." % [float(buf.size() / 2) / Synth.RATE, "song" if _play_song_mode else "pattern"])


func _stop() -> void:
	_player.stop()


func _play_preview(ci: int, pitch: int) -> void:
	if ci < 0 or ci >= (_project["channels"] as Array).size():
		return
	var ch := _chan(ci)
	var st := _live_stream(ci, String(ch["type"]), pitch)
	if st != null:
		_pool_play(st, linear_to_db(maxf(0.01, float(ch["vol"]))))


func _process(_delta: float) -> void:
	if _player != null and _player.playing:
		var t := _player.get_playback_position()
		_time_label.text = "%d:%02d:%02d" % [int(t / 60.0), int(fmod(t, 60.0)), int(fmod(t, 1.0) * 100.0)]
		_playlist.queue_redraw()
		_roll.queue_redraw()
	else:
		_playlist.queue_redraw()
		_roll.queue_redraw()
		set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != KEY_SPACE or not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return
	if _player.playing:
		_stop()
	else:
		_play()
	get_viewport().set_input_as_handled()


# --- Patterns ----------------------------------------------------------------------------------------------

func _on_new_pattern() -> void:
	var pats: Array = _project["patterns"]
	pats.append(_new_pattern("Pattern %d" % (pats.size() + 1), (_project["channels"] as Array).size()))
	_pat = pats.size() - 1
	_refresh_all()


func _on_clone_pattern() -> void:
	var pats: Array = _project["patterns"]
	var copy: Dictionary = _pattern().duplicate(true)
	copy["name"] = String(copy["name"]) + " copy"
	pats.append(copy)
	_pat = pats.size() - 1
	_refresh_all()


func _on_clear_pattern() -> void:
	_project["patterns"][_pat] = _new_pattern(String(_pattern()["name"]), (_project["channels"] as Array).size())
	_refresh_all()


func _refresh_all() -> void:
	if _rack_box == null:
		return
	Synth.ensure_shape(_project)
	var pats: Array = _project["patterns"]
	var chans: Array = _project["channels"]
	_pat = clampi(_pat, 0, pats.size() - 1)
	if chans.is_empty():
		_sel_ch = -1
	elif _sel_ch < 0 or _sel_ch >= chans.size():
		_sel_ch = 0
	_bpm_spin.set_value_no_signal(float(_project["bpm"]))
	_master.set_value_no_signal(float(_project["master"]))
	_pat_opt.clear()
	for p in pats:
		_pat_opt.add_item(String(p["name"]))
	_pat_opt.select(_pat)
	(_titles["roll"] as Label).text = "Piano roll - " + (String(_chan(_sel_ch)["name"]) if _has_channel() else "no channel")
	_rebuild_rack()
	_rebuild_mixer()
	_rebuild_slots()
	_rebuild_browser()
	_refresh_plugin_menus()
	_roll.queue_redraw()
	_vel.queue_redraw()
	_playlist.queue_redraw()
	_wave_changed()


# --- Files -------------------------------------------------------------------------------------------------

func _pick(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	match mode:
		"open":
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.add_filter("*.sndcraft", "SoundCraft project")
		"open_wav":
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.add_filter("*.wav", "WAV audio")
		"export_song", "export_clip":
			DirAccess.make_dir_recursive_absolute(ROOT + "rendered")
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.wav", "WAV audio")
			_file_dialog.current_dir = ROOT + "rendered"
		"save":
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.sndcraft", "SoundCraft project")
	_file_dialog.popup_centered_ratio(0.6)


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s (error %d)." % [path, FileAccess.get_open_error()])
		return false
	f.store_buffer(bytes)
	f.close()
	if path.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()
	return true


func _open_wav(path: String) -> void:
	var parsed := Synth.parse_wav(FileAccess.get_file_as_bytes(path))
	if parsed.is_empty():
		_say("Could not read %s as a WAV file." % path.get_file())
		return
	_push_undo()
	_clip = parsed["samples"]
	_sel_a = 0
	_sel_b = 0
	_fit()
	_bottom_tabs.current_tab = 1
	_say("Opened %s (%.1f s, mixed to mono, %d Hz)." % [path.get_file(), float(_clip.size()) / Synth.RATE, int(parsed["orig_rate"])])


func _on_file_picked(path: String) -> void:
	match _dialog_mode:
		"open":
			_load_project(path)
		"save":
			_path = path if path.get_extension() != "" else path + ".sndcraft"
			_save_project()
		"open_wav":
			_open_wav(path)
		"export_clip":
			if _clip.is_empty():
				_say("The wave editor is empty.")
				return
			var r := _range()
			var out := path if path.get_extension() != "" else path + ".wav"
			if _write_bytes(out, Synth.wav_file(_clip.slice(r.x, r.y), 1)):
				_say("Exported %s." % out)
		"export_song":
			var buf := Synth.render(_project, _samples, -1)
			if buf.is_empty():
				_say("The playlist is empty: paint some pattern clips into it first.")
				return
			var out2 := path if path.get_extension() != "" else path + ".wav"
			if _write_bytes(out2, Synth.wav_file(buf, 2)):
				_say("Exported %s (%.1f s)." % [out2, float(buf.size() / 2) / Synth.RATE])


func _save_project() -> void:
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f == null:
		_pick("save")
		return
	var text := JSON.stringify({"format": 2, "project": _project}, "\t")
	f.store_string(text)
	f.close()
	DirAccess.make_dir_recursive_absolute(ROOT + "backup")
	var b := FileAccess.open(ROOT + "backup/" + _path.get_file().get_basename() + "_backup.sndcraft", FileAccess.WRITE)
	if b != null:
		b.store_string(text)
		b.close()
	_say("Saved %s (a backup copy is in soundcraft/backup)." % _path)
	EditorInterface.get_resource_filesystem().scan()


func _load_project(path: String) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or not (data.get("project") is Dictionary):
		_say("%s is not a SoundCraft project." % path.get_file())
		return
	var p: Dictionary = data["project"]
	if not (p.get("channels") is Array) or not (p.get("patterns") is Array) or (p["patterns"] as Array).is_empty():
		_say("%s is missing parts of the project." % path.get_file())
		return
	_load_dict(p, path)
	_say("Opened %s" % path.get_file())


func _load_dict(p: Dictionary, path: String) -> void:
	_close_plugin_windows()
	p["bpm"] = int(p.get("bpm", 120))
	p["master"] = float(p.get("master", 0.8))
	_project = p
	_samples.clear()
	var chans: Array = _project["channels"]
	for ci in chans.size():
		var sp := String(chans[ci].get("path", ""))
		if sp != "" and FileAccess.file_exists(sp):
			var parsed := Synth.parse_wav(FileAccess.get_file_as_bytes(sp))
			if not parsed.is_empty():
				_samples[ci] = parsed["samples"]
	_path = path
	_pat = 0
	_sel_ch = 0 if not chans.is_empty() else -1
	_refresh_all()


# --- playing and recording live: computer keyboard, MIDI keyboard, audio input ---------------------------
# Plug in a MIDI keyboard (MIDI button) or use the computer keyboard (KEYS button) to play the selected channel's
# instrument. REC + Play loops the pattern with a click and writes what you play into the piano roll.

const PIANO_KEYS := {
	KEY_Z: 0, KEY_S: 1, KEY_X: 2, KEY_D: 3, KEY_C: 4, KEY_V: 5, KEY_G: 6, KEY_B: 7, KEY_H: 8, KEY_N: 9, KEY_J: 10, KEY_M: 11,
	KEY_Q: 12, KEY_2: 13, KEY_W: 14, KEY_3: 15, KEY_E: 16, KEY_R: 17, KEY_5: 18, KEY_T: 19, KEY_6: 20, KEY_Y: 21, KEY_7: 22, KEY_U: 23,
	KEY_I: 24, KEY_9: 25, KEY_O: 26, KEY_0: 27, KEY_P: 28,
}


func _set_kb(on: bool) -> void:
	_kb_on = on
	if on:
		_warm_live()
		_say("Computer keyboard piano on: Z S X D C V G B H N J M play from C%d, Q 2 W 3 E R 5 T 6 Y 7 U from C%d. [ and ] change the octave." % [4 + _kb_octave, 5 + _kb_octave])
	else:
		_release_all()
		_say("Computer keyboard piano off.")


func _set_midi(on: bool) -> void:
	_midi_on = on
	if on:
		OS.open_midi_inputs()
		_warm_live()
		var names := OS.get_connected_midi_inputs()
		if names.is_empty():
			_say("MIDI on, but no MIDI keyboard was found. Plug it in, then switch MIDI off and on again.")
		else:
			_say("MIDI on: %s. Play the selected channel's instrument." % ", ".join(names))
	else:
		OS.close_midi_inputs()
		_release_all()
		_say("MIDI input off.")


func _midi_info() -> void:
	var names := OS.get_connected_midi_inputs()
	_say("MIDI keyboards found: %s" % (", ".join(names) if not names.is_empty() else "none. Plug one in, then switch MIDI off and on."))


func _set_rec(on: bool) -> void:
	_rec_on = on
	if on:
		_say("REC armed. Pick the instrument's channel, press Play: the pattern loops with a click and the notes you play are written into the piano roll (nearest step).")
	else:
		_say("REC off.")


func _shift_octave(d: int) -> void:
	_kb_octave = clampi(_kb_octave + d, -3, 3)
	_say("Keyboard octave: the bottom row starts at C%d." % (4 + _kb_octave))


## The channel played live: the selected one, or a new Grand piano if the project has none yet.
func _live_channel() -> int:
	var chans: Array = _project["channels"]
	if chans.is_empty():
		var ci := _add_channel("piano")
		_sel_ch = ci
		_refresh_all()
		return ci
	if _sel_ch >= 0 and _sel_ch < chans.size():
		return _sel_ch
	return 0


## Frames a live note is made for. Held instruments get long notes; ringing ones their natural length.
func _live_hold(ctype: String) -> int:
	match ctype:
		"piano", "epiano":
			return int(Synth.RATE * 1.5)
		"pluck":
			return int(Synth.RATE * 1.2)
		"bell":
			return int(Synth.RATE * 2.0)
	return int(Synth.RATE * 3.0)


func _live_stream(ci: int, ctype: String, pitch: int) -> AudioStreamWAV:
	var drum := not Synth.is_note_type(ctype)
	var p := 60 if (drum and ctype != "sample") else pitch
	var plug_vals: Dictionary = _chan(ci).get("plug", {}) if ci >= 0 and ci < (_project["channels"] as Array).size() else {}
	var key := "%s:%d:%d" % [ctype, p, ci if ctype == "sample" else -1]
	if Plug.is_plugin(ctype):
		key += "|%d|%d" % [ci, hash(plug_vals)]
	_live_mutex.lock()
	var hit: Variant = _live_cache.get(key)
	_live_mutex.unlock()
	if hit != null:
		return hit as AudioStreamWAV
	var smp: PackedFloat32Array = _samples.get(ci, PackedFloat32Array())
	var v := Synth.voice_samples(ctype, p, _live_hold(ctype), smp, plug_vals)
	if v.is_empty():
		return null
	var st := Synth.to_stream(v, false)
	_live_mutex.lock()
	_live_cache[key] = st
	_live_mutex.unlock()
	return st


## Makes the notes of the selected instrument ahead of time in the background, so the first keys do not lag.
func _warm_live() -> void:
	var chans: Array = _project["channels"]
	if chans.is_empty():
		return
	var ctype := String(_chan(clampi(_sel_ch, 0, chans.size() - 1))["type"])
	if not Synth.Inst.is_instrument(ctype) or _warm_for == ctype:
		return
	_warm_for = ctype
	var lo := PITCH_TOP - ROWS + 1 - 12
	var hi := PITCH_TOP + 12
	var hold := _live_hold(ctype)
	WorkerThreadPool.add_task(func() -> void:
		for p in range(lo, hi + 1):
			var key := "%s:%d:-1" % [ctype, p]
			_live_mutex.lock()
			var have := _live_cache.has(key)
			_live_mutex.unlock()
			if have:
				continue
			var st := Synth.to_stream(Synth.voice_samples(ctype, p, hold, PackedFloat32Array()), false)
			_live_mutex.lock()
			_live_cache[key] = st
			_live_mutex.unlock())


func _pool_play(stream: AudioStream, db: float) -> int:
	var idx := _vnext
	_vnext = (_vnext + 1) % _voices.size()
	var pl := _voices[idx]
	_vgen[idx] += 1
	pl.stop()
	pl.stream = stream
	pl.volume_db = db
	pl.play()
	return idx


func _live_note_on(pitch: int, vel: int) -> void:
	var ci := _live_channel()
	if ci < 0:
		return
	_sel_ch = ci
	var ch := _chan(ci)
	var ctype := String(ch["type"])
	_warm_live()
	var st := _live_stream(ci, ctype, pitch)
	if st == null:
		return
	var idx := _pool_play(st, linear_to_db(clampf(float(vel) / 127.0, 0.05, 1.0) * float(ch["vol"]) * 1.1))
	var step := _rec_step() if _rec_on else -1
	if not Synth.is_note_type(ctype):          # drums and samples are one-shots
		if step >= 0:
			_commit_note(ci, pitch, step, 1, vel)
		return
	_held[pitch] = {"voice": idx, "gen": _vgen[idx], "t0": Time.get_ticks_msec(), "vel": vel, "step": step, "ci": ci}


func _live_note_off(pitch: int) -> void:
	if _sustain:
		if not _pedal_pending.has(pitch):
			_pedal_pending.append(pitch)
		return
	_end_note(pitch)


func _end_note(pitch: int) -> void:
	var h: Variant = _held.get(pitch)
	if h == null:
		return
	_held.erase(pitch)
	var hd: Dictionary = h
	var idx: int = hd["voice"]
	var gen: int = hd["gen"]
	var ctype := String(_chan(int(hd["ci"]))["type"])
	var fade := 0.12
	match ctype:
		"piano", "epiano":
			fade = 0.3
		"strings", "pad":
			fade = 0.45
		"bell":
			fade = 0.6
		"pluck":
			fade = 0.25
		"organ":
			fade = 0.05
	var pl := _voices[idx]
	var tw := create_tween()
	tw.tween_property(pl, "volume_db", -60.0, fade)
	tw.tween_callback(func() -> void:
		if _vgen[idx] == gen:
			pl.stop())
	if int(hd["step"]) >= 0:
		var steps := maxi(1, int(round(float(Time.get_ticks_msec() - int(hd["t0"])) / 1000.0 / _step_seconds())))
		_commit_note(int(hd["ci"]), pitch, int(hd["step"]), steps, int(hd["vel"]))


func _release_all() -> void:
	_sustain = false
	_pedal_pending.clear()
	for p in _held.keys():
		_end_note(int(p))
	_kb_down.clear()


## Where the loop is, to the nearest step (0 to 15), or -1 when not playing a pattern.
func _rec_step() -> int:
	if _player == null or not _player.playing or _play_song_mode:
		return -1
	return int(floor(_play_seconds() / _step_seconds() + 0.5)) % Synth.PATTERN_STEPS


## Writes a played note into the pattern (a drum hit switches its step on).
func _commit_note(ci: int, pitch: int, step: int, len_steps: int, vel: int) -> void:
	Synth.ensure_shape(_project)
	var pat := _pattern()
	var ctype := String(_chan(ci)["type"])
	var st := clampi(step, 0, Synth.PATTERN_STEPS - 1)
	if not Synth.is_note_type(ctype):
		(pat["steps"][ci] as Array)[st] = true
		_refresh_all()
		return
	var p := pitch
	var lo := PITCH_TOP - ROWS + 1
	while p < lo:
		p += 12
	while p > PITCH_TOP:
		p -= 12
	var notes: Array = pat["notes"][ci]
	for i in range(notes.size() - 1, -1, -1):
		if int(notes[i][0]) == p and int(notes[i][1]) == st:
			notes.remove_at(i)
	notes.append([p, st, clampi(len_steps, 1, Synth.PATTERN_STEPS - st), clampi(vel, 1, 127)])
	_roll.queue_redraw()


## A click on every beat while recording.
func _add_metronome(buf: PackedFloat32Array) -> void:
	var sf := Synth.step_frames(float(_project["bpm"]))
	for beat in range(4):
		var start := beat * 4 * sf
		var amp := 0.5 if beat == 0 else 0.3
		var hz := 1800.0 if beat == 0 else 1200.0
		for i in range(1200):
			var j := (start + i) * 2
			if j + 1 >= buf.size():
				break
			var v := sin(TAU * hz * float(i) / Synth.RATE) * exp(-float(i) / 200.0) * amp
			buf[j] += v
			buf[j + 1] += v


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMIDI:
		if _midi_on:
			_on_midi(event as InputEventMIDI)
		return
	if not _kb_on or not (event is InputEventKey):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var k := event as InputEventKey
	if k.is_command_or_control_pressed() or k.alt_pressed:
		return
	var handled := false
	if k.pressed and not k.echo:
		if k.keycode == KEY_BRACKETLEFT:
			_shift_octave(-1)
			handled = true
		elif k.keycode == KEY_BRACKETRIGHT:
			_shift_octave(1)
			handled = true
		elif PIANO_KEYS.has(k.keycode) and not _kb_down.has(k.keycode):
			var pitch := 60 + 12 * _kb_octave + int(PIANO_KEYS[k.keycode])
			_kb_down[k.keycode] = pitch
			_live_note_on(pitch, 100)
			handled = true
	elif not k.pressed and _kb_down.has(k.keycode):
		_live_note_off(int(_kb_down[k.keycode]))
		_kb_down.erase(k.keycode)
		handled = true
	if handled:
		get_viewport().set_input_as_handled()


func _on_midi(ev: InputEventMIDI) -> void:
	match ev.message:
		MIDI_MESSAGE_NOTE_ON:
			if ev.velocity > 0:
				_live_note_on(ev.pitch, ev.velocity)
			else:
				_live_note_off(ev.pitch)
		MIDI_MESSAGE_NOTE_OFF:
			_live_note_off(ev.pitch)
		MIDI_MESSAGE_CONTROL_CHANGE:
			if ev.controller_number == 64:           # sustain pedal
				var down := ev.controller_value >= 64
				if _sustain and not down:
					_sustain = false
					for p in _pedal_pending:
						_end_note(int(p))
					_pedal_pending.clear()
				_sustain = down


# --- audio input (a guitar, bass or microphone through an audio interface) ------------------------------

func _next_audio_input() -> void:
	var devs := AudioServer.get_input_device_list()
	if devs.is_empty():
		_say("No audio input device was found.")
		return
	var i := (devs.find(AudioServer.input_device) + 1) % devs.size()
	AudioServer.input_device = devs[i]
	_say("Audio input: %s (%d of %d)" % [devs[i], i + 1, devs.size()])


func _toggle_audio_record() -> void:
	if _audio_rec_on:
		_stop_audio_record()
		return
	if not bool(ProjectSettings.get_setting("audio/driver/enable_input", false)):
		_say("Audio input is switched off in Godot. Turn on Project Settings > Audio > Driver > Enable Input, restart the editor, then try again.")
		return
	var bus := AudioServer.get_bus_index("SoundCraftInput")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "SoundCraftInput")
		AudioServer.set_bus_volume_db(bus, -80.0)        # recorded, not played back through the speakers
		_rec_effect = AudioEffectRecord.new()
		AudioServer.add_bus_effect(bus, _rec_effect)
	elif _rec_effect == null:
		_rec_effect = AudioServer.get_bus_effect(bus, 0) as AudioEffectRecord
	if _mic_player == null:
		_mic_player = AudioStreamPlayer.new()
		_mic_player.stream = AudioStreamMicrophone.new()
		_mic_player.bus = "SoundCraftInput"
		add_child(_mic_player)
	_mic_player.play()
	_rec_effect.set_recording_active(true)
	_audio_rec_on = true
	_say("Recording from the audio input... choose OPTIONS > Record from audio input again to stop. The take goes into the wave editor.")


func _stop_audio_record() -> void:
	_audio_rec_on = false
	if _rec_effect == null:
		return
	_rec_effect.set_recording_active(false)
	if _mic_player != null:
		_mic_player.stop()
	var rec := _rec_effect.get_recording()
	if rec == null or rec.data.is_empty():
		_say("Nothing was recorded. Check the audio input device (OPTIONS > Next audio input device).")
		return
	var mono := _wav_to_mono(rec)
	_push_undo()
	_clip = mono
	_sel_a = 0
	_sel_b = 0
	_fit()
	_bottom_tabs.current_tab = 1
	_say("Recorded %.1f s into the wave editor. Edit it there, or use TOOLS > Wave clip as sample channel." % (float(mono.size()) / Synth.RATE))


## A 16-bit recording to mono floats at SoundCraft's sample rate.
func _wav_to_mono(w: AudioStreamWAV) -> PackedFloat32Array:
	var d := w.data
	var step := 4 if w.stereo else 2
	var n := int(d.size() / step)
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in range(n):
		var v := float(d.decode_s16(i * step)) / 32768.0
		if w.stereo:
			v = (v + float(d.decode_s16(i * step + 2)) / 32768.0) * 0.5
		raw[i] = v
	if w.mix_rate == Synth.RATE or w.mix_rate <= 0:
		return raw
	var ratio := float(w.mix_rate) / float(Synth.RATE)
	var m := int(float(n) / ratio)
	var out := PackedFloat32Array()
	out.resize(m)
	for i in range(m):
		var pos := float(i) * ratio
		var i0 := int(pos)
		var i1 := mini(i0 + 1, n - 1)
		out[i] = raw[i0] * (1.0 - (pos - i0)) + raw[i1] * (pos - i0)
	return out


# --- Plugins (File > Settings..., plugin windows) -------------------------------------------------------------------

func _open_settings() -> void:
	if _settings_win == null:
		_settings_win = PlugUI.SettingsWindow.new()
		_settings_win.plugins_changed.connect(_on_plugins_changed)
		add_child(_settings_win)
	_settings_win.open()


func _on_plugins_changed(msg: String) -> void:
	_clear_live_cache()
	_warm_for = ""
	_close_plugin_windows()
	_say(msg)
	_refresh_all()


func _clear_live_cache() -> void:
	_live_mutex.lock()
	_live_cache.clear()
	_live_mutex.unlock()


## Puts the added plugins at the end of the ADD menu, the "+ Add channel" menu and the channel's Type menu.
func _refresh_plugin_menus() -> void:
	var ins := Plug.instruments()
	for m in [_add_pop, _rack_add_pop, _ctx_menu]:
		if m == null:
			continue
		var pp: PopupMenu = m
		for i in range(pp.item_count - 1, -1, -1):
			if pp.get_item_id(i) >= PLUG_ID_BASE - 1:
				pp.remove_item(i)
		if ins.is_empty():
			continue
		pp.add_separator("", PLUG_ID_BASE - 1)
		for i in ins.size():
			var pd: Dictionary = ins[i]
			var text := String(pd["name"])
			if pp == _ctx_menu:
				text = "Type: " + text
			pp.add_item(text, PLUG_ID_BASE + i)
			if pp == _add_pop:
				pp.set_item_metadata(pp.get_item_index(PLUG_ID_BASE + i), "add:" + Plug.type_of(String(pd["id"])))


func _close_plugin_windows() -> void:
	for k in _plug_wins.keys():
		var w: Variant = _plug_wins[k]
		if is_instance_valid(w):
			(w as Node).queue_free()
	_plug_wins.clear()


## The floating window with a plugin's knobs for one channel.
func _open_plugin_window(ci: int) -> void:
	if ci < 0 or ci >= (_project["channels"] as Array).size():
		return
	var ch := _chan(ci)
	var ptype := String(ch["type"])
	var p := Plug.find(ptype)
	if p.is_empty():
		_say("That plugin is not installed. Add it in File > Settings...")
		return
	if _plug_wins.has(ci) and is_instance_valid(_plug_wins[ci]):
		var old: Window = _plug_wins[ci]
		old.show()
		old.grab_focus()
		return
	var w := PlugUI.PluginWindow.new()
	add_child(w)
	w.setup(ci, p, String(ch["name"]),
		func() -> Dictionary: return Plug.values(Plug.find(ptype), _chan(ci).get("plug", {})),
		func(id: String, v: Variant) -> void: _plugin_set_value(ci, ptype, id, v),
		func() -> void: _play_preview(ci, 60),
		func() -> void: _plugin_save_defaults(ci, ptype))
	_plug_wins[ci] = w
	w.popup_centered()


func _plugin_set_value(ci: int, ptype: String, id: String, v: Variant) -> void:
	if ci < 0 or ci >= (_project["channels"] as Array).size() or String(_chan(ci)["type"]) != ptype:
		return
	var ch := _chan(ci)
	if not (ch.get("plug") is Dictionary):
		ch["plug"] = {}
	(ch["plug"] as Dictionary)[id] = v
	_clear_live_cache()


func _plugin_save_defaults(ci: int, ptype: String) -> void:
	if ci < 0 or ci >= (_project["channels"] as Array).size():
		return
	var p := Plug.find(ptype)
	if p.is_empty():
		return
	var ok := Plug.save_values(String(p["id"]), Plug.values(p, _chan(ci).get("plug", {})))
	_clear_live_cache()
	_say("Saved the knobs into %s." % String(p["path"]).get_file() if ok else "Could not save the plugin file.")
