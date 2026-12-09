extends Control
## Settings screen (written by UICraft): volume per audio bus, graphics, controls, interface,
## accessibility, online and gameplay options (tabs, only what you ticked in UICraft), and key rebinding. Add it anywhere:  add_child(preload("res://uicraft/settings_menu.gd").new())
## It frees itself when you press Back and emits `closed`.

signal closed

const CONFIG_PATH := "res://uicraft/ui_config.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"

var _gs: Node
var _waiting_action := ""
var _bind_buttons := {}


func _t(key: String, fallback: String) -> String:
	var s := tr(key)
	return fallback if s == key else s


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	_gs = get_node_or_null("/root/GameSettings")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 0)
	centre.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	var head := Label.new()
	head.text = _t("MENU_SETTINGS", "Settings")
	head.add_theme_font_size_override("font_size", 28)
	outer.add_child(head)
	if _gs == null:
		var warn := Label.new()
		warn.text = "GameSettings is not installed. Press Build in UICraft."
		outer.add_child(warn)
	else:
		_build_tabs(outer)
	var row := HBoxContainer.new()
	outer.add_child(row)
	if _gs != null and bool(_gs.call("feature", "reset")):
		var reset := Button.new()
		reset.text = _t("SET_RESET", "Reset to defaults")
		reset.pressed.connect(func():
			_gs.call("reset_all")
			_rebuild())
		row.add_child(reset)
	row.add_child(Control.new())
	row.get_child(row.get_child_count() - 1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Button.new()
	back.text = _t("MENU_BACK", "Back")
	back.pressed.connect(_on_back)
	row.add_child(back)


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_bind_buttons.clear()
	_waiting_action = ""
	_ready.call_deferred()


func _on_back() -> void:
	closed.emit()
	queue_free()


func _heading(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	parent.add_child(l)


func _page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


func _build_tabs(outer: VBoxContainer) -> void:
	var tabs := TabContainer.new()
	outer.add_child(tabs)
	var catalog: Array = _gs.get("ui").get("catalog", [])
	for g in catalog:
		var gid := String(g["id"])
		var items: Array = []
		for it in g["items"]:
			if bool(_gs.call("feature", String(it["id"]))) and not (gid == "interface" and String(it["id"]) == "language" and (_gs.call("languages") as Array).size() < 2):
				items.append(it)
		var has_audio := gid == "audio" and bool(_gs.call("feature", "audio"))
		var has_controls := gid == "controls" and bool(_gs.call("feature", "controls")) and not (_gs.call("actions") as Array).is_empty()
		if items.is_empty() and not has_audio and not has_controls:
			continue
		var box := _page(tabs, _t("SET_" + gid.to_upper(), String(g["title"])))
		if has_audio:
			_build_audio(box)
		for it in items:
			_build_item(box, it)
		if has_controls:
			_build_controls(box)


func _label(row: HBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(200, 0)
	row.add_child(l)


func _build_item(box: VBoxContainer, it: Dictionary) -> void:
	var id := String(it["id"])
	var label := _t("SET_" + id.to_upper(), String(it["label"]))
	var kind := String(it["kind"])
	if kind == "t":
		var cb := CheckBox.new()
		cb.text = label
		cb.button_pressed = bool(_gs.call("get_value", id))
		cb.toggled.connect(func(on: bool): _gs.call("set_value", id, on))
		box.add_child(cb)
		return
	var row := HBoxContainer.new()
	box.add_child(row)
	_label(row, label)
	if kind == "s":
		var ex: Array = it["extra"]
		var s := HSlider.new()
		s.min_value = float(ex[0])
		s.max_value = float(ex[1])
		s.step = float(ex[2])
		s.value = float(_gs.call("get_value", id))
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val := Label.new()
		val.custom_minimum_size = Vector2(56, 0)
		val.text = "%.2f" % s.value
		s.value_changed.connect(func(v: float):
			val.text = "%.2f" % v
			_gs.call("set_value", id, v))
		row.add_child(s)
		row.add_child(val)
		return
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ob)
	if kind == "lang":
		var langs: Array = _gs.call("languages")
		var current := String(_gs.call("get_language"))
		for i in langs.size():
			ob.add_item(String(langs[i][1]))
			if String(langs[i][0]) == current or current.begins_with(String(langs[i][0])):
				ob.select(i)
		ob.item_selected.connect(func(i: int): _gs.call("set_value", "language", String(langs[i][0])))
		return
	if kind == "res":
		for r in _gs.call("resolutions"):
			ob.add_item("%d x %d" % [r.x, r.y])
	elif kind == "audiodev":
		for d in AudioServer.get_output_device_list():
			ob.add_item(String(d))
	else:
		for c in it["extra"]:
			ob.add_item(String(c))
	if ob.item_count > 0:
		ob.select(clampi(int(_gs.call("get_value", id)), 0, ob.item_count - 1))
	ob.item_selected.connect(func(i: int):
		_gs.call("set_value", id, i)
		if id == "quality":
			_rebuild_soon())


func _rebuild_soon() -> void:
	_rebuild.call_deferred()


func _build_audio(box: VBoxContainer) -> void:
	for b in _gs.call("buses"):
		var bus := String(b)
		var row := HBoxContainer.new()
		box.add_child(row)
		_label(row, bus)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.01
		s.value = float(_gs.call("get_volume", bus))
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(func(v: float): _gs.call("set_volume", bus, v))
		row.add_child(s)


func _build_controls(box: VBoxContainer) -> void:
	var actions: Array = _gs.call("actions")
	for a in actions:
		var action := String(a)
		var row := HBoxContainer.new()
		box.add_child(row)
		_label(row, action.capitalize())
		var b := Button.new()
		b.text = String(_gs.call("describe", action))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_waiting_action = action
			b.text = _t("SET_PRESS_KEY", "Press a key..."))
		row.add_child(b)
		_bind_buttons[action] = b


func _input(event: InputEvent) -> void:
	if _waiting_action == "":
		return
	var ok: bool = (event is InputEventKey and event.pressed and not event.echo) \
			or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventJoypadButton and event.pressed)
	if not ok:
		return
	get_viewport().set_input_as_handled()
	if not (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE):
		_gs.call("rebind", _waiting_action, event)
	(_bind_buttons[_waiting_action] as Button).text = String(_gs.call("describe", _waiting_action))
	_waiting_action = ""
