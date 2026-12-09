@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## UICraft (Zetra Green > Bolt): the menus every game needs, without writing them.
##
## You fill in a form: title and buttons for the main menu, which audio buses, which keys can be rebound,
## how many save slots, the colours of the UI theme. UICraft then writes plain scripts into your project
## (res://uicraft/): a main menu, a settings screen (volume, fullscreen, vsync, language, key rebinding),
## a pause menu, a save system with slots and autosave, and a Theme resource. They need no addon at run
## time, so they export with your game. Settings are saved to user://settings.cfg, saves to user://saves/.
##
## "Build" (re)writes everything and installs the autoloads GameSettings, SaveSystem, Inventory, PauseMenu and GameHUD.

const Catalog := preload("res://addons/zetra_blue/uicraft/settings_catalog.gd")
const OUT := "res://uicraft"
const SRC := "res://addons/zetra_blue/uicraft/runtime/%s.gd.tpl"
const RUNTIME := ["game_settings", "save_system", "custom_ui", "inventory", "game_hud", "main_menu", "settings_menu", "pause_menu"]
const AUTOLOADS := [["GameSettings", "game_settings"], ["SaveSystem", "save_system"], ["Inventory", "inventory"], ["PauseMenu", "pause_menu"], ["GameHUD", "game_hud"]]
const CONFIG_PATH := "res://uicraft/ui_config.json"

const DEFAULTS := {
	"title": "My Game", "subtitle": "", "play_scene": "", "bg_color": "151a24", "bg_image": "", "music": "",
	"btn_continue": true, "btn_load": true, "btn_settings": true, "btn_credits": true, "btn_quit": true,
	"credits": "Made with Godot and Zetra.\n\nThank you for playing!",
	"buses": ["Master", "Music", "SFX"], "actions": ["ui_left", "ui_right", "ui_up", "ui_down", "ui_accept"],
	"languages": [], "set_audio": true, "set_fullscreen": true, "set_vsync": true, "set_controls": true, "set_language": true, "set_reset": true, "save_slots": 3, "autosave": true, "main_menu_scene": "res://uicraft/main_menu.tscn",
	"inv_slots": 20, "inv_columns": 5, "inv_pause": true, "inv_action": "inventory", "inv_in_pause": true,
	"inv_hud_button": true, "inv_corner": "top_right",
	"inv_items": [
		{"id": "potion", "name": "Potion", "icon": "", "stack": 10, "usable": true, "desc": "Restores a little health."},
		{"id": "key", "name": "Old key", "icon": "", "stack": 1, "usable": false, "desc": "Opens something."},
	],
	"custom_buttons": [], "custom_screens": [],
	"t_bg": "151a24", "t_panel": "232b3b", "t_accent": "4da3ff", "t_text": "e8edf5", "t_font": 18, "t_radius": 8,
}

var _cfg: Dictionary = {}
var _dirty := false
var _status: Label
var _dialog: EditorFileDialog
var _pick_cb: Callable
var _preview: Control
var _set_main: CheckBox
var _custom_page: VBoxContainer


func _get_id() -> String:
	return "uicraft"


func _get_title() -> String:
	return "UICraft"


func _get_icon_name() -> String:
	return "Control"


# --- config -----------------------------------------------------------------------------------------

func _load_config() -> void:
	_cfg = DEFAULTS.duplicate(true)
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			for k in (parsed as Dictionary):
				_cfg[k] = parsed[k]


func _write_config() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s." % CONFIG_PATH)
		return false
	var out: Dictionary = _cfg.duplicate(true)
	out["catalog"] = Catalog.as_json()
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	_dirty = false
	return true


func _changed() -> void:
	_dirty = true
	if _preview != null:
		_preview.theme = _make_theme()


func _say(msg: String) -> void:
	if _status != null:
		_status.text = msg


# --- UI ---------------------------------------------------------------------------------------------

func _register() -> void:
	_load_config()
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	_tab_menu(_page(tabs, "Main menu"))
	_tab_settings(_page(tabs, "Settings"))
	_tab_saves(_page(tabs, "Save system"))
	_tab_inventory(_page(tabs, "Inventory"))
	_custom_page = _page(tabs, "Custom buttons")
	_tab_custom(_custom_page)
	_tab_theme(_page(tabs, "Theme"))
	_tab_build(_page(tabs, "Build"))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.file_selected.connect(func(p: String):
		if _pick_cb.is_valid():
			_pick_cb.call(p))
	add_child(_dialog)


