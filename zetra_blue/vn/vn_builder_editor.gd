@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Visual Novel Builder: the "VN Builder" editor inside the Zetra Blue tab.
##
## Left:    scenes and characters.
## Middle:  the events of the selected scene (dialogue, backgrounds, choices ...).
## Right:   inspector for whatever is selected.
## Top:     story file, title, Save / Reload / Check / Player scene / Play.
## The story is stored as JSON (default res://vn/story.json) and played by VNPlayer.

const BASE := "res://addons/zetra_blue/"
const Story := preload("res://addons/zetra_blue/vn/vn_story.gd")
const Relations := preload("res://addons/zetra_blue/vn/vn_relations.gd")
const Extras := preload("res://addons/zetra_blue/vn/vn_builder_extras.gd")
const Timeline := preload("res://addons/zetra_blue/vn/vn_timeline.gd")
const StylesPage := preload("res://addons/zetra_blue/vn/vn_styles_page.gd")
const Picker := preload("res://addons/zetra_blue/studio/zb_picker.gd")
const SETTING_PATH := "zetra_blue/vn/story_path"
const DEFAULT_STORY_PATH := "res://vn/story.json"
const PLAYER_SCENE := "res://vn/vn_player.tscn"

const TYPE_LABELS := {
	"say": "Dialogue / Narration",
	"background": "Background",
	"show": "Show Character",
	"hide": "Hide Character",
	"choice": "Choice",
	"jump": "Jump to Scene",
	"music": "Music",
	"sfx": "Sound Effect",
	"effect": "Screen Effect",
	"wait": "Wait",
	"set": "Set Variable",
	"if": "If (condition)",
	"relationship": "Relationship",
	"return": "Return to Main Menu",
}
const TYPE_COLORS := {
	"say": Color("#e6e6e6"),
	"background": Color("#8fd3ff"),
	"show": Color("#a8e6a1"),
	"hide": Color("#d9b38c"),
	"choice": Color("#ffd479"),
	"jump": Color("#ff9ec4"),
	"music": Color("#c3a6ff"),
	"sfx": Color("#c3a6ff"),
	"effect": Color("#ff9a6b"),
	"wait": Color("#9aa4b2"),
	"set": Color("#7fe0d0"),
	"if": Color("#ffb070"),
	"relationship": Color("#ff8fb5"),
	"return": Color("#ff6b6b"),
}

## The "+ Add event" pop-up: category tabs of [event types, one-line description].
const EVENT_CATEGORIES := [
	["Story", [["say", "A line of dialogue or narration"], ["choice", "Let the player pick an option"], ["jump", "Go to another scene"], ["return", "Back to the main menu (the ending)"]]],
	["Stage", [["background", "Change the backdrop"], ["show", "Bring a character on screen"], ["hide", "Take a character off screen"], ["effect", "Shake, flash, fade ..."], ["wait", "Pause for a moment"]]],
	["Audio", [["music", "Start or stop music"], ["sfx", "Play a sound effect"]]],
	["Logic", [["set", "Change a variable"], ["if", "Branch on a condition"], ["relationship", "Change how a character feels"]]],
]
const IMAGE_FILTERS := ["*.png, *.jpg, *.jpeg, *.webp, *.svg ; Images"]
const AUDIO_FILTERS := ["*.ogg, *.mp3, *.wav ; Audio"]

## The category tabs under the top bar: [id, label, editor icon]. One page per kind of thing you build.
const TABS := [
	["story", "Story", "Script"],
	["characters", "Characters", "CharacterBody2D"],
	["background", "Backgrounds", "Image"],
	["music", "Music", "AudioStreamPlayer"],
	["sfx", "Sound FX", "AudioStreamPlayer2D"],
	["effects", "Effects", "GPUParticles2D"],
	["variables", "Variables", "Variant"],
	["styles", "Customize Styles", "Theme"],
	["menus", "Menus", "Control"],
]
const TAB_ACCENT := Color("43c463")
const LIBRARY_TABS := ["background", "music", "sfx"]
const LIB_TEXT := {
	"background": {"one": "background", "add": "Import backgrounds...", "tip": "Pictures for your scenes. Import them here, then add one to the scene you are editing."},
	"music": {"one": "track", "add": "Import music...", "tip": "Background music. A track keeps playing until another Music event replaces it (or a Music event with no file stops it)."},
	"sfx": {"one": "sound", "add": "Import sounds...", "tip": "Short sounds: doors, steps, chimes. They play once, on top of the music."},
}
const EFFECT_TEXT := {
	"shake": ["Screen shake", "The whole picture shakes, then settles. Good for impacts and shocks."],
	"flash": ["White flash", "A quick white flash that fades away. Good for lightning or a camera."],
	"fade_out": ["Fade to black", "The screen goes dark and stays dark until a Fade from black."],
	"fade_in": ["Fade from black", "The screen starts black and fades up. Use it after a Fade to black."],
}

var _story
var _path: String = DEFAULT_STORY_PATH
var _loaded := false
var _dirty := false
var _on_disk := false
var _load_error := ""
var _file_mtime := 0
var _scene_idx := -1
var _event_idx := -1

# Undo / redo: whole-story snapshots (JSON text). Edits made within 0.7 s of each other count as one step.
const UNDO_LIMIT := 100
const UNDO_MERGE_MSEC := 700
var _undo: Array[String] = []
var _redo: Array[String] = []
var _snapshot := ""
var _last_change_msec := 0
var _undo_button: Button
var _redo_button: Button

var _path_edit: LineEdit
var _title_edit: LineEdit
var _status: Label
var _scene_list: ItemList
var _scene_drop_line: ColorRect   # blue insertion line shown while dragging a scene
var _event_list: ScrollContainer   # the timeline (vn_timeline.gd)
var _insp_timer: Timer
var _char_list: ItemList
var _inspector: VBoxContainer
var _event_picker: ConfirmationDialog
var _log_panel: VBoxContainer
var _log: RichTextLabel
var _file_dialog: EditorFileDialog
var _confirm: ConfirmationDialog
var _confirm_action := Callable()
var _browse_target: LineEdit
var _browse_callback := Callable()
var _extras
var _styles_page   # the Customize Styles tab (vn_styles_page.gd)

# Category tabs (v2.14)
var _tab_buttons: Dictionary = {}
var _tab_group := ButtonGroup.new()
var _pages: Dictionary = {}
var _slots: Dictionary = {}          # tab id -> container that receives the inspector
var _inspector_scroll: ScrollContainer
var _current_tab := "story"
var _lib_lists: Dictionary = {}      # kind -> ItemList
var _lib_detail: Dictionary = {}     # kind -> VBoxContainer
var _lib_dialog: EditorFileDialog
var _lib_kind := ""
var _thumbs: Dictionary = {}
var _audio_preview: AudioStreamPlayer
var _fx_list: ItemList
var _fx_detail: VBoxContainer
var _fx_seconds := 0.5
var _var_list: ItemList
var _var_detail: VBoxContainer
var _menu_list: ItemList


func _get_id() -> String:
	return "vn_builder"


func _get_title() -> String:
	return "VN Builder"


func _get_icon_name() -> String:
	return "Edit"


# --- Studio hooks ----------------------------------------------------------------------------

func _register() -> void:
	_extras = Extras.new(self)
	_styles_page = StylesPage.new(self)
	_path = String(ProjectSettings.get_setting(SETTING_PATH, DEFAULT_STORY_PATH))
	_build_ui()


func _open(_extra = null) -> void:
	if not _loaded:
		_load()
	elif not _dirty and _on_disk and FileAccess.file_exists(_path) and FileAccess.get_modified_time(_path) != _file_mtime:
		_load()  # changed on disk (git, external editor) and we have no unsaved work


func _save_changes() -> void:
	if _loaded and _dirty:
		_save()


# --- UI construction -------------------------------------------------------------------------

func _build_ui() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_make_label("Story file:"))
	_path_edit = LineEdit.new()
	_path_edit.text = _path
	_path_edit.custom_minimum_size.x = 240
	_path_edit.tooltip_text = "Where the story JSON lives. Press Enter to switch files."
	_path_edit.text_submitted.connect(_on_path_submitted)
	bar.add_child(_path_edit)
	bar.add_child(_make_label("Title:"))
	_title_edit = LineEdit.new()
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.text_changed.connect(_on_title_changed)
	bar.add_child(_title_edit)
	bar.add_child(_make_button("Save", _save_pressed, "Write the story file now"))
	bar.add_child(_make_button("Reload", _reload_pressed, "Discard unsaved changes and read the file again"))
	_undo_button = _make_button("Undo", _undo_pressed, "Undo the last change (Ctrl+Z, when no text box has focus)")
	bar.add_child(_undo_button)
	_redo_button = _make_button("Redo", _redo_pressed, "Redo (Ctrl+Y or Ctrl+Shift+Z)")
	bar.add_child(_redo_button)
	bar.add_child(_make_button("Check", _check_pressed, "Look for broken jumps, unknown characters, missing files"))
	bar.add_child(_make_button("Player Scene", _open_player_scene, "Create (if needed) and open res://vn/vn_player.tscn"))
	bar.add_child(_make_button("Build", _make_game_pressed, "Save, then make all the menu screens and the visual novel (it starts on the main menu)"))
	bar.add_child(_make_button("Play", _play_pressed, "Save, then run the story"))

	_build_tabs()

	# Check results + status line
	_log_panel = VBoxContainer.new()
	_log_panel.visible = false
	add_child(_log_panel)
	var log_row := HBoxContainer.new()
	_log_panel.add_child(log_row)
	var log_title := _make_header("Check results")
	log_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_row.add_child(log_title)
	log_row.add_child(_make_button("Close", _log_panel.hide))
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.custom_minimum_size.y = 110
	_log.selection_enabled = true
	_log_panel.add_child(_log)

	_status = Label.new()
	add_child(_status)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_file_dialog.file_selected.connect(_on_file_picked)
	add_child(_file_dialog)

	_lib_dialog = EditorFileDialog.new()
	_lib_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	_lib_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_lib_dialog.files_selected.connect(_on_library_files_picked)
	add_child(_lib_dialog)

	_audio_preview = AudioStreamPlayer.new()
	add_child(_audio_preview)
	_select_tab("story")

	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _make_header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("#8fd3ff"))
	return l


