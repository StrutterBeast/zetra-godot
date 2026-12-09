extends RefCounted
## Custom buttons and screens (written by UICraft). Nothing to call yourself: the main menu, the pause menu and
## the in-game HUD ask this helper for the buttons you built in UICraft > Custom buttons.
##
## A button has: label, place ("Main menu", "Pause menu", "In game" or "screen:<screen name>"), action, argument,
## optional icon, colour and corner (for "In game"). Actions:
##   scene      change to the scene in the argument          screen     open a custom screen (argument = its name)
##   inventory  open the inventory                           settings   open the settings screen
##   url        open a web address                           call       "Autoload.method" is called, e.g. Quests.open
##   resume     close the pause menu                         quit       quit the game

const CONFIG_PATH := "res://uicraft/ui_config.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"
const SettingsMenu := preload("res://uicraft/settings_menu.gd")


static func load_config() -> Dictionary:
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			return parsed
	return {}


static func entries(cfg: Dictionary, place: String) -> Array:
	var out: Array = []
	for e in cfg.get("custom_buttons", []):
		if e is Dictionary and String((e as Dictionary).get("place", "")) == place:
			out.append(e)
	return out


static func make_button(host: Node, cfg: Dictionary, e: Dictionary) -> Button:
	var b := Button.new()
	b.text = String(e.get("label", "Button"))
	b.tooltip_text = String(e.get("tip", ""))
	b.custom_minimum_size = Vector2(0, 46)
	var icon_path := String(e.get("icon", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		b.icon = load(icon_path) as Texture2D
		b.expand_icon = true
	var col := String(e.get("color", ""))
	if col != "":
		var base := Color.html(col)
		for state in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = base.lightened(0.15) if state == "hover" else (base.darkened(0.2) if state == "pressed" else base)
			sb.set_corner_radius_all(8)
			sb.content_margin_left = 14
			sb.content_margin_right = 14
			sb.content_margin_top = 8
			sb.content_margin_bottom = 8
			b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func() -> void: run(host, cfg, e))
	return b


static func add_buttons(host: Node, parent: Control, cfg: Dictionary, place: String) -> void:
	for e in entries(cfg, place):
		parent.add_child(make_button(host, cfg, e))


static func run(host: Node, cfg: Dictionary, e: Dictionary) -> void:
	var arg := String(e.get("arg", ""))
	var tree := host.get_tree()
	match String(e.get("action", "screen")):
		"scene":
			if arg != "" and ResourceLoader.exists(arg):
				tree.paused = false
				tree.change_scene_to_file(arg)
		"screen":
			open_screen(host, cfg, arg)
		"inventory":
			var inv := host.get_node_or_null("/root/Inventory")
			if inv != null:
				inv.call("open")
		"settings":
			var s: Control = SettingsMenu.new()
			host.add_child(s)
		"url":
			if arg != "":
				OS.shell_open(arg)
		"call":
			var parts := arg.split(".")
			if parts.size() == 2:
				var n := host.get_node_or_null("/root/" + parts[0])
				if n != null and n.has_method(parts[1]):
					n.call(parts[1])
		"resume":
			var pm := host.get_node_or_null("/root/PauseMenu")
			if pm != null:
				pm.call("close")
		"quit":
			tree.quit()


## A screen you made in UICraft (title, text, optional picture, and the buttons placed on "screen:<name>").
static func open_screen(host: Node, cfg: Dictionary, screen_name: String) -> void:
	var def: Dictionary = {}
	for s in cfg.get("custom_screens", []):
		if s is Dictionary and String((s as Dictionary).get("name", "")) == screen_name:
			def = s
	if def.is_empty():
		return
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(THEME_PATH):
		holder.theme = load(THEME_PATH) as Theme
	host.add_child(holder)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := Label.new()
	head.text = String(def.get("title", screen_name))
	head.add_theme_font_size_override("font_size", 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var img := String(def.get("image", ""))
	if img != "" and ResourceLoader.exists(img):
		var tr_rect := TextureRect.new()
		tr_rect.texture = load(img) as Texture2D
		tr_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_rect.custom_minimum_size = Vector2(0, 160)
		box.add_child(tr_rect)
	if String(def.get("text", "")) != "":
		var body := Label.new()
		body.text = String(def["text"])
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(body)
	add_buttons(host, box, cfg, "screen:" + screen_name)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 42)
	back.pressed.connect(func() -> void: holder.queue_free())
	box.add_child(back)