func _open(_extra = null) -> void:
	pass


func _save_changes() -> void:
	if _dirty:
		_write_config()


func _page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


func _row(parent: Control, text: String, tip := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.tooltip_text = tip
	l.custom_minimum_size = Vector2(210, 0)
	row.add_child(l)
	return row


func _note(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.7)
	parent.add_child(l)


func _line(parent: Control, text: String, key: String, tip := "") -> void:
	var row := _row(parent, text, tip)
	var le := LineEdit.new()
	le.text = String(_cfg.get(key, ""))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = tip
	le.text_changed.connect(func(t: String):
		_cfg[key] = t
		_changed())
	row.add_child(le)


func _check(parent: Control, text: String, key: String, default := false) -> void:
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = bool(_cfg.get(key, default))
	cb.toggled.connect(func(on: bool):
		_cfg[key] = on
		_changed())
	parent.add_child(cb)


func _spin(parent: Control, text: String, key: String, lo: float, hi: float, step := 1.0) -> void:
	var row := _row(parent, text)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.value = float(_cfg.get(key, lo))
	sp.value_changed.connect(func(v: float):
		_cfg[key] = int(v) if step >= 1.0 else v
		_changed())
	row.add_child(sp)


func _color(parent: Control, text: String, key: String) -> void:
	var row := _row(parent, text)
	var cp := ColorPickerButton.new()
	cp.color = Color.html(String(_cfg.get(key, "ffffff")))
	cp.custom_minimum_size = Vector2(90, 28)
	cp.color_changed.connect(func(c: Color):
		_cfg[key] = c.to_html(false)
		_changed())
	row.add_child(cp)


## Comma separated list, stored as an Array of strings.
func _list(parent: Control, text: String, key: String, tip := "") -> void:
	var row := _row(parent, text, tip)
	var le := LineEdit.new()
	le.text = ", ".join(PackedStringArray(_cfg.get(key, [])))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = tip
	le.text_changed.connect(func(t: String):
		var out: Array = []
		for part in t.split(","):
			if part.strip_edges() != "":
				out.append(part.strip_edges())
		_cfg[key] = out
		_changed())
	row.add_child(le)


func _path(parent: Control, text: String, key: String, filters: PackedStringArray) -> void:
	var row := _row(parent, text)
	var le := LineEdit.new()
	le.text = String(_cfg.get(key, ""))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_changed.connect(func(t: String):
		_cfg[key] = t
		_changed())
	row.add_child(le)
	var b := Button.new()
	b.text = "..."
	b.pressed.connect(func():
		_dialog.filters = filters
		_pick_cb = func(p: String):
			le.text = p
			_cfg[key] = p
			_changed()
		_dialog.popup_file_dialog())
	row.add_child(b)


func _tab_menu(p: VBoxContainer) -> void:
	_note(p, "The title screen. Every piece is optional.")
	_line(p, "Game title", "title")
	_line(p, "Subtitle", "subtitle")
	_path(p, "Game scene (New game starts it)", "play_scene", PackedStringArray(["*.tscn, *.scn ; Scene"]))
	_color(p, "Background colour", "bg_color")
	_path(p, "Background picture", "bg_image", PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image"]))
	_path(p, "Menu music", "music", PackedStringArray(["*.ogg, *.wav, *.mp3 ; Audio"]))
	_check(p, "Continue button (shown when a save exists)", "btn_continue")
	_check(p, "Load game button", "btn_load")
	_check(p, "Settings button", "btn_settings")
	_check(p, "Credits button", "btn_credits")
	_check(p, "Quit button (hidden on the web)", "btn_quit")
	var row := _row(p, "Credits text")
	var te := TextEdit.new()
	te.text = String(_cfg.get("credits", ""))
	te.custom_minimum_size = Vector2(0, 110)
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	te.text_changed.connect(func():
		_cfg["credits"] = te.text
		_changed())
	row.add_child(te)
	_note(p, "Button words come from your translations when you have them. The keys are MENU_NEW_GAME, MENU_CONTINUE, MENU_LOAD, MENU_SETTINGS, MENU_CREDITS, MENU_QUIT, MENU_BACK, MENU_RESUME, MENU_SAVE, MENU_MAIN_MENU, SET_AUDIO, SET_DISPLAY, SET_FULLSCREEN, SET_VSYNC, SET_LANGUAGE, SET_CONTROLS. Without a translation you get the English words.")


func _tab_settings(p: VBoxContainer) -> void:
	_note(p, "What the Settings screen (and the pause menu's Settings button) offers. Pick a part on the tabs: tick a box to include that setting, untick it to leave it out. Settings marked (auto) are applied by the engine for you. The others are saved and handed to your game: GameSettings.get_value(\"id\").")
	var sub := TabContainer.new()
	sub.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sub.custom_minimum_size = Vector2(0, 320)
	p.add_child(sub)
	for g in Catalog.GROUPS:
		var page := _page(sub, String(g[1]))
		var gid := String(g[0])
		if gid == "audio":
			_check(page, "Volume sliders", "set_audio", true)
			_list(page, "Audio buses", "buses", "One volume slider per bus. Missing buses (like Music, SFX) are created when the game starts.")
		elif gid == "controls":
			_check(page, "Key rebinding", "set_controls", true)
			_list(page, "Rebindable actions", "actions", "Names from Project Settings > Input Map. Each gets a button the player can click to set a new key.")
		elif gid == "interface":
			_list(page, "Languages", "languages", "code:Name, for example en:English, fr:Francais. Leave empty to list every language your translations provide.")
		_group_buttons(page, g[2])
		for it in g[2]:
			var tip := "Applied automatically by the engine." if bool(it[6]) else "Saved for your game: GameSettings.get_value(\"%s\")" % String(it[0])
			var cb := CheckBox.new()
			cb.text = String(it[1]) + (" (auto)" if bool(it[6]) else "")
			cb.tooltip_text = tip
			cb.set_meta("setting_id", String(it[0]))
			var key := "set_" + String(it[0])
			cb.button_pressed = bool(_cfg.get(key, it[5]))
			cb.toggled.connect(func(on: bool):
				_cfg[key] = on
				_changed())
			page.add_child(cb)
	var more := _page(sub, "Buttons")
	_check(more, "Reset to defaults button", "set_reset", true)


func _group_buttons(page: VBoxContainer, items: Array) -> void:
	var row := HBoxContainer.new()
	page.add_child(row)
	for mode in [["Tick all", true], ["Untick all", false]]:
		var b := Button.new()
		b.text = String(mode[0])
		var on: bool = bool(mode[1])
		b.pressed.connect(func():
			for it in items:
				_cfg["set_" + String(it[0])] = on
			for c in page.get_children():
				if c is CheckBox and c.has_meta("setting_id"):
					(c as CheckBox).set_pressed_no_signal(on)
			_changed())
		row.add_child(b)


func _tab_saves(p: VBoxContainer) -> void:
	_note(p, "The SaveSystem autoload: slots, autosave, and a simple way to save your game's state.")
	_spin(p, "Save slots", "save_slots", 1, 30)
	_check(p, "Autosave every 2 minutes (slot 0)", "autosave")
	_note(p, "In your game:\n  func save_data() -> Dictionary:  return {\"hp\": hp, \"pos\": SaveSystem.encode(position)}\n  func load_data(d: Dictionary) -> void:  hp = d[\"hp\"]; position = SaveSystem.decode(d[\"pos\"])\nAdd those two methods to any node in the group \"persist\". Then SaveSystem.save_slot(1) and SaveSystem.load_slot(1). Values that have no node can live in SaveSystem.data. Loading changes to the scene you saved in and restores every persist node.")


## A list of records edited as rows (add / remove). `fields`: [key, label, kind, width, extra]; kind is "line",
## "check", "spin" (extra = [min, max]) or "option" (extra = the choices). `options_fn` may give the choices lazily.
func _records(parent: Control, key: String, fields: Array, add_text: String, blank: Dictionary, on_structure := Callable()) -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 6)
	parent.add_child(holder)
	var rebuild := func() -> void: pass
	rebuild = func() -> void:
		for c in holder.get_children():
			c.queue_free()
		var arr: Array = _cfg.get(key, [])
		for i in arr.size():
			var rec: Dictionary = arr[i]
			var panel := PanelContainer.new()
			holder.add_child(panel)
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 8)
			flow.add_theme_constant_override("v_separation", 4)
			panel.add_child(flow)
			for f in fields:
				var fk := String(f[0])
				var wrap := HBoxContainer.new()
				var lab := Label.new()
				lab.text = String(f[1])
				lab.modulate = Color(1, 1, 1, 0.7)
				wrap.add_child(lab)
				match String(f[2]):
					"check":
						var cb := CheckBox.new()
						cb.button_pressed = bool(rec.get(fk, false))
						cb.toggled.connect(func(on: bool) -> void:
							rec[fk] = on
							_changed())
						wrap.add_child(cb)
					"spin":
						var sp := SpinBox.new()
						sp.min_value = float((f[4] as Array)[0])
						sp.max_value = float((f[4] as Array)[1])
						sp.value = float(rec.get(fk, sp.min_value))
						sp.value_changed.connect(func(v: float) -> void:
							rec[fk] = int(v)
							_changed())
						wrap.add_child(sp)
					"option":
						var ob := OptionButton.new()
						var choices: Array = (f[4] as Callable).call() if f[4] is Callable else f[4]
						var cur := String(rec.get(fk, choices[0] if not choices.is_empty() else ""))
						for ci in choices.size():
							ob.add_item(String(choices[ci]))
							if String(choices[ci]) == cur:
								ob.select(ci)
						if not choices.has(cur):
							rec[fk] = String(choices[0]) if not choices.is_empty() else ""
						ob.item_selected.connect(func(idx: int) -> void:
							rec[fk] = String(choices[idx])
							_changed())
						wrap.add_child(ob)
					_:
						var le := LineEdit.new()
						le.text = String(rec.get(fk, ""))
						le.custom_minimum_size = Vector2(float(f[3]), 0)
						le.tooltip_text = String(f[4]) if f.size() > 4 and f[4] is String else ""
						le.text_changed.connect(func(t: String) -> void:
							rec[fk] = t
							_changed())
						if on_structure.is_valid() and fk == "name":
							le.text_submitted.connect(func(_t: String) -> void: on_structure.call())
							le.focus_exited.connect(func() -> void: on_structure.call())
						wrap.add_child(le)
				flow.add_child(wrap)
			var rm := Button.new()
			rm.text = "Remove"
			var idx2 := i
			rm.pressed.connect(func() -> void:
				(_cfg[key] as Array).remove_at(idx2)
				_changed()
				if on_structure.is_valid():
					on_structure.call()
				else:
					holder.get_meta("rebuild").call())
			flow.add_child(rm)
	holder.set_meta("rebuild", rebuild)
	rebuild.call()
	var add := Button.new()
	add.text = add_text
	add.pressed.connect(func() -> void:
		(_cfg[key] as Array).append(blank.duplicate(true))
		_changed()
		if on_structure.is_valid():
			on_structure.call()
		else:
			rebuild.call())
	parent.add_child(add)


