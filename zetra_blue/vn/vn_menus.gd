@tool
class_name VNMenuScreen
extends Control
## Menu screens for the Zetra Blue visual novel player (v2.13.0): title, pause, save, load,
## relationships and settings. Each one builds its interface in code from a small config, so a screen
## can be restyled in the VN Builder (Menu screens) and saved as its own scene.
##
## The VNPlayer opens them (Esc = pause menu, or `title_screen`). To use one on its own, add a
## VNMenuScreen as a child of a VNPlayer (or set `player`), pick `screen`, and optionally fill
## `config_json`. A screen saved from the builder is exactly that: a single VNMenuScreen node.
##
## Config keys (all optional), stored in the story file under "menus": { "<screen>": { ... } }
##   title, subtitle                    heading texts
##   background                         image path (empty = colour)
##   background_color, panel_color, accent_color, text_color      "#rrggbb" or "#rrggbbaa"
##   font_size                          base text size, default 22
##   labels                             { button id: text }   e.g. {"new_game": "Begin"}
##   hide                               [button ids to leave out]
## Button ids: title: new_game continue load settings quit
##             pause: resume save load relationships settings title quit
##             game menu screens (save, load, relationships, settings) also use: save load relationships settings title quit
##             all:   back ("Return")
##
## Layout follows Ren'Py's default GUI: a translucent navigation panel on the left, the page on the right,
## the game title bottom-right on the title screen, 3 x 2 save slots with page tabs, and a Yes / No pop-up.

const _Story := preload("vn_story.gd")
const _Relations := preload("vn_relations.gd")
const _Save := preload("vn_save.gd")

const SCREENS: Array[String] = ["title", "pause", "save", "load", "relationships", "settings"]
const SCREEN_LABELS := {
	"title": "Title screen", "pause": "Pause menu", "save": "Save screen", "load": "Load screen",
	"relationships": "Relationships screen", "settings": "Settings screen",
}
const SETTINGS_PATH := "user://vn_settings.cfg"

signal closed

@export_enum("title", "pause", "save", "load", "relationships", "settings") var screen: String = "pause"
@export_multiline var config_json: String = ""
## The VNPlayer this screen belongs to. Left empty it is looked up among the parents.
var player: Node = null
## Screen to return to on Back (empty = close the menu).
var back_to: String = ""
## True in the builder: nothing is saved or quit, the sample story is shown.
var preview: bool = false
var preview_story: _Story = null

var config: Dictionary = {}
var _status: Label
var _panel: PanelContainer
var _content: VBoxContainer
var _confirm_box: Control
var _nav: VBoxContainer
var _page := "1"
var _confirm_label: Label
var _confirm_action := Callable()
var _accent := Color("#8fd3ff")
var _text_color := Color("#f2f4f8")
var _font := 22


## Makes a screen. `config` overrides the story's menus entry when not empty.
static func create(kind: String, owner_player: Node, back: String = "", override_config: Dictionary = {}) -> Control:
	var m = new()
	m.screen = kind
	m.player = owner_player
	m.back_to = back
	m.config = override_config
	return m


func _ready() -> void:
	if player == null:
		var n := get_parent()
		while n != null and not n.has_method("open_menu"):
			n = n.get_parent()
		player = n
	if config.is_empty() and config_json.strip_edges() != "":
		var parsed = JSON.parse_string(config_json)
		if parsed is Dictionary:
			config = parsed
	if config.is_empty():
		config = _story_config()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_accent = _color("accent_color", "#8fd3ff")
	_text_color = _color("text_color", "#f2f4f8")
	_font = int(config.get("font_size", 22))
	_build()


func _story() -> _Story:
	if preview_story != null:
		return preview_story
	if player != null and player.get("story") != null:
		return player.get("story")
	if player != null:
		var res: Dictionary = _Story.try_load(String(player.get("story_path")))
		if res["story"] != null:
			preview_story = res["story"]
			return preview_story
	return null


func _story_config() -> Dictionary:
	var s := _story()
	if s != null and s.menus.get(screen) is Dictionary:
		return s.menus[screen]
	return {}


