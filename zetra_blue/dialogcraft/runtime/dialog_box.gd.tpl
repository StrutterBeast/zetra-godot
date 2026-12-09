extends CanvasLayer
## Dialogue box (written by DialogCraft): typewriter text, name tag, portrait, choices, a history log,
## glossary pop-up on hover, a quest tracker and a quest log. It is added by the DialogCraft autoload.
## The player advances with ui_accept (Enter/Space) or a click. Keys for the history log and the quest log
## are set in DialogCraft > UI Style (H and J by default); Escape closes them.

var _dc: Node
var _root: Control
var _panel: PanelContainer
var _who: Label
var _text: RichTextLabel
var _portrait: TextureRect
var _choices: VBoxContainer
var _history: PanelContainer
var _history_text: RichTextLabel
var _log: PanelContainer
var _log_text: RichTextLabel
var _gloss: PanelContainer
var _gloss_title: Label
var _gloss_text: Label
var _tracker: RichTextLabel
var _typing := false
var _progress := 0.0
var _waiting_choice := false
var _in_timeline := false


func _ready() -> void:
	layer = 50
	_dc = get_node_or_null("/root/DialogCraft")
	if _dc != null and get_parent() != _dc and _dc.has_node("DialogBox"):
		queue_free()   # older games add the box by hand: the autoload already has one
		return
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_root.add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_panel.add_child(row)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(150, 150)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.visible = false
	row.add_child(_portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	_who = Label.new()
	col.add_child(_who)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.meta_underlined = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_text.meta_hover_started.connect(_on_term_hover)
	_text.meta_hover_ended.connect(_on_term_leave)
	col.add_child(_text)

	_choices = VBoxContainer.new()
	_choices.set_anchors_preset(Control.PRESET_CENTER)
	_choices.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_choices.grow_vertical = Control.GROW_DIRECTION_BOTH
	_choices.custom_minimum_size = Vector2(420, 0)
	_root.add_child(_choices)

	_history = _overlay("History")
	_history_text = _history.get_meta("body")
	_log = _overlay("Quests")
	_log_text = _log.get_meta("body")

	_gloss = PanelContainer.new()
	_gloss.visible = false
	_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gv := VBoxContainer.new()
	_gloss.add_child(gv)
	_gloss_title = Label.new()
	gv.add_child(_gloss_title)
	_gloss_text = Label.new()
	_gloss_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gloss_text.custom_minimum_size = Vector2(320, 0)
	gv.add_child(_gloss_text)
	_root.add_child(_gloss)

	_tracker = RichTextLabel.new()
	_tracker.bbcode_enabled = true
	_tracker.fit_content = true
	_tracker.scroll_active = false
	_tracker.custom_minimum_size = Vector2(300, 0)
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_tracker.offset_left = -320
	_tracker.offset_right = -20
	_tracker.offset_top = 20
	_root.add_child(_tracker)

	_panel.visible = false
	_choices.visible = false
	if _dc == null:
		return
	_dc.connect("started", _on_started)
	_dc.connect("finished", _on_finished)
	_dc.connect("line_shown", _on_line)
	_dc.connect("choice_shown", _on_choices)
	_dc.connect("style_changed", func(_n): _apply_style())
	for s in ["quest_started", "quest_updated", "quest_ready", "quest_completed"]:
		_dc.connect(s, func(_a = null, _b = null): _refresh_tracker())
	_apply_style()
	_refresh_tracker()


func _overlay(title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.visible = false
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 80
	p.offset_right = -80
	p.offset_top = 60
	p.offset_bottom = -60
	var v := VBoxContainer.new()
	p.add_child(v)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 28)
	v.add_child(l)
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	p.set_meta("body", body)
	_root.add_child(p)
	return p


func _style(key: String, fallback):
	return (_dc.get("style") as Dictionary).get(key, fallback)


func _color(key: String, fallback: String) -> Color:
	return Color.from_string(String(_style(key, fallback)), Color.from_string(fallback, Color.WHITE))


func _apply_style() -> void:
	var fs := int(_style("font_size", 22))
	var text_color := _color("text_color", "#f2f4f8")
	var accent := _color("accent_color", "#8fd3ff")
	for p in [_panel, _history, _log, _gloss]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = _color("panel_color", "#141824e6")
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(16)
		sb.border_color = Color(accent, 0.6)
		sb.set_border_width_all(1)
		(p as PanelContainer).add_theme_stylebox_override("panel", sb)
	var h := int(_style("box_height", 190))
	if String(_style("box_position", "bottom")) == "top":
		_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_panel.offset_top = 30
		_panel.offset_bottom = 30 + h
	else:
		_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_panel.offset_top = -h - 30
		_panel.offset_bottom = -30
	_panel.offset_left = 40
	_panel.offset_right = -40
	_text.add_theme_font_size_override("normal_font_size", fs)
	_text.add_theme_color_override("default_color", text_color)
	_who.add_theme_font_size_override("font_size", fs + 2)
	_gloss_title.add_theme_color_override("font_color", accent)
	_tracker.add_theme_font_size_override("normal_font_size", maxi(fs - 6, 12))
	_tracker.add_theme_color_override("default_color", text_color)
	for r in [_history_text, _log_text]:
		(r as RichTextLabel).add_theme_font_size_override("normal_font_size", fs)
		(r as RichTextLabel).add_theme_color_override("default_color", text_color)


# --- dialogue ----------------------------------------------------------------------------------------

func _on_started(_id: String) -> void:
	_in_timeline = true
	_panel.visible = false


func _on_finished(_id: String) -> void:
	_in_timeline = false
	_panel.visible = false
	_choices.visible = false
	_gloss.visible = false


func _on_line(character_id: String, text: String) -> void:
	var c: Dictionary = _dc.call("character", character_id)
	_panel.visible = true
	_who.text = String(c.get("name", character_id)) if character_id != "" else ""
	_who.visible = character_id != ""
	_who.add_theme_color_override("font_color", Color.from_string(String(c.get("color", "#ffffff")), Color.WHITE))
	var path := String(c.get("portrait", ""))
	_portrait.visible = bool(_style("show_portrait", true)) and path != "" and ResourceLoader.exists(path)
	if _portrait.visible:
		_portrait.texture = load(path) as Texture2D
	_text.text = _dc.call("link_terms", text, "#" + _color("accent_color", "#8fd3ff").to_html(false))
	var cps := float(_style("chars_per_second", 45))
	_text.visible_characters = 0 if cps > 0.0 else -1
	_progress = 0.0
	_typing = cps > 0.0


func _on_choices(options: Array) -> void:
	_waiting_choice = true
	_choices.visible = true
	for c in _choices.get_children():
		c.queue_free()
	for i in options.size():
		var b := Button.new()
		b.text = String(options[i])
		b.pressed.connect(_pick.bind(i))
		_choices.add_child(b)
	if _choices.get_child_count() > 0:
		(_choices.get_child(0) as Button).grab_focus.call_deferred()


func _pick(index: int) -> void:
	_waiting_choice = false
	_choices.visible = false
	for c in _choices.get_children():
		c.queue_free()
	_dc.call("choose", index)


func _process(delta: float) -> void:
	if not _typing:
		return
	_progress += delta * float(_style("chars_per_second", 45))
	_text.visible_characters = int(_progress)
	if _text.visible_characters >= _text.get_total_character_count():
		_typing = false
		_text.visible_characters = -1


# --- glossary, history, quests -------------------------------------------------------------------------

func _on_term_hover(meta) -> void:
	var glossary: Array = _dc.get("glossary")
	var i := int(str(meta))
	if i < 0 or i >= glossary.size():
		return
	var entry: Dictionary = glossary[i]
	_gloss_title.text = String(entry.get("title", ""))
	_gloss_text.text = String(entry.get("text", ""))
	_gloss.visible = true
	_gloss.reset_size()
	var m := _root.get_local_mouse_position()
	_gloss.position = Vector2(clampf(m.x + 16, 0.0, _root.size.x - 360.0), clampf(m.y - _gloss.size.y - 16, 0.0, _root.size.y))


func _on_term_leave(_meta) -> void:
	_gloss.visible = false


func _toggle_history() -> void:
	_log.visible = false
	_history.visible = not _history.visible
	if not _history.visible:
		return
	var out := ""
	for h in (_dc.get("history") as Array):
		var who := String(h.get("who", ""))
		var who_name := String((_dc.call("character", who) as Dictionary).get("name", who)) if who != "" else ""
		out += ("[color=#%s]%s[/color]  " % [_color("accent_color", "#8fd3ff").to_html(false), who_name] if who_name != "" else "") + String(h.get("text", "")) + "\n\n"
	_history_text.text = out
	_history_text.scroll_to_line(_history_text.get_line_count())


func _toggle_quest_log() -> void:
	_history.visible = false
	_log.visible = not _log.visible
	if not _log.visible:
		return
	var out := ""
	var groups := {"active": "In progress", "ready": "Ready to hand in", "completed": "Done"}
	for state in groups:
		var part := ""
		for id in (_dc.get("quest_state") as Dictionary):
			if String(_dc.get("quest_state")[id]) != state:
				continue
			var q: Dictionary = _dc.get("quests")[id]
			part += "[b]%s[/b]\n%s\n" % [q.get("title", id), q.get("desc", "")]
			for line in (_dc.call("quest_lines", id) as PackedStringArray):
				part += "  - %s\n" % line
			part += "\n"
		if part != "":
			out += "[color=#%s]%s[/color]\n%s" % [_color("accent_color", "#8fd3ff").to_html(false), groups[state], part]
	_log_text.text = out if out != "" else "No quests yet."


func _refresh_tracker() -> void:
	var out := ""
	for id in (_dc.get("quest_state") as Dictionary):
		var s := String(_dc.get("quest_state")[id])
		if s == "completed":
			continue
		var q: Dictionary = _dc.get("quests")[id]
		out += "[b]%s[/b]%s\n" % [q.get("title", id), "  (ready)" if s == "ready" else ""]
		for line in (_dc.call("quest_lines", id) as PackedStringArray):
			out += "  %s\n" % line
	_tracker.text = out
	_tracker.visible = out != ""


func _input(event: InputEvent) -> void:
	if _dc == null:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key := (event as InputEventKey).keycode
		if key == OS.find_keycode_from_string(String(_style("history_key", "H"))) and not _waiting_choice:
			_toggle_history()
			get_viewport().set_input_as_handled()
			return
		if key == OS.find_keycode_from_string(String(_style("quest_key", "J"))) and not _waiting_choice:
			_toggle_quest_log()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_ESCAPE and (_history.visible or _log.visible):
			_history.visible = false
			_log.visible = false
			get_viewport().set_input_as_handled()
			return
	if _history.visible or _log.visible or not _in_timeline or _waiting_choice or not _panel.visible:
		return
	var pressed := event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton:
		pressed = pressed or ((event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_typing = false
		_text.visible_characters = -1
	else:
		_dc.call("advance")
