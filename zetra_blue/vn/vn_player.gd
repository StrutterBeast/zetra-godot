class_name VNPlayer
extends Control
## Plays a visual novel written in the Zetra Blue VN Builder (a story .json, see vn_story.gd).
## It builds its whole interface in code, so a scene only needs this one node.
##
## Use: add a VNPlayer (or open res://vn/vn_player.tscn from the builder), set story_path, run.
## Click or press Enter / Space to advance; click a button to choose.
##
## Signals let your game react: scene_started, line_started, story_finished.
## Call start("scene_id") yourself when autostart is off.
##
## v2.13.0: relationships (relationship events, see vn_relations.gd), 3D model characters
## (an expression path to a .glb / .gltf / .fbx / .tscn, see vn_model_view.gd), safe save games
## (vn_save.gd) and menu screens (vn_menus.gd): Esc opens the pause menu; set `title_screen` to
## begin with a title menu. capture_state() / load_state() / save_to_slot() / load_from_slot()
## are there for your own code.

signal scene_started(scene_id: String)
signal line_started(who: String, text: String)
signal story_finished
signal variable_changed(variable_name: String, value: Variant)
signal relationship_changed(who: String, kind: String, value: Variant)
signal game_saved(slot: String)
signal game_loaded(slot: String)

signal _advanced
signal _chosen(index: int)

const _Story := preload("vn_story.gd")
const _Relations := preload("vn_relations.gd")
const _Save := preload("vn_save.gd")
const _ModelView := preload("vn_model_view.gd")
const _Menus := preload("vn_menus.gd")
const _Styles := preload("vn_styles.gd")
const _SLOT_X := {"left": 0.2, "center": 0.5, "right": 0.8}

@export_file("*.json") var story_path: String = "res://vn/story.json"
@export var autostart: bool = true
@export_range(0.0, 300.0, 1.0, "or_greater") var characters_per_second: float = 45.0
@export_range(0.2, 1.0, 0.01) var sprite_height_ratio: float = 0.85
@export var textbox_height: float = 180.0
## Esc (or ui_cancel) opens the pause menu: Resume, Save, Load, Relationships, Settings, Title.
@export var menus_enabled: bool = true
## Start with the title menu (New game / Continue / Load / Settings) instead of playing at once.
@export var title_screen: bool = false
## Save the "auto" slot at the start of every scene.
@export var autosave: bool = true
## Briefly show "Aoi  Love +5" when a relationship event runs.
@export var relationship_toasts: bool = true
## Ren'Py-style row under the text box: Back, History, Skip, Auto, Save, Q.Save, Q.Load, Prefs.
@export var quick_menu: bool = true
## When the story runs out of events, show a "Return" button at the bottom that goes back to the main
## menu (the title). Only used when menus_enabled is on, so a game that embeds the player is not blocked.
@export var end_return: bool = true
## Seconds the Auto button waits after a line has finished before it moves on (Prefs > Auto-forward time).
var auto_delay: float = 2.0
## When false, Skip stops at lines you have not read yet (Prefs > Skip unseen text).
var skip_unseen: bool = false

var story: _Story
## Story variables (set events, set_variable()). Conditions and {name} text read from here.
var variables: Dictionary = {}

var _bg_color: ColorRect
var _bg_back: TextureRect
var _bg_front: TextureRect
var _stage: Control
var _box: PanelContainer
var _name_label: Label
var _text: RichTextLabel
var _hint: Label
var _style_set: Dictionary = {}     # the active style set from the Customize Styles tab ({} = the default look)
var _choices_root: CenterContainer
var _choices: VBoxContainer
var _music: AudioStreamPlayer
var _sfx: AudioStreamPlayer

var _sprites: Dictionary = {}
var _typing := false
var _waiting := false
var _typing_tween: Tween
var _running := false
var _gen := 0                      # bumped whenever a run is replaced (load game) so the old one stops quietly
var _cur_scene := ""
var _cur_event := 0
var _bg_state: Dictionary = {"path": "", "color": "#10131c"}
var _music_path := ""
var _menu: Control = null
var _toast_label: Label
var _fx_rect: ColorRect

# Quick menu state (see "Quick menu" below).
const _SEEN_PATH := "user://vn_seen.json"
const _ROLLBACK_MAX := 200
const _LOG_MAX := 300
var _quick: HBoxContainer
var _qbtns: Dictionary = {}
var _quick_accent := Color("#8fd3ff")
var _quick_t := 0.0
var _rollback: Array = []        # one snapshot per line / choice; Back restores the one before the current
var _no_push := false            # set while Back is replaying a snapshot so it is not pushed twice
var _keep_rollback := false
var _log: Array = []             # History: { name, color, text }
var _hist: Control = null
var _skipping := false
var _auto := false
var _auto_token := 0
var _seen: Dictionary = {}
var _seen_dirty := false
var _notice: Control
var _notice_label: Label
var _notice_tween: Tween
var _skip_banner: Control
var _shot: Image = null          # the game as it looked when a menu opened (for save thumbnails)

## True while a menu screen is open (the story does not advance then).
var menu_open: bool:
	get:
		return (_menu != null and is_instance_valid(_menu)) or (_hist != null and is_instance_valid(_hist))


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_build_quick()
	_load_seen()
	resized.connect(_relayout_sprites)
	_Menus.apply_settings(self)
	if title_screen:
		open_menu("title")
	elif autostart:
		start()