func _color(key: String, fallback: String) -> Color:
	return Color.from_string(String(config.get(key, fallback)), Color.from_string(fallback, Color.WHITE))


func _label_for(id: String, fallback: String) -> String:
	var labels = config.get("labels", {})
	if labels is Dictionary and (labels as Dictionary).has(id):
		return String((labels as Dictionary)[id])
	return fallback


func _hidden(id: String) -> bool:
	var h = config.get("hide", [])
	return h is Array and (h as Array).has(id)


# --- Frame -----------------------------------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = _color("background_color", "#0b0d14e6" if screen != "title" else "#10131c")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_path := String(config.get("background", ""))
	if bg_path != "" and ResourceLoader.exists(bg_path):
		var pic := TextureRect.new()
		pic.texture = load(bg_path) as Texture2D
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var is_game_menu := screen != "title" and screen != "pause"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Left: translucent navigation panel (Ren'Py's navigation / main menu list)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = _color("panel_color", "#141824e6")
	sb.content_margin_left = 48
	sb.content_margin_right = 28
	sb.content_margin_top = 40
	sb.content_margin_bottom = 40
	sb.border_color = Color(_accent, 0.55)
	sb.border_width_right = 2
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(400 if screen == "title" else 300, 0)
	row.add_child(_panel)
	_nav = VBoxContainer.new()
	_nav.add_theme_constant_override("separation", 6)
	_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_nav)

	# Right: page title and content (title screen: the game title sits bottom-right)
	var right := MarginContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_theme_constant_override("margin_left", 56)
	right.add_theme_constant_override("margin_right", 56)
	right.add_theme_constant_override("margin_top", 40)
	right.add_theme_constant_override("margin_bottom", 40)
	row.add_child(right)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 14)
	right.add_child(col)

	var head := Label.new()
	head.text = String(config.get("title", _default_title()))
	head.add_theme_color_override("font_color", _accent)
	var sub_text := String(config.get("subtitle", ""))
	var sub := Label.new()
	sub.text = sub_text
	sub.add_theme_color_override("font_color", _text_color)
	sub.modulate.a = 0.75
	if screen == "title":
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(spacer)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_theme_font_size_override("font_size", int(_font * 2.3))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_content = _nav
	else:
		head.add_theme_font_size_override("font_size", int(_font * 1.9))
		if is_game_menu:
			_content = VBoxContainer.new()
			_content.add_theme_constant_override("separation", 10)
			_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		else:
			_content = _nav
	col.add_child(head)
	if sub_text != "":
		col.add_child(sub)
	if is_game_menu:
		col.add_child(_content)
	elif screen == "pause":
		var fill := Control.new()
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(fill)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if screen == "title" else HORIZONTAL_ALIGNMENT_LEFT
	_status.add_theme_color_override("font_color", _text_color)
	col.add_child(_status)

	match screen:
		"title":
			_build_title()
		"pause":
			_build_pause()
		"save", "load":
			_build_nav()
			_build_slots(screen == "save")
		"relationships":
			_build_nav()
			_build_relationships()
		"settings":
			_build_nav()
			_build_settings()
		_:
			_status.text = "Unknown screen '%s'." % screen

	# Yes / No pop-up: dims the screen, centred panel (Ren'Py's confirm screen)
	_confirm_box = Control.new()
	_confirm_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_box.hide()
	add_child(_confirm_box)
	_confirm_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_box.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mid := CenterContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_box.add_child(mid)
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = _color("panel_color", "#141824f2")
	bsb.set_content_margin_all(32)
	bsb.border_color = _accent
	bsb.set_border_width_all(1)
	box.add_theme_stylebox_override("panel", bsb)
	box.custom_minimum_size = Vector2(420, 0)
	mid.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	box.add_child(vb)
	_confirm_label = Label.new()
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.add_theme_font_size_override("font_size", int(_font * 1.2))
	_confirm_label.add_theme_color_override("font_color", _text_color)
	vb.add_child(_confirm_label)
	var yn := HBoxContainer.new()
	yn.alignment = BoxContainer.ALIGNMENT_CENTER
	yn.add_theme_constant_override("separation", 40)
	yn.add_child(_text_button("Yes", _on_confirm_yes))
	yn.add_child(_text_button("No", _on_confirm_no))
	vb.add_child(yn)


