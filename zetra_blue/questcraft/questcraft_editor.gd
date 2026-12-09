@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## QuestCraft (Zetra Green > Assets): design quests without code.
##
## A quest has a title, description, optional prerequisites, one or more objectives (kill / collect / talk /
## reach / your own kind), rewards and a few switches. QuestCraft saves them in res://questcraft/quests.json
## and, on Build, writes a small runtime into your project: the autoload QuestLog (start, report, complete,
## save and load) and a quest tracker HUD node. They need no addon, so they export with your game.

const OUT := "res://questcraft"
const DATA_PATH := "res://questcraft/quests.json"
const SRC := "res://addons/zetra_blue/questcraft/runtime/%s.gd.tpl"
const KINDS := ["kill", "collect", "talk", "reach", "custom"]
const CATEGORIES := ["Main", "Side", "Daily", "Hidden"]

var _quests: Dictionary = {}
var _order: Array = []
var _cur := ""
var _dirty := false
var _building := false          # true while the form is being filled (so it does not write back)
var _list: ItemList
var _filter: LineEdit
var _form: VBoxContainer
var _id: LineEdit
var _title: LineEdit
var _desc: TextEdit
var _cat: OptionButton
var _giver: LineEdit
var _prereq: LineEdit
var _auto: CheckBox
var _repeat: CheckBox
var _hidden: CheckBox
var _obj_box: VBoxContainer
var _gold: SpinBox
var _xp: SpinBox
var _items: LineEdit
var _status: Label


func _get_id() -> String:
	return "questcraft"


func _get_title() -> String:
	return "QuestCraft"


func _get_icon_name() -> String:
	return "Bookmark"


# --- data -------------------------------------------------------------------------------------------

func _load() -> void:
	_quests = {}
	_order = []
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary and (parsed as Dictionary).get("quests") is Dictionary:
			_quests = (parsed as Dictionary)["quests"]
			_order = (parsed as Dictionary).get("order", _quests.keys())
	for id in _quests:
		if not _order.has(id):
			_order.append(id)


func _save_file() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(DATA_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % DATA_PATH)
		return false
	f.store_string(JSON.stringify({"version": 1, "quests": _quests, "order": _order}, "\t"))
	f.close()
	_dirty = false
	return true


func _save_changes() -> void:
	if _dirty:
		_save_file()


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


# --- UI ---------------------------------------------------------------------------------------------

func _register() -> void:
	_load()
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	split.add_child(left)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Search quests"
	_filter.text_changed.connect(_on_filter)
	left.add_child(_filter)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_pick)
	left.add_child(_list)
	var lrow := HBoxContainer.new()
	left.add_child(lrow)
	lrow.add_child(_btn("New", _new_quest))
	lrow.add_child(_btn("Duplicate", _duplicate))
	lrow.add_child(_btn("Delete", _delete))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override("separation", 8)
	scroll.add_child(_form)
	_build_form()

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	bar.add_child(_btn("Check quests", _validate))
	bar.add_child(_btn("Build runtime", _build))
	bar.add_child(_btn("Save", _save_pressed))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_refresh_list()
	if _order.size() > 0:
		_list.select(0)
		_on_pick(0)
	else:
		_set_form_enabled(false)


func _open(_extra = null) -> void:
	pass


func _save_pressed() -> void:
	_write_back()
	_say("Saved." if _save_file() else "Not saved.")


func _on_filter(_t: String) -> void:
	_refresh_list()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_form.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(130, 0)
	row.add_child(l)
	return row


func _field(text: String, tip := "") -> LineEdit:
	var row := _row(text)
	var le := LineEdit.new()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = tip
	le.text_changed.connect(func(_t): _write_back())
	row.add_child(le)
	return le


func _build_form() -> void:
	_id = _field("Id", "Short name used in code, like find_key. Letters, digits and underscores.")
	_id.text_submitted.connect(func(_t): _rename())
	_id.focus_exited.connect(_rename)
	_title = _field("Title")
	var drow := _row("Description")
	_desc = TextEdit.new()
	_desc.custom_minimum_size = Vector2(0, 80)
	_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc.text_changed.connect(_write_back)
	drow.add_child(_desc)
	var crow := _row("Category")
	_cat = OptionButton.new()
	for c in CATEGORIES:
		_cat.add_item(c)
	_cat.item_selected.connect(func(_i): _write_back())
	crow.add_child(_cat)
	_giver = _field("Quest giver", "Who gives it (free text, for your own use).")
	_prereq = _field("Needs quests done", "Comma separated quest ids that must be completed first.")
	_auto = _check("Completes by itself when all objectives are done")
	_repeat = _check("Can be repeated")
	_hidden = _check("Hidden until you start it (not listed as available)")
	var h := Label.new()
	h.text = "Objectives"
	h.add_theme_font_size_override("font_size", 18)
	_form.add_child(h)
	_obj_box = VBoxContainer.new()
	_form.add_child(_obj_box)
	_form.add_child(_btn("+ Add objective", _add_objective))
	var h2 := Label.new()
	h2.text = "Rewards (your game decides what they do: connect to quest_completed)"
	h2.add_theme_font_size_override("font_size", 18)
	_form.add_child(h2)
	var grow := _row("Gold")
	_gold = _spin()
	grow.add_child(_gold)
	var xrow := _row("XP")
	_xp = _spin()
	xrow.add_child(_xp)
	_items = _field("Items", "Comma separated, like potion:2, key:1")