## Applies the story's active style set (builder > Customize Styles) to the text box, name tag, next arrow
## and choice buttons. Called by start(); call it again if you change story.styles while the game runs.
func apply_style() -> void:
	_style_set = _Styles.active_set(story.styles) if story != null else {}
	_Styles.apply_textbox(_style_set, _box, _name_label, _text, _hint, textbox_height)
	_Styles.apply_choices(_style_set, _choices)
	_Styles.apply_background(_style_set, [_bg_back, _bg_front])
	_bg_color.color = _Styles.base_color(_style_set)
	_relayout_sprites()


## Loads the story file and plays it from scene_id (or the story's start scene).
func start(scene_id: String = "", reset_variables: bool = true, from_state: Dictionary = {}) -> void:
	if _running:
		return
	var res: Dictionary = _Story.try_load(story_path)
	if res["story"] == null:
		push_error("VNPlayer: %s" % res["error"])
		return
	story = res["story"]
	apply_style()
	var fresh := {}
	_Relations.init_vars(fresh, story.characters)
	if reset_variables:
		variables.clear()
		variables.merge(fresh)
	else:
		for k in fresh.keys():
			if not variables.has(k):
				variables[k] = fresh[k]
	_gen += 1
	_dismiss_ending()
	var gen := _gen
	_running = true
	if from_state.is_empty():
		_log.clear()
		_rollback.clear()
	_quick_accent = _accent_from_story()
	_style_quick()
	var id := scene_id
	var from_index := 0
	if not from_state.is_empty():
		id = String(from_state.get("scene", ""))
		from_index = int(from_state.get("event", 0))
		_restore_stage(from_state)
	if id == "" and story.start != "":
		id = story.start
	if id == "" and not story.scenes.is_empty():
		id = String(story.scenes[0]["id"])
	while id != "" and is_inside_tree() and gen == _gen:
		id = await _play_scene(id, gen, from_index)
		from_index = 0
	if gen != _gen:
		return  # replaced by a loaded game: the new run owns the stage now
	if end_return and menus_enabled:
		await _show_ending(gen)
		if gen != _gen:
			return
	_running = false
	_set_skip(false)
	_set_auto(false)
	_save_seen()
	_clear_stage()
	story_finished.emit()


# --- Running events --------------------------------------------------------------------------

func _play_scene(id: String, gen: int = -1, from_index: int = 0) -> String:
	var scene: Dictionary = story.get_scene(id)
	if scene.is_empty():
		push_error("VNPlayer: scene '%s' not found." % id)
		return ""
	if gen < 0:
		gen = _gen
	_cur_scene = id
	_cur_event = from_index
	scene_started.emit(id)
	if autosave and from_index == 0:
		_autosave()
	var events: Array = scene["events"]
	var i := from_index
	while i < events.size():
		if not is_inside_tree() or gen != _gen:
			return ""
		_cur_event = i
		var next: String = await _run_event(events[i])
		if gen != _gen:
			return ""
		if next != "":
			return next
		i += 1
	return ""


func _run_event(e: Dictionary) -> String:
	var type := String(e.get("type", ""))
	if type == "say" or type == "choice":
		_push_rollback()
	match type:
		"say":
			await _do_say(e)
		"background":
			await _do_background(e)
		"show":
			_do_show(e)
		"hide":
			_do_hide(e)
		"choice":
			return await _do_choice(e)
		"jump":
			return String(e.get("goto", ""))
		"music":
			_do_music(e)
		"sfx":
			_do_sfx(e)
		"effect":
			await _do_effect(e)
		"wait":
			await get_tree().create_timer(maxf(0.0, float(e.get("seconds", 1.0)))).timeout
		"set":
			_do_set(e)
		"if":
			return _do_if(e)
		"relationship":
			_do_relationship(e)
		"return":
			_set_skip(false)
			_set_auto(false)
			return_to_title()
		_:
			push_warning("VNPlayer: unknown event type '%s'." % type)
	return ""


func _do_say(e: Dictionary) -> void:
	var who := String(e.get("who", ""))
	var expression := String(e.get("expression", ""))
	if who != "" and expression != "" and _sprites.has(who):
		_sprites[who]["expression"] = expression
		_apply_expression(_sprites[who]["node"], who, expression)
		_layout_sprite(who)
	var line := _Story.interpolate(String(e.get("text", "")), variables)
	var key := _seen_key()
	var fast := _skipping and (_seen.has(key) or skip_unseen)
	if _skipping and not fast:
		_set_skip(false)   # reached text you have not read: Skip stops, like Ren'Py
	_show_line(who, line, fast)
	_seen[key] = true
	_seen_dirty = true
	_log_add(who, line)
	line_started.emit(who, line)
	_waiting = true
	if fast:
		_skip_kick()
	elif _auto and not _typing:
		_auto_kick()
	await _advanced


func _show_line(who: String, text: String, instant: bool) -> void:
	var ch: Dictionary = story.characters.get(who, {})
	var shown := String(ch.get("name", who))
	_name_label.text = shown
	_name_label.visible = _Styles.name_shown(_style_set, shown)
	_name_label.add_theme_color_override("font_color", _Styles.name_color(_style_set, Color.from_string(String(ch.get("color", "#ffffff")), Color.WHITE)))
	_text.text = _Styles.wrap_align(_style_set, text)
	_text.visible_ratio = 0.0
	_hint.visible = false
	_box.show()
	if _typing_tween != null:
		_typing_tween.kill()
	var total := _text.get_total_character_count()
	if instant or characters_per_second <= 0.0 or total <= 0:
		_text.visible_ratio = 1.0
		_typing = false
		_hint.visible = not instant
		return
	_typing = true
	_typing_tween = create_tween()
	_typing_tween.tween_property(_text, "visible_ratio", 1.0, float(total) / characters_per_second)
	_typing_tween.finished.connect(_on_typing_done)