func _default_title() -> String:
	match screen:
		"title":
			var s := _story()
			return s.title if s != null else "Visual Novel"
		"pause":
			return "Paused"
		"save":
			return "Save"
		"load":
			return "Load"
		"relationships":
			return "Relationships"
		"settings":
			return "Settings"
	return ""


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", _font)
	b.add_theme_color_override("font_color", _text_color)
	b.custom_minimum_size = Vector2(0, int(_font * 2.0))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(8)
		st.set_content_margin_all(8)
		var base := _accent
		match state:
			"normal":
				st.bg_color = Color(base, 0.14)
			"hover":
				st.bg_color = Color(base, 0.34)
			"pressed":
				st.bg_color = Color(base, 0.5)
			"disabled":
				st.bg_color = Color(1, 1, 1, 0.05)
		b.add_theme_stylebox_override(state, st)
	b.pressed.connect(callback)
	return b


## Plain text button in the Ren'Py style: no box, accent colour on hover, accent when it is the current page.
func _text_button(text: String, callback: Callable, selected: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", int(_font * 1.25))
	var base := _accent if selected else _text_color
	b.add_theme_color_override("font_color", base)
	b.add_theme_color_override("font_focus_color", base)
	b.add_theme_color_override("font_hover_color", _accent)
	b.add_theme_color_override("font_pressed_color", _accent)
	b.add_theme_color_override("font_hover_pressed_color", _accent)
	b.add_theme_color_override("font_disabled_color", Color(_text_color, 0.35))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(callback)
	return b


## Adds a main-column button unless the config hides it.
func _add_button(id: String, fallback: String, callback: Callable, disabled: bool = false) -> Button:
	if _hidden(id):
		return null
	var b := _text_button(_label_for(id, fallback), callback, id == screen)
	b.disabled = disabled
	_content.add_child(b)
	return b


func _say(text: String) -> void:
	_status.text = text


# --- Navigation ------------------------------------------------------------------------------

func _open(kind: String) -> void:
	if preview:
		_say("Preview: this would open the %s screen." % kind)
		return
	if player != null:
		player.call("open_menu", kind, screen if screen != "title" or kind != "title" else "")


## Opens another game-menu screen from the navigation list. Return still leaves the whole menu.
func _open_nav(kind: String) -> void:
	if kind == screen:
		return
	if preview:
		_say("Preview: this would open the %s screen." % kind)
		return
	if player == null:
		return
	var next_back := back_to
	if screen == "pause":
		next_back = ""
	elif screen == "title":
		next_back = "title"
	player.call("open_menu", kind, next_back)


## Navigation list shown on the left of save, load, relationships and settings (same ids as the pause menu).
func _build_nav() -> void:
	var from_title := back_to == "title"
	for item in [["save", "Save game"], ["load", "Load game"], ["relationships", "Relationships"], ["settings", "Settings"], ["title", "Main menu"], ["quit", "Quit"]]:
		var id := String(item[0])
		if _hidden(id) or (from_title and (id == "save" or id == "relationships" or id == "title")):
			continue
		var cb: Callable
		match id:
			"title":
				cb = _on_title
			"quit":
				cb = _on_quit
			_:
				cb = _open_nav.bind(id)
		_nav.add_child(_text_button(_label_for(id, String(item[1])), cb, id == screen))
	if not _hidden("back"):
		_nav.add_child(_text_button(_label_for("back", "Return"), _back))


func _back() -> void:
	if preview:
		_say("Preview: this would go back.")
		return
	closed.emit()
	if player != null and back_to != "":
		player.call("open_menu", back_to)
	elif player != null:
		player.call("close_menu")
	else:
		queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not preview and screen != "title":
		_back()
		get_viewport().set_input_as_handled()


func _can_act() -> bool:
	if preview:
		_say("Preview only: this button works in the running game.")
		return false
	if player == null:
		_say("This screen is not inside a VNPlayer.")
		return false
	return true


# --- Title and pause ---------------------------------------------------------------------------

func _build_title() -> void:
	_add_button("new_game", "Start", _on_new_game)
	var newest := _newest_slot()
	_add_button("continue", "Continue", _on_continue.bind(newest), newest == "")
	_add_button("load", "Load game", _open.bind("load"))
	_add_button("settings", "Settings", _open.bind("settings"))
	_add_button("quit", "Quit", _on_quit)


func _build_pause() -> void:
	_add_button("resume", "Resume", _back)
	_add_button("save", "Save game", _open_nav.bind("save"))
	_add_button("load", "Load game", _open_nav.bind("load"))
	_add_button("relationships", "Relationships", _open_nav.bind("relationships"))
	_add_button("settings", "Settings", _open_nav.bind("settings"))
	_add_button("title", "Main menu", _on_title)
	_add_button("quit", "Quit", _on_quit)


func _on_new_game() -> void:
	if _can_act():
		player.call("new_game")


func _on_continue(slot: String) -> void:
	if _can_act() and slot != "":
		_do_load(slot)


func _on_title() -> void:
	if _can_act():
		player.call("return_to_title")


func _on_quit() -> void:
	if preview:
		_say("Preview: this would quit the game.")
		return
	get_tree().quit()


func _newest_slot() -> String:
	var best := ""
	var best_time := -1
	if preview:
		return ""
	for entry in _Save.list_slots():
		if bool(entry["exists"]) and not bool(entry["damaged"]) and int(entry["saved_at"]) > best_time:
			best_time = int(entry["saved_at"])
			best = String(entry["slot"])
	return best


# --- Save and load -----------------------------------------------------------------------------

const SLOTS_PER_PAGE := 6


## Pages of save slots: A (autosave), Q (quick save), then 1, 2, ... six slots each.
func _slot_pages() -> Array:
	var pages: Array = []
	var manual: Array = []
	for entry in _Save.list_slots():
		var slot := String(entry["slot"])
		if slot == _Save.AUTO:
			pages.append(["A", [entry]])
		elif slot == _Save.QUICK:
			pages.append(["Q", [entry]])
		else:
			manual.append(entry)
	var n := 1
	for i in range(0, manual.size(), SLOTS_PER_PAGE):
		pages.append([str(n), manual.slice(i, i + SLOTS_PER_PAGE)])
		n += 1
	return pages


func _build_slots(saving: bool) -> void:
	var pages := _slot_pages()
	var found := false
	for pg in pages:
		if String(pg[0]) == _page:
			found = true
	if not found and not pages.is_empty():
		_page = String(pages[0][0])
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 18)
	_content.add_child(tabs)
	var entries: Array = []
	for pg in pages:
		var key := String(pg[0])
		tabs.add_child(_text_button(key, _on_page.bind(key), key == _page))
		if key == _page:
			entries = pg[1]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for entry in entries:
		grid.add_child(_slot_card(entry, saving))


