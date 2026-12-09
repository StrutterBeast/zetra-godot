@tool
extends VBoxContainer
## The Preview / Info / Audio panel.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")

var ed
var _tabs: TabContainer
var _loop: CheckBox
var _range_opt: OptionButton
var _from_opt: OptionButton
var _fps_label: Label
var _res_opt: OptionButton
var _cache_bar: ProgressBar
var _cache_label: Label
var _play_btn: UI.IcoBtn
var _info: Label
var _meter_l: ProgressBar
var _meter_r: ProgressBar
var _audio_note: Label


func setup(editor) -> void:
	ed = editor
	add_theme_constant_override("separation", 0)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.set_theme_type_variation("")
	add_child(_tabs)
	_tabs.add_child(_build_preview())
	_tabs.add_child(_build_info())
	_tabs.add_child(_build_audio())
	_tabs.set_tab_title(0, "Preview")
	_tabs.set_tab_title(1, "Info")
	_tabs.set_tab_title(2, "Audio")
	ed.time_changed.connect(_refresh)
	ed.comp_changed.connect(_refresh)
	ed.playing_changed.connect(func() -> void: _play_btn.kind = "pause" if ed.playing else "play"; _play_btn.queue_redraw())
	ed.cache_changed.connect(_refresh_cache)
	ed.pointer_changed.connect(_refresh_info)
	_refresh()


func _transport(id: int) -> void:
	match id:
		0:
			ed.go_first()
		1:
			ed.step_frames(-1)
		2:
			ed.toggle_play()
		3:
			ed.step_frames(1)
		4:
			ed.go_last()


func _row(label: String, w: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 110
	l.add_theme_color_override("font_color", UI.MUTED)
	h.add_child(l)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(w)
	return h


func _build_preview() -> Control:
	var m := MarginContainer.new()
	m.name = "Preview"
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 8)
	var v := VBoxContainer.new()
	m.add_child(v)
	var tr := HBoxContainer.new()
	tr.alignment = BoxContainer.ALIGNMENT_CENTER
	tr.add_theme_constant_override("separation", 14)
	v.add_child(tr)
	for it in [["first", "Go to the first frame (Home)", 0], ["prev", "Previous frame (Page Up)", 1], ["play", "Play / pause (Space)", 2], ["next", "Next frame (Page Down)", 3], ["last", "Go to the last frame (End)", 4]]:
		var b := UI.IcoBtn.new(String(it[0]), String(it[1]), Vector2(30, 28))
		b.pad = 6.0
		var id := int(it[2])
		b.pressed.connect(func() -> void: _transport(id))
		tr.add_child(b)
		if id == 2:
			_play_btn = b
	var sc := Label.new()
	sc.text = "Spacebar"
	v.add_child(_row("Shortcut", sc))
	_loop = CheckBox.new()
	_loop.button_pressed = true
	_loop.text = "Loop"
	_loop.focus_mode = Control.FOCUS_NONE
	_loop.toggled.connect(func(on: bool) -> void: ed.loop = on)
	v.add_child(_loop)
	_range_opt = OptionButton.new()
	for n in ["Work Area", "Entire Composition", "Work Area Extended By Current Time"]:
		_range_opt.add_item(n)
	_range_opt.select(2)
	_range_opt.focus_mode = Control.FOCUS_NONE
	_range_opt.item_selected.connect(func(i: int) -> void: ed.play_range = i)
	v.add_child(_row("Range", _range_opt))
	_from_opt = OptionButton.new()
	for n in ["Current Time", "Start of Range"]:
		_from_opt.add_item(n)
	_from_opt.focus_mode = Control.FOCUS_NONE
	_from_opt.item_selected.connect(func(i: int) -> void: ed.play_from_start = i == 1)
	v.add_child(_row("Play From", _from_opt))
	_fps_label = Label.new()
	v.add_child(_row("Frame Rate", _fps_label))
	_res_opt = OptionButton.new()
	for n in ["Auto", "Full", "Half", "Third", "Quarter"]:
		_res_opt.add_item(n)
	_res_opt.focus_mode = Control.FOCUS_NONE
	_res_opt.item_selected.connect(func(i: int) -> void: ed.set_res_mode(["auto", "full", "half", "third", "quarter"][i]))
	v.add_child(_row("Resolution", _res_opt))
	_cache_bar = ProgressBar.new()
	_cache_bar.custom_minimum_size.y = 6
	_cache_bar.show_percentage = false
	_cache_bar.max_value = 1.0
	v.add_child(_cache_bar)
	_cache_label = Label.new()
	_cache_label.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(_cache_label)
	var bh := HBoxContainer.new()
	v.add_child(bh)
	var ram := Button.new()
	ram.text = "RAM Preview"
	ram.tooltip_text = "Render the work area into memory so it plays at full speed (green bar in the timeline)"
	ram.pressed.connect(func() -> void: ed.ram_preview())
	bh.add_child(ram)
	var clr := Button.new()
	clr.text = "Clear Cache"
	clr.pressed.connect(func() -> void: ed.clear_cache())
	bh.add_child(clr)
	return m