func _make_button(text: String, callback: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(callback)
	return b


# --- Load / save -----------------------------------------------------------------------------

func _load() -> void:
	_load_error = ""
	_on_disk = FileAccess.file_exists(_path)
	_story = null
	if _on_disk:
		var res: Dictionary = Story.try_load(_path)
		_story = res["story"]
		_load_error = String(res["error"])
		_file_mtime = FileAccess.get_modified_time(_path)
	if _story == null:
		_story = Story.default_story()
	_dirty = false
	_loaded = true
	_scene_idx = 0 if not _story.scenes.is_empty() else -1
	_event_idx = -1
	_title_edit.text = _story.title
	_path_edit.text = _path
	_refresh_all()
	_reset_history()
	_update_status()


func _refresh_all() -> void:
	_refresh_scenes()
	_refresh_events()
	_refresh_characters()
	_refresh_tab_labels()
	_refresh_current_tab()


func _save_pressed() -> void:
	_save()


func _reload_pressed() -> void:
	_load()
	_set_status("Reloaded %s" % _path)


## Writes the story. Refuses to overwrite a file that failed to parse.
func _save() -> bool:
	if not _loaded or _story == null:
		return false
	if _load_error != "":
		_set_status("Not saved. %s Fix the file or pick another story path above." % _load_error, true)
		return false
	var err: int = _story.save_file(_path)
	if err != OK:
		_set_status("Could not save %s (error %d)." % [_path, err], true)
		return false
	var first_write := not _on_disk
	_on_disk = true
	_dirty = false
	_file_mtime = FileAccess.get_modified_time(_path)
	if first_write:
		EditorInterface.get_resource_filesystem().scan()
	_update_status("Saved")
	return true


func _mark_dirty() -> void:
	_dirty = true
	_record_change()
	_update_status()
	_refresh_tab_labels()


# --- Undo / redo -----------------------------------------------------------------------------

func _current_snapshot() -> String:
	if _story == null:
		return ""
	return JSON.stringify(_story.to_dict())


func _reset_history() -> void:
	_undo.clear()
	_redo.clear()
	_snapshot = _current_snapshot()
	_last_change_msec = 0
	_update_history_buttons()


## Called after every edit. Keeps the state from before the edit so Undo can return to it.
func _record_change() -> void:
	var now := Time.get_ticks_msec()
	var current := _current_snapshot()
	if current == _snapshot:
		return
	if _undo.is_empty() or now - _last_change_msec > UNDO_MERGE_MSEC:
		_undo.append(_snapshot)
		if _undo.size() > UNDO_LIMIT:
			_undo.pop_front()
	_last_change_msec = now
	_snapshot = current
	_redo.clear()
	_update_history_buttons()


func _update_history_buttons() -> void:
	if _undo_button != null:
		_undo_button.disabled = _undo.is_empty()
	if _redo_button != null:
		_redo_button.disabled = _redo.is_empty()


func _undo_pressed() -> void:
	if _undo.is_empty() or _story == null:
		return
	_redo.append(_current_snapshot())
	_restore(_undo.pop_back())


func _redo_pressed() -> void:
	if _redo.is_empty() or _story == null:
		return
	_undo.append(_current_snapshot())
	_restore(_redo.pop_back())


func _restore(snapshot: String) -> void:
	var data = JSON.parse_string(snapshot)
	if not (data is Dictionary):
		_set_status("Could not restore that step.", true)
		return
	_story = Story.from_dict(data)
	_snapshot = snapshot
	_last_change_msec = 0
	_dirty = true
	_title_edit.text = _story.title
	_scene_idx = clampi(_scene_idx, -1 if _story.scenes.is_empty() else 0, _story.scenes.size() - 1)
	var events := _events()
	_event_idx = _event_idx if _event_idx < events.size() else events.size() - 1
	_refresh_all()
	_update_history_buttons()
	_update_status("Restored")


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or not key.is_command_or_control_pressed():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return  # those boxes have their own undo
	if key.keycode == KEY_Z and not key.shift_pressed:
		_undo_pressed()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_Y or (key.keycode == KEY_Z and key.shift_pressed):
		_redo_pressed()
		get_viewport().set_input_as_handled()


func _update_status(prefix: String = "") -> void:
	if _load_error != "":
		_set_status(_load_error, true)
		return
	var state := "unsaved changes" if _dirty else ("new story, not saved yet" if not _on_disk else "saved")
	var text := "%s  (%s)" % [_path, state]
	if prefix != "":
		text = "%s. %s" % [prefix, text]
	_set_status(text)


func _set_status(text: String, is_error: bool = false) -> void:
	_status.text = text
	if is_error:
		_status.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
	else:
		_status.remove_theme_color_override("font_color")


func _on_path_submitted(text: String) -> void:
	var p := text.strip_edges()
	if not p.begins_with("res://") or not p.ends_with(".json"):
		_set_status("The story file must be a res:// path ending in .json", true)
		_path_edit.text = _path
		return
	_save_changes()
	_path = p
	ProjectSettings.set_setting(SETTING_PATH, null if p == DEFAULT_STORY_PATH else p)
	ProjectSettings.save()
	_load()


func _on_title_changed(text: String) -> void:
	if _story == null:
		return
	_story.title = text
	_mark_dirty()


# --- Check / play ----------------------------------------------------------------------------

func _check_pressed() -> void:
	if _story == null:
		return
	var issues: PackedStringArray = _story.validate()
	_log.clear()
	if issues.is_empty():
		_log.append_text("[color=#7fdc8c]No problems found.[/color]")
	else:
		for line in issues:
			var color := "#ff8080" if line.begins_with("error") else "#ffd479"
			_log.append_text("[color=%s]%s[/color]\n" % [color, line.replace("[", "[lb]")])
	_log_panel.show()


func _open_player_scene() -> void:
	if not _prepare_player_scene():
		return
	EditorInterface.open_scene_from_path(PLAYER_SCENE)
	EditorInterface.set_main_screen_editor("2D")


## The Build button: saves the story, makes every menu screen (main menu, pause, save, load, settings and the
## relationships screen), then makes the visual novel (player scene), which always starts on the main menu.
func _make_game_pressed() -> void:
	if _story == null:
		return
	var made: int = _extras.make_menus()
	if not _prepare_player_scene():
		return
	_set_status("Done: %d menu screens and %s are ready. The game starts on the main menu." % [made, PLAYER_SCENE])


func _play_pressed() -> void:
	if not _prepare_player_scene():
		return
	EditorInterface.play_custom_scene(PLAYER_SCENE)


## Saves the story and makes sure the player scene exists.
func _prepare_player_scene() -> bool:
	if _story == null:
		return false
	if _dirty or not _on_disk:
		if not _save():
			return false
	if FileAccess.file_exists(PLAYER_SCENE):
		return _boot_on_main_menu()
	return _create_player_scene()


## Makes sure an existing player scene starts on the main menu (title_screen = true), for Play and for Build.
func _boot_on_main_menu() -> bool:
	var text := FileAccess.get_file_as_string(PLAYER_SCENE)
	if text.contains("\ntitle_screen = true"):
		return true
	var lines := text.split("\n")
	var out: PackedStringArray = []
	var in_root := false
	var done := false
	for l in lines:
		if l.begins_with("title_screen = "):
			continue   # a false value is replaced below
		out.append(l)
		if l.begins_with("[node "):
			in_root = not l.contains("parent=")
		if in_root and not done and l.begins_with("script = "):
			out.append("title_screen = true")
			done = true
	if not done:
		_set_status("Could not make %s start on the main menu. Delete it and press Build." % PLAYER_SCENE, true)
		return false
	var f := FileAccess.open(PLAYER_SCENE, FileAccess.WRITE)
	if f == null:
		_set_status("Could not write %s" % PLAYER_SCENE, true)
		return false
	f.store_string("\n".join(out))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	return true


func _create_player_scene() -> bool:
	DirAccess.make_dir_recursive_absolute(PLAYER_SCENE.get_base_dir())
	var node := Control.new()
	node.set_script(load(BASE + "vn/vn_player.gd"))
	node.name = "VNPlayer"
	node.set("story_path", _path)
	node.set("title_screen", true)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var packed := PackedScene.new()
	var err := packed.pack(node)
	node.free()
	if err == OK:
		err = ResourceSaver.save(packed, PLAYER_SCENE)
	if err != OK:
		_set_status("Could not create %s (error %d)." % [PLAYER_SCENE, err], true)
		return false
	EditorInterface.get_resource_filesystem().scan()
	_update_status("Created %s" % PLAYER_SCENE)
	return true


# --- Lists -----------------------------------------------------------------------------------

func _events() -> Array:
	if _story == null or _scene_idx < 0 or _scene_idx >= _story.scenes.size():
		return []
	return _story.scenes[_scene_idx]["events"]


func _scene_id() -> String:
	if _story == null or _scene_idx < 0 or _scene_idx >= _story.scenes.size():
		return ""
	return String(_story.scenes[_scene_idx]["id"])


func _refresh_scenes() -> void:
	_scene_list.clear()
	for sc in _story.scenes:
		var id := String(sc["id"])
		_scene_list.add_item(("★ " if id == _story.start else "") + id)
	if _scene_idx >= 0 and _scene_idx < _scene_list.item_count:
		_scene_list.select(_scene_idx)


func _refresh_events() -> void:
	var events := _events()
	if _event_idx >= events.size():
		_event_idx = -1
	_event_list.rebuild(events, _event_idx)


func _refresh_characters() -> void:
	_char_list.clear()
	for id in _story.characters.keys():
		var idx := _char_list.add_item("%s  (%s)" % [_story.display_name(String(id)), id])
		_char_list.set_item_metadata(idx, String(id))


## The blocks show their own fields, so there is no row text to refresh any more.
func _update_event_row() -> void:
	pass


func _summarize(e: Dictionary) -> String:
	var type := String(e.get("type", ""))
	match type:
		"say":
			var who := String(e.get("who", ""))
			var text := String(e.get("text", "")).replace("\n", " ")
			if text.length() > 60:
				text = text.substr(0, 57) + "..."
			return "%s: %s" % [_story.display_name(who) if who != "" else "Narration", text]
		"background":
			var p := String(e.get("path", ""))
			return "Background: %s" % (p.get_file() if p != "" else "colour " + String(e.get("color", "")))
		"show":
			return "Show %s (%s) at %s" % [_story.display_name(String(e.get("who", ""))), String(e.get("expression", "")), String(e.get("position", ""))]
		"hide":
			return "Hide %s" % _story.display_name(String(e.get("who", "")))
		"choice":
			return "Choice: %d options" % e.get("options", []).size()
		"jump":
			return "Jump → %s" % String(e.get("goto", ""))
		"music":
			var m := String(e.get("path", ""))
			return "Music: %s" % (m.get_file() if m != "" else "stop")
		"sfx":
			return "Sound: %s" % String(e.get("path", "")).get_file()
		"effect":
			return "Effect: %s (%.1f s)" % [String((EFFECT_TEXT.get(String(e.get("kind", "")), ["?"]) as Array)[0]), float(e.get("seconds", 0.5))]
		"wait":
			return "Wait %.1f s" % float(e.get("seconds", 0.0))
		"set":
			var op := String(e.get("op", "="))
			if op == "toggle":
				return "Set: toggle %s" % String(e.get("var", ""))
			return "Set: %s %s %s" % [String(e.get("var", "")), op, String(e.get("value", ""))]
		"relationship":
			return Relations.summarize(e, _story.display_name(String(e.get("who", ""))))
		"return":
			return "Return to the main menu"
		"if":
			var yes := String(e.get("goto", ""))
			var els := String(e.get("else_goto", ""))
			var line := "If %s → %s" % [String(e.get("cond", "")), yes if yes != "" else "(continue)"]
			if els != "":
				line += "  else → " + els
			return line
	return "?? %s" % type


# --- Selection -------------------------------------------------------------------------------

func _on_scene_selected(index: int) -> void:
	_scene_idx = index
	_event_idx = -1
	_char_list.deselect_all()
	_refresh_events()
	_show_scene_inspector()


func _on_event_selected(index: int) -> void:
	_event_idx = index
	_char_list.deselect_all()
	_show_event_inspector()


func _on_character_selected(index: int) -> void:
	_event_list.select_index(-1)
	_event_idx = -1
	_show_character_inspector(String(_char_list.get_item_metadata(index)))


# --- Scene operations ------------------------------------------------------------------------

func _add_scene() -> void:
	if _story == null:
		return
	var id: String = _story.unique_scene_id()
	_story.scenes.append({"id": id, "events": []})
	if _story.start == "":
		_story.start = id
	_scene_idx = _story.scenes.size() - 1
	_event_idx = -1
	_mark_dirty()
	_refresh_scenes()
	_refresh_events()
	_show_scene_inspector()


func _duplicate_scene() -> void:
	if _scene_idx < 0:
		return
	var copy: Dictionary = _story.scenes[_scene_idx].duplicate(true)
	var base := String(copy["id"]) + "_copy"
	var id := base
	var n := 2
	while _story.scene_index(id) >= 0:
		id = "%s%d" % [base, n]
		n += 1
	copy["id"] = id
	_story.scenes.insert(_scene_idx + 1, copy)
	_scene_idx += 1
	_event_idx = -1
	_mark_dirty()
	_refresh_scenes()
	_refresh_events()
	_show_scene_inspector()


## Drag and drop reordering for the Scenes list (no arrow buttons).
func _scene_get_drag(at: Vector2) -> Variant:
	var i := _scene_list.get_item_at_position(at, true)
	if i < 0 or i >= _story.scenes.size():
		return null
	var preview := Label.new()
	preview.text = "  " + _scene_list.get_item_text(i) + "  "
	preview.add_theme_stylebox_override("normal", _scene_preview_style())
	_scene_list.set_drag_preview(preview)
	return {"zb_scene_from": i}


func _scene_preview_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2d4a6e")
	sb.set_corner_radius_all(4)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


## Where a drop at `at` would insert: 0..scene count (before item i, or after the last one).
func _scene_insert_at(at: Vector2) -> int:
	var n := _scene_list.item_count
	var i := _scene_list.get_item_at_position(at, false)
	if i < 0:
		return n   # empty space below the last scene: drop at the end
	var r := _scene_list.get_item_rect(i)
	return i if at.y < r.position.y + r.size.y * 0.5 else i + 1


func _scene_can_drop(at: Vector2, data: Variant) -> bool:
	var ok: bool = data is Dictionary and (data as Dictionary).has("zb_scene_from")
	if not ok:
		_scene_drop_line.visible = false
		return false
	var ins := _scene_insert_at(at)
	var n := _scene_list.item_count
	var y := 0.0
	if n > 0:
		y = _scene_list.get_item_rect(ins).position.y if ins < n else _scene_list.get_item_rect(n - 1).end.y
	_scene_drop_line.position = Vector2(2, y - 1)
	_scene_drop_line.size = Vector2(_scene_list.size.x - 4, 3)
	_scene_drop_line.visible = true
	return true


func _scene_drop(at: Vector2, data: Variant) -> void:
	_scene_drop_line.visible = false
	if not (data is Dictionary) or not (data as Dictionary).has("zb_scene_from"):
		return
	var from_i := int((data as Dictionary)["zb_scene_from"])
	var to_i := _scene_insert_at(at)
	if to_i > from_i:
		to_i -= 1   # removing the dragged scene shifts everything after it up by one
	if from_i == to_i or from_i < 0 or from_i >= _story.scenes.size():
		return
	var moved_scene = _story.scenes[from_i]
	_story.scenes.remove_at(from_i)
	_story.scenes.insert(to_i, moved_scene)
	_scene_idx = to_i
	_mark_dirty()
	_refresh_scenes()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _scene_drop_line != null:
		_scene_drop_line.visible = false   # drag cancelled or finished somewhere else


func _delete_scene() -> void:
	if _scene_idx < 0:
		return
	_ask("Delete scene '%s' and its %d events?" % [_scene_id(), _events().size()], _do_delete_scene)


func _do_delete_scene() -> void:
	var id := _scene_id()
	_story.scenes.remove_at(_scene_idx)
	if _story.start == id:
		_story.start = String(_story.scenes[0]["id"]) if not _story.scenes.is_empty() else ""
	_scene_idx = mini(_scene_idx, _story.scenes.size() - 1)
	_event_idx = -1
	_mark_dirty()
	_refresh_scenes()
	_refresh_events()
	_show_story_inspector()


# --- Character operations --------------------------------------------------------------------

func _add_character() -> void:
	if _story == null:
		return
	var id: String = _story.unique_character_id()
	_story.characters[id] = {"name": id.capitalize(), "color": "#ffffff", "expressions": {"neutral": ""}, "relationship": Relations.default_block()}
	_mark_dirty()
	_refresh_characters()
	_char_list.select(_char_list.item_count - 1)
	_event_list.select_index(-1)
	_event_idx = -1
	_show_character_inspector(id)


func _delete_character() -> void:
	var sel := _char_list.get_selected_items()
	if sel.is_empty():
		return
	var id := String(_char_list.get_item_metadata(sel[0]))
	_ask("Delete character '%s'? Events that use them will be flagged by Check." % id, _do_delete_character.bind(id))


func _do_delete_character(id: String) -> void:
	_story.characters.erase(id)
	_mark_dirty()
	_refresh_characters()
	_refresh_events()
	_show_story_inspector()


# --- Event operations ------------------------------------------------------------------------

## "+ Add event": opens the New Document style pop-up (event categories, Create / Close).
func _open_event_picker() -> void:
	if _scene_idx < 0:
		_set_status("Add or select a scene first.", true)
		return
	if _event_picker == null:
		var cats: Array = []
		for c in EVENT_CATEGORIES:
			var items: Array = []
			for it in (c[1] as Array):
				var t := String(it[0])
				items.append({"id": t, "name": String(TYPE_LABELS[t]), "sub": String(it[1]), "color": TYPE_COLORS[t]})
			cats.append([String(c[0]), items])
		_event_picker = Picker.new()
		_event_picker.setup("New event", cats)
		_event_picker.picked.connect(_on_add_event_type)
		add_child(_event_picker)
	_event_picker.open()


func _on_add_event_type(type: String) -> void:
	var e: Dictionary = Story.new_event(type)
	var events := _events()
	var at := _event_idx + 1 if _event_idx >= 0 else events.size()
	_apply_character_default(e, events, at)
	events.insert(at, e)
	_event_idx = at
	_mark_dirty()
	_refresh_events()
	_show_event_inspector()


## New say / show / hide events start with the previous speaker (or the first character).
func _apply_character_default(e: Dictionary, events: Array, at: int) -> void:
	var type := String(e.get("type", ""))
	if type != "say" and type != "show" and type != "hide" and type != "relationship":
		return
	if _story.characters.is_empty():
		return
	var who := ""
	for i in range(mini(at, events.size()) - 1, -1, -1):
		var w := String(events[i].get("who", ""))
		if w != "" and _story.characters.has(w):
			who = w
			break
	if who == "":
		who = String(_story.characters.keys()[0])
	if type == "say" and at > 0:
		# Keep narration going if the previous line was narration.
		var prev: Dictionary = events[at - 1]
		if String(prev.get("type", "")) == "say" and String(prev.get("who", "")) == "":
			who = ""
	e["who"] = who
	if e.has("expression") and who != "":
		var expressions: Dictionary = _story.characters[who]["expressions"]
		e["expression"] = String(expressions.keys()[0]) if not expressions.is_empty() else ""


func _duplicate_event() -> void:
	var events := _events()
	if _event_idx < 0 or _event_idx >= events.size():
		return
	events.insert(_event_idx + 1, events[_event_idx].duplicate(true))
	_event_idx += 1
	_mark_dirty()
	_refresh_events()
	_show_event_inspector()


## A block was dragged to a new place in the timeline.
func _on_event_dragged(from_index: int, to_index: int) -> void:
	var events := _events()
	if from_index < 0 or from_index >= events.size() or to_index < 0 or to_index >= events.size():
		return
	var moved_e = events[from_index]
	events.remove_at(from_index)
	events.insert(to_index, moved_e)
	_event_idx = to_index
	_mark_dirty()
	_refresh_events()
	_show_event_inspector()


func _delete_event() -> void:
	var events := _events()
	if _event_idx < 0 or _event_idx >= events.size():
		return
	events.remove_at(_event_idx)
	_event_idx = mini(_event_idx, events.size() - 1)
	_mark_dirty()
	_refresh_events()
	_show_event_inspector()


# --- Inspector: general ----------------------------------------------------------------------

func _clear_inspector() -> void:
	for c in _inspector.get_children():
		_inspector.remove_child(c)
		c.queue_free()


func _show_story_inspector() -> void:
	_clear_inspector()
	if _story == null:
		return
	_inspector.add_child(_make_header("Story"))
	_add_field("Start scene", _option_button(_scene_items(false), String(_story.start), _set_start))
	var events_total := 0
	for sc in _story.scenes:
		events_total += sc["events"].size()
	var stats := Label.new()
	stats.text = "%d scenes, %d characters, %d events" % [_story.scenes.size(), _story.characters.size(), events_total]
	_inspector.add_child(stats)
	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.text = "Pick a scene, event or character to edit it.\n\nA scene that runs out of events ends the story, so finish each scene with a Jump or a Choice. Use Check to find broken links, then Play to try it."
	_inspector.add_child(tip)
	_extras.story_sections()


func _set_start(value: String) -> void:
	_story.start = value
	_mark_dirty()
	_refresh_scenes()


func _show_scene_inspector() -> void:
	_clear_inspector()
	if _scene_idx < 0 or _scene_idx >= _story.scenes.size():
		_show_story_inspector()
		return
	var id := _scene_id()
	_inspector.add_child(_make_header("Scene: %s" % id))
	var row := HBoxContainer.new()
	var edit := LineEdit.new()
	edit.text = id
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_submitted.connect(_on_scene_id_submitted.bind(id, edit))
	row.add_child(edit)
	row.add_child(_make_button("Rename", _rename_scene.bind(id, edit), "Jumps and choices that point here are updated"))
	_add_field("ID (jump target)", row)
	var is_start: bool = id == _story.start
	var check := CheckBox.new()
	check.text = "This is the start scene"
	check.button_pressed = is_start
	check.disabled = is_start
	check.toggled.connect(_on_start_toggled.bind(id))
	_inspector.add_child(check)
	var count := Label.new()
	count.text = "%d events" % _events().size()
	_inspector.add_child(count)


func _on_scene_id_submitted(_text: String, old_id: String, edit: LineEdit) -> void:
	_rename_scene(old_id, edit)


func _rename_scene(old_id: String, edit: LineEdit) -> void:
	var new_id := edit.text.strip_edges()
	if new_id == old_id:
		return
	if not _story.rename_scene(old_id, new_id):
		_set_status("Scene ID '%s' is empty or already used." % new_id, true)
		edit.text = old_id
		return
	_mark_dirty()
	_refresh_scenes()
	_refresh_events()
	_show_scene_inspector()


func _on_start_toggled(pressed: bool, id: String) -> void:
	if pressed:
		_story.start = id
		_mark_dirty()
		_refresh_scenes()
		_show_scene_inspector.call_deferred()


# --- Inspector: characters -------------------------------------------------------------------

func _show_character_inspector(id: String) -> void:
	_clear_inspector()
	if not _story.characters.has(id):
		_show_story_inspector()
		return
	var ch: Dictionary = _story.characters[id]
	_inspector.add_child(_make_header("Character: %s" % id))

	var row := HBoxContainer.new()
	var id_edit := LineEdit.new()
	id_edit.text = id
	id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_edit.text_submitted.connect(_on_character_id_submitted.bind(id, id_edit))
	row.add_child(id_edit)
	row.add_child(_make_button("Rename", _rename_character.bind(id, id_edit), "Events that use this character are updated"))
	_add_field("ID (used in events)", row)

	_add_field("Display name", _line_edit(String(ch.get("name", "")), _set_character_field.bind(ch, "name", id)))
	_add_field("Name colour", _color_button(String(ch.get("color", "#ffffff")), _set_character_field.bind(ch, "color", id)))

	_inspector.add_child(_make_header("Expressions (sprites)"))
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "An image, or a 3D model (.glb / .gltf / .fbx). Leave a path empty to show a coloured placeholder card (or, with a 3D model below, to name an animation)."
	_inspector.add_child(hint)
	var expressions: Dictionary = ch["expressions"]
	for key in expressions.keys():
		_add_expression_row(id, expressions, String(key))
	_inspector.add_child(_make_button("+ Add expression", _add_expression.bind(id)))
	_extras.character_sections(id, ch)


func _add_expression_row(id: String, expressions: Dictionary, key: String) -> void:
	var box := VBoxContainer.new()
	var row := HBoxContainer.new()
	box.add_child(row)
	var key_edit := LineEdit.new()
	key_edit.text = key
	key_edit.custom_minimum_size.x = 90
	key_edit.text_submitted.connect(_on_expression_key_submitted.bind(id, key, key_edit))
	key_edit.focus_exited.connect(_on_expression_key_blur.bind(id, key, key_edit))
	row.add_child(key_edit)
	var path_edit := LineEdit.new()
	path_edit.text = String(expressions.get(key, ""))
	path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_edit.placeholder_text = "res://..."
	var thumb := _make_thumb(path_edit.text)
	var set_path := _set_expression_path.bind(expressions, key)
	path_edit.text_changed.connect(set_path)
	path_edit.text_changed.connect(_update_thumb.bind(thumb))
	row.add_child(path_edit)
	row.add_child(_make_button("…", _browse.bind(path_edit, Extras.IMAGE_AND_MODEL_FILTERS, set_path), "Pick an image or a 3D model"))
	row.add_child(_make_button("✕", _remove_expression.bind(id, key), "Remove expression"))
	box.add_child(thumb)
	_inspector.add_child(box)


func _on_character_id_submitted(_text: String, old_id: String, edit: LineEdit) -> void:
	_rename_character(old_id, edit)


func _rename_character(old_id: String, edit: LineEdit) -> void:
	var new_id := edit.text.strip_edges()
	if new_id == old_id:
		return
	if not _story.rename_character(old_id, new_id):
		_set_status("Character ID '%s' is empty or already used." % new_id, true)
		edit.text = old_id
		return
	_mark_dirty()
	_refresh_characters()
	_refresh_events()
	for i in _char_list.item_count:
		if String(_char_list.get_item_metadata(i)) == new_id:
			_char_list.select(i)
	_show_character_inspector(new_id)


func _set_character_field(value, ch: Dictionary, key: String, id: String) -> void:
	ch[key] = value if not (value is Color) else "#" + (value as Color).to_html(false)
	_mark_dirty()
	if key == "name":
		for i in _char_list.item_count:
			if String(_char_list.get_item_metadata(i)) == id:
				_char_list.set_item_text(i, "%s  (%s)" % [String(value), id])
		_refresh_events()


func _set_expression_path(value: String, expressions: Dictionary, key: String) -> void:
	expressions[key] = value
	_mark_dirty()


func _add_expression(id: String) -> void:
	var expressions: Dictionary = _story.characters[id]["expressions"]
	var n := expressions.size() + 1
	while expressions.has("expression_%d" % n):
		n += 1
	expressions["expression_%d" % n] = ""
	_mark_dirty()
	_show_character_inspector(id)


func _remove_expression(id: String, key: String) -> void:
	(_story.characters[id]["expressions"] as Dictionary).erase(key)
	_mark_dirty()
	_show_character_inspector.call_deferred(id)


func _on_expression_key_submitted(_text: String, id: String, key: String, edit: LineEdit) -> void:
	_rename_expression(id, key, edit.text.strip_edges())


func _on_expression_key_blur(id: String, key: String, edit: LineEdit) -> void:
	if is_instance_valid(edit):
		_rename_expression(id, key, edit.text.strip_edges())


func _rename_expression(id: String, old_key: String, new_key: String) -> void:
	if not _story.characters.has(id):
		return
	var expressions: Dictionary = _story.characters[id]["expressions"]
	if new_key == old_key or not expressions.has(old_key):
		return
	if new_key == "" or expressions.has(new_key):
		_set_status("Expression names must be unique and not empty.", true)
		_show_character_inspector.call_deferred(id)
		return
	var rebuilt := {}
	for k in expressions.keys():
		rebuilt[new_key if String(k) == old_key else String(k)] = expressions[k]
	_story.characters[id]["expressions"] = rebuilt
	for sc in _story.scenes:
		for e in sc["events"]:
			if String(e.get("who", "")) == id and String(e.get("expression", "")) == old_key:
				e["expression"] = new_key
	_mark_dirty()
	_show_character_inspector.call_deferred(id)


# --- Inspector: events -----------------------------------------------------------------------

func _show_event_inspector() -> void:
	_clear_inspector()
	var events := _events()
	if _event_idx < 0 or _event_idx >= events.size():
		_show_story_inspector()
		return
	var e: Dictionary = events[_event_idx]
	var type := String(e.get("type", ""))
	_inspector.add_child(_make_header(String(TYPE_LABELS.get(type, type))))
	match type:
		"say":
			_add_field("Character", _option_button(_character_items(true), String(e.get("who", "")), _set_say_who.bind(e)))
			_add_field("Expression", _option_button(_expression_items(String(e.get("who", "")), true), String(e.get("expression", "")), _set_event_field.bind(e, "expression", false)))
			_add_field("Text (BBCode allowed)", _text_edit(String(e.get("text", "")), _set_event_field.bind(e, "text", false)))
		"background":
			_add_path_field("Image (empty = solid colour)", String(e.get("path", "")), IMAGE_FILTERS, e, "path", true)
			_add_field("Colour", _color_button(String(e.get("color", "#000000")), _set_event_field.bind(e, "color", false)))
			_add_field("Transition", _option_button(_plain_items(Story.TRANSITIONS), String(e.get("transition", "fade")), _set_event_field.bind(e, "transition", false)))
		"show":
			_add_field("Character", _option_button(_character_items(false), String(e.get("who", "")), _set_show_who.bind(e)))
			_add_field("Expression", _option_button(_expression_items(String(e.get("who", "")), false), String(e.get("expression", "")), _set_event_field.bind(e, "expression", false)))
			_add_field("Position", _option_button(_plain_items(Story.POSITIONS), String(e.get("position", "center")), _set_event_field.bind(e, "position", false)))
		"hide":
			_add_field("Character", _option_button(_character_items(false), String(e.get("who", "")), _set_event_field.bind(e, "who", false)))
		"choice":
			_inspect_choice(e)
		"jump":
			_add_field("Go to scene", _option_button(_scene_items(false), String(e.get("goto", "")), _set_event_field.bind(e, "goto", false)))
		"music":
			_add_path_field("Audio file (empty = stop music)", String(e.get("path", "")), AUDIO_FILTERS, e, "path", false)
		"sfx":
			_add_path_field("Audio file", String(e.get("path", "")), AUDIO_FILTERS, e, "path", false)
		"effect":
			var kinds := []
			for k in Story.EFFECT_KINDS:
				kinds.append([k, String((EFFECT_TEXT[k] as Array)[0])])
			_add_field("Effect", _option_button(kinds, String(e.get("kind", "shake")), _set_event_field.bind(e, "kind", false)))
			_add_field("Seconds", _spin_box(float(e.get("seconds", 0.5)), _set_event_field.bind(e, "seconds", false)))
		"wait":
			_add_field("Seconds", _spin_box(float(e.get("seconds", 1.0)), _set_event_field.bind(e, "seconds", false)))
		"set":
			_add_field("Variable name", _line_edit(String(e.get("var", "")), _set_event_field.bind(e, "var", false)))
			_add_field("Operation", _option_button(_plain_items(Story.SET_OPS), String(e.get("op", "=")), _set_event_field.bind(e, "op", false)))
			_add_field("Value (number, true / false, or text; unused for toggle)", _line_edit(String(e.get("value", "")), _set_event_field.bind(e, "value", false)))
			_inspector.add_child(_make_label("Use it in dialogue as {name}."))
		"relationship":
			_extras.inspect_relationship_event(e)
		"return":
			_inspector.add_child(_make_label("Ends the story here and goes back to the main menu (the title screen).\nUse it as the last event of an ending."))
		"if":
			_add_field("Condition (e.g. gold >= 5 and met_aoi, or !door_open)", _line_edit(String(e.get("cond", "")), _set_event_field.bind(e, "cond", false)))
			_add_field("When true, go to scene", _option_button(_scene_items(true, "(carry on)"), String(e.get("goto", "")), _set_event_field.bind(e, "goto", false)))
			_add_field("When false, go to scene", _option_button(_scene_items(true, "(carry on)"), String(e.get("else_goto", "")), _set_event_field.bind(e, "else_goto", false)))


func _inspect_choice(e: Dictionary) -> void:
	_add_field("Prompt (optional, shown in the text box)", _line_edit(String(e.get("prompt", "")), _set_event_field.bind(e, "prompt", false)))
	var options: Array = e["options"]
	for i in options.size():
		var opt: Dictionary = options[i]
		var box := VBoxContainer.new()
		var row := HBoxContainer.new()
		box.add_child(row)
		var text_edit := _line_edit(String(opt.get("text", "")), _set_option_field.bind(opt, "text", e))
		text_edit.placeholder_text = "Option text"
		row.add_child(text_edit)
		row.add_child(_make_button("✕", _remove_option.bind(e, i), "Remove option"))
		var cond_edit := _line_edit(String(opt.get("if", "")), _set_option_field.bind(opt, "if", e))
		cond_edit.placeholder_text = "Show only if... (optional condition)"
		box.add_child(cond_edit)
		var goto_row := HBoxContainer.new()
		box.add_child(goto_row)
		goto_row.add_child(_make_label("→"))
		var picker := _option_button(_scene_items(true), String(opt.get("goto", "")), _set_option_field.bind(opt, "goto", e))
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goto_row.add_child(picker)
		box.add_child(HSeparator.new())
		_inspector.add_child(box)
	_inspector.add_child(_make_button("+ Add option", _add_option.bind(e)))


func _set_event_field(value, e: Dictionary, key: String, rebuild: bool) -> void:
	e[key] = value
	_mark_dirty()
	_update_event_row()
	if rebuild:
		_show_event_inspector.call_deferred()


func _set_say_who(value: String, e: Dictionary) -> void:
	e["who"] = value
	e["expression"] = ""
	_mark_dirty()
	_update_event_row()
	_show_event_inspector.call_deferred()


func _set_show_who(value: String, e: Dictionary) -> void:
	e["who"] = value
	var expressions: Dictionary = _story.characters[value]["expressions"] if _story.characters.has(value) else {}
	e["expression"] = String(expressions.keys()[0]) if not expressions.is_empty() else ""
	_mark_dirty()
	_update_event_row()
	_show_event_inspector.call_deferred()


func _set_option_field(value, opt: Dictionary, key: String, _e: Dictionary) -> void:
	opt[key] = value
	_mark_dirty()
	_update_event_row()


func _add_option(e: Dictionary) -> void:
	(e["options"] as Array).append({"text": "New option", "goto": ""})
	_mark_dirty()
	_update_event_row()
	_show_event_inspector()


func _remove_option(e: Dictionary, index: int) -> void:
	(e["options"] as Array).remove_at(index)
	_mark_dirty()
	_update_event_row()
	_show_event_inspector.call_deferred()


# --- Field builders --------------------------------------------------------------------------

func _add_field(label_text: String, control: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var l := Label.new()
	l.text = label_text
	l.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	box.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(control)
	_inspector.add_child(box)


func _line_edit(value: String, callback: Callable) -> LineEdit:
	var le := LineEdit.new()
	le.text = value
	le.text_changed.connect(callback)
	return le


func _text_edit(value: String, callback: Callable) -> TextEdit:
	var te := TextEdit.new()
	te.text = value
	te.custom_minimum_size.y = 130
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text_changed.connect(_on_text_edit_changed.bind(te, callback))
	return te


func _on_text_edit_changed(te: TextEdit, callback: Callable) -> void:
	callback.call(te.text)


func _spin_box(value: float, callback: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = 0.0
	sb.max_value = 600.0
	sb.step = 0.1
	sb.value = value
	sb.value_changed.connect(callback)
	return sb


func _color_button(value: String, callback: Callable) -> ColorPickerButton:
	var cb := ColorPickerButton.new()
	cb.color = Color.from_string(value, Color.WHITE)
	cb.custom_minimum_size.y = 28
	cb.edit_alpha = false
	cb.color_changed.connect(_on_color_changed.bind(callback))
	return cb


func _on_color_changed(color: Color, callback: Callable) -> void:
	callback.call("#" + color.to_html(false))


## items: Array of [value, label]. Unknown current values are kept as a "(missing)" entry.
func _option_button(items: Array, value: String, callback: Callable) -> OptionButton:
	var ob := OptionButton.new()
	var selected := -1
	for i in items.size():
		ob.add_item(String(items[i][1]))
		if String(items[i][0]) == value:
			selected = i
	if selected < 0:
		ob.add_item("(missing) %s" % value)
		selected = ob.item_count - 1
	ob.select(selected)
	ob.item_selected.connect(_on_option_selected.bind(items, callback))
	return ob


func _on_option_selected(index: int, items: Array, callback: Callable) -> void:
	if index >= 0 and index < items.size():
		callback.call(String(items[index][0]))


func _add_path_field(label_text: String, value: String, filters: Array, e: Dictionary, key: String, thumbnail: bool) -> void:
	var box := VBoxContainer.new()
	var row := HBoxContainer.new()
	box.add_child(row)
	var edit := LineEdit.new()
	edit.text = value
	edit.placeholder_text = "res://..."
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var setter := _set_event_field.bind(e, key, false)
	edit.text_changed.connect(setter)
	row.add_child(edit)
	row.add_child(_make_button("…", _browse.bind(edit, filters, setter), "Browse project files"))
	if thumbnail:
		var thumb := _make_thumb(value)
		edit.text_changed.connect(_update_thumb.bind(thumb))
		box.add_child(thumb)
	_add_field(label_text, box)


func _make_thumb(path: String) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(0, 90)
	_update_thumb(path, t)
	return t


func _update_thumb(path: String, thumb: TextureRect) -> void:
	if not is_instance_valid(thumb):
		return
	var tex: Texture2D = null
	if path != "" and not Story.is_model_path(path) and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	thumb.texture = tex
	thumb.visible = tex != null


func _browse(target: LineEdit, filters: Array, callback: Callable) -> void:
	_browse_target = target
	_browse_callback = callback
	_file_dialog.filters = PackedStringArray(filters)
	_file_dialog.popup_file_dialog()


func _on_file_picked(path: String) -> void:
	if is_instance_valid(_browse_target):
		_browse_target.text = path
		_browse_target.text_changed.emit(path)  # runs the setter and the thumbnail update
	_browse_target = null


# --- Category tabs (v2.14) -------------------------------------------------------------------
# One page per kind of thing you build: Story, Characters, Backgrounds, Music, Sound FX, Effects,
# Variables and Menus. They all edit the same story; the inspector on the right moves between pages.

func _close() -> void:
	if _audio_preview != null and _audio_preview.playing:
		_audio_preview.stop()


func _tab_title(id: String) -> String:
	for t in TABS:
		if String(t[0]) == id:
			return String(t[1])
	return id


func _build_tabs() -> void:
	var tab_panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0, 0, 0, 0.22)
	panel_style.content_margin_left = 6
	panel_style.content_margin_right = 6
	panel_style.content_margin_top = 2
	panel_style.content_margin_bottom = 0
	tab_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(tab_panel)
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 2)
	tab_panel.add_child(tab_bar)
	var theme := EditorInterface.get_editor_theme()
	for t in TABS:
		var id := String(t[0])
		var b := Button.new()
		b.text = String(t[1])
		b.toggle_mode = true
		b.button_group = _tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 34)
		if theme != null and theme.has_icon(String(t[2]), "EditorIcons"):
			b.icon = theme.get_icon(String(t[2]), "EditorIcons")
		_style_tab_button(b)
		b.pressed.connect(_select_tab.bind(id))
		tab_bar.add_child(b)
		_tab_buttons[id] = b

	var holder := VBoxContainer.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(holder)

	_inspector_scroll = ScrollContainer.new()
	_inspector_scroll.custom_minimum_size.x = 340
	_inspector_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_scroll.add_child(_inspector)

	_pages["story"] = _build_story_page()
	_pages["characters"] = _build_characters_page()
	for kind in LIBRARY_TABS:
		_pages[kind] = _build_library_page(kind)
	_pages["effects"] = _build_effects_page()
	_pages["variables"] = _build_variables_page()
	_pages["styles"] = _styles_page.build()
	_pages["menus"] = _build_menus_page()
	for id in _pages.keys():
		var page: Control = _pages[id]
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.visible = false
		holder.add_child(page)


