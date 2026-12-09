extends CanvasLayer
## Pause menu (written by UICraft, installed as the autoload "PauseMenu"). Press Esc (ui_cancel) while a
## game is running: Resume, Save game, Settings, Main menu, Quit. The main menu turns it on when a game
## starts; set  PauseMenu.enabled = false  in scenes where it should not open (cutscenes, title).

const CONFIG_PATH := "res://uicraft/ui_config.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"
const SettingsMenu := preload("res://uicraft/settings_menu.gd")
const CustomUI := preload("res://uicraft/custom_ui.gd")

var enabled := false
var _root: Control
var _settings_open := false
var _menu_scene := "res://uicraft/main_menu.tscn"
var _cfg: Dictionary = {}


func _t(key: String, fallback: String) -> String:
	var s := tr(key)
	return fallback if s == key else s


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			_cfg = parsed
			if String(_cfg.get("main_menu_scene", "")) != "":
				_menu_scene = String(_cfg["main_menu_scene"])


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or _settings_open or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_root):
		close()
	else:
		open()


func is_open() -> bool:
	return is_instance_valid(_root)


func open() -> void:
	if is_open():
		return
	get_tree().paused = true
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(THEME_PATH):
		holder.theme = load(THEME_PATH) as Theme
	add_child(holder)
	_root = holder
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := Label.new()
	head.text = "Paused"
	head.add_theme_font_size_override("font_size", 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	_button(box, _t("MENU_RESUME", "Resume"), close)
	var save := get_node_or_null("/root/SaveSystem")
	if save != null:
		var slot := int(save.get("current_slot"))
		_button(box, "%s (%s %d)" % [_t("MENU_SAVE", "Save game"), _t("MENU_SLOT", "Slot"), slot], func():
			save.call("save_slot", slot)
			close())
	if bool(_cfg.get("inv_in_pause", true)) and get_node_or_null("/root/Inventory") != null:
		_button(box, _t("MENU_INVENTORY", "Inventory"), func():
			close()
			get_node("/root/Inventory").call("open"))
	CustomUI.add_buttons(self, box, _cfg, "Pause menu")
	_button(box, _t("MENU_SETTINGS", "Settings"), _open_settings)
	_button(box, _t("MENU_MAIN_MENU", "Main menu"), func():
		close()
		get_tree().change_scene_to_file(_menu_scene))
	if not OS.has_feature("web"):
		_button(box, _t("MENU_QUIT", "Quit"), func(): get_tree().quit())


func close() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
	_root = null
	get_tree().paused = false


func _open_settings() -> void:
	_settings_open = true
	var s: Control = SettingsMenu.new()
	add_child(s)
	s.connect("closed", func(): _settings_open = false)


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.pressed.connect(cb)
	parent.add_child(b)
