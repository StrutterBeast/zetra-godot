@tool
extends RefCounted
## Inspector sections the VN Builder gained in v2.13.0: relationship events and character settings,
## 3D model characters (with a live preview) and the menu screen designer. Kept in its own file so the
## builder stays readable. `ed` is the builder editor; this file only calls its field helpers.

const Story := preload("vn_story.gd")
const Relations := preload("vn_relations.gd")
const ModelView := preload("vn_model_view.gd")
const Menus := preload("vn_menus.gd")

const MODEL_FILTERS := ["*.glb, *.gltf, *.fbx, *.tscn, *.scn ; 3D models"]
const IMAGE_AND_MODEL_FILTERS := ["*.png, *.jpg, *.jpeg, *.webp, *.svg, *.glb, *.gltf, *.fbx, *.tscn, *.scn ; Images and 3D models"]
const MENU_DIR := "res://vn/menus"

## Buttons of each screen, for the label / hide editors: [id, default label]
const NAV_BUTTONS := [["save", "Save game"], ["load", "Load game"], ["relationships", "Relationships"], ["settings", "Settings"], ["title", "Main menu"], ["quit", "Quit"], ["back", "Return"]]
const MENU_BUTTONS := {
	"title": [["new_game", "Start"], ["continue", "Continue"], ["load", "Load game"], ["settings", "Settings"], ["quit", "Quit"]],
	"pause": [["resume", "Resume"], ["save", "Save game"], ["load", "Load game"], ["relationships", "Relationships"], ["settings", "Settings"], ["title", "Main menu"], ["quit", "Quit"]],
	"save": NAV_BUTTONS,
	"load": NAV_BUTTONS,
	"relationships": NAV_BUTTONS,
	"settings": NAV_BUTTONS,
}

var ed
var _preview_view: ModelView = null


func _init(editor) -> void:
	ed = editor