func _on_typing_done() -> void:
	_typing = false
	_hint.visible = _waiting
	if _auto and _waiting:
		_auto_kick()


func _advance() -> void:
	if not _waiting or menu_open:
		return
	if _typing:
		if _typing_tween != null:
			_typing_tween.kill()
		_text.visible_ratio = 1.0
		_typing = false
		_hint.visible = true
	else:
		_waiting = false
		_hint.visible = false
		_auto_token += 1
		_advanced.emit()


func _do_background(e: Dictionary, instant: bool = false) -> void:
	var path := String(e.get("path", ""))
	var fade := String(e.get("transition", "fade")) == "fade" and not instant
	var g := _gen
	var fade_time := _Styles.bg_fade(_style_set)
	_bg_state = {"path": path, "color": String(e.get("color", "#000000"))}
	if path == "":
		var color := Color.from_string(String(e.get("color", "#000000")), Color.BLACK)
		_bg_back.texture = null
		_bg_front.texture = null
		if fade:
			var t := create_tween()
			t.tween_property(_bg_color, "color", color, fade_time)
			await t.finished
			if g != _gen:
				return
		else:
			_bg_color.color = color
		return
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		push_warning("VNPlayer: could not load background '%s'." % path)
		return
	if fade:
		_bg_front.texture = tex
		_bg_front.modulate.a = 0.0
		var t2 := create_tween()
		t2.tween_property(_bg_front, "modulate:a", 1.0, fade_time)
		await t2.finished
		if g != _gen:
			return
	_bg_back.texture = tex
	_bg_front.texture = null
	_bg_front.modulate.a = 1.0


func _do_show(e: Dictionary) -> void:
	var who := String(e.get("who", ""))
	if who == "":
		return
	var position_name := String(e.get("position", "center"))
	if _sprites.has(who):
		var existing: Dictionary = _sprites[who]
		existing["position"] = position_name
		var expression := String(e.get("expression", ""))
		if expression != "":
			existing["expression"] = expression
			_apply_expression(existing["node"], who, expression)
		_layout_sprite(who)
		return
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(rect)  # in the tree first: a 3D model character needs it
	_apply_expression(rect, who, String(e.get("expression", "")))
	_sprites[who] = {"node": rect, "position": position_name, "expression": String(e.get("expression", ""))}
	_layout_sprite(who)
	rect.modulate.a = 0.0
	create_tween().tween_property(rect, "modulate:a", 1.0, _Styles.sprite_fade(_style_set))


func _do_hide(e: Dictionary) -> void:
	var who := String(e.get("who", ""))
	if not _sprites.has(who):
		return
	var rect: TextureRect = _sprites[who]["node"]
	_sprites.erase(who)
	var t := create_tween()
	t.tween_property(rect, "modulate:a", 0.0, 0.2)
	t.finished.connect(rect.queue_free)


func _do_choice(e: Dictionary) -> String:
	var options: Array = e.get("options", [])
	if options.is_empty():
		return ""
	# Options with a false "if" condition are hidden; `index` stays the position in the full list.
	var visible_options: Array[int] = []
	for i in options.size():
		if _Story.eval_condition(String(options[i].get("if", "")), variables):
			visible_options.append(i)
	if visible_options.is_empty():
		return ""
	_set_skip(false)   # Skip always stops at a choice
	var prompt := String(e.get("prompt", ""))
	if prompt != "":
		var prompt_text := _Story.interpolate(prompt, variables)
		_show_line("", prompt_text, true)
		_log_add("", prompt_text)
	for c in _choices.get_children():
		_choices.remove_child(c)
		c.queue_free()
	for i in visible_options:
		var b := Button.new()
		b.text = _Story.interpolate(String(options[i].get("text", "...")), variables)
		_Styles.style_choice(_style_set, b)
		b.pressed.connect(_on_choice_pressed.bind(i))
		_choices.add_child(b)
	_choices_root.show()
	var picked: int = await _chosen
	_choices_root.hide()
	if picked >= 0 and picked < options.size():
		return String(options[picked].get("goto", ""))
	return ""


func _on_choice_pressed(index: int) -> void:
	_chosen.emit(index)


## Screen effects (VN Builder > Effects). Shake moves the stage, the others tint a full-screen overlay.
func _do_effect(e: Dictionary) -> void:
	var kind := String(e.get("kind", "shake"))
	var secs := clampf(float(e.get("seconds", 0.5)), 0.05, 10.0)
	if _fx_rect == null:
		_fx_rect = ColorRect.new()
		_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_rect.color = Color(0, 0, 0, 0)
		_fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_fx_rect)
		move_child(_fx_rect, _stage.get_index() + 1)
	var t := create_tween()
	match kind:
		"shake":
			var base := _stage.position
			var steps := maxi(4, int(secs * 30.0))
			for i in steps:
				var fade := 1.0 - float(i) / float(steps)
				t.tween_property(_stage, "position", base + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * fade, secs / float(steps))
			t.tween_property(_stage, "position", base, 0.03)
		"flash":
			_fx_rect.color = Color(1, 1, 1, 0.9)
			t.tween_property(_fx_rect, "color:a", 0.0, secs)
		"fade_out":
			_fx_rect.color = Color(0, 0, 0, 0)
			t.tween_property(_fx_rect, "color:a", 1.0, secs)
		"fade_in":
			_fx_rect.color = Color(0, 0, 0, 1)
			t.tween_property(_fx_rect, "color:a", 0.0, secs)
		_:
			t.kill()
			return
	await t.finished


