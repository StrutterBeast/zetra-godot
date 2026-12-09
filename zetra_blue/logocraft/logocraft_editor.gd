@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## LogoCraft (Zetra Green tab): design your game's startup screens. Original code.
##
## Optional drop-in file, like the Blender and PaintCraft tools: if it exists, studio_main.gd adds
## the LogoCraft button to the Zetra Green tab; delete the file and the button is gone.
##
## You build a sequence of cards (logo, text, scrolling credits), each with its own timing, fades,
## background, and a sound effect; plus optional music for the whole intro. LogoCraft then talks to
## Godot for you:
##   Build scene       writes res://logocraft/intro.tscn (+ a copy of the player script), so the intro
##                     is a normal scene that ships with the game and needs no addon
##   Play intro        runs that scene in the game window
##   Set as startup    makes it the project's main scene and remembers your old main scene as the
##                     scene to load afterwards (Restore startup puts it back)
##   Boot splash       copies the first logo into the engine's own boot splash settings

const PLAYER_SRC := "res://addons/zetra_blue/logocraft/lc_player.gd"
const OUT_DIR := "res://logocraft"
const PLAYER_DST := "res://logocraft/logocraft_player.gd"
const SCENE_PATH := "res://logocraft/intro.tscn"
const PROJECT_PATH := "res://logocraft/intro.logocraft"
const Player := preload("res://addons/zetra_blue/logocraft/lc_player.gd")

const TYPES: PackedStringArray = ["logo", "text", "credits", "studio"]
const TYPE_LABELS: PackedStringArray = ["Logo (image + caption)", "Text", "Scrolling credits", "Studio clip (layers on a timeline)"]
const LAYER_TYPES: PackedStringArray = ["image", "text", "shape", "tap"]
const ANIM_IN: PackedStringArray = ["fade", "zoom", "pop", "slide_up", "slide_down", "slide_left", "slide_right", "drop", "spin", "typewriter", "none"]
const ANIM_OUT: PackedStringArray = ["fade", "zoom_out", "slide_up", "slide_down", "none"]
const LOOPS: PackedStringArray = ["none", "pulse", "float", "glow", "wobble", "blink", "spin", "shake"]
const SHAPES: PackedStringArray = ["rect", "circle", "line"]
const ANIMS: PackedStringArray = ["fade", "zoom", "slide_up", "none"]
const IMAGE_FILTER := "*.png, *.jpg, *.jpeg, *.webp, *.svg, *.tga, *.bmp"
const AUDIO_FILTER := "*.ogg, *.wav, *.mp3"

var _data: Dictionary = {}
var _sel: int = 0
var _dirty: bool = false
var _loading: bool = false

var _list: ItemList
var _player: Control
var _status: Label
var _props: Dictionary = {}          # card key -> control
var _prop_box: VBoxContainer
var _g_next: LineEdit
var _g_skip: CheckBox
var _g_music: LineEdit
var _g_music_vol: SpinBox
var _dialog: EditorFileDialog
var _pick_cb: Callable
var _basic_box: VBoxContainer
var _motion_box: VBoxContainer
var _studio_box: VBoxContainer
var _row_target: VBoxContainer
var _lsel := 0
var _llist: ItemList
var _lprops: Dictionary = {}
var _lrows: Dictionary = {}
var _bar: Control
var _scrub: HSlider
var _scrub_row: HBoxContainer


func _get_id() -> String:
	return "logocraft"


func _get_title() -> String:
	return "LogoCraft"


func _get_icon_name() -> String:
	return "Play"


# --- data ---------------------------------------------------------------------------------------

func _new_card(type: String) -> Dictionary:
	var c: Dictionary = {
		"type": type, "text": "", "image": "", "image_scale": 0.5, "font": "", "font_size": 64,
		"color": "ffffff", "bg": "000000", "duration": 3.5, "fade_in": 0.8, "fade_out": 0.8,
		"anim": "fade", "sound": "", "volume_db": 0.0, "sound_delay": 0.0,
	}
	match type:
		"logo":
			c["text"] = "Your Studio"
			c["anim"] = "zoom"
		"text":
			c["text"] = "Presents"
		"studio":
			c["duration"] = 10.0
			c["fade_in"] = 0.5
			c["fade_out"] = 0.5
			c["layers"] = [
				_new_layer("shape", {"shape": "circle", "color": "4da3ff", "w": 22.0, "h": 40.0, "y": -4.0, "start": 0.0, "end": 8.5, "anim_in": "zoom", "anim_out": "zoom_out", "loop": "glow", "in_dur": 1.2}),
				_new_layer("text", {"text": "YOUR STUDIO", "font_size": 120, "y": -4.0, "start": 0.8, "end": 9.5, "anim_in": "pop", "loop": "pulse"}),
				_new_layer("text", {"text": "presents", "font_size": 48, "color": "cfd6e4", "y": 12.0, "start": 2.0, "end": 9.5, "anim_in": "typewriter", "in_dur": 1.0}),
				_new_layer("tap", {"start": 4.5, "end": 9.8}),
			]
		"credits":
			c["text"] = "# My Game\n\n# Design\nYour Name\n\n# Music\nComposer Name\n\nThank you for playing!"
			c["duration"] = 12.0
			c["font_size"] = 44
	return c