func _tab_inventory(p: VBoxContainer) -> void:
	_note(p, "A grid inventory the player opens in game, with items you list here. Build writes it as the autoload Inventory (res://uicraft/inventory.gd).")
	_spin(p, "Slots", "inv_slots", 1, 200)
	_spin(p, "Slots per row", "inv_columns", 1, 20)
	_check(p, "Pause the game while it is open", "inv_pause")
	_line(p, "Key (Input Map action)", "inv_action", "The name of an action from Project Settings > Input Map. If it does not exist, the I key is used.")
	_check(p, "Inventory button in the pause menu", "inv_in_pause")
	_check(p, "Inventory button on screen while playing", "inv_hud_button")
	var row := _row(p, "Button corner")
	var ob := OptionButton.new()
	var corners := ["top_left", "top_right", "bottom_left", "bottom_right"]
	for i in corners.size():
		ob.add_item(String(corners[i]).replace("_", " "))
		if String(corners[i]) == String(_cfg.get("inv_corner", "top_right")):
			ob.select(i)
	ob.item_selected.connect(func(i: int) -> void:
		_cfg["inv_corner"] = corners[i]
		_changed())
	row.add_child(ob)
	_note(p, "Items. The id is what your code uses: Inventory.add_item(\"potion\", 3). The picture is optional (a short name is shown without one). Usable items get a Use button; connect Inventory.item_used to react.")
	_records(p, "inv_items", [["id", "id", "line", 90], ["name", "Name", "line", 130], ["icon", "Picture", "line", 190, "res:// path to an image"], ["stack", "Stack", "spin", 0, [1, 999]], ["usable", "Usable", "check", 0], ["desc", "Description", "line", 260]], "Add item", {"id": "item", "name": "New item", "icon": "", "stack": 10, "usable": false, "desc": ""})