func _style_tab_button(b: Button) -> void:
	var blank := StyleBoxFlat.new()
	blank.bg_color = Color(0, 0, 0, 0)
	blank.border_width_bottom = 3
	blank.border_color = Color(0, 0, 0, 0)
	blank.content_margin_left = 14
	blank.content_margin_right = 14
	blank.content_margin_top = 5
	blank.content_margin_bottom = 4
	var hover := blank.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1, 1, 1, 0.06)
	var active := blank.duplicate() as StyleBoxFlat
	active.bg_color = Color(1, 1, 1, 0.09)
	active.border_color = TAB_ACCENT
	b.add_theme_stylebox_override("normal", blank)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("hover_pressed", active)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


## Puts a control in a bordered dock frame (the shared ObCraft look).
func _frame(c: Control) -> PanelContainer:
	var f := PanelContainer.new()
	f.size_flags_vertical = Control.SIZE_EXPAND_FILL
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_child(c)
	return f


func _make_slot() -> VBoxContainer:
	var slot := VBoxContainer.new()
	slot.custom_minimum_size.x = 340
	slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return slot


func _make_tip(text: String) -> Label:
	var tip := Label.new()
	tip.text = text
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.modulate = Color(1, 1, 1, 0.7)
	return tip


func _make_page_split(left_width: float) -> Array:
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	var frame := PanelContainer.new()   # a bordered dock, like ObCraft's panels
	frame.custom_minimum_size.x = left_width
	frame.add_child(left)
	split.add_child(frame)
	return [split, left]