func _build_info() -> Control:
	var m := MarginContainer.new()
	m.name = "Info"
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_top", 8)
	_info = Label.new()
	_info.add_theme_color_override("font_color", UI.TEXT)
	m.add_child(_info)
	return m


func _build_audio() -> Control:
	var m := MarginContainer.new()
	m.name = "Audio"
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 8)
	var v := VBoxContainer.new()
	m.add_child(v)
	_audio_note = Label.new()
	_audio_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_audio_note.text = "Audio layers (.wav / .ogg / .mp3 from your project) play while you preview. Level meters show the editor's Master bus."
	_audio_note.add_theme_color_override("font_color", UI.MUTED)
	v.add_child(_audio_note)
	_meter_l = ProgressBar.new()
	_meter_l.min_value = -60.0
	_meter_l.max_value = 6.0
	_meter_l.show_percentage = false
	_meter_l.custom_minimum_size.y = 8
	v.add_child(_meter_l)
	_meter_r = ProgressBar.new()
	_meter_r.min_value = -60.0
	_meter_r.max_value = 6.0
	_meter_r.show_percentage = false
	_meter_r.custom_minimum_size.y = 8
	v.add_child(_meter_r)
	return m


func process_meters() -> void:
	if _tabs.current_tab != 2:
		return
	_meter_l.value = AudioServer.get_bus_peak_volume_left_db(0, 0)
	_meter_r.value = AudioServer.get_bus_peak_volume_right_db(0, 0)


func _refresh() -> void:
	if _fps_label == null:
		return
	var f: float = ed.fps()
	_fps_label.text = "(%s)" % ("%.2f" % f).trim_suffix("0").trim_suffix(".0")
	_res_opt.select(["auto", "full", "half", "third", "quarter"].find(ed.res_mode))
	_refresh_cache()
	_refresh_info()


func _refresh_cache() -> void:
	var c: Dictionary = ed.comp()
	if c.is_empty():
		return
	var total := int(round(float(c["dur"]) * float(c["fps"])))
	_cache_bar.max_value = float(maxi(1, total))
	_cache_bar.value = float(ed.cache.size())
	_cache_label.text = "%d / %d frames cached" % [ed.cache.size(), total]


func _refresh_info() -> void:
	if _info == null:
		return
	var c: Dictionary = ed.comp()
	if c.is_empty():
		_info.text = ""
		return
	var p: Vector2 = ed.pointer
	var col: Color = ed.pixel_at(p)
	var txt := "R: %d\nG: %d\nB: %d\nA: %d\n\nX: %d   Y: %d\n" % [int(col.r * 255), int(col.g * 255), int(col.b * 255), int(col.a * 255), int(p.x), int(p.y)]
	if ed.sel.size() == 1:
		var l: Dictionary = ed.doc.find_layer(c, int(ed.sel[0]))
		if not l.is_empty():
			var f: float = ed.fps()
			txt += "\n%s\nIn: %s   Out: %s\nDuration: %s" % [l["name"], Doc.timecode(float(l["in"]), f), Doc.timecode(float(l["out"]), f), Doc.timecode(float(l["out"]) - float(l["in"]), f)]
	_info.text = txt