const BUTTON_PLACES := ["Main menu", "Pause menu", "In game"]
const BUTTON_ACTIONS := ["screen", "scene", "inventory", "settings", "url", "call", "resume", "quit"]


func _places() -> Array:
	var out: Array = BUTTON_PLACES.duplicate()
	for sc in _cfg.get("custom_screens", []):
		if String((sc as Dictionary).get("name", "")) != "":
			out.append("screen:" + String((sc as Dictionary)["name"]))
	return out


var _rebuilding := false


func _tab_custom(p: VBoxContainer) -> void:
	if _rebuilding:
		return
	_rebuilding = true
	for c in p.get_children():
		p.remove_child(c)
		c.queue_free()
	_note(p, "Build your own buttons and screens. A button goes on the main menu, the pause menu, the game screen (a corner) or on one of your own screens, and does one thing: open a screen or a scene, the inventory, settings, a web page, call a method of one of your autoloads, resume, or quit. Build writes it all into res://uicraft/custom_ui.gd.")
	_note(p, "1. Screens: panels with a title, text and a picture. Put buttons on them by choosing \"screen:<name>\" as the place.")
	_records(p, "custom_screens", [["name", "Name", "line", 110, "short id, e.g. shop"], ["title", "Title", "line", 150], ["text", "Text", "line", 260], ["image", "Picture", "line", 190, "res:// path to an image"]], "Add screen", {"name": "screen1", "title": "My screen", "text": "", "image": ""}, func() -> void: _tab_custom(_custom_page))
	_note(p, "2. Buttons.")
	var places: Callable = func() -> Array: return _places()
	_records(p, "custom_buttons", [["label", "Label", "line", 130], ["place", "Place", "option", 0, places], ["action", "Does", "option", 0, BUTTON_ACTIONS], ["arg", "Argument", "line", 190, "scene path, screen name, web address, or Autoload.method"], ["icon", "Picture", "line", 150, "res:// path to an image (optional)"], ["color", "Colour", "line", 70, "hex like 4da3ff (optional)"], ["corner", "Corner", "option", 0, ["top_left", "top_right", "bottom_left", "bottom_right"]]], "Add button", {"label": "My button", "place": "Main menu", "action": "screen", "arg": "", "icon": "", "color": "", "corner": "top_left"}, func() -> void: _tab_custom(_custom_page))
	_rebuilding = false