func _on_page(key: String) -> void:
	_page = key
	_rebuild()


func _slot_card(entry: Dictionary, saving: bool) -> Control:
	var slot := String(entry["slot"])
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 170)
	b.add_theme_font_size_override("font_size", int(_font * 0.7))
	b.add_theme_color_override("font_color", _text_color)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.clip_text = true
	for state in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(2)
		st.set_content_margin_all(6)
		st.bg_color = Color(_accent, 0.1 if state == "normal" else (0.3 if state == "hover" else 0.45)) if state != "disabled" else Color(1, 1, 1, 0.04)
		st.border_color = Color(_accent, 0.5)
		st.set_border_width_all(1)
		b.add_theme_stylebox_override(state, st)
	var exists := bool(entry["exists"])
	var damaged := bool(entry["damaged"])
	var text := String(entry["name"])
	if damaged:
		text += "\nDamaged"
	elif exists:
		text += "\n%s\n%s" % [_Save.format_time(int(entry["saved_at"])), String(entry["label"])]
	else:
		text += "\nEmpty slot"
	b.text = text
	if entry["thumb"] is Texture2D:
		b.icon = entry["thumb"]
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 200)
	if saving:
		b.disabled = slot == _Save.AUTO
		b.pressed.connect(_on_save_slot.bind(slot, exists))
	else:
		b.disabled = not exists or damaged
		b.pressed.connect(_do_load.bind(slot))
	box.add_child(b)
	if exists and slot != _Save.AUTO:
		var x := _text_button("Delete", _ask.bind("Delete %s?" % entry["name"], _on_delete_slot.bind(slot)))
		x.add_theme_font_size_override("font_size", int(_font * 0.7))
		x.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(x)
	return box