## A layer of a Studio clip. Positions are percent of the screen from the centre; sizes are percent too.
func _new_layer(type: String, over: Dictionary = {}) -> Dictionary:
	var l: Dictionary = {
		"type": type, "text": "", "image": "", "image_scale": 0.4, "shape": "rect", "w": 30.0, "h": 30.0,
		"font": "", "font_size": 64, "color": "ffffff", "x": 0.0, "y": 0.0, "start": 0.0, "end": 8.0,
		"anim_in": "fade", "in_dur": 0.7, "anim_out": "fade", "out_dur": 0.5, "loop": "none", "speed": 1.0,
	}
	match type:
		"text":
			l["text"] = "Your text"
		"tap":
			l["text"] = "TAP TO START"
			l["font_size"] = 44
			l["y"] = 38.0
			l["loop"] = "blink"
			l["end"] = 9.5
		"shape":
			l["color"] = "4da3ff"
	for k in over:
		l[k] = over[k]
	return l


func _new_document() -> void:
	_data = {
		"version": 1, "skippable": true, "next_scene": _current_main_scene(),
		"music": {"path": "", "volume_db": 0.0},
		"cards": [_new_card("logo"), _new_card("text")],
	}
	_sel = 0


func _current_main_scene() -> String:
	var cur: String = String(ProjectSettings.get_setting("application/run/main_scene", ""))
	if cur.begins_with("uid://"):
		cur = ResourceUID.ensure_path(cur)
	if cur == SCENE_PATH:
		return ""
	return cur


func _cards() -> Array:
	return _data["cards"]


func _card() -> Dictionary:
	var cards: Array = _cards()
	if cards.is_empty():
		return {}
	_sel = clampi(_sel, 0, cards.size() - 1)
	return cards[_sel]


# --- UI -----------------------------------------------------------------------------------------