func _select_tab(id: String) -> void:
	if _audio_preview != null and _audio_preview.playing:
		_audio_preview.stop()
	_current_tab = id
	for k in _pages.keys():
		(_pages[k] as Control).visible = (k == id)
	for k in _tab_buttons.keys():
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == id)
	var slot = _slots.get(id)
	if slot != null and _inspector_scroll.get_parent() != slot:
		if _inspector_scroll.get_parent() != null:
			_inspector_scroll.get_parent().remove_child(_inspector_scroll)
		(slot as Control).add_child(_inspector_scroll)
	_refresh_current_tab()


## Redraws whatever the visible tab shows (and puts the right thing in the inspector).
func _refresh_current_tab() -> void:
	if _story == null:
		return
	match _current_tab:
		"story":
			if _event_idx >= 0 and _event_idx < _events().size():
				_show_event_inspector()
			elif _scene_idx >= 0:
				_show_scene_inspector()
			else:
				_show_story_inspector()
		"characters":
			var sel := _char_list.get_selected_items()
			if sel.is_empty() and _char_list.item_count > 0:
				_char_list.select(0)
				sel = _char_list.get_selected_items()
			if sel.is_empty():
				_clear_inspector()
				_inspector.add_child(_make_header("Characters"))
				_inspector.add_child(_make_tip("No characters yet. Press + to add one, then give it a name, a colour and some expressions."))
			else:
				_show_character_inspector(String(_char_list.get_item_metadata(sel[0])))
		"background", "music", "sfx":
			_refresh_library(_current_tab)
		"effects":
			_refresh_effects()
		"variables":
			_refresh_variables()
		"styles":
			_styles_page.refresh()
		"menus":
			var picked := _menu_list.get_selected_items()
			if picked.is_empty() and _menu_list.item_count > 0:
				_menu_list.select(0)
				picked = _menu_list.get_selected_items()
			if not picked.is_empty():
				_extras.show_menu_inspector(String(_menu_list.get_item_metadata(picked[0])))