func _on_save_slot(slot: String, exists: bool) -> void:
	if exists:
		_ask("Overwrite %s?" % _Save.slot_label(slot), _do_save.bind(slot))
	else:
		_do_save(slot)


func _do_save(slot: String) -> void:
	if not _can_act():
		return
	var res: Dictionary = player.call("save_to_slot", slot)
	if bool(res["ok"]):
		_say("Saved to %s." % _Save.slot_label(slot))
		_rebuild()
	else:
		_say("Could not save: %s" % res["error"])


func _do_load(slot: String) -> void:
	if not _can_act():
		return
	var res: Dictionary = await player.call("load_from_slot", slot)
	if not bool(res["ok"]):
		_say("Could not load: %s" % res["error"])
	elif bool(res.get("recovered", false)) and is_instance_valid(player):
		player.call("_toast", "Loaded from the backup copy of that save.")


func _on_delete_slot(slot: String) -> void:
	if preview:
		_say("Preview only.")
		return
	_Save.delete(slot)
	_say("Deleted %s." % _Save.slot_label(slot))
	_rebuild()


func _rebuild() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	match screen:
		"save", "load":
			_build_slots(screen == "save")


func _ask(text: String, action: Callable) -> void:
	_confirm_label.text = text
	_confirm_action = action
	_confirm_box.show()


func _on_confirm_yes() -> void:
	_confirm_box.hide()
	if _confirm_action.is_valid():
		_confirm_action.call()
	_confirm_action = Callable()


func _on_confirm_no() -> void:
	_confirm_box.hide()
	_confirm_action = Callable()


# --- Relationships -----------------------------------------------------------------------------

func _build_relationships() -> void:
	var s := _story()
	var vars: Dictionary = {}
	if player != null and player.get("variables") is Dictionary:
		vars = player.get("variables")
	if s == null:
		_say("No story is loaded.")
		return
	if vars.is_empty() or preview:
		_Relations.init_vars(vars, s.characters)
	var partner := String(vars.get(_Relations.PARTNER_VAR, ""))
	if partner != "" and s.characters.has(partner):
		var p := Label.new()
		p.text = "♥ Partner: %s" % s.display_name(partner)
		p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_theme_color_override("font_color", Color(_Relations.KIND_COLORS["love"]))
		_content.add_child(p)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 340)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)
	var shown := 0
	for id in s.characters.keys():
		var ch: Dictionary = s.characters[id]
		if not _Relations.is_tracked(ch):
			continue
		shown += 1
		list.add_child(_relation_card(String(id), ch, vars))
	if shown == 0:
		var none := Label.new()
		none.text = "No character tracks a relationship yet."
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(none)


func _relation_card(id: String, ch: Dictionary, vars: Dictionary) -> Control:
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	box.add_child(top)
	var name_label := Label.new()
	name_label.text = String(ch.get("name", id))
	name_label.add_theme_font_size_override("font_size", int(_font * 1.1))
	name_label.add_theme_color_override("font_color", Color.from_string(String(ch.get("color", "#ffffff")), Color.WHITE))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var status := Label.new()
	var st := _Relations.get_status(vars, id)
	status.text = ("♥ " if st == "married" or st == "engaged" or st == "dating" else "") + _Relations.status_label(st)
	status.add_theme_color_override("font_color", _accent)
	top.add_child(status)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	for kind in _Relations.KINDS:
		var l := Label.new()
		l.text = _Relations.kind_label(kind)
		l.custom_minimum_size.x = 90
		l.add_theme_font_size_override("font_size", int(_font * 0.8))
		grid.add_child(l)
		var bar := ProgressBar.new()
		bar.min_value = _Relations.MIN_VALUE
		bar.max_value = _Relations.MAX_VALUE
		bar.value = _Relations.get_stat(vars, id, kind)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color.from_string(String(_Relations.KIND_COLORS[kind]), Color.WHITE)
		fill.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		var back := StyleBoxFlat.new()
		back.bg_color = Color(1, 1, 1, 0.1)
		back.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("background", back)
		grid.add_child(bar)
	box.add_child(HSeparator.new())
	return box