func _tab_theme(p: VBoxContainer) -> void:
	_note(p, "A Theme resource (res://uicraft/ui_theme.tres) that the menus use. Assign it to your own Control nodes (Theme in the Inspector) to make the whole game match.")
	_color(p, "Background", "t_bg")
	_color(p, "Panels and buttons", "t_panel")
	_color(p, "Accent", "t_accent")
	_color(p, "Text", "t_text")
	_spin(p, "Font size", "t_font", 10, 48)
	_spin(p, "Corner roundness", "t_radius", 0, 32)
	var panel := PanelContainer.new()
	p.add_child(panel)
	_preview = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var l := Label.new()
	l.text = "Preview"
	box.add_child(l)
	var b := Button.new()
	b.text = "A button"
	box.add_child(b)
	var cb := CheckBox.new()
	cb.text = "A check box"
	box.add_child(cb)
	var sl := HSlider.new()
	sl.value = 60
	box.add_child(sl)
	var le := LineEdit.new()
	le.text = "A text field"
	box.add_child(le)
	_preview.theme = _make_theme()


func _tab_build(p: VBoxContainer) -> void:
	_note(p, "Build writes your settings, the scripts and the theme into res://uicraft/ and installs the autoloads GameSettings, SaveSystem, Inventory, PauseMenu and GameHUD. Pressing Build again regenerates the scripts (your edits to them are replaced; the settings file stays).")
	_set_main = CheckBox.new()
	_set_main.text = "Make the main menu the project's main scene"
	_set_main.button_pressed = true
	p.add_child(_set_main)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	row.add_child(_btn("Build", _build))
	row.add_child(_btn("Preview main menu", _preview_menu))
	row.add_child(_btn("Show in FileSystem", func():
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)):
			EditorInterface.get_file_system_dock().navigate_to_path(OUT)))
	row.add_child(_btn("Remove autoloads", _remove_autoloads))
	_note(p, "Esc opens the pause menu while a game started from the main menu is running. To use the pause menu in a scene you run directly, set PauseMenu.enabled = true from a script.")


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