func _do_set(e: Dictionary) -> void:
	var var_name := String(e.get("var", "")).strip_edges()
	if var_name == "":
		return
	_Story.apply_set(variables, e)
	variable_changed.emit(var_name, variables.get(var_name))


func _do_if(e: Dictionary) -> String:
	if _Story.eval_condition(String(e.get("cond", "")), variables):
		return String(e.get("goto", ""))
	return String(e.get("else_goto", ""))


func _do_relationship(e: Dictionary) -> void:
	var who := String(e.get("who", ""))
	var kind := String(e.get("kind", "love"))
	var changed := _Relations.apply_event(variables, e)
	for n in changed:
		variable_changed.emit(n, variables.get(n))
	if who == "" or changed.is_empty():
		return
	var value: Variant = _Relations.get_status(variables, who) if kind == "status" else _Relations.get_stat(variables, who, kind)
	relationship_changed.emit(who, kind, value)
	if relationship_toasts:
		var shown := story.display_name(who)
		if kind == "status":
			_toast("%s: %s" % [shown, _Relations.status_label(String(value))])
		else:
			var op := String(e.get("op", "+="))
			var amount := String(e.get("value", ""))
			var shown_amount := ("+" + amount) if op == "+=" else (("-" + amount) if op == "-=" else ("= " + amount))
			_toast("%s  %s %s" % [shown, _Relations.kind_label(kind), shown_amount])