# --- Settings ----------------------------------------------------------------------------------

## Reads user://vn_settings.cfg and applies it to a player: text speed and volumes.
static func apply_settings(p: Node) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK or p == null:
		return
	p.set("characters_per_second", float(cfg.get_value("vn", "text_speed", p.get("characters_per_second"))))
	if cfg.has_section_key("vn", "fullscreen") and p is Node and (p as Node).is_inside_tree():
		(p as Node).get_window().mode = Window.MODE_FULLSCREEN if bool(cfg.get_value("vn", "fullscreen", false)) else Window.MODE_WINDOWED
	if p.has_method("set_volumes"):
		p.call("set_volumes", float(cfg.get_value("vn", "music", 1.0)), float(cfg.get_value("vn", "sfx", 1.0)))
	if "auto_delay" in p:
		p.set("auto_delay", float(cfg.get_value("vn", "auto_delay", p.get("auto_delay"))))
	if "skip_unseen" in p:
		p.set("skip_unseen", bool(cfg.get_value("vn", "skip_unseen", false)))


func _build_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	var speed := float(cfg.get_value("vn", "text_speed", 45.0))
	if player != null and player.get("characters_per_second") != null:
		speed = float(cfg.get_value("vn", "text_speed", player.get("characters_per_second")))
	var disp := HBoxContainer.new()
	disp.add_theme_constant_override("separation", 24)
	var dl := Label.new()
	dl.text = "Display"
	dl.add_theme_color_override("font_color", _text_color)
	disp.add_child(dl)
	var full_now := bool(cfg.get_value("vn", "fullscreen", false))
	disp.add_child(_text_button("Window", _on_display.bind(false), not full_now))
	disp.add_child(_text_button("Fullscreen", _on_display.bind(true), full_now))
	_content.add_child(disp)
	_slider("Text speed (0 = instant)", 0.0, 120.0, 5.0, speed, "text_speed")
	_slider("Music volume", 0.0, 1.0, 0.05, float(cfg.get_value("vn", "music", 1.0)), "music")
	_slider("Sound effects volume", 0.0, 1.0, 0.05, float(cfg.get_value("vn", "sfx", 1.0)), "sfx")
	var auto_now := 2.0
	if player != null and player.get("auto_delay") != null:
		auto_now = float(player.get("auto_delay"))
	_slider("Auto-forward time (seconds)", 0.5, 10.0, 0.5, float(cfg.get_value("vn", "auto_delay", auto_now)), "auto_delay")
	var unseen := CheckBox.new()
	unseen.text = "Skip unseen text"
	unseen.button_pressed = bool(cfg.get_value("vn", "skip_unseen", false))
	unseen.add_theme_color_override("font_color", _text_color)
	unseen.toggled.connect(_on_toggle.bind("skip_unseen"))
	_content.add_child(unseen)


func _on_display(full: bool) -> void:
	if preview:
		_say("Preview only.")
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("vn", "fullscreen", full)
	cfg.save(SETTINGS_PATH)
	apply_settings(player)
	_rebuild_settings()


func _rebuild_settings() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_build_settings()


func _slider(text: String, lo: float, hi: float, step: float, value: float, key: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", _text_color)
	_content.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 24)
	s.value_changed.connect(_on_setting.bind(key))
	_content.add_child(s)


func _on_toggle(on: bool, key: String) -> void:
	if preview:
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("vn", key, on)
	cfg.save(SETTINGS_PATH)
	apply_settings(player)


func _on_setting(value: float, key: String) -> void:
	if preview:
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("vn", key, value)
	cfg.save(SETTINGS_PATH)
	apply_settings(player)