func _register() -> void:
	_new_document()

	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(_btn("New", func():
		_new_document()
		_dirty = true
		_reload_all()))
	top.add_child(_btn("Open...", func(): _pick([ "*.logocraft" ], _open_file)))
	top.add_child(_btn("Save", _save_project))
	top.add_child(VSeparator.new())
	top.add_child(_btn("Build scene", _on_build))
	top.add_child(_btn("Play intro", _on_play_intro))
	top.add_child(_btn("Set as game startup", _on_set_startup))
	top.add_child(_btn("Restore startup", _on_restore_startup))
	top.add_child(_btn("Boot splash from first logo", _on_boot_splash))

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	# Left: the cards and the whole-intro settings.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	split.add_child(left)
	var ll := Label.new()
	ll.text = "Cards (played top to bottom)"
	left.add_child(ll)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int):
		_sel = i
		_load_card())
	left.add_child(_list)
	var add_row := HFlowContainer.new()
	left.add_child(add_row)
	for i in TYPES.size():
		add_row.add_child(_btn("+ " + TYPES[i].capitalize(), _add_card.bind(TYPES[i])))
	var ops := HFlowContainer.new()
	left.add_child(ops)
	ops.add_child(_btn("Duplicate", _dup_card))
	ops.add_child(_btn("Delete", _del_card))
	ops.add_child(_btn("Up", _move_card.bind(-1)))
	ops.add_child(_btn("Down", _move_card.bind(1)))

	left.add_child(HSeparator.new())
	var gl := Label.new()
	gl.text = "Whole intro"
	left.add_child(gl)
	_g_skip = CheckBox.new()
	_g_skip.text = "Player can skip (key / click / Esc)"
	_g_skip.toggled.connect(func(on: bool):
		_data["skippable"] = on
		_mark())
	left.add_child(_g_skip)
	_g_next = LineEdit.new()
	_g_next.placeholder_text = "Scene to load afterwards (res://...)"
	_g_next.text_changed.connect(func(t: String):
		_data["next_scene"] = t
		_mark())
	left.add_child(_g_next)
	var nrow := HBoxContainer.new()
	left.add_child(nrow)
	nrow.add_child(_btn("Browse...", func(): _pick(["*.tscn, *.scn"], func(p: String):
		_g_next.text = p
		_data["next_scene"] = p
		_mark())))
	nrow.add_child(_btn("Use project main scene", func():
		var cur: String = _current_main_scene()
		_g_next.text = cur
		_data["next_scene"] = cur
		_mark()))
	_g_music = LineEdit.new()
	_g_music.placeholder_text = "Music for the whole intro (optional)"
	_g_music.text_changed.connect(func(t: String):
		(_data["music"] as Dictionary)["path"] = t
		_mark())
	left.add_child(_g_music)
	var mrow := HBoxContainer.new()
	left.add_child(mrow)
	mrow.add_child(_btn("Browse...", func(): _pick([AUDIO_FILTER], func(p: String):
		_g_music.text = p
		(_data["music"] as Dictionary)["path"] = p
		_mark())))
	var vl := Label.new()
	vl.text = "dB"
	mrow.add_child(vl)
	_g_music_vol = SpinBox.new()
	_g_music_vol.min_value = -40
	_g_music_vol.max_value = 6
	_g_music_vol.step = 1
	_g_music_vol.value_changed.connect(func(v: float):
		(_data["music"] as Dictionary)["volume_db"] = v
		_mark())
	mrow.add_child(_g_music_vol)

	# Centre: preview.
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(centre)
	var arc := AspectRatioContainer.new()
	arc.ratio = 16.0 / 9.0
	arc.stretch_mode = AspectRatioContainer.STRETCH_FIT
	arc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arc.custom_minimum_size = Vector2(420, 236)
	centre.add_child(arc)
	_player = Player.new()
	_player.set("embedded", true)
	_player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arc.add_child(_player)
	var pb := HBoxContainer.new()
	centre.add_child(pb)
	pb.add_child(_btn("Play all", func(): _preview(false)))
	pb.add_child(_btn("Play this card", func(): _preview(true)))
	pb.add_child(_btn("Stop", func(): _player.call("stop")))
	_build_studio_bar(centre)

	# Right: properties of the selected card.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_prop_box = VBoxContainer.new()
	_prop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_prop_box)
	_build_props()

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)

	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.file_selected.connect(func(p: String):
		if _pick_cb.is_valid():
			_pick_cb.call(p))
	EditorInterface.get_base_control().add_child(_dialog)

	if FileAccess.file_exists(PROJECT_PATH):
		_open_file(PROJECT_PATH)
	else:
		_reload_all()
	_say("Add cards on the left, edit them on the right, press Play all to preview. Build scene, then Set as game startup.")


func _exit_tree() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _say(text: String) -> void:
	print("[Zetra LogoCraft] ", text)
	if _status != null:
		_status.text = text


func _pick(filters: Array, cb: Callable) -> void:
	_dialog.clear_filters()
	for f in filters:
		_dialog.add_filter(String(f))
	_pick_cb = cb
	_dialog.popup_centered_ratio(0.6)