func _toast(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_label.show()
	var t := create_tween()
	t.tween_interval(1.6)
	t.tween_property(_toast_label, "modulate:a", 0.0, 0.5)


## Current relationship values of a character (love, trust, friendship, rivalry, jealousy, status).
func get_relationship(who: String) -> Dictionary:
	var out := {"status": _Relations.get_status(variables, who)}
	for kind in _Relations.KINDS:
		out[kind] = _Relations.get_stat(variables, who, kind)
	return out


## Change a relationship from your own code (same fields as the relationship event).
func change_relationship(who: String, kind: String, op: String, value: Variant) -> void:
	_do_relationship({"who": who, "kind": kind, "op": op, "value": value})


# --- Save games and menus --------------------------------------------------------------------

## Everything needed to continue from here: scene, event, variables (relationships included) and the stage.
func capture_state() -> Dictionary:
	var sprites: Array = []
	for who in _sprites.keys():
		var entry: Dictionary = _sprites[who]
		sprites.append({"who": String(who), "expression": String(entry.get("expression", "")), "position": String(entry.get("position", "center"))})
	return {
		"scene": _cur_scene,
		"event": _cur_event,
		"variables": variables.duplicate(true),
		"bg": _bg_state.duplicate(),
		"music": _music_path,
		"sprites": sprites,
		"log": _log.duplicate(true),
	}


func _save_key() -> String:
	return story_path


func _slot_label() -> String:
	var text := _text.text if _text != null else ""
	var who := _name_label.text if _name_label != null and _name_label.visible else ""
	text = text.replace("\n", " ")
	if text.length() > 48:
		text = text.substr(0, 45) + "..."
	return ("%s: %s" % [who, text]) if who != "" else text


func _screenshot() -> Image:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return null
	var tex := get_viewport().get_texture()
	return tex.get_image() if tex != null else null


## Saves into a slot ("1".."12", "quick", "auto"). Returns { ok, error }.
func save_to_slot(slot: String, with_screenshot: bool = true) -> Dictionary:
	if story == null or not _running:
		return {"ok": false, "error": "There is nothing to save yet."}
	# From a menu, use the picture taken as it opened; the menu itself would cover the game.
	var shot: Image = null
	if with_screenshot:
		shot = _shot if (menu_open and _shot != null) else _screenshot()
	var res: Dictionary = _Save.write(slot, capture_state(), _save_key(), story.title, _slot_label(), shot)
	if bool(res["ok"]):
		game_saved.emit(slot)
	return res


func _autosave() -> void:
	if story != null:
		_Save.write(_Save.AUTO, capture_state(), _save_key(), story.title, "Start of scene %s" % _cur_scene)


## Loads a slot and carries on from there. Returns { ok, error }. A damaged save never loads.
func load_from_slot(slot: String) -> Dictionary:
	var r: Dictionary = _Save.read(slot)
	if not bool(r["ok"]):
		return r
	var res: Dictionary = await load_state(r["state"])
	if bool(res["ok"]):
		game_loaded.emit(slot)
		res["recovered"] = r["recovered"]
	return res


## Continues from a captured state. Returns { ok, error }.
func load_state(state: Dictionary) -> Dictionary:
	var res: Dictionary = _Story.try_load(story_path)
	if res["story"] == null:
		return {"ok": false, "error": String(res["error"])}
	var sc: _Story = res["story"]
	var scene_id := String(state.get("scene", ""))
	var scene := sc.get_scene(scene_id)
	if scene.is_empty():
		return {"ok": false, "error": "This save is from a different version of the story (scene '%s' no longer exists)." % scene_id}
	var event_index := clampi(int(state.get("event", 0)), 0, maxi(0, (scene["events"] as Array).size() - 1))
	var clean: Dictionary = state.duplicate(true)
	clean["event"] = event_index
	close_menu()
	if _keep_rollback:
		_keep_rollback = false
	else:
		_rollback.clear()
	_set_skip(false)
	_gen += 1  # the running story (if any) stops quietly
	_dismiss_ending()
	_advanced.emit()
	_chosen.emit(-1)
	_running = false
	_waiting = false
	_typing = false
	if _typing_tween != null:
		_typing_tween.kill()
	if _choices_root != null:
		_choices_root.hide()
	start("", true, clean)
	return {"ok": true, "error": ""}


## Starts the story from the beginning (the title menu's "New game").
func new_game() -> void:
	close_menu()
	_set_skip(false)
	_set_auto(false)
	_gen += 1
	_dismiss_ending()
	_advanced.emit()
	_chosen.emit(-1)
	_running = false
	_clear_stage()
	start()


## Opens a menu screen: "title", "pause", "save", "load", "relationships" or "settings".
## `back_to` is the screen its Back button returns to (empty = close the menu).
func open_menu(kind: String, back_to: String = "") -> void:
	if not menu_open:
		_shot = _screenshot()
	if _menu != null and is_instance_valid(_menu):
		var old := _menu
		_menu = null
		old.queue_free()
	_menu = null
	var scene_path := ""
	if story == null:
		var loaded: Dictionary = _Story.try_load(story_path)
		if loaded["story"] != null:
			story = loaded["story"]
	if story != null and story.menus.get(kind) is Dictionary:
		scene_path = String(story.menus[kind].get("scene", ""))
	if scene_path != "" and ResourceLoader.exists(scene_path):
		var packed := load(scene_path) as PackedScene
		var inst := packed.instantiate() as Control if packed != null else null
		if inst != null and "player" in inst:
			inst.set("player", self)
			inst.set("back_to", back_to)
			_menu = inst
	if _menu == null:
		_menu = _Menus.create(kind, self, back_to)
	add_child(_menu)


var _end_btn: Button = null
signal _ending_closed


## The ending: a "Return" button at the bottom of the screen. Waits until it is pressed (it then goes
## back to the main menu) or until something else takes over the player (load, new game, title).
func _show_ending(gen: int) -> void:
	_set_skip(false)
	_set_auto(false)
	_end_btn = Button.new()
	_end_btn.text = "Return"
	_end_btn.tooltip_text = "Back to the main menu"
	_end_btn.custom_minimum_size = Vector2(160, 44)
	_end_btn.add_theme_font_size_override("font_size", 20)
	_end_btn.add_theme_color_override("font_hover_color", _quick_accent)
	add_child(_end_btn)
	_end_btn.anchor_left = 0.5
	_end_btn.anchor_right = 0.5
	_end_btn.anchor_top = 1.0
	_end_btn.anchor_bottom = 1.0
	_end_btn.offset_left = -80
	_end_btn.offset_right = 80
	_end_btn.offset_top = -(_Styles.textbox_height(_style_set, textbox_height) + 74)
	_end_btn.offset_bottom = -(_Styles.textbox_height(_style_set, textbox_height) + 30)
	_end_btn.pressed.connect(func():
		if gen == _gen:
			story_finished.emit()
			return_to_title())
	await _ending_closed


func _dismiss_ending() -> void:
	if _end_btn != null and is_instance_valid(_end_btn):
		_end_btn.queue_free()
	_end_btn = null
	_ending_closed.emit()


## Stops the story and shows the title menu.
func return_to_title() -> void:
	_set_skip(false)
	_set_auto(false)
	_save_seen()
	_gen += 1
	_dismiss_ending()
	_advanced.emit()
	_chosen.emit(-1)
	_running = false
	_waiting = false
	_clear_stage()
	open_menu("title")


func set_volumes(music: float, sfx: float) -> void:
	if _music != null:
		_music.volume_db = linear_to_db(clampf(music, 0.0001, 1.0))
	if _sfx != null:
		_sfx.volume_db = linear_to_db(clampf(sfx, 0.0001, 1.0))


func close_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		var m := _menu
		_menu = null
		m.queue_free()
	_shot = null
	_resume_timers()


## Set a variable from your own game code (before or during the story).
func set_variable(var_name: String, value: Variant) -> void:
	variables[var_name] = value
	variable_changed.emit(var_name, value)


func get_variable(var_name: String, default_value: Variant = null) -> Variant:
	return variables.get(var_name, default_value)


func _do_music(e: Dictionary) -> void:
	var path := String(e.get("path", ""))
	_music_path = path
	if path == "":
		_music.stop()
		return
	var stream := load(path) as AudioStream if ResourceLoader.exists(path) else null
	if stream == null:
		push_warning("VNPlayer: could not load music '%s'." % path)
		return
	if "loop" in stream:
		stream.set("loop", true)
	_music.stream = stream
	_music.play()


func _do_sfx(e: Dictionary) -> void:
	var path := String(e.get("path", ""))
	if path == "":
		return
	var stream := load(path) as AudioStream if ResourceLoader.exists(path) else null
	if stream == null:
		push_warning("VNPlayer: could not load sound '%s'." % path)
		return
	_sfx.stream = stream
	_sfx.play()


# --- Sprites ---------------------------------------------------------------------------------

func _apply_expression(rect: TextureRect, who: String, expression: String) -> void:
	var ch: Dictionary = story.characters.get(who, {})
	var expressions: Dictionary = ch.get("expressions", {})
	if expression == "" and not expressions.is_empty():
		expression = String(expressions.keys()[0])
	var path := String(expressions.get(expression, ""))
	# A 3D model: from this expression, or one model for the whole character (its expressions are animations).
	var model_path := path if _Story.is_model_path(path) else String(ch.get("model", ""))
	if model_path != "" and _Story.is_model_path(model_path):
		if _show_model_on(rect, model_path, ch, expression):
			return
	else:
		var stale := rect.get_node_or_null("ModelView")
		if stale != null:
			rect.remove_child(stale)
			stale.queue_free()
	var tex: Texture2D = null
	if path != "" and not _Story.is_model_path(path) and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	var old := rect.get_node_or_null("PlaceholderLabel")
	if old != null:
		rect.remove_child(old)
		old.queue_free()
	if tex != null:
		rect.texture = tex
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return
	# No image yet: show a tinted card with the character's name so the story is still playable.
	var tint := Color.from_string(String(ch.get("color", "#8888aa")), Color(0.5, 0.5, 0.65))
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(tint, 0.55))
	rect.texture = ImageTexture.create_from_image(img)
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	var label := Label.new()
	label.name = "PlaceholderLabel"
	label.text = "%s\n(%s)" % [String(ch.get("name", who)), expression] if expression != "" else String(ch.get("name", who))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Puts a 3D model on a sprite slot. False when it cannot be loaded (the caller then shows the placeholder card).
