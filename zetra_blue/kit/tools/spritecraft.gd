@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## SpriteCraft (Zetra Green > Assets): slice a sprite sheet into animations and save SpriteFrames,
## with a live preview and onion skin.

var _path: LineEdit
var _fw: SpinBox
var _fh: SpinBox
var _anims: TextEdit
var _out: LineEdit
var _pick: OptionButton
var _onion: CheckBox
var _prev: Control
var _timer: Timer
var _tex: Texture2D
var _frame := 0


func _get_id() -> String:
	return "spritecraft"


func _get_title() -> String:
	return "SpriteCraft"


func _get_icon_name() -> String:
	return "SpriteFrames"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Sheet")
	_path = _edit(r1, "", "res://hero.png")
	_label(r1, "Frame width")
	_fw = _spin(r1, 32, 1, 1024)
	_label(r1, "height")
	_fh = _spin(r1, 32, 1, 1024)
	_btn(r1, "Load", _load_sheet)
	_label(self, "Animations, one per line:  name | first frame | frame count | fps | loop (true/false). Frames are numbered left to right, top to bottom, from 0.")
	_anims = TextEdit.new()
	_anims.custom_minimum_size = Vector2(0, 90)
	_anims.text = "idle | 0 | 4 | 6 | true\nwalk | 4 | 6 | 10 | true"
	add_child(_anims)
	var r2 := _hflow()
	_btn(r2, "Update preview list", _refresh_list)
	_pick = OptionButton.new()
	_pick.item_selected.connect(_on_pick)
	r2.add_child(_pick)
	_onion = CheckBox.new()
	_onion.text = "Onion skin"
	r2.add_child(_onion)
	_prev = Control.new()
	_prev.custom_minimum_size = Vector2(0, 220)
	_prev.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prev.draw.connect(_on_draw)
	add_child(_prev)
	_timer = Timer.new()
	_timer.timeout.connect(_tick)
	add_child(_timer)
	var r3 := _hflow()
	_label(r3, "Save SpriteFrames as")
	_out = _edit(r3, "res://sprites/frames.tres")
	_btn(r3, "Create SpriteFrames", _create)
	_make_status()


func _parse() -> Array:
	var out: Array = []
	for line in _anims.text.split("\n"):
		var p := line.split("|")
		if p.size() < 3 or p[0].strip_edges() == "":
			continue
		out.append({"name": p[0].strip_edges(), "start": int(p[1]), "count": maxi(1, int(p[2])),
				"fps": float(p[3]) if p.size() > 3 else 8.0, "loop": p.size() < 5 or p[4].strip_edges() != "false"})
	return out


func _load_sheet() -> void:
	if not ResourceLoader.exists(_path.text):
		_say("That picture does not exist.")
		return
	_tex = load(_path.text) as Texture2D
	_refresh_list()
	_say("Loaded %dx%d, %d frames across." % [_tex.get_width(), _tex.get_height(), _tex.get_width() / int(_fw.value)])


func _refresh_list() -> void:
	_pick.clear()
	for a in _parse():
		_pick.add_item(String(a["name"]))
	_on_pick(0)


func _on_pick(_i: int) -> void:
	_frame = 0
	var list := _parse()
	if _pick.selected >= 0 and _pick.selected < list.size():
		_timer.wait_time = 1.0 / maxf(1.0, float(list[_pick.selected]["fps"]))
		_timer.start()
	_prev.queue_redraw()


func _tick() -> void:
	var list := _parse()
	if _pick.selected < 0 or _pick.selected >= list.size():
		return
	var a: Dictionary = list[_pick.selected]
	_frame += 1
	if _frame >= int(a["count"]):
		_frame = 0 if bool(a["loop"]) else int(a["count"]) - 1
	_prev.queue_redraw()


func _region(index: int) -> Rect2:
	var cols := maxi(1, _tex.get_width() / int(_fw.value))
	return Rect2((index % cols) * int(_fw.value), (index / cols) * int(_fh.value), _fw.value, _fh.value)


func _on_draw() -> void:
	if _tex == null:
		return
	var list := _parse()
	if _pick.selected < 0 or _pick.selected >= list.size():
		return
	var a: Dictionary = list[_pick.selected]
	var zoom_f := minf(_prev.size.x / (_fw.value * 2.0), _prev.size.y / _fh.value)
	zoom_f = maxf(1.0, floorf(zoom_f))
	var dest := Rect2((_prev.size - Vector2(_fw.value, _fh.value) * zoom_f) / 2.0, Vector2(_fw.value, _fh.value) * zoom_f)
	if _onion.button_pressed and _frame > 0:
		_prev.draw_texture_rect_region(_tex, dest, _region(int(a["start"]) + _frame - 1), Color(1, 1, 1, 0.35))
	_prev.draw_texture_rect_region(_tex, dest, _region(int(a["start"]) + _frame))


func _create() -> void:
	if _tex == null:
		_say("Load a sheet first.")
		return
	var list := _parse()
	if list.is_empty():
		_say("Write at least one animation.")
		return
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	var total := _tex.get_width() / int(_fw.value) * (_tex.get_height() / int(_fh.value))
	for a in list:
		var n := String(a["name"])
		sf.add_animation(n)
		sf.set_animation_speed(n, float(a["fps"]))
		sf.set_animation_loop(n, bool(a["loop"]))
		for i in int(a["count"]):
			if int(a["start"]) + i >= total:
				break
			var at := AtlasTexture.new()
			at.atlas = _tex
			at.region = _region(int(a["start"]) + i)
			sf.add_frame(n, at)
	var out := _out.text if _out.text != "" else "res://sprites/frames.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var err := ResourceSaver.save(sf, out)
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved %s with %d animation(s). Use it in an AnimatedSprite2D." % [out, list.size()] if err == OK else "Could not save (error %d)." % err)