## Small counters on the tab buttons ("Characters  3").
func _refresh_tab_labels() -> void:
	if _story == null or _tab_buttons.is_empty():
		return
	var effects := 0
	for sc in _story.scenes:
		for e in sc["events"]:
			if String(e.get("type", "")) == "effect":
				effects += 1
	var counts := {
		"story": _story.scenes.size(),
		"characters": _story.characters.size(),
		"background": _story.library_usage("background").size(),
		"music": _story.library_usage("music").size(),
		"sfx": _story.library_usage("sfx").size(),
		"effects": effects,
		"variables": _story.variable_usage().size(),
	}
	for id in counts.keys():
		var n: int = counts[id]
		var text := _tab_title(String(id)) if n == 0 else "%s  %d" % [_tab_title(String(id)), n]
		var b: Button = _tab_buttons[id]
		if b.text != text:
			b.text = text


# --- Page: Story -----------------------------------------------------------------------------

func _build_story_page() -> Control:
	var parts := _make_page_split(220)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	left.add_child(_make_header("Scenes"))
	_scene_list = ItemList.new()
	_scene_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene_list.item_selected.connect(_on_scene_selected)
	_scene_list.tooltip_text = "Drag a scene up or down to reorder it."
	_scene_list.set_drag_forwarding(_scene_get_drag, _scene_can_drop, _scene_drop)
	_scene_drop_line = ColorRect.new()
	_scene_drop_line.color = Color("#5aa9ff")
	_scene_drop_line.custom_minimum_size = Vector2(0, 3)
	_scene_drop_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene_drop_line.visible = false
	_scene_list.add_child(_scene_drop_line)
	left.add_child(_scene_list)
	var scene_row := HBoxContainer.new()
	left.add_child(scene_row)
	scene_row.add_child(_make_button("+", _add_scene, "Add scene"))
	scene_row.add_child(_make_button("Copy", _duplicate_scene, "Duplicate scene"))
	scene_row.add_child(_make_button("Del", _delete_scene, "Delete scene"))

	var split2 := HSplitContainer.new()
	split2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(split2)

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.custom_minimum_size.x = 320
	var center_frame := PanelContainer.new()
	center_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_frame.custom_minimum_size.x = 320
	center_frame.add_child(center)
	split2.add_child(center_frame)
	var event_row := HBoxContainer.new()
	center.add_child(event_row)
	var events_header := _make_header("Events")
	events_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	event_row.add_child(events_header)
	event_row.add_child(_make_button("+ Add event", _open_event_picker, "Pick an event from the categories"))
	event_row.add_child(_make_button("Copy", _duplicate_event, "Duplicate event"))
	event_row.add_child(_make_button("Del", _delete_event, "Delete event"))
	_event_list = Timeline.new()
	_event_list.body_builder = _event_body
	_event_list.icon_for = _event_icon
	_event_list.color_for = func(t: String) -> Color: return TYPE_COLORS.get(t, Color.WHITE)
	_event_list.label_for = func(t: String) -> String: return String(TYPE_LABELS.get(t, t))
	_event_list.selected.connect(_on_event_selected)
	_event_list.moved.connect(_on_event_dragged)
	center.add_child(_event_list)
	_insp_timer = Timer.new()
	_insp_timer.one_shot = true
	_insp_timer.wait_time = 0.6
	_insp_timer.timeout.connect(func():
		if _event_idx >= 0:
			_show_event_inspector())
	add_child(_insp_timer)

	var slot := _make_slot()
	slot.add_child(_inspector_scroll)
	split2.add_child(_frame(slot))
	_slots["story"] = slot
	return split