# --- theme ------------------------------------------------------------------------------------------

func _box(col: Color, radius: int, border: Color = Color(0, 0, 0, 0), border_w := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	var bg := Color.html(String(_cfg["t_bg"]))
	var panel := Color.html(String(_cfg["t_panel"]))
	var accent := Color.html(String(_cfg["t_accent"]))
	var text := Color.html(String(_cfg["t_text"]))
	var r := int(_cfg["t_radius"])
	t.default_font_size = int(_cfg["t_font"])
	t.set_stylebox("panel", "PanelContainer", _box(panel.darkened(0.1), r, panel.lightened(0.15), 1))
	t.set_stylebox("panel", "Panel", _box(panel, r))
	t.set_stylebox("normal", "Button", _box(panel, r))
	t.set_stylebox("hover", "Button", _box(panel.lightened(0.12), r, accent, 1))
	t.set_stylebox("pressed", "Button", _box(accent.darkened(0.3), r))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), r, accent, 2))
	t.set_stylebox("disabled", "Button", _box(panel.darkened(0.3), r))
	t.set_stylebox("normal", "LineEdit", _box(bg.darkened(0.2), r, panel.lightened(0.15), 1))
	t.set_stylebox("focus", "LineEdit", _box(bg.darkened(0.2), r, accent, 2))
	t.set_stylebox("slider", "HSlider", _box(panel.darkened(0.2), 4))
	t.set_stylebox("grabber_area", "HSlider", _box(accent, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(accent.lightened(0.2), 4))
	for cls in ["Button", "Label", "CheckBox", "LineEdit", "OptionButton"]:
		t.set_color("font_color", cls, text)
	t.set_color("font_hover_color", "Button", accent.lightened(0.3))
	t.set_color("font_disabled_color", "Button", text.darkened(0.5))
	return t


# --- build ------------------------------------------------------------------------------------------

func _build() -> void:
	if not _write_config():
		return
	for name_ in RUNTIME:
		var src := FileAccess.open(SRC % name_, FileAccess.READ)
		if src == null:
			_say("Missing %s. Reinstall the addon." % (SRC % name_))
			return
		var text := src.get_as_text()
		src.close()
		var dst := FileAccess.open("%s/%s.gd" % [OUT, name_], FileAccess.WRITE)
		if dst == null:
			_say("Could not write %s/%s.gd" % [OUT, name_])
			return
		dst.store_string(text)
		dst.close()
	var tscn := "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"%s/main_menu.gd\" id=\"1\"]\n\n[node name=\"MainMenu\" type=\"Control\"]\nlayout_mode = 3\nanchors_preset = 15\nanchor_right = 1.0\nanchor_bottom = 1.0\nscript = ExtResource(\"1\")\n" % OUT
	var sf := FileAccess.open(OUT + "/main_menu.tscn", FileAccess.WRITE)
	if sf == null:
		_say("Could not write main_menu.tscn")
		return
	sf.store_string(tscn)
	sf.close()
	var err := ResourceSaver.save(_make_theme(), OUT + "/ui_theme.tres")
	if err != OK:
		_say("Could not save the theme (error %d)." % err)
		return
	for pair in AUTOLOADS:
		ProjectSettings.set_setting("autoload/" + String(pair[0]), "*%s/%s.gd" % [OUT, pair[1]])
	if _set_main.button_pressed:
		ProjectSettings.set_setting("application/run/main_scene", OUT + "/main_menu.tscn")
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	var warn := ""
	if String(_cfg.get("play_scene", "")) == "":
		warn = " New game does nothing until you pick a game scene in Main menu, then Build again."
	_say("Built. Press Preview main menu to try it. If the autoloads do not show up in Project Settings, restart Godot once." + warn)


func _preview_menu() -> void:
	if not FileAccess.file_exists(OUT + "/main_menu.tscn"):
		_say("Press Build first.")
		return
	EditorInterface.play_custom_scene(OUT + "/main_menu.tscn")


func _remove_autoloads() -> void:
	for pair in AUTOLOADS:
		if ProjectSettings.has_setting("autoload/" + String(pair[0])):
			ProjectSettings.set_setting("autoload/" + String(pair[0]), null)
	ProjectSettings.save()
	_say("Autoloads removed. The files in res://uicraft/ are kept.")