func _range(value: float, lo: float, hi: float, step: float, callback: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.value = value
	sb.value_changed.connect(callback)
	return sb


func _plain(values: Array, labels: Dictionary = {}) -> Array:
	var out := []
	for v in values:
		out.append([v, String(labels.get(v, v))])
	return out


# --- Relationship event --------------------------------------------------------------------------

func inspect_relationship_event(e: Dictionary) -> void:
	var kind := String(e.get("kind", "love"))
	ed._add_field("Character", ed._option_button(ed._character_items(false), String(e.get("who", "")), ed._set_event_field.bind(e, "who", false)))
	var kinds: Array = []
	for k in Relations.KINDS:
		kinds.append([k, Relations.kind_label(k)])
	kinds.append(["status", "Status (dating, engaged, married ...)"])
	ed._add_field("What changes", ed._option_button(kinds, kind, _set_kind.bind(e)))
	if kind == "status":
		var statuses: Array = []
		for st in Relations.STATUSES:
			statuses.append([st, Relations.status_label(st)])
		ed._add_field("Becomes", ed._option_button(statuses, String(e.get("value", "friend")), ed._set_event_field.bind(e, "value", false)))
		var tip := Label.new()
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.text = "Married and engaged make this character the player's partner (player.partner). Divorced, separated or any other status clears it. Test it in dialogue with: rel.%s.married" % String(e.get("who", "id"))
		ed._inspector.add_child(tip)
	else:
		ed._add_field("Operation", ed._option_button(_plain(Relations.OPS), String(e.get("op", "+=")), ed._set_event_field.bind(e, "op", false)))
		ed._add_field("Amount (0 to 100 total)", _range(float(String(e.get("value", "5")).to_float()), 0.0, 100.0, 1.0, _set_amount.bind(e)))
		var tip2 := Label.new()
		tip2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip2.text = "Read it anywhere: {rel.%s.%s} in text, or a condition like rel.%s.%s >= 30." % [String(e.get("who", "id")), kind, String(e.get("who", "id")), kind]
		ed._inspector.add_child(tip2)


func _set_kind(value: String, e: Dictionary) -> void:
	e["kind"] = value
	e["value"] = "friend" if value == "status" else "5"
	if value != "status" and not Relations.OPS.has(String(e.get("op", ""))):
		e["op"] = "+="
	ed._mark_dirty()
	ed._update_event_row()
	ed._show_event_inspector.call_deferred()


func _set_amount(value: float, e: Dictionary) -> void:
	e["value"] = str(int(value)) if is_equal_approx(value, round(value)) else str(value)
	ed._mark_dirty()
	ed._update_event_row()


# --- Character: relationship + 3D model --------------------------------------------------------

func character_sections(id: String, ch: Dictionary) -> void:
	_relationship_section(id, ch)
	_model_section(id, ch)


func _relationship_section(_id: String, ch: Dictionary) -> void:
	ed._inspector.add_child(ed._make_header("Relationship"))
	var tracked := Relations.is_tracked(ch)
	var check := CheckButton.new()
	check.text = "Track love, trust, friendship, rivalry, jealousy and marriage"
	check.button_pressed = tracked
	check.toggled.connect(_on_track_toggled.bind(ch, _id))
	ed._inspector.add_child(check)
	if not tracked:
		return
	var block: Dictionary = ch["relationship"]
	var statuses: Array = []
	for st in Relations.STATUSES:
		statuses.append([st, Relations.status_label(st)])
	ed._add_field("Starting status", ed._option_button(statuses, String(block.get("status", "stranger")), _set_block.bind(block, "status")))
	for kind in Relations.KINDS:
		ed._add_field("Starting %s" % Relations.kind_label(kind).to_lower(), _range(float(block.get(kind, 0)), 0.0, 100.0, 1.0, _set_block.bind(block, kind)))


func _on_track_toggled(on: bool, ch: Dictionary, id: String) -> void:
	if on:
		if not (ch.get("relationship") is Dictionary):
			ch["relationship"] = Relations.default_block()
		ch["relationship"]["enabled"] = true
	elif ch.get("relationship") is Dictionary:
		ch["relationship"]["enabled"] = false
	ed._mark_dirty()
	ed._show_character_inspector.call_deferred(id)


func _set_block(value, block: Dictionary, key: String) -> void:
	block[key] = int(value) if typeof(value) == TYPE_FLOAT else value
	ed._mark_dirty()


func _model_section(id: String, ch: Dictionary) -> void:
	ed._inspector.add_child(ed._make_header("3D model (optional)"))
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = ("Use one .glb / .gltf / .fbx / .tscn model for this whole character. Its expressions then name an animation or a blend shape " +
		"(Talk|Smile plays Talk and sets the Smile shape). An expression can also hold its own model path instead of an image.")
	ed._inspector.add_child(hint)
	var box := VBoxContainer.new()
	var row := HBoxContainer.new()
	box.add_child(row)
	var edit := LineEdit.new()
	edit.text = String(ch.get("model", ""))
	edit.placeholder_text = "res://models/character.fbx"
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var setter := _set_model_path.bind(ch, id)
	edit.text_submitted.connect(setter)
	edit.focus_exited.connect(_on_model_blur.bind(edit, setter))
	row.add_child(edit)
	row.add_child(ed._make_button("…", ed._browse.bind(edit, MODEL_FILTERS, setter), "Pick a 3D model"))
	ed._add_field("Model file", box)
	var path := String(ch.get("model", ""))
	if path == "":
		# Models given per expression still deserve a preview of the first one.
		for k in ch["expressions"].keys():
			if Story.is_model_path(String(ch["expressions"][k])):
				path = String(ch["expressions"][k])
				break
	if path == "" or not Story.is_model_path(path):
		return
	ed._add_field("Zoom (1 = fit the whole model)", _range(float(ch.get("model_scale", 1.0)), 0.2, 4.0, 0.05, _set_model_number.bind(ch, "model_scale")))
	ed._add_field("Turn (degrees)", _range(float(ch.get("model_yaw", 0.0)), -180.0, 180.0, 5.0, _set_model_number.bind(ch, "model_yaw")))

	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(0, 320)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_view = ModelView.new()
	holder.add_child(_preview_view)
	ed._inspector.add_child(holder)
	holder.resized.connect(_refit_preview)
	var ok := _preview_view.show_model(path, float(ch.get("model_scale", 1.0)), float(ch.get("model_yaw", 0.0)))
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ed._inspector.add_child(info)
	if not ok:
		info.text = _preview_view.load_error
		return
	var anims := _preview_view.animation_names()
	var shapes := _preview_view.blend_shape_names()
	info.text = "Animations: %s\nBlend shapes: %s" % [", ".join(anims) if not anims.is_empty() else "(none)", ", ".join(shapes) if not shapes.is_empty() else "(none)"]
	# Per expression: which animation / shape it uses (empty = the expression's own name).
	if not (ch.get("animations") is Dictionary):
		ch["animations"] = {}
	var mapping: Dictionary = ch["animations"]
	for key in ch["expressions"].keys():
		var le := LineEdit.new()
		le.text = String(mapping.get(key, ""))
		le.placeholder_text = String(key)
		le.text_changed.connect(_set_mapping.bind(mapping, String(key)))
		var try_btn: Button = ed._make_button("Show", _preview_expression.bind(String(key), mapping), "Try it in the preview")
		var line := HBoxContainer.new()
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(le)
		line.add_child(try_btn)
		ed._add_field("Expression '%s' plays" % key, line)


func _refit_preview() -> void:
	if is_instance_valid(_preview_view):
		_preview_view.refit()


func _preview_expression(key: String, mapping: Dictionary) -> void:
	if is_instance_valid(_preview_view):
		_preview_view.apply_expression(key, mapping)


func _set_mapping(value: String, mapping: Dictionary, key: String) -> void:
	if value.strip_edges() == "":
		mapping.erase(key)
	else:
		mapping[key] = value
	ed._mark_dirty()


func _on_model_blur(edit: LineEdit, setter: Callable) -> void:
	if is_instance_valid(edit):
		setter.call(edit.text)


func _set_model_path(value: String, ch: Dictionary, id: String) -> void:
	value = value.strip_edges()
	if value == String(ch.get("model", "")):
		return
	if value == "":
		ch.erase("model")
	else:
		ch["model"] = value
	ed._mark_dirty()
	ed._show_character_inspector.call_deferred(id)


func _set_model_number(value: float, ch: Dictionary, key: String) -> void:
	ch[key] = value
	ed._mark_dirty()
	if is_instance_valid(_preview_view):
		_preview_view.show_model(_preview_view.model_path, float(ch.get("model_scale", 1.0)), float(ch.get("model_yaw", 0.0)))


# --- Menu screens ------------------------------------------------------------------------------

func story_sections() -> void:
	ed._inspector.add_child(ed._make_header("Relationships"))
	var tracked := 0
	for id in ed._story.characters.keys():
		if Relations.is_tracked(ed._story.characters[id]):
			tracked += 1
	var rel := Label.new()
	rel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rel.text = "%d of %d characters track relationships. Turn it on in a character, change it with a Relationship event, and read it as rel.<id>.love, rel.<id>.married and so on." % [tracked, ed._story.characters.size()]
	ed._inspector.add_child(rel)
	ed._inspector.add_child(ed._make_header("Menu screens"))
	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.text = "Players open the pause menu with Esc. Design each screen here, preview it, or save it as its own scene to edit further."
	ed._inspector.add_child(tip)
	for kind in Menus.SCREENS:
		var mark := " (customised)" if ed._story.menus.get(kind) is Dictionary and not (ed._story.menus[kind] as Dictionary).is_empty() else ""
		ed._inspector.add_child(ed._make_button("%s%s" % [Menus.SCREEN_LABELS[kind], mark], show_menu_inspector.bind(kind)))


func _cfg(kind: String) -> Dictionary:
	if not (ed._story.menus.get(kind) is Dictionary):
		ed._story.menus[kind] = {}
	return ed._story.menus[kind]


func show_menu_inspector(kind: String) -> void:
	ed._clear_inspector()
	var cfg := _cfg(kind)
	ed._inspector.add_child(ed._make_header(String(Menus.SCREEN_LABELS[kind])))
	ed._add_field("Heading (empty = default)", ed._line_edit(String(cfg.get("title", "")), _set_cfg.bind(kind, "title")))
	ed._add_field("Sub heading", ed._line_edit(String(cfg.get("subtitle", "")), _set_cfg.bind(kind, "subtitle")))
	ed._add_path_field("Background image (empty = colour)", String(cfg.get("background", "")), ed.IMAGE_FILTERS, cfg, "background", true)
	ed._add_field("Background colour", ed._color_button(String(cfg.get("background_color", "#0b0d14")), _set_cfg.bind(kind, "background_color")))
	ed._add_field("Panel colour", ed._color_button(String(cfg.get("panel_color", "#141824")), _set_cfg.bind(kind, "panel_color")))
	ed._add_field("Accent colour", ed._color_button(String(cfg.get("accent_color", "#8fd3ff")), _set_cfg.bind(kind, "accent_color")))
	ed._add_field("Text colour", ed._color_button(String(cfg.get("text_color", "#f2f4f8")), _set_cfg.bind(kind, "text_color")))
	ed._add_field("Text size", _range(float(cfg.get("font_size", 22)), 12.0, 48.0, 1.0, _set_cfg.bind(kind, "font_size")))
	ed._inspector.add_child(ed._make_header("Buttons"))
	var labels: Dictionary = cfg["labels"] if cfg.get("labels") is Dictionary else {}
	var hidden: Array = cfg["hide"] if cfg.get("hide") is Array else []
	for b in MENU_BUTTONS[kind]:
		var id := String(b[0])
		var row := HBoxContainer.new()
		var le := LineEdit.new()
		le.text = String(labels.get(id, ""))
		le.placeholder_text = String(b[1])
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(_set_label.bind(kind, id))
		row.add_child(le)
		if id != "back" and id != "resume":
			var show_box := CheckBox.new()
			show_box.text = "show"
			show_box.button_pressed = not hidden.has(id)
			show_box.toggled.connect(_set_shown.bind(kind, id))
			row.add_child(show_box)
		ed._add_field(id, row)
	var bar := HBoxContainer.new()
	bar.add_child(ed._make_button("Preview", preview.bind(kind), "Show how this screen looks (nothing is saved or quit)"))
	bar.add_child(ed._make_button("Save as scene", save_scene.bind(kind), "Write res://vn/menus/%s_menu.tscn; the player then uses that scene for this screen" % kind))
	bar.add_child(ed._make_button("Reset", reset_menu.bind(kind), "Back to the default look"))
	ed._inspector.add_child(bar)
	if String(cfg.get("scene", "")) != "":
		var scene_row := HBoxContainer.new()
		var l := Label.new()
		l.text = "Uses scene: %s" % String(cfg["scene"])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		scene_row.add_child(l)
		scene_row.add_child(ed._make_button("Stop using", _stop_scene.bind(kind)))
		ed._inspector.add_child(scene_row)
	ed._inspector.add_child(ed._make_button("◀ Back to story", ed._show_story_inspector))


func _set_cfg(value, kind: String, key: String) -> void:
	var cfg := _cfg(kind)
	if (typeof(value) == TYPE_STRING and String(value) == "") :
		cfg.erase(key)
	elif typeof(value) == TYPE_FLOAT:
		cfg[key] = int(value) if is_equal_approx(value, round(value)) else value
	else:
		cfg[key] = value
	ed._mark_dirty()


func _set_label(value: String, kind: String, id: String) -> void:
	var cfg := _cfg(kind)
	var labels: Dictionary = cfg["labels"] if cfg.get("labels") is Dictionary else {}
	if value.strip_edges() == "":
		labels.erase(id)
	else:
		labels[id] = value
	if labels.is_empty():
		cfg.erase("labels")
	else:
		cfg["labels"] = labels
	ed._mark_dirty()


func _set_shown(shown: bool, kind: String, id: String) -> void:
	var cfg := _cfg(kind)
	var hidden: Array = cfg["hide"] if cfg.get("hide") is Array else []
	if shown:
		hidden.erase(id)
	elif not hidden.has(id):
		hidden.append(id)
	if hidden.is_empty():
		cfg.erase("hide")
	else:
		cfg["hide"] = hidden
	ed._mark_dirty()


func reset_menu(kind: String) -> void:
	ed._story.menus.erase(kind)
	ed._mark_dirty()
	show_menu_inspector(kind)


func _stop_scene(kind: String) -> void:
	_cfg(kind).erase("scene")
	ed._mark_dirty()
	show_menu_inspector(kind)


func preview(kind: String) -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Preview: %s" % Menus.SCREEN_LABELS[kind]
	dlg.ok_button_text = "Close"
	var host := Control.new()
	host.custom_minimum_size = Vector2(940, 560)
	dlg.add_child(host)
	var m = Menus.create(kind, null, "", _cfg(kind).duplicate(true))
	m.preview = true
	m.preview_story = ed._story
	host.add_child(m)
	ed.add_child(dlg)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered(Vector2i(980, 640))


## Writes a scene holding just this screen. The player uses it from then on (menus[kind].scene).
func save_scene(kind: String) -> void:
	if not _write_scene(kind):
		return
	ed._mark_dirty()
	EditorInterface.get_resource_filesystem().scan()
	ed._set_status("Saved %s/%s_menu.tscn. The player uses it for this screen now." % [MENU_DIR, kind])
	show_menu_inspector(kind)


## Writes res://vn/menus/<kind>_menu.tscn and points menus[kind].scene at it. No refresh, no status.
func _write_scene(kind: String) -> bool:
	DirAccess.make_dir_recursive_absolute(MENU_DIR)
	var path := "%s/%s_menu.tscn" % [MENU_DIR, kind]
	var cfg := _cfg(kind).duplicate(true)
	cfg.erase("scene")
	var node := Control.new()
	node.set_script(load("res://addons/zetra_blue/vn/vn_menus.gd"))
	node.name = String(Menus.SCREEN_LABELS[kind]).replace(" ", "")
	node.set("screen", kind)
	node.set("config_json", JSON.stringify(cfg, "\t"))
	var packed := PackedScene.new()
	var err := packed.pack(node)
	node.free()
	if err == OK:
		err = ResourceSaver.save(packed, path)
	if err != OK:
		ed._set_status("Could not save %s (error %d)." % [path, err], true)
		return false
	_cfg(kind)["scene"] = path
	return true


# --- Menu screens (made by the Build button) -----------------------------------------------

## Every screen the Build button makes: the main menu and all the screens attached to it.
const ALL_SCREENS: Array[String] = ["title", "pause", "save", "load", "settings", "relationships"]
## Look settings the other screens inherit from the main menu when they have none of their own.
const SHARED_LOOK := ["background", "background_color", "panel_color", "accent_color", "text_color", "font_size"]


## Writes the main menu and the pause, save, load, settings and relationships screens as scenes and points
## the story at them. Scenes made here are rewritten from the settings each time; a scene you pointed a
## screen at yourself (outside res://vn/menus/) is left alone. Returns how many screens were written.
func make_menus() -> int:
	var title_cfg := _cfg("title")
	var made := 0
	for kind in ALL_SCREENS:
		var cfg := _cfg(kind)
		var existing := String(cfg.get("scene", ""))
		if existing != "" and not existing.begins_with(MENU_DIR) and FileAccess.file_exists(existing):
			continue
		for key in SHARED_LOOK:
			if title_cfg.has(key) and not cfg.has(key):
				cfg[key] = title_cfg[key]
		if _write_scene(kind):
			made += 1
	if made > 0:
		ed._mark_dirty()
		EditorInterface.get_resource_filesystem().scan()
	return made