func _show_model_on(rect: TextureRect, model_path: String, ch: Dictionary, expression: String) -> bool:
	var view := rect.get_node_or_null("ModelView") as _ModelView
	if view == null:
		view = _ModelView.new()
		view.name = "ModelView"
		rect.add_child(view)
	if not view.show_model(model_path, float(ch.get("model_scale", 1.0)), float(ch.get("model_yaw", 0.0))):
		push_warning("VNPlayer: %s" % view.load_error)
		rect.remove_child(view)
		view.queue_free()
		return false
	var mapping = ch.get("animations", {})
	view.apply_expression(expression, mapping if mapping is Dictionary else {})
	var old := rect.get_node_or_null("PlaceholderLabel")
	if old != null:
		rect.remove_child(old)
		old.queue_free()
	rect.texture = view.get_texture()
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return true


func _layout_sprite(who: String) -> void:
	if not _sprites.has(who) or _stage == null:
		return
	var entry: Dictionary = _sprites[who]
	var rect: TextureRect = entry["node"]
	var rect_tex := rect.texture
	var tex_size := Vector2.ZERO
	if rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and rect_tex != null and rect_tex.get_height() > 0:
		tex_size = Vector2(rect_tex.get_width(), rect_tex.get_height())
	var box := _Styles.sprite_rect(_style_set, _stage.size, tex_size, String(entry["position"]), sprite_height_ratio)
	var h := box.size.y
	var mv := rect.get_node_or_null("ModelView") as _ModelView
	if mv != null and h > 0.0:
		var target := Vector2i(clampi(int(h * 0.5), 256, 1536), clampi(int(h), 512, 3072))
		if mv.size != target:
			mv.size = target
			mv.refit()
	rect.size = box.size
	rect.position = box.position


func _relayout_sprites() -> void:
	for who in _sprites.keys():
		_layout_sprite(String(who))


func _clear_stage() -> void:
	if _box != null:
		_box.hide()
	if _choices_root != null:
		_choices_root.hide()
	for who in _sprites.keys():
		var rect: TextureRect = _sprites[who]["node"]
		rect.queue_free()
	_sprites.clear()
	if _fx_rect != null:
		_fx_rect.color = Color(0, 0, 0, 0)
	if _stage != null:
		_stage.position = Vector2.ZERO


## Puts the stage back as a save game describes it, without fades.
func _restore_stage(state: Dictionary) -> void:
	_clear_stage()
	var fresh := {}
	_Relations.init_vars(fresh, story.characters)
	var lg = state.get("log", [])
	_log = (lg as Array).duplicate(true) if lg is Array else []
	var saved = state.get("variables", {})
	if saved is Dictionary:
		variables = (saved as Dictionary).duplicate(true)
	for k in fresh.keys():
		if not variables.has(k):
			variables[k] = fresh[k]
	var bg: Dictionary = state.get("bg", {}) if state.get("bg") is Dictionary else {}
	_do_background({"path": String(bg.get("path", "")), "color": String(bg.get("color", "#10131c")), "transition": "none"}, true)
	_do_music({"path": String(state.get("music", ""))})
	for sp in state.get("sprites", []):
		if sp is Dictionary and story.characters.has(String(sp.get("who", ""))):
			_do_show({"who": sp["who"], "expression": String(sp.get("expression", "")), "position": String(sp.get("position", "center"))})


# --- Input -----------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if menu_open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP and quick_menu:
		rollback()   # mouse wheel up = Back, like Ren'Py
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if _hist != null and is_instance_valid(_hist):
		if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H):
			close_history()
			get_viewport().set_input_as_handled()
		return
	if menu_open:
		return
	if quick_menu and _running and event is InputEventKey and event.pressed and not event.echo:
		var used := true
		match event.keycode:
			KEY_H: open_history()
			KEY_TAB: _set_skip(not _skipping)
			KEY_A: _set_auto(not _auto)
			KEY_PAGEUP: rollback()
			KEY_F5: quick_save()
			KEY_F9: quick_load()
			_: used = false
		if used:
			get_viewport().set_input_as_handled()
			return
	if menus_enabled and _running and event.is_action_pressed("ui_cancel"):
		open_menu("pause")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_accept"):
		_advance()
		get_viewport().set_input_as_handled()