func _row(label: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(88, 0)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	(_row_target if _row_target != null else _prop_box).add_child(h)


func _spin(key: String, lo: float, hi: float, step: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value_changed.connect(func(v: float): _set_key(key, v))
	_props[key] = s
	return s


func _color(key: String) -> ColorPickerButton:
	var c := ColorPickerButton.new()
	c.edit_alpha = false
	c.custom_minimum_size = Vector2(0, 26)
	c.color_changed.connect(func(col: Color): _set_key(key, col.to_html(false)))
	_props[key] = c
	return c


func _path_row(key: String, filters: Array, hint: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_changed.connect(func(t: String): _set_key(key, t))
	h.add_child(e)
	h.add_child(_btn("...", func(): _pick(filters, func(p: String):
		e.text = p
		_set_key(key, p))))
	_props[key] = e
	return h


func _build_props() -> void:
	var type_opt := OptionButton.new()
	for t in TYPE_LABELS:
		type_opt.add_item(t)
	type_opt.item_selected.connect(func(i: int): _set_key("type", TYPES[i]))
	_props["type"] = type_opt
	_row_target = _prop_box
	_row("Type", type_opt)

	_basic_box = VBoxContainer.new()
	_prop_box.add_child(_basic_box)
	_row_target = _basic_box
	var text := TextEdit.new()
	text.custom_minimum_size = Vector2(0, 110)
	text.text_changed.connect(func(): _set_key("text", text.text))
	_props["text"] = text
	_row("Text", text)
	var hint := Label.new()
	hint.text = "Credits: a line starting with \"# \" is a heading."
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_basic_box.add_child(hint)

	_row("Image", _path_row("image", [IMAGE_FILTER], "logo image (res://...)"))
	_row("Image size", _spin("image_scale", 0.05, 1.0, 0.05))
	_row("Font", _path_row("font", ["*.ttf, *.otf, *.woff, *.woff2"], "default font"))
	_row("Font size", _spin("font_size", 8, 400, 1))
	_row("Text color", _color("color"))
	_row_target = _prop_box
	_row("Background", _color("bg"))

	_prop_box.add_child(HSeparator.new())
	_row("Duration (s)", _spin("duration", 0.3, 120, 0.1))
	_row("Fade in (s)", _spin("fade_in", 0, 10, 0.1))
	_row("Fade out (s)", _spin("fade_out", 0, 10, 0.1))
	_motion_box = VBoxContainer.new()
	_prop_box.add_child(_motion_box)
	_row_target = _motion_box
	var anim := OptionButton.new()
	for a in ANIMS:
		anim.add_item(a.replace("_", " "))
	anim.item_selected.connect(func(i: int): _set_key("anim", ANIMS[i]))
	_props["anim"] = anim
	_row("Motion", anim)
	_row_target = _prop_box

	_prop_box.add_child(HSeparator.new())
	_row("Sound", _path_row("sound", [AUDIO_FILTER], "sound effect / audio"))
	_row("Volume (dB)", _spin("volume_db", -40, 6, 1))
	_row("Delay (s)", _spin("sound_delay", 0, 30, 0.1))
	_build_studio_ui()


# --- studio clip editor -------------------------------------------------------------------------

## The bar under the preview: one row per layer from its start to its end, the playhead, click or drag to scrub.
class StudioBar extends Control:
	signal scrubbed(t: float)
	signal picked(i: int)
	var layers: Array = []
	var dur := 10.0
	var t := 0.0
	var sel := 0
	const ROW := 16.0
	const HEAD := 6.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 90)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.12, 0.14))
		var font := get_theme_default_font()
		for sec in range(0, int(dur) + 1):
			var x := size.x * float(sec) / maxf(dur, 0.1)
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.07), 1.0)
			draw_string(font, Vector2(x + 2.0, 10.0), str(sec), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.4))
		for i in layers.size():
			var l: Dictionary = layers[i]
			var y := HEAD + 8.0 + float(i) * ROW
			var x0 := size.x * clampf(float(l.get("start", 0.0)) / dur, 0.0, 1.0)
			var x1 := size.x * clampf(float(l.get("end", 1.0)) / dur, 0.0, 1.0)
			var col := Color("#4da3ff") if String(l.get("type", "")) != "tap" else Color("#ffb347")
			draw_rect(Rect2(x0, y, maxf(x1 - x0, 3.0), ROW - 3.0), Color(col, 0.55 if i != sel else 0.95))
			draw_string(font, Vector2(x0 + 3.0, y + ROW - 5.0), "%s %s" % [String(l.get("type", "")), String(l.get("text", "")).left(14)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
		var px := size.x * clampf(t / maxf(dur, 0.1), 0.0, 1.0)
		draw_line(Vector2(px, 0), Vector2(px, size.y), Color("#ff5555"), 2.0)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		var mm := ev as InputEventMouseMotion
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var i := int(floorf((mb.position.y - HEAD - 8.0) / ROW))
			if i >= 0 and i < layers.size():
				picked.emit(i)
			scrubbed.emit(clampf(mb.position.x / maxf(size.x, 1.0), 0.0, 1.0) * dur)
		elif mm != null and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			scrubbed.emit(clampf(mm.position.x / maxf(size.x, 1.0), 0.0, 1.0) * dur)


func _layers() -> Array:
	var c: Dictionary = _card()
	if c.is_empty():
		return []
	if not c.has("layers"):
		c["layers"] = []
	return c["layers"]


func _layer() -> Dictionary:
	var ls := _layers()
	if ls.is_empty():
		return {}
	_lsel = clampi(_lsel, 0, ls.size() - 1)
	return ls[_lsel]


func _lrow(key: String, label: String, control: Control, types: Array = []) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(88, 0)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	_studio_box.add_child(h)
	_lrows[key] = [h, types]
	_lprops[key] = control


func _lspin(key: String, lo: float, hi: float, step: float) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.value_changed.connect(func(v: float): _lset(key, v))
	return sp


func _lopt(key: String, items: PackedStringArray) -> OptionButton:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(it.replace("_", " "))
	ob.item_selected.connect(func(i: int): _lset(key, items[i]))
	return ob


func _build_studio_ui() -> void:
	_studio_box = VBoxContainer.new()
	_studio_box.add_theme_constant_override("separation", 4)
	_prop_box.add_child(_studio_box)
	_studio_box.add_child(HSeparator.new())
	var head := Label.new()
	head.text = "Studio layers"
	_studio_box.add_child(head)
	var hint := Label.new()
	hint.text = "Layers play on the timeline (the bar under the preview). A Tap screen layer holds the clip until the player taps, clicks or presses a key."
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_studio_box.add_child(hint)
	_llist = ItemList.new()
	_llist.custom_minimum_size = Vector2(0, 110)
	_llist.item_selected.connect(func(i: int):
		_lsel = i
		_load_layer())
	_studio_box.add_child(_llist)
	var adds := HFlowContainer.new()
	_studio_box.add_child(adds)
	adds.add_child(_btn("+ Image", _add_layer.bind("image")))
	adds.add_child(_btn("+ Text", _add_layer.bind("text")))
	adds.add_child(_btn("+ Shape", _add_layer.bind("shape")))
	adds.add_child(_btn("+ Tap screen", _add_layer.bind("tap")))
	var ops := HFlowContainer.new()
	_studio_box.add_child(ops)
	ops.add_child(_btn("Duplicate", _dup_layer))
	ops.add_child(_btn("Delete", _del_layer))
	ops.add_child(_btn("Up", _move_layer.bind(-1)))
	ops.add_child(_btn("Down", _move_layer.bind(1)))
	_studio_box.add_child(HSeparator.new())
	var txt := LineEdit.new()
	txt.text_changed.connect(func(t: String): _lset("text", t))
	_lrow("text", "Text", txt, ["text", "tap"])
	var imgrow := HBoxContainer.new()
	var ie := LineEdit.new()
	ie.placeholder_text = "image (res://...)"
	ie.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ie.text_changed.connect(func(t: String): _lset("image", t))
	imgrow.add_child(ie)
	imgrow.add_child(_btn("...", func(): _pick([IMAGE_FILTER], func(p: String):
		ie.text = p
		_lset("image", p))))
	_lrow("image", "Image", imgrow, ["image"])
	_lprops["image"] = ie
	_lrow("image_scale", "Image size", _lspin("image_scale", 0.02, 1.5, 0.02), ["image"])
	_lrow("shape", "Shape", _lopt("shape", SHAPES), ["shape"])
	_lrow("w", "Width %", _lspin("w", 1, 200, 1), ["shape"])
	_lrow("h", "Height %", _lspin("h", 1, 200, 1), ["shape"])
	_lrow("font_size", "Font size", _lspin("font_size", 8, 400, 1), ["text", "tap"])
	var lc := ColorPickerButton.new()
	lc.edit_alpha = false
	lc.custom_minimum_size = Vector2(0, 26)
	lc.color_changed.connect(func(c: Color): _lset("color", c.to_html(false)))
	_lrow("color", "Colour", lc, ["text", "tap", "shape"])
	_lrow("x", "Across %", _lspin("x", -80, 80, 0.5))
	_lrow("y", "Down %", _lspin("y", -80, 80, 0.5))
	_lrow("start", "Starts (s)", _lspin("start", 0, 60, 0.1))
	_lrow("end", "Ends (s)", _lspin("end", 0.1, 60, 0.1))
	_lrow("anim_in", "Comes in", _lopt("anim_in", ANIM_IN))
	_lrow("in_dur", "In time (s)", _lspin("in_dur", 0.05, 10, 0.05))
	_lrow("anim_out", "Goes out", _lopt("anim_out", ANIM_OUT))
	_lrow("out_dur", "Out time (s)", _lspin("out_dur", 0.05, 10, 0.05))
	_lrow("loop", "Keeps moving", _lopt("loop", LOOPS))
	_lrow("speed", "Move speed", _lspin("speed", 0.1, 5, 0.1))


func _build_studio_bar(parent: Control) -> void:
	_bar = StudioBar.new()
	_bar.scrubbed.connect(func(t: float):
		_scrub.value = t)
	_bar.picked.connect(func(i: int):
		_lsel = i
		_load_layer())
	parent.add_child(_bar)
	_scrub_row = HBoxContainer.new()
	parent.add_child(_scrub_row)
	var sl := Label.new()
	sl.text = "Time"
	_scrub_row.add_child(sl)
	_scrub = HSlider.new()
	_scrub.min_value = 0.0
	_scrub.max_value = 10.0
	_scrub.step = 0.05
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.value_changed.connect(func(v: float):
		_bar.set("t", v)
		_bar.queue_redraw()
		var c: Dictionary = _card()
		if not c.is_empty() and String(c.get("type", "")) == "studio":
			_player.call("show_studio_at", c, v))
	_scrub_row.add_child(_scrub)


func _lset(key: String, value: Variant) -> void:
	if _loading:
		return
	var l: Dictionary = _layer()
	if l.is_empty():
		return
	l[key] = value
	_dirty = true
	if key == "text" or key == "image" or key == "start" or key == "end":
		_refresh_layers()
	_studio_redraw()


func _studio_redraw() -> void:
	if _bar != null:
		_bar.set("layers", _layers())
		_bar.set("dur", maxf(float(_card().get("duration", 10.0)), 0.5))
		_bar.set("sel", _lsel)
		_bar.queue_redraw()
	if _scrub != null:
		_scrub.max_value = maxf(float(_card().get("duration", 10.0)), 0.5)
		var c: Dictionary = _card()
		if not c.is_empty() and String(c.get("type", "")) == "studio":
			_player.call("show_studio_at", c, _scrub.value)


func _refresh_layers() -> void:
	if _llist == null:
		return
	_llist.clear()
	var ls := _layers()
	for i in ls.size():
		var l: Dictionary = ls[i]
		var label := String(l.get("text", "")) if String(l.get("type", "")) != "image" else String(l.get("image", "")).get_file()
		_llist.add_item("%d. %s %s  (%.1f-%.1f s)" % [i + 1, String(l.get("type", "")).capitalize(), label.left(16), float(l.get("start", 0.0)), float(l.get("end", 0.0))])
	if not ls.is_empty():
		_lsel = clampi(_lsel, 0, ls.size() - 1)
		_llist.select(_lsel)


func _load_layer() -> void:
	var l: Dictionary = _layer()
	var typ := String(l.get("type", "text"))
	_loading = true
	for key in _lprops:
		var ctl: Control = _lprops[key]
		var v: Variant = l.get(key, null)
		if _lrows.has(key):
			var info: Array = _lrows[key]
			var types: Array = info[1]
			(info[0] as Control).visible = types.is_empty() or types.has(typ)
		if v == null:
			continue
		if ctl is SpinBox:
			(ctl as SpinBox).set_value_no_signal(float(v))
		elif ctl is ColorPickerButton:
			(ctl as ColorPickerButton).color = Color.html(String(v))
		elif ctl is LineEdit:
			(ctl as LineEdit).text = String(v)
		elif ctl is OptionButton:
			var opt := ctl as OptionButton
			var arr: PackedStringArray = ANIM_IN
			match key:
				"anim_out":
					arr = ANIM_OUT
				"loop":
					arr = LOOPS
				"shape":
					arr = SHAPES
			opt.select(maxi(arr.find(String(v)), 0))
	_loading = false
	_refresh_layers()
	_studio_redraw()


func _add_layer(type: String) -> void:
	var ls := _layers()
	var l := _new_layer(type)
	l["start"] = minf(float(_scrub.value) if _scrub != null else 0.0, 9.0)
	l["end"] = maxf(float(l["start"]) + 4.0, float(l["end"])) if type != "tap" else float(_card().get("duration", 10.0)) - 0.2
	ls.insert(_lsel + 1 if not ls.is_empty() else 0, l)
	_lsel = _lsel + 1 if ls.size() > 1 else 0
	_dirty = true
	_load_layer()


func _dup_layer() -> void:
	var l: Dictionary = _layer()
	if l.is_empty():
		return
	_layers().insert(_lsel + 1, l.duplicate(true))
	_lsel += 1
	_dirty = true
	_load_layer()


func _del_layer() -> void:
	var ls := _layers()
	if ls.is_empty():
		return
	ls.remove_at(_lsel)
	_lsel = clampi(_lsel, 0, maxi(ls.size() - 1, 0))
	_dirty = true
	_load_layer()


func _move_layer(dir: int) -> void:
	var ls := _layers()
	var j := _lsel + dir
	if j < 0 or j >= ls.size():
		return
	var tmp: Variant = ls[_lsel]
	ls[_lsel] = ls[j]
	ls[j] = tmp
	_lsel = j
	_dirty = true
	_load_layer()


# --- card editing -------------------------------------------------------------------------------

func _mark() -> void:
	if _loading:
		return
	_dirty = true


func _set_key(key: String, value: Variant) -> void:
	if _loading:
		return
	var c: Dictionary = _card()
	if c.is_empty():
		return
	c[key] = value
	_dirty = true
	if key == "type" or key == "text" or key == "image":
		_refresh_list()
	if key == "type":
		if value == "studio" and not c.has("layers"):
			var fresh := _new_card("studio")
			for k2 in ["layers", "duration", "fade_in", "fade_out"]:
				c[k2] = fresh[k2]
		_load_card()
	elif key == "duration":
		_studio_redraw()


func _reload_all() -> void:
	_loading = true
	_g_skip.set_pressed_no_signal(bool(_data.get("skippable", true)))
	_g_next.text = String(_data.get("next_scene", ""))
	var m: Dictionary = _data.get("music", {"path": "", "volume_db": 0.0})
	_data["music"] = m
	_g_music.text = String(m.get("path", ""))
	_g_music_vol.set_value_no_signal(float(m.get("volume_db", 0.0)))
	_loading = false
	_refresh_list()
	_load_card()


func _refresh_list() -> void:
	_list.clear()
	var cards: Array = _cards()
	for i in cards.size():
		var c: Dictionary = cards[i]
		var t: String = String(c.get("text", "")).get_slice("\n", 0)
		if t == "":
			t = String(c.get("image", "")).get_file()
		_list.add_item("%d. %s: %s" % [i + 1, String(c.get("type", "text")).capitalize(), t.left(24)])
	if not cards.is_empty():
		_sel = clampi(_sel, 0, cards.size() - 1)
		_list.select(_sel)


func _load_card() -> void:
	var c: Dictionary = _card()
	_loading = true
	for key in _props:
		var ctl: Control = _props[key]
		var v: Variant = c.get(key, null)
		if v == null:
			continue
		if ctl is SpinBox:
			(ctl as SpinBox).set_value_no_signal(float(v))
		elif ctl is ColorPickerButton:
			(ctl as ColorPickerButton).color = Color.html(String(v))
		elif ctl is LineEdit:
			(ctl as LineEdit).text = String(v)
		elif ctl is TextEdit:
			(ctl as TextEdit).text = String(v)
		elif ctl is OptionButton:
			var opt := ctl as OptionButton
			if key == "type":
				opt.select(maxi(TYPES.find(String(v)), 0))
			else:
				opt.select(maxi(ANIMS.find(String(v)), 0))
	_loading = false
	var is_studio := String(c.get("type", "")) == "studio"
	if _basic_box != null:
		_basic_box.visible = not is_studio
		_motion_box.visible = not is_studio
		_studio_box.visible = is_studio
		_bar.visible = is_studio
		_scrub_row.visible = is_studio
		if is_studio:
			_lsel = 0
			_load_layer()


func _add_card(type: String) -> void:
	var cards: Array = _cards()
	cards.insert(_sel + 1 if not cards.is_empty() else 0, _new_card(type))
	_sel = _sel + 1 if cards.size() > 1 else 0
	_dirty = true
	_refresh_list()
	_load_card()


func _dup_card() -> void:
	var c: Dictionary = _card()
	if c.is_empty():
		return
	_cards().insert(_sel + 1, c.duplicate(true))
	_sel += 1
	_dirty = true
	_refresh_list()
	_load_card()


func _del_card() -> void:
	var cards: Array = _cards()
	if cards.size() <= 1:
		_say("Keep at least one card.")
		return
	cards.remove_at(_sel)
	_sel = clampi(_sel, 0, cards.size() - 1)
	_dirty = true
	_refresh_list()
	_load_card()


func _move_card(dir: int) -> void:
	var cards: Array = _cards()
	var j: int = _sel + dir
	if j < 0 or j >= cards.size():
		return
	var tmp: Variant = cards[_sel]
	cards[_sel] = cards[j]
	cards[j] = tmp
	_sel = j
	_dirty = true
	_refresh_list()


# --- preview ------------------------------------------------------------------------------------

func _preview(only_selected: bool) -> void:
	_player.call("load_data", _data)
	_player.call("play", _sel if only_selected else 0, only_selected)


func _open(_extra = null) -> void:
	_refresh_list()


func _close() -> void:
	if _player != null:
		_player.call("stop")


# --- files and Godot hookup ---------------------------------------------------------------------

func _save_changes() -> void:
	if _dirty:
		_save_project()


func _save_project() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var f := FileAccess.open(PROJECT_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s." % PROJECT_PATH)
		return
	f.store_string(JSON.stringify(_data, "\t"))
	f.close()
	_dirty = false


func _open_file(path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("cards"):
		_say("%s is not a LogoCraft file." % path)
		return
	_data = parsed
	_sel = 0
	_dirty = false
	_reload_all()
	_say("Opened %s." % path)


## Writes the project file, a copy of the player script and the scene. True on success.
func _build() -> bool:
	_save_project()
	var src: String = FileAccess.get_file_as_string(PLAYER_SRC)
	if src == "":
		_say("Could not read the player script %s." % PLAYER_SRC)
		return false
	var pf := FileAccess.open(PLAYER_DST, FileAccess.WRITE)
	if pf == null:
		_say("Could not write %s." % PLAYER_DST)
		return false
	pf.store_string(src)
	pf.close()
	var json: String = JSON.stringify(_data)
	var scene: String = '[gd_scene load_steps=2 format=3]\n\n'
	scene += '[ext_resource type="Script" path="%s" id="1_lc"]\n\n' % PLAYER_DST
	scene += '[node name="LogoCraftIntro" type="Control"]\n'
	scene += 'layout_mode = 3\nanchors_preset = 15\nanchor_right = 1.0\nanchor_bottom = 1.0\n'
	scene += 'grow_horizontal = 2\ngrow_vertical = 2\n'
	scene += 'script = ExtResource("1_lc")\n'
	scene += 'data_json = %s\n' % var_to_str(json)
	var sf := FileAccess.open(SCENE_PATH, FileAccess.WRITE)
	if sf == null:
		_say("Could not write %s." % SCENE_PATH)
		return false
	sf.store_string(scene)
	sf.close()
	EditorInterface.get_resource_filesystem().scan()
	return true


func _on_build() -> void:
	if _build():
		_say("Built %s. It is a normal scene: you can also instance it or open it in the 2D editor." % SCENE_PATH)


func _on_play_intro() -> void:
	if _build():
		await get_tree().create_timer(0.8).timeout  # let Godot pick up the new files
		EditorInterface.play_custom_scene(SCENE_PATH)


func _on_set_startup() -> void:
	var next_path: String = String(_data.get("next_scene", ""))
	if next_path == "":
		next_path = _current_main_scene()
		_data["next_scene"] = next_path
		_g_next.text = next_path
	if not _build():
		return
	ProjectSettings.set_setting("application/run/main_scene", SCENE_PATH)
	ProjectSettings.save()
	if next_path == "":
		_say("The intro is now the startup scene, but no scene is set to load afterwards: set one under Whole intro.")
	else:
		_say("The intro is now your game's startup scene and will load %s afterwards." % next_path)


func _on_restore_startup() -> void:
	var next_path: String = String(_data.get("next_scene", ""))
	if next_path == "":
		_say("No scene is stored to restore. Pick one under Whole intro first.")
		return
	ProjectSettings.set_setting("application/run/main_scene", next_path)
	ProjectSettings.save()
	_say("Startup scene is back to %s." % next_path)


func _on_boot_splash() -> void:
	for c in _cards():
		var card: Dictionary = c
		if String(card.get("type", "")) == "logo" and String(card.get("image", "")) != "":
			ProjectSettings.set_setting("application/boot_splash/image", String(card["image"]))
			ProjectSettings.set_setting("application/boot_splash/show_image", true)
			ProjectSettings.set_setting("application/boot_splash/bg_color", Color.html(String(card.get("bg", "000000"))))
			ProjectSettings.save()
			_say("Boot splash set to %s (shown by Godot before the intro starts)." % String(card["image"]))
			return
	_say("No logo card with an image yet.")
