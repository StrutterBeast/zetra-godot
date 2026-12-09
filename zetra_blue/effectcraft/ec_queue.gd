@tool
extends VBoxContainer
## The Render Queue tab: PNG sequences, and MP4 / GIF when ffmpeg is installed.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")

const FORMATS := ["png", "mp4", "gif"]
const FORMAT_NAMES := ["PNG Sequence", "MP4 (needs ffmpeg)", "GIF (needs ffmpeg)"]
const SCALES := [1.0, 0.5, 0.25]
const SCALE_NAMES := ["Full", "Half", "Quarter"]

var ed
var _list: VBoxContainer
var _bars: Dictionary = {}
var _status_labels: Dictionary = {}
var _render_btn: Button
var _pick_index := -1


func setup(editor) -> void:
	ed = editor
	add_theme_constant_override("separation", 0)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 10, 6))
	add_child(top)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	top.add_child(h)
	var add := Button.new()
	add.text = "Add Current Comp"
	add.pressed.connect(func() -> void: ed.add_to_queue())
	h.add_child(add)
	_render_btn = Button.new()
	_render_btn.text = "Render"
	_render_btn.pressed.connect(func() -> void:
		if ed._rendering:
			ed.cancel_render()
		else:
			ed.run_queue())
	h.add_child(_render_btn)
	var clr := Button.new()
	clr.text = "Remove Finished"
	clr.pressed.connect(func() -> void:
		ed.queue = ed.queue.filter(func(i) -> bool: return not String(i["status"]).begins_with("Done"))
		rebuild())
	h.add_child(clr)
	var note := Label.new()
	note.add_theme_color_override("font_color", UI.MUTED)
	note.text = "ffmpeg found: %s" % ("yes" if ed.ffmpeg_available() else "no (PNG sequences only)")
	h.add_child(note)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	sc.add_child(_list)
	rebuild()


func rebuild() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	_bars.clear()
	_status_labels.clear()
	_render_btn.text = "Stop" if ed._rendering else "Render"
	if ed.queue.is_empty():
		var l := Label.new()
		l.text = "The queue is empty. Use File > Add to Render Queue (Ctrl+M) to add the open composition."
		l.add_theme_color_override("font_color", UI.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(l)
		return
	for i in ed.queue.size():
		_list.add_child(_make_row(i))


func _make_row(i: int) -> Control:
	var item: Dictionary = ed.queue[i]
	var c: Dictionary = ed.doc.item(int(item["comp"]))
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI._sb(UI.BG2, Color(0, 0, 0, 0), 0, 0, 10, 6))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	pc.add_child(h)
	var nm := Label.new()
	nm.text = String(c.get("name", "(missing)"))
	nm.custom_minimum_size.x = 140
	nm.clip_text = true
	h.add_child(nm)
	var fo := OptionButton.new()
	for n in FORMAT_NAMES:
		fo.add_item(n)
	fo.select(FORMATS.find(String(item["format"])))
	fo.item_selected.connect(func(k: int) -> void: item["format"] = FORMATS[k])
	h.add_child(fo)
	var so := OptionButton.new()
	for n in SCALE_NAMES:
		so.add_item(n)
	so.select(maxi(0, SCALES.find(float(item["scale"]))))
	so.item_selected.connect(func(k: int) -> void: item["scale"] = SCALES[k])
	h.add_child(so)
	var ro := OptionButton.new()
	ro.add_item("Entire Comp")
	ro.add_item("Work Area")
	ro.select(int(item["range"]))
	ro.item_selected.connect(func(k: int) -> void: item["range"] = k)
	h.add_child(ro)
	var tr := CheckBox.new()
	tr.text = "Alpha"
	tr.tooltip_text = "Keep the background transparent (PNG sequence)"
	tr.button_pressed = bool(item["transparent"])
	tr.toggled.connect(func(on: bool) -> void: item["transparent"] = on)
	h.add_child(tr)
	var dir := LineEdit.new()
	dir.text = String(item["dir"])
	dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir.text_changed.connect(func(t: String) -> void: item["dir"] = t)
	h.add_child(dir)
	var br := Button.new()
	br.text = "..."
	br.pressed.connect(func() -> void:
		_pick_index = i
		ed.pick_folder("queue_dir"))
	h.add_child(br)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.x = 120
	bar.max_value = 1.0
	bar.value = float(item["progress"])
	bar.show_percentage = false
	h.add_child(bar)
	_bars[i] = bar
	var st := Label.new()
	st.text = String(item["status"])
	st.custom_minimum_size.x = 90
	h.add_child(st)
	_status_labels[i] = st
	var rm := UI.IcoBtn.new("trash", "Remove from queue", Vector2(24, 24))
	rm.pressed.connect(func() -> void:
		ed.queue.remove_at(i)
		rebuild())
	h.add_child(rm)
	return pc


func set_output_dir(dir: String) -> void:
	if _pick_index >= 0 and _pick_index < ed.queue.size():
		var d := dir
		if d.begins_with(ProjectSettings.globalize_path("res://")):
			d = "res://" + d.trim_prefix(ProjectSettings.globalize_path("res://")).trim_prefix("/")
		ed.queue[_pick_index]["dir"] = d
		rebuild()


func update_progress() -> void:
	for i in _bars.keys():
		if i < ed.queue.size():
			(_bars[i] as ProgressBar).value = float(ed.queue[i]["progress"])
			(_status_labels[i] as Label).text = String(ed.queue[i]["status"])
	_render_btn.text = "Stop" if ed._rendering else "Render"
