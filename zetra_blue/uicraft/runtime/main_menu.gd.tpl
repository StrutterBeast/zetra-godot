extends Control
## Main menu (written by UICraft). Built from res://uicraft/ui_config.json, so change it in UICraft and
## press Build again, or edit the code. Buttons: New game, Continue, Load game, Settings, Credits, Quit.

const CONFIG_PATH := "res://uicraft/ui_config.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"
const SettingsMenu := preload("res://uicraft/settings_menu.gd")
const CustomUI := preload("res://uicraft/custom_ui.gd")

var cfg: Dictionary = {}
var _overlay: Control
var _toast_label: Label


func _t(key: String, fallback: String) -> String:
	var s := tr(key)
	return fallback if s == key else s


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			cfg = parsed
	var save := get_node_or_null("/root/SaveSystem")
	if save != null:
		save.set("playing", false)
	var pause := get_node_or_null("/root/PauseMenu")
	if pause != null:
		pause.set("enabled", false)
	get_tree().paused = false

	var bg := ColorRect.new()
	bg.color = Color.html(String(cfg.get("bg_color", "151a24")))
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var img := String(cfg.get("bg_image", ""))
	if img != "" and ResourceLoader.exists(img):
		var tr_rect := TextureRect.new()
		tr_rect.texture = load(img) as Texture2D
		tr_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(tr_rect)
	var music := String(cfg.get("music", ""))
	if music != "" and ResourceLoader.exists(music):
		var p := AudioStreamPlayer.new()
		p.stream = load(music) as AudioStream
		p.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
		p.finished.connect(p.play)
		add_child(p)
		p.play()

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(300, 0)
	centre.add_child(box)
	var title := Label.new()
	title.text = String(cfg.get("title", "My Game"))
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if String(cfg.get("subtitle", "")) != "":
		var sub := Label.new()
		sub.text = String(cfg["subtitle"])
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.modulate = Color(1, 1, 1, 0.7)
		box.add_child(sub)
	box.add_child(Control.new())

	_button(box, _t("MENU_NEW_GAME", "New game"), _new_game)
	if bool(cfg.get("btn_continue", true)) and save != null and int(save.call("latest_slot")) >= 0:
		_button(box, _t("MENU_CONTINUE", "Continue"), _continue)
	if bool(cfg.get("btn_load", true)) and save != null:
		_button(box, _t("MENU_LOAD", "Load game"), _show_slots)
	if bool(cfg.get("btn_settings", true)):
		_button(box, _t("MENU_SETTINGS", "Settings"), _show_settings)
	if bool(cfg.get("btn_credits", true)) and String(cfg.get("credits", "")) != "":
		_button(box, _t("MENU_CREDITS", "Credits"), _show_credits)
	CustomUI.add_buttons(self, box, cfg, "Main menu")
	if bool(cfg.get("btn_quit", true)) and not OS.has_feature("web"):
		_button(box, _t("MENU_QUIT", "Quit"), func(): get_tree().quit())

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.position.y -= 40
	add_child(_toast_label)


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _toast(text: String) -> void:
	_toast_label.text = text
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_callback(func(): _toast_label.text = "")


func _start_game() -> void:
	var path := String(cfg.get("play_scene", ""))
	if path == "" or not ResourceLoader.exists(path):
		_toast("Set a game scene in UICraft > Main menu, then press Build.")
		return
	var save := get_node_or_null("/root/SaveSystem")
	if save != null:
		save.set("playing", true)
	var pause := get_node_or_null("/root/PauseMenu")
	if pause != null:
		pause.set("enabled", true)
	get_tree().change_scene_to_file(path)


func _new_game() -> void:
	var save := get_node_or_null("/root/SaveSystem")
	if save != null:
		save.call("reset")
	_start_game()


func _continue() -> void:
	var save := get_node_or_null("/root/SaveSystem")
	if save != null:
		save.call("load_slot", int(save.call("latest_slot")))


# --- overlays ---------------------------------------------------------------------------------------

func _open_overlay(heading: String) -> VBoxContainer:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_overlay = dim
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 28)
	box.add_child(h)
	return box


func _close_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()


func _show_settings() -> void:
	var s: Control = SettingsMenu.new()
	add_child(s)
	s.connect("closed", func(): pass)


func _show_credits() -> void:
	var box := _open_overlay(_t("MENU_CREDITS", "Credits"))
	var l := Label.new()
	l.text = String(cfg.get("credits", ""))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	_button(box, _t("MENU_BACK", "Back"), _close_overlay)


func _show_slots() -> void:
	var save := get_node_or_null("/root/SaveSystem")
	if save == null:
		return
	var box := _open_overlay(_t("MENU_LOAD", "Load game"))
	for s in range(0, int(save.get("slots")) + 1):
		var info: Dictionary = save.call("slot_info", s)
		var slot_name := _t("MENU_AUTOSAVE", "Autosave") if s == 0 else "%s %d" % [_t("MENU_SLOT", "Slot"), s]
		var b := _button(box, "%s  -  %s" % [slot_name, ("%s   %s" % [info["when"], info["playtime"]]) if info["exists"] else _t("MENU_EMPTY_SLOT", "Empty")], func(): save.call("load_slot", s))
		b.disabled = not bool(info["exists"])
	_button(box, _t("MENU_BACK", "Back"), _close_overlay)