# --- Page: Characters ------------------------------------------------------------------------

func _build_characters_page() -> Control:
	var parts := _make_page_split(260)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	left.add_child(_make_header("Characters"))
	left.add_child(_make_tip("Everyone who speaks or appears. Pick one to edit their name, colour, expressions, relationships and 3D model."))
	_char_list = ItemList.new()
	_char_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_char_list.item_selected.connect(_on_character_selected)
	left.add_child(_char_list)
	var char_row := HBoxContainer.new()
	left.add_child(char_row)
	char_row.add_child(_make_button("+ Add character", _add_character, "Add character"))
	char_row.add_child(_make_button("Del", _delete_character, "Delete character"))
	var slot := _make_slot()
	split.add_child(_frame(slot))
	_slots["characters"] = slot
	return split


# --- Pages: Backgrounds / Music / Sound FX ---------------------------------------------------

func _build_library_page(kind: String) -> Control:
	var parts := _make_page_split(330)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	var info: Dictionary = LIB_TEXT[kind]
	left.add_child(_make_header(_tab_title(kind)))
	left.add_child(_make_tip(String(info["tip"])))
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2i(72, 44)
	list.item_selected.connect(_on_library_selected.bind(kind))
	left.add_child(list)
	_lib_lists[kind] = list
	left.add_child(_make_button(String(info["add"]), _import_library.bind(kind), "Pick files from your project"))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(detail)
	_lib_detail[kind] = detail
	return split


