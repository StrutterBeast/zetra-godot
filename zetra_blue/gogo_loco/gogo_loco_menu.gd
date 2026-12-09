class_name GogoLocoMenu
extends Control
## On-screen menu that reads and writes a GogoLoco's parameters.
## Put it under a CanvasLayer, assign `loco`, and press the gogo_menu key (M).

signal opened
signal closed

@export var loco: GogoLoco
## Leave empty to use the default Gogo Loco layout.
@export var root_menu: GogoMenu
@export var open_action: StringName = &"gogo_menu"
@export var panel_width := 340.0

var _stack: Array[GogoMenu] = []
var _bindings: Array[Dictionary] = []
var _panel: PanelContainer
var _title_label: Label
var _list: VBoxContainer
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	GogoInput.ensure_runtime_actions()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if root_menu == null:
		root_menu = GogoMenu.make_default()
	_build_panel()
	_panel.visible = false
	if loco == null:
		push_warning("GogoLocoMenu: assign a GogoLoco to `loco`.")
	else:
		loco.params.changed.connect(_on_param_changed)
	_show_menu(root_menu, true)


func is_open() -> bool:
	return _panel.visible


func open() -> void:
	if _panel.visible:
		return
	_show_menu(root_menu, true)
	_panel.visible = true
	if loco != null:
		loco.input_blocked = true
	_saved_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()


func close() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	if loco != null:
		loco.input_blocked = false
	Input.mouse_mode = _saved_mouse_mode
	closed.emit()


func toggle() -> void:
	if _panel.visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(open_action):
		toggle()
		get_viewport().set_input_as_handled()
	elif _panel.visible and event.is_action_pressed(&"ui_cancel"):
		if _stack.size() > 1:
			_go_back()
		else:
			close()
		get_viewport().set_input_as_handled()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(panel_width, 0.0)
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title_label)
	column.add_child(HSeparator.new())

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	column.add_child(_list)


func _show_menu(menu: GogoMenu, reset: bool = false) -> void:
	if reset:
		_stack.clear()
	_stack.append(menu)
	_rebuild()


func _go_back() -> void:
	if _stack.size() > 1:
		_stack.pop_back()
		_rebuild()


func _rebuild() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_bindings.clear()

	var menu: GogoMenu = _stack.back()
	_title_label.text = menu.title if menu.title != "" else "Gogo Loco"
	for item in menu.items:
		if item != null:
			_add_item(item)
	if _stack.size() > 1:
		var back := Button.new()
		back.text = "‹ Back"
		back.pressed.connect(_go_back)
		_list.add_child(back)
	_sync_controls()


func _add_item(item: GogoMenuItem) -> void:
	match item.type:
		GogoMenuItem.Type.TOGGLE:
			var check := CheckButton.new()
			check.text = item.label
			check.toggled.connect(func(on: bool) -> void:
				_set_param(item.parameter, item.value if on else 0.0)
			)
			_list.add_child(check)
			_bindings.append({"item": item, "control": check})
		GogoMenuItem.Type.BUTTON:
			var button := Button.new()
			button.text = item.label
			button.pressed.connect(_press_button.bind(item))
			_list.add_child(button)
		GogoMenuItem.Type.RADIAL:
			var row := HBoxContainer.new()
			var name_label := Label.new()
			name_label.text = item.label
			name_label.custom_minimum_size.x = 110.0
			var slider := HSlider.new()
			slider.min_value = item.min_value
			slider.max_value = item.max_value
			slider.step = item.step
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var value_label := Label.new()
			value_label.custom_minimum_size.x = 46.0
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			slider.value_changed.connect(func(v: float) -> void:
				value_label.text = "%.2f" % v
				_set_param(item.parameter, v)
			)
			row.add_child(name_label)
			row.add_child(slider)
			row.add_child(value_label)
			_list.add_child(row)
			_bindings.append({"item": item, "control": slider, "label": value_label})
		GogoMenuItem.Type.SUBMENU:
			var button := Button.new()
			button.text = item.label + "  ›"
			button.pressed.connect(func() -> void:
				if item.submenu != null:
					_show_menu(item.submenu)
			)
			_list.add_child(button)


func _set_param(param: StringName, value: float) -> void:
	if loco != null and param != &"":
		loco.params.set_value(param, value)


func _press_button(item: GogoMenuItem) -> void:
	_set_param(item.parameter, item.value)
	await get_tree().create_timer(item.hold_time).timeout
	_set_param(item.parameter, 0.0)


## Make the controls show the current parameter values (without re-firing them).
func _sync_controls() -> void:
	if loco == null:
		return
	for binding in _bindings:
		var item: GogoMenuItem = binding["item"]
		var current := float(loco.params.get_value(item.parameter, 0.0))
		match item.type:
			GogoMenuItem.Type.TOGGLE:
				(binding["control"] as CheckButton).set_pressed_no_signal(is_equal_approx(current, item.value))
			GogoMenuItem.Type.RADIAL:
				(binding["control"] as HSlider).set_value_no_signal(current)
				(binding["label"] as Label).text = "%.2f" % current


func _on_param_changed(param: StringName, _value: Variant) -> void:
	if not _panel.visible:
		return
	for binding in _bindings:
		var item: GogoMenuItem = binding["item"]
		if item.parameter == param:
			_sync_controls()
			return