# --- Quick menu --------------------------------------------------------------------------------
# Ren'Py's row under the text box: Back, History, Skip, Auto, Save, Q.Save, Q.Load, Prefs.
# Keys: H history, Tab skip, A auto, Page Up / mouse wheel up back, F5 quick save, F9 quick load.

func _build_quick() -> void:
	_quick = HBoxContainer.new()
	_quick.alignment = BoxContainer.ALIGNMENT_CENTER
	_quick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick.add_theme_constant_override("separation", 22)
	add_child(_quick)
	_quick.anchor_left = 0.0
	_quick.anchor_right = 1.0
	_quick.anchor_top = 1.0
	_quick.anchor_bottom = 1.0
	_quick.offset_left = 0.0
	_quick.offset_right = 0.0
	_quick.offset_top = -26.0
	_quick.offset_bottom = -2.0
	for spec in [["back", "Back", false], ["history", "History", false], ["skip", "Skip", true], ["auto", "Auto", true],
			["save", "Save", false], ["qsave", "Q.Save", false], ["qload", "Q.Load", false], ["prefs", "Prefs", false]]:
		var b := Button.new()
		b.text = String(spec[1])
		b.flat = true
		b.toggle_mode = bool(spec[2])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		for sb in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(sb, StyleBoxEmpty.new())
		_qbtns[String(spec[0])] = b
		_quick.add_child(b)
	(_qbtns["back"] as Button).pressed.connect(rollback)
	(_qbtns["history"] as Button).pressed.connect(open_history)
	(_qbtns["skip"] as Button).toggled.connect(func(on: bool): _set_skip(on))
	(_qbtns["auto"] as Button).toggled.connect(func(on: bool): _set_auto(on))
	(_qbtns["save"] as Button).pressed.connect(func(): if _running: open_menu("save"))
	(_qbtns["qsave"] as Button).pressed.connect(quick_save)
	(_qbtns["qload"] as Button).pressed.connect(quick_load)
	(_qbtns["prefs"] as Button).pressed.connect(func(): if _running: open_menu("settings"))
	_style_quick()
	_quick.hide()
	# Top-left bars like Ren'Py's notify and skip indicator: a dark band that fades out to the right.
	var n := _make_banner(70.0)
	_notice = n[0]
	_notice_label = n[1]
	var sk := _make_banner(12.0)
	_skip_banner = sk[0]
	(sk[1] as Label).text = "Skipping  ▸▸▸"


func _style_quick() -> void:
	for id in _qbtns.keys():
		var b: Button = _qbtns[id]
		b.add_theme_color_override("font_color", Color(0.88, 0.9, 0.95, 0.82))
		b.add_theme_color_override("font_focus_color", Color(0.88, 0.9, 0.95, 0.82))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", _quick_accent)
		b.add_theme_color_override("font_hover_pressed_color", _quick_accent)
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		b.add_theme_constant_override("outline_size", 4)


func _accent_from_story() -> Color:
	if story != null and story.menus.get("pause") is Dictionary:
		return Color.from_string(String((story.menus["pause"] as Dictionary).get("accent_color", "#8fd3ff")), Color("#8fd3ff"))
	return Color("#8fd3ff")


func _make_banner(top: float) -> Array:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.anchor_left = 0.0
	root.anchor_right = 0.0
	root.anchor_top = 0.0
	root.anchor_bottom = 0.0
	root.offset_left = 0.0
	root.offset_right = 460.0
	root.offset_top = top
	root.offset_bottom = top + 46.0
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.78), Color(0, 0, 0, 0.0)])
	g.offsets = PackedFloat32Array([0.55, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 8
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 20)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 22.0
	root.hide()
	return [root, l]


## Top-left message that fades out ("Quick saved.").
func _notify(text: String) -> void:
	if _notice == null:
		return
	_notice_label.text = text
	_notice.modulate.a = 1.0
	_notice.show()
	if _notice_tween != null:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(2.6)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.5)
	_notice_tween.tween_callback(_notice.hide)


func _process(delta: float) -> void:
	if _quick == null or Engine.is_editor_hint():
		return
	var show_it := quick_menu and _running and not menu_open
	_quick.visible = show_it
	if not show_it:
		return
	_quick_t += delta
	if _quick_t >= 0.2:
		_quick_t = 0.0
		(_qbtns["back"] as Button).disabled = not can_rollback()
		(_qbtns["qload"] as Button).disabled = not _Save.exists(_Save.QUICK)


# --- Back (rollback) ---------------------------------------------------------------------------

func _push_rollback() -> void:
	if _no_push:
		_no_push = false
		return
	_rollback.append(capture_state())
	if _rollback.size() > _ROLLBACK_MAX:
		_rollback.pop_front()


func can_rollback() -> bool:
	return _running and not menu_open and _rollback.size() >= 2


## Goes back one line (or one choice), with the stage, variables and history as they were.
func rollback() -> void:
	if not can_rollback():
		return
	_set_skip(false)
	_rollback.pop_back()
	var prev: Dictionary = (_rollback.back() as Dictionary).duplicate(true)
	_no_push = true
	_keep_rollback = true
	var res: Dictionary = load_state(prev)
	if not bool(res["ok"]):
		_no_push = false
		_keep_rollback = false
		_notify("Could not go back: %s" % res["error"])


# --- History -----------------------------------------------------------------------------------

func _log_add(who: String, text: String) -> void:
	var ch: Dictionary = story.characters.get(who, {}) if story != null else {}
	_log.append({"name": String(ch.get("name", who)), "color": String(ch.get("color", "#ffffff")), "text": text})
	while _log.size() > _LOG_MAX:
		_log.pop_front()