func _thumb(path: String) -> Texture2D:
	if _thumbs.has(path):
		return _thumbs[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_thumbs[path] = tex
	return tex


func _refresh_library(kind: String) -> void:
	var list: ItemList = _lib_lists[kind]
	var keep := ""
	var sel := list.get_selected_items()
	if not sel.is_empty():
		keep = String(list.get_item_metadata(sel[0]))
	list.clear()
	var usage: Dictionary = _story.library_usage(kind)
	var paths: Array = usage.keys()
	paths.sort()
	var chosen := -1
	for p in paths:
		var path := String(p)
		var uses: int = (usage[path] as Array).size()
		var label := path.get_file()
		if uses > 0:
			label += "    %d scene%s" % [uses, "" if uses == 1 else "s"]
		var missing := not FileAccess.file_exists(path)
		if missing:
			label += "    (missing)"
		var idx := list.add_item(label)
		list.set_item_metadata(idx, path)
		list.set_item_tooltip(idx, path)
		if missing:
			list.set_item_custom_fg_color(idx, Color("#ff7a7a"))
		elif kind == "background":
			var tex := _thumb(path)
			if tex != null:
				list.set_item_icon(idx, tex)
		if path == keep:
			chosen = idx
	if chosen < 0 and list.item_count > 0:
		chosen = 0
	if chosen >= 0:
		list.select(chosen)
		_show_library_detail(kind, String(list.get_item_metadata(chosen)))
	else:
		_show_library_detail(kind, "")


func _on_library_selected(index: int, kind: String) -> void:
	var list: ItemList = _lib_lists[kind]
	_show_library_detail(kind, String(list.get_item_metadata(index)))


func _clear_box(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _show_library_detail(kind: String, path: String) -> void:
	var box: VBoxContainer = _lib_detail[kind]
	_clear_box(box)
	var info: Dictionary = LIB_TEXT[kind]
	if path == "":
		box.add_child(_make_header("Nothing here yet"))
		box.add_child(_make_tip("Import some files with the button on the left. Anything you use in a scene shows up here too."))
		return
	box.add_child(_make_header(path.get_file()))
	var where := _make_tip(path)
	box.add_child(where)
	if kind == "background":
		var rect := TextureRect.new()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.custom_minimum_size = Vector2(0, 240)
		rect.texture = _thumb(path)
		box.add_child(rect)
	else:
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		var length := Label.new()
		length.text = "Length: %.1f s" % stream.get_length() if stream != null else "Could not load this file."
		box.add_child(length)
		if stream != null:
			var play := Button.new()
			play.text = "▶ Play"
			play.pressed.connect(_toggle_audio_preview.bind(stream, play))
			box.add_child(play)
	var usage: Dictionary = _story.library_usage(kind)
	var scenes: Array = usage.get(path, [])
	var used := Label.new()
	used.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	used.text = "Used in: %s" % ", ".join(PackedStringArray(scenes)) if not scenes.is_empty() else "Not used in any scene yet."
	box.add_child(used)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_make_button("Add to current scene", _add_library_event.bind(kind, path), "Inserts a %s event after the selected event" % String(info["one"])))
	var in_library: bool = (_story.library[kind] as Array).has(path)
	if in_library:
		row.add_child(_make_button("Remove from list", _library_remove.bind(kind, path), "Takes it off this list (the file stays in your project)"))
	elif scenes.size() > 0:
		row.add_child(_make_button("Keep in list", _library_keep.bind(kind, path), "Keep it here even if no scene uses it"))


func _toggle_audio_preview(stream: AudioStream, button: Button) -> void:
	if _audio_preview.playing:
		_audio_preview.stop()
		button.text = "▶ Play"
		return
	_audio_preview.stream = stream
	_audio_preview.play()
	button.text = "■ Stop"


func _import_library(kind: String) -> void:
	_lib_kind = kind
	_lib_dialog.filters = PackedStringArray(IMAGE_FILTERS if kind == "background" else AUDIO_FILTERS)
	_lib_dialog.popup_file_dialog()


func _on_library_files_picked(paths: PackedStringArray) -> void:
	if _story == null or _lib_kind == "":
		return
	var list: Array = _story.library[_lib_kind]
	var added := 0
	for p in paths:
		if not list.has(p):
			list.append(p)
			added += 1
	if added > 0:
		_mark_dirty()
	_refresh_library(_lib_kind)
	_set_status("Added %d file%s to %s." % [added, "" if added == 1 else "s", _tab_title(_lib_kind)])


func _library_remove(kind: String, path: String) -> void:
	(_story.library[kind] as Array).erase(path)
	_mark_dirty()
	_refresh_library(kind)


func _library_keep(kind: String, path: String) -> void:
	var list: Array = _story.library[kind]
	if not list.has(path):
		list.append(path)
	_mark_dirty()
	_refresh_library(kind)


## Inserts an event of this kind into the current scene (after the selected event) and jumps to it.
func _insert_event(e: Dictionary) -> void:
	if _scene_idx < 0:
		_set_status("Add or select a scene first (Story tab).", true)
		return
	var events := _events()
	var at := _event_idx + 1 if _event_idx >= 0 else events.size()
	events.insert(at, e)
	_event_idx = at
	_mark_dirty()
	_refresh_events()
	_select_tab("story")
	_set_status("Added to scene '%s'." % _scene_id())


func _add_library_event(kind: String, path: String) -> void:
	var e: Dictionary = Story.new_event(kind)
	e["path"] = path
	_insert_event(e)


# --- Page: Effects ---------------------------------------------------------------------------

func _build_effects_page() -> Control:
	var parts := _make_page_split(330)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	left.add_child(_make_header("Effects"))
	left.add_child(_make_tip("Screen effects you can drop into a scene. Each one is an Effect event, so you can reorder it with the other events."))
	_fx_list = ItemList.new()
	_fx_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fx_list.item_selected.connect(_on_effect_selected)
	left.add_child(_fx_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_fx_detail = VBoxContainer.new()
	_fx_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fx_detail)
	return split


func _refresh_effects() -> void:
	var counts := {}
	for sc in _story.scenes:
		for e in sc["events"]:
			if String(e.get("type", "")) == "effect":
				var k := String(e.get("kind", ""))
				counts[k] = int(counts.get(k, 0)) + 1
	var keep := ""
	var sel := _fx_list.get_selected_items()
	if not sel.is_empty():
		keep = String(_fx_list.get_item_metadata(sel[0]))
	_fx_list.clear()
	var chosen := 0
	for k in Story.EFFECT_KINDS:
		var n: int = int(counts.get(k, 0))
		var label := String((EFFECT_TEXT[k] as Array)[0])
		if n > 0:
			label += "    used %d×" % n
		var idx := _fx_list.add_item(label)
		_fx_list.set_item_metadata(idx, k)
		if k == keep:
			chosen = idx
	_fx_list.select(chosen)
	_show_effect_detail(String(_fx_list.get_item_metadata(chosen)))


func _on_effect_selected(index: int) -> void:
	_show_effect_detail(String(_fx_list.get_item_metadata(index)))


func _show_effect_detail(kind: String) -> void:
	_clear_box(_fx_detail)
	var text: Array = EFFECT_TEXT[kind]
	_fx_detail.add_child(_make_header(String(text[0])))
	_fx_detail.add_child(_make_tip(String(text[1])))
	var row := HBoxContainer.new()
	row.add_child(_make_label("Length (seconds)"))
	var spin := SpinBox.new()
	spin.min_value = 0.1
	spin.max_value = 10.0
	spin.step = 0.1
	spin.value = _fx_seconds
	spin.value_changed.connect(_on_fx_seconds_changed)
	row.add_child(spin)
	_fx_detail.add_child(row)
	_fx_detail.add_child(_make_button("Add to current scene", _add_effect_event.bind(kind), "Inserts an Effect event after the selected event"))


func _on_fx_seconds_changed(value: float) -> void:
	_fx_seconds = value


func _add_effect_event(kind: String) -> void:
	var e: Dictionary = Story.new_event("effect")
	e["kind"] = kind
	e["seconds"] = _fx_seconds
	_insert_event(e)


# --- Page: Variables -------------------------------------------------------------------------

func _build_variables_page() -> Control:
	var parts := _make_page_split(330)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	left.add_child(_make_header("Variables"))
	left.add_child(_make_tip("Numbers, flags and words the story remembers: gold, met_aoi, route. Every name that a Set Variable or If event uses is listed here."))
	_var_list = ItemList.new()
	_var_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_var_list.item_selected.connect(_on_variable_selected)
	left.add_child(_var_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_var_detail = VBoxContainer.new()
	_var_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_var_detail)
	return split


func _refresh_variables() -> void:
	var usage: Dictionary = _story.variable_usage()
	var names: Array = usage.keys()
	names.sort()
	var keep := ""
	var sel := _var_list.get_selected_items()
	if not sel.is_empty():
		keep = String(_var_list.get_item_metadata(sel[0]))
	_var_list.clear()
	var chosen := -1
	for n in names:
		var idx := _var_list.add_item("%s    %d event%s" % [n, int(usage[n]), "" if int(usage[n]) == 1 else "s"])
		_var_list.set_item_metadata(idx, String(n))
		if String(n) == keep:
			chosen = idx
	if chosen >= 0:
		_var_list.select(chosen)
	_show_variable_detail(String(_var_list.get_item_metadata(chosen)) if chosen >= 0 else "")


func _on_variable_selected(index: int) -> void:
	_show_variable_detail(String(_var_list.get_item_metadata(index)))


func _show_variable_detail(name: String) -> void:
	_clear_box(_var_detail)
	if name == "":
		_var_detail.add_child(_make_header("New variable"))
		_var_detail.add_child(_make_tip("A variable exists as soon as a Set Variable event names it. Type a name below to add that event to the current scene."))
	else:
		_var_detail.add_child(_make_header(name))
		var scenes: Array = []
		for sc in _story.scenes:
			for e in sc["events"]:
				var t := String(e.get("type", ""))
				var hit: bool = (t == "set" and String(e.get("var", "")).strip_edges() == name) or ((t == "if") and name in String(e.get("cond", "")))
				if t == "choice":
					for opt in e.get("options", []):
						if name in String(opt.get("if", "")):
							hit = true
				if hit and not scenes.has(String(sc["id"])):
					scenes.append(String(sc["id"]))
		_var_detail.add_child(_make_tip("Used in: %s\n\nShow it in dialogue as {%s}. Test it with an If event or a choice option's \"Show only if\" box." % [", ".join(PackedStringArray(scenes)), name]))
	var edit := LineEdit.new()
	edit.placeholder_text = "variable_name"
	edit.text = name
	_var_detail.add_child(edit)
	_var_detail.add_child(_make_button("Add Set Variable to current scene", _add_variable_event.bind(edit)))


func _add_variable_event(edit: LineEdit) -> void:
	var n := edit.text.strip_edges()
	if n == "":
		_set_status("Type a variable name first.", true)
		return
	var e: Dictionary = Story.new_event("set")
	e["var"] = n
	_insert_event(e)


# --- Page: Menus -----------------------------------------------------------------------------

func _build_menus_page() -> Control:
	var parts := _make_page_split(260)
	var split: HSplitContainer = parts[0]
	var left: VBoxContainer = parts[1]
	left.add_child(_make_header("Menu screens"))
	left.add_child(_make_tip("Title, pause, save, load, relationships and settings screens. Pick one to design it, preview it, or save it as its own scene."))
	_menu_list = ItemList.new()
	_menu_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for kind in Extras.Menus.SCREENS:
		var idx := _menu_list.add_item(String(Extras.Menus.SCREEN_LABELS[kind]))
		_menu_list.set_item_metadata(idx, String(kind))
	_menu_list.item_selected.connect(_on_menu_selected)
	left.add_child(_menu_list)
	var slot := _make_slot()
	split.add_child(_frame(slot))
	_slots["menus"] = slot
	return split


func _on_menu_selected(index: int) -> void:
	_extras.show_menu_inspector(String(_menu_list.get_item_metadata(index)))


# --- Item lists for option buttons -----------------------------------------------------------

func _plain_items(values: Array) -> Array:
	var out := []
	for v in values:
		out.append([v, v])
	return out


func _character_items(allow_narration: bool) -> Array:
	var out := []
	if allow_narration:
		out.append(["", "(narration)"])
	elif _story.characters.is_empty():
		out.append(["", "(add a character first)"])
	for id in _story.characters.keys():
		out.append([String(id), "%s (%s)" % [_story.display_name(String(id)), id]])
	return out


func _expression_items(who: String, allow_keep: bool) -> Array:
	var out := []
	if allow_keep:
		out.append(["", "(keep current)"])
	if _story.characters.has(who):
		for key in _story.characters[who]["expressions"].keys():
			out.append([String(key), String(key)])
	elif not allow_keep:
		out.append(["", "(pick a character)"])
	return out


func _scene_items(allow_continue: bool, continue_label: String = "(continue after the choice)") -> Array:
	var out := []
	if allow_continue:
		out.append(["", continue_label])
	elif _story.scenes.is_empty():
		out.append(["", "(add a scene first)"])
	for sc in _story.scenes:
		out.append([String(sc["id"]), String(sc["id"])])
	return out


# --- Confirmation ----------------------------------------------------------------------------

func _ask(text: String, action: Callable) -> void:
	_confirm_action = action
	_confirm.dialog_text = text
	_confirm.popup_centered()


func _on_confirmed() -> void:
	if _confirm_action.is_valid():
		_confirm_action.call()
	_confirm_action = Callable()


# --- Timeline blocks (inline fields) ------------------------------------------------------------

const EVENT_ICONS := {
	"say": "RichTextLabel", "background": "Image", "show": "Sprite2D", "hide": "GuiVisibilityHidden",
	"choice": "ItemList", "jump": "Forward", "music": "AudioStreamPlayer", "sfx": "AudioStreamPlayer2D",
	"effect": "GPUParticles2D", "wait": "Timer", "set": "Variant", "if": "Script",
	"relationship": "Favorites", "return": "Back",
}


func _event_icon(type: String) -> Texture2D:
	if not Engine.is_editor_hint():
		return null
	var theme := EditorInterface.get_editor_theme()
	var name := String(EVENT_ICONS.get(type, ""))
	if theme != null and name != "" and theme.has_icon(name, "EditorIcons"):
		return theme.get_icon(name, "EditorIcons")
	return null


## Moves the selection to a block without rebuilding anything (used when you edit inside it).
func _inline_focus(index: int) -> void:
	if _event_idx != index:
		_event_idx = index
		_char_list.deselect_all()
		_event_list.select_index(index)
		_show_event_inspector.call_deferred()


## Wraps a field setter so that editing inside a block also selects that block.
func _inl(index: int, setter: Callable, typing: bool = false) -> Callable:
	return func(v):
		_inline_focus(index)
		setter.call(v)
		if typing:
			_insp_timer.start()   # the inspector catches up shortly after you stop typing


func _inl_who(index: int, e: Dictionary, is_show: bool) -> Callable:
	return func(v):
		_inline_focus(index)
		if is_show:
			_set_show_who(String(v), e)
		else:
			_set_say_who(String(v), e)
		_refresh_events.call_deferred()


func _grab_select(c: Control, index: int) -> void:
	if c is OptionButton or c is Button:
		(c as Button).pressed.connect(_inline_focus.bind(index))
	elif c is LineEdit or c is TextEdit:
		c.focus_entered.connect(_inline_focus.bind(index))
	elif c is SpinBox:
		(c as SpinBox).get_line_edit().focus_entered.connect(_inline_focus.bind(index))


func _inl_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.75)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _inl_opt(index: int, items: Array, value: String, setter: Callable, expand: bool = false) -> OptionButton:
	var ob := _option_button(items, value, setter)
	ob.fit_to_longest_item = false
	ob.clip_text = true
	ob.custom_minimum_size.x = 120
	if expand:
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grab_select(ob, index)
	return ob