func _check(text: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.toggled.connect(func(_on): _write_back())
	_form.add_child(cb)
	return cb


func _spin() -> SpinBox:
	var s := SpinBox.new()
	s.max_value = 1000000
	s.value_changed.connect(func(_v): _write_back())
	return s


func _set_form_enabled(on: bool) -> void:
	_form.visible = on


func _refresh_list() -> void:
	_list.clear()
	var f := _filter.text.to_lower()
	for id in _order:
		var q: Dictionary = _quests[id]
		var text := "%s  (%s)" % [q.get("title", id), id]
		if f == "" or text.to_lower().contains(f):
			var i := _list.add_item(text)
			_list.set_item_metadata(i, id)


func _on_pick(i: int) -> void:
	_cur = String(_list.get_item_metadata(i))
	_fill()


func _fill() -> void:
	if not _quests.has(_cur):
		_set_form_enabled(false)
		return
	_set_form_enabled(true)
	_building = true
	var q: Dictionary = _quests[_cur]
	_id.text = _cur
	_title.text = String(q.get("title", ""))
	_desc.text = String(q.get("description", ""))
	_cat.select(maxi(0, CATEGORIES.find(String(q.get("category", "Main")))))
	_giver.text = String(q.get("giver", ""))
	_prereq.text = ", ".join(PackedStringArray(q.get("prereq", [])))
	_auto.button_pressed = bool(q.get("auto_complete", true))
	_repeat.button_pressed = bool(q.get("repeatable", false))
	_hidden.button_pressed = bool(q.get("hidden", false))
	var r: Dictionary = q.get("rewards", {})
	_gold.value = float(r.get("gold", 0))
	_xp.value = float(r.get("xp", 0))
	_items.text = String(r.get("items_text", ""))
	for c in _obj_box.get_children():
		c.queue_free()
	for o in (q.get("objectives", []) as Array):
		_add_objective_row(o)
	_building = false


func _add_objective_row(o: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_obj_box.add_child(row)
	var kind := OptionButton.new()
	for k in KINDS:
		kind.add_item(k)
	kind.select(maxi(0, KINDS.find(String(o.get("kind", "kill")))))
	kind.item_selected.connect(func(_i): _write_back())
	row.add_child(kind)
	var target := LineEdit.new()
	target.placeholder_text = "target id (slime, herb, elder...)"
	target.text = String(o.get("target", ""))
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.text_changed.connect(func(_t): _write_back())
	row.add_child(target)
	var amount := SpinBox.new()
	amount.min_value = 1
	amount.max_value = 9999
	amount.value = float(o.get("amount", 1))
	amount.value_changed.connect(func(_v): _write_back())
	row.add_child(amount)
	var text := LineEdit.new()
	text.placeholder_text = "text shown (optional)"
	text.text = String(o.get("text", ""))
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text_changed.connect(func(_t): _write_back())
	row.add_child(text)
	var del := Button.new()
	del.text = "x"
	del.pressed.connect(_del_objective.bind(row))
	row.add_child(del)


func _del_objective(row: Control) -> void:
	row.queue_free()
	_write_back.call_deferred()


func _add_objective() -> void:
	_add_objective_row({})
	_write_back.call_deferred()


## Reads the form back into the quest dictionary.
func _write_back() -> void:
	if _building or not _quests.has(_cur):
		return
	var q: Dictionary = _quests[_cur]
	q["title"] = _title.text
	q["description"] = _desc.text
	q["category"] = CATEGORIES[_cat.selected]
	q["giver"] = _giver.text
	q["prereq"] = _split(_prereq.text)
	q["auto_complete"] = _auto.button_pressed
	q["repeatable"] = _repeat.button_pressed
	q["hidden"] = _hidden.button_pressed
	var objectives: Array = []
	for row in _obj_box.get_children():
		if row.is_queued_for_deletion():
			continue
		var parts := row.get_children()
		objectives.append({"kind": KINDS[(parts[0] as OptionButton).selected], "target": (parts[1] as LineEdit).text.strip_edges(),
				"amount": int((parts[2] as SpinBox).value), "text": (parts[3] as LineEdit).text})
	q["objectives"] = objectives
	q["rewards"] = {"gold": int(_gold.value), "xp": int(_xp.value), "items": _items_dict(_items.text), "items_text": _items.text}
	_dirty = true
	var idx := _order.find(_cur)
	if idx >= 0 and idx < _list.item_count:
		_list.set_item_text(idx, "%s  (%s)" % [_title.text, _cur])


func _split(t: String) -> Array:
	var out: Array = []
	for p in t.split(","):
		if p.strip_edges() != "":
			out.append(p.strip_edges())
	return out


func _items_dict(t: String) -> Dictionary:
	var d := {}
	for p in t.split(","):
		var bits := p.strip_edges().split(":")
		if bits[0] != "":
			d[bits[0]] = int(bits[1]) if bits.size() > 1 else 1
	return d


func _clean_id(t: String) -> String:
	var out := ""
	for c in t.strip_edges().to_lower().replace(" ", "_"):
		if c == "_" or (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out


func _rename() -> void:
	if _building or not _quests.has(_cur):
		return
	var new_id := _clean_id(_id.text)
	if new_id == "" or new_id == _cur:
		_id.text = _cur
		return
	if _quests.has(new_id):
		_say("A quest called '%s' already exists." % new_id)
		_id.text = _cur
		return
	_quests[new_id] = _quests[_cur]
	_quests.erase(_cur)
	_order[_order.find(_cur)] = new_id
	for q in _quests.values():
		var pr: Array = q.get("prereq", [])
		if pr.has(_cur):
			pr[pr.find(_cur)] = new_id
	_cur = new_id
	_dirty = true
	_refresh_list()
	_say("Renamed. Prerequisites in other quests were updated; check your code for the old id.")


func _new_quest() -> void:
	var n := 1
	while _quests.has("quest_%d" % n):
		n += 1
	var id := "quest_%d" % n
	_quests[id] = {"title": "New quest", "description": "", "category": "Side", "giver": "", "prereq": [], "auto_complete": true,
			"repeatable": false, "hidden": false, "objectives": [{"kind": "kill", "target": "slime", "amount": 3, "text": ""}],
			"rewards": {"gold": 10, "xp": 20, "items": {}, "items_text": ""}}
	_order.append(id)
	_dirty = true
	_filter.text = ""
	_refresh_list()
	_list.select(_order.size() - 1)
	_on_pick(_order.size() - 1)


func _duplicate() -> void:
	if not _quests.has(_cur):
		return
	var n := 2
	while _quests.has("%s_%d" % [_cur, n]):
		n += 1
	var id := "%s_%d" % [_cur, n]
	_quests[id] = (_quests[_cur] as Dictionary).duplicate(true)
	_order.insert(_order.find(_cur) + 1, id)
	_dirty = true
	_refresh_list()


func _delete() -> void:
	if not _quests.has(_cur):
		return
	_quests.erase(_cur)
	_order.erase(_cur)
	_cur = ""
	_dirty = true
	_refresh_list()
	_set_form_enabled(false)


# --- check and build --------------------------------------------------------------------------------

func _validate() -> void:
	_write_back()
	var problems: PackedStringArray = []
	for id in _order:
		var q: Dictionary = _quests[id]
		if String(q.get("title", "")).strip_edges() == "":
			problems.append("%s has no title." % id)
		if (q.get("objectives", []) as Array).is_empty():
			problems.append("%s has no objectives." % id)
		for o in (q.get("objectives", []) as Array):
			if String(o.get("target", "")) == "":
				problems.append("%s has an objective with no target." % id)
		for p in (q.get("prereq", []) as Array):
			if not _quests.has(String(p)):
				problems.append("%s needs '%s' which does not exist." % [id, p])
		if _loops(id, {}):
			problems.append("%s is part of a prerequisite loop, so it can never start." % id)
	_say("All %d quests look fine." % _order.size() if problems.is_empty() else "Found %d problem(s):\n%s" % [problems.size(), "\n".join(problems.slice(0, 10))])


func _loops(id: String, seen: Dictionary) -> bool:
	if seen.has(id):
		return true
	seen[id] = true
	for p in ((_quests.get(id, {}) as Dictionary).get("prereq", []) as Array):
		if _loops(String(p), seen.duplicate()):
			return true
	return false


func _build() -> void:
	_write_back()
	if not _save_file():
		return
	for name_ in ["quest_log", "quest_tracker"]:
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
	ProjectSettings.set_setting("autoload/QuestLog", "*%s/quest_log.gd" % OUT)
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Built: autoload QuestLog and the tracker HUD node are in %s. If QuestLog is not listed in Project Settings, restart Godot once. Use it with QuestLog.start(\"id\") and QuestLog.report(\"kill\", \"slime\")." % OUT)