func open_history() -> void:
	if not _running or menu_open:
		return
	var built: Dictionary = _Styles.build_history(_style_set, _log, close_history)
	_hist = built["root"]
	add_child(_hist)
	_hist.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sc: ScrollContainer = built["scroll"]
	await get_tree().process_frame
	if is_instance_valid(sc):
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


func close_history() -> void:
	if _hist != null and is_instance_valid(_hist):
		_hist.queue_free()
	_hist = null
	_resume_timers()


# --- Skip and Auto -----------------------------------------------------------------------------

func _seen_key() -> String:
	return "%s:%d" % [_cur_scene, _cur_event]


func _set_skip(on: bool) -> void:
	if on and not _running:
		on = false
	var was := _skipping
	_skipping = on
	if on:
		_set_auto(false)
	if _qbtns.has("skip"):
		(_qbtns["skip"] as Button).set_pressed_no_signal(on)
	if _skip_banner != null:
		_skip_banner.visible = on
	if on and _waiting and not menu_open:
		_seen[_seen_key()] = true
		_skip_kick()
	if was and not on:
		_save_seen()


func _set_auto(on: bool) -> void:
	if on and not _running:
		on = false
	_auto = on
	if on and _skipping:
		_set_skip(false)
	if _qbtns.has("auto"):
		(_qbtns["auto"] as Button).set_pressed_no_signal(on)
	if on and _waiting and not _typing and not menu_open:
		_auto_kick()


func _skip_kick() -> void:
	var gen := _gen
	await get_tree().create_timer(0.06).timeout
	if _skipping and _waiting and gen == _gen and not menu_open:
		if _typing_tween != null:
			_typing_tween.kill()
		_typing = false
		_text.visible_ratio = 1.0
		_waiting = false
		_hint.visible = false
		_advanced.emit()


func _auto_kick() -> void:
	_auto_token += 1
	var token := _auto_token
	var gen := _gen
	var delay := auto_delay + float(_text.get_total_character_count()) * 0.02
	await get_tree().create_timer(delay).timeout
	if _auto and token == _auto_token and gen == _gen and _waiting and not _typing and not menu_open:
		_advance()


## After a menu or History closes, Skip and Auto carry on.
func _resume_timers() -> void:
	if not _running or _waiting == false or menu_open:
		return
	if _skipping:
		_skip_kick()
	elif _auto and not _typing:
		_auto_kick()


func _load_seen() -> void:
	_seen = {}
	if not FileAccess.file_exists(_SEEN_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(_SEEN_PATH))
	if data is Dictionary and (data as Dictionary).get(story_path) is Dictionary:
		_seen = ((data as Dictionary)[story_path] as Dictionary).duplicate()


func _save_seen() -> void:
	if not _seen_dirty:
		return
	_seen_dirty = false
	var data := {}
	if FileAccess.file_exists(_SEEN_PATH):
		var old = JSON.parse_string(FileAccess.get_file_as_string(_SEEN_PATH))
		if old is Dictionary:
			data = old
	data[story_path] = _seen
	var f := FileAccess.open(_SEEN_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _exit_tree() -> void:
	_save_seen()


# --- Q.Save / Q.Load ---------------------------------------------------------------------------

func quick_save() -> void:
	if not _running or menu_open:
		return
	var res: Dictionary = save_to_slot(_Save.QUICK)
	_notify("Quick saved." if bool(res["ok"]) else "Could not quick save: %s" % res["error"])


func quick_load() -> void:
	if menu_open:
		return
	if not _Save.exists(_Save.QUICK):
		_notify("There is no quick save yet.")
		return
	var res: Dictionary = await load_from_slot(_Save.QUICK)
	_notify("Quick loaded." if bool(res["ok"]) else "Could not quick load: %s" % res["error"])


# --- Interface -------------------------------------------------------------------------------

func _build_ui() -> void:
	_bg_color = ColorRect.new()
	_bg_color.color = Color("#10131c")
	_fill(_bg_color)

	_bg_back = _make_bg()
	_bg_front = _make_bg()

	_stage = Control.new()
	_fill(_stage)

	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.88)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	_box.add_theme_stylebox_override("panel", style)
	add_child(_box)
	_box.anchor_left = 0.04
	_box.anchor_right = 0.96
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = 0.0
	_box.offset_right = 0.0
	_box.offset_top = -(textbox_height + 24.0)
	_box.offset_bottom = -24.0
	_box.hide()

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(vbox)

	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(_name_label)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("normal_font_size", 22)
	_text.add_theme_font_size_override("bold_font_size", 22)
	vbox.add_child(_text)

	_hint = Label.new()
	_hint.text = "▼"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = false
	vbox.add_child(_hint)

	_choices_root = CenterContainer.new()
	_choices_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_choices_root)
	_choices_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choices_root.hide()
	_choices = VBoxContainer.new()
	_choices.custom_minimum_size = Vector2(520, 0)
	_choices.add_theme_constant_override("separation", 12)
	_choices_root.add_child(_choices)

	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.add_theme_color_override("font_color", Color("#ffd6e3"))
	_toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast_label.add_theme_constant_override("outline_size", 6)
	add_child(_toast_label)
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_toast_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_label.offset_top = 18.0
	_toast_label.offset_right = -22.0
	_toast_label.hide()

	_music = AudioStreamPlayer.new()
	add_child(_music)
	_sfx = AudioStreamPlayer.new()
	add_child(_sfx)


func _fill(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _make_bg() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fill(r)
	return r