func _inl_line(index: int, value: String, setter: Callable, hint: String = "") -> LineEdit:
	var le := _line_edit(value, setter)
	le.placeholder_text = hint
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grab_select(le, index)
	return le


## The fields shown inside one timeline block.
func _event_body(e: Dictionary, index: int) -> Control:
	var type := String(e.get("type", ""))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	match type:
		"say":
			row.add_child(_inl_opt(index, _character_items(true), String(e.get("who", "")), _inl_who(index, e, false)))
			var who := String(e.get("who", ""))
			if who != "":
				row.add_child(_inl_opt(index, _expression_items(who, true), String(e.get("expression", "")), _inl(index, _set_event_field.bind(e, "expression", false))))
			var te := _text_edit(String(e.get("text", "")), _inl(index, _set_event_field.bind(e, "text", false), true))
			te.custom_minimum_size.y = 58
			te.placeholder_text = "What do they say?"
			_grab_select(te, index)
			col.add_child(te)
		"background":
			row.add_child(_inl_label("Background"))
			var path := String(e.get("path", ""))
			row.add_child(_inl_label(path.get_file() if path != "" else "solid colour"))
			if path == "":
				var cb := _color_button(String(e.get("color", "#000000")), _inl(index, _set_event_field.bind(e, "color", false)))
				cb.custom_minimum_size.x = 60
				row.add_child(cb)
			row.add_child(_inl_label("with"))
			row.add_child(_inl_opt(index, _plain_items(Story.TRANSITIONS), String(e.get("transition", "fade")), _inl(index, _set_event_field.bind(e, "transition", false))))
		"show":
			row.add_child(_inl_label("Join"))
			row.add_child(_inl_opt(index, _character_items(false), String(e.get("who", "")), _inl_who(index, e, true)))
			row.add_child(_inl_label("at position"))
			row.add_child(_inl_opt(index, _plain_items(Story.POSITIONS), String(e.get("position", "center")), _inl(index, _set_event_field.bind(e, "position", false))))
			row.add_child(_inl_opt(index, _expression_items(String(e.get("who", "")), false), String(e.get("expression", "")), _inl(index, _set_event_field.bind(e, "expression", false))))
		"hide":
			row.add_child(_inl_label("Leave"))
			row.add_child(_inl_opt(index, _character_items(false), String(e.get("who", "")), _inl(index, _set_event_field.bind(e, "who", false))))
		"choice":
			row.add_child(_inl_label("Choice"))
			row.add_child(_inl_line(index, String(e.get("prompt", "")), _inl(index, _set_event_field.bind(e, "prompt", false), true), "Prompt (optional)"))
			var options: Array = e.get("options", [])
			for i in options.size():
				var opt: Dictionary = options[i]
				var branch := HBoxContainer.new()
				branch.add_theme_constant_override("separation", 8)
				var bar := ColorRect.new()
				bar.color = TYPE_COLORS["choice"].darkened(0.3)
				bar.custom_minimum_size = Vector2(3, 0)
				var indent := Control.new()
				indent.custom_minimum_size = Vector2(14, 0)
				branch.add_child(indent)
				branch.add_child(bar)
				branch.add_child(_inl_line(index, String(opt.get("text", "")), _inl(index, _set_option_field.bind(opt, "text", e), true), "Option text"))
				branch.add_child(_inl_label("Jump to"))
				branch.add_child(_inl_opt(index, _scene_items(true), String(opt.get("goto", "")), _inl(index, _set_option_field.bind(opt, "goto", e))))
				col.add_child(branch)
		"jump":
			row.add_child(_inl_label("Jump to"))
			row.add_child(_inl_opt(index, _scene_items(false), String(e.get("goto", "")), _inl(index, _set_event_field.bind(e, "goto", false)), true))
		"music", "sfx":
			var p := String(e.get("path", ""))
			row.add_child(_inl_label("Music" if type == "music" else "Sound"))
			row.add_child(_inl_label(p.get_file() if p != "" else ("stop" if type == "music" else "(no file)")))
		"effect":
			var kinds := []
			for k in Story.EFFECT_KINDS:
				kinds.append([k, String((EFFECT_TEXT[k] as Array)[0])])
			row.add_child(_inl_label("Effect"))
			row.add_child(_inl_opt(index, kinds, String(e.get("kind", "shake")), _inl(index, _set_event_field.bind(e, "kind", false))))
			row.add_child(_inl_label("for"))
			var sp := _spin_box(float(e.get("seconds", 0.5)), _inl(index, _set_event_field.bind(e, "seconds", false)))
			sp.suffix = "s"
			_grab_select(sp, index)
			row.add_child(sp)
		"wait":
			row.add_child(_inl_label("Wait"))
			var sp2 := _spin_box(float(e.get("seconds", 1.0)), _inl(index, _set_event_field.bind(e, "seconds", false)))
			sp2.suffix = "s"
			_grab_select(sp2, index)
			row.add_child(sp2)
		"set":
			row.add_child(_inl_label("Set"))
			var vn := _inl_line(index, String(e.get("var", "")), _inl(index, _set_event_field.bind(e, "var", false), true), "variable")
			row.add_child(vn)
			row.add_child(_inl_opt(index, _plain_items(Story.SET_OPS), String(e.get("op", "=")), _inl(index, _set_event_field.bind(e, "op", false))))
			row.add_child(_inl_line(index, String(e.get("value", "")), _inl(index, _set_event_field.bind(e, "value", false), true), "value"))
		"if":
			row.add_child(_inl_label("If"))
			row.add_child(_inl_line(index, String(e.get("cond", "")), _inl(index, _set_event_field.bind(e, "cond", false), true), "condition"))
			row.add_child(_inl_label("→"))
			row.add_child(_inl_opt(index, _scene_items(true, "(carry on)"), String(e.get("goto", "")), _inl(index, _set_event_field.bind(e, "goto", false))))
			row.add_child(_inl_label("else"))
			row.add_child(_inl_opt(index, _scene_items(true, "(carry on)"), String(e.get("else_goto", "")), _inl(index, _set_event_field.bind(e, "else_goto", false))))
		_:
			var l := _inl_label(_summarize(e))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(l)
	return col
