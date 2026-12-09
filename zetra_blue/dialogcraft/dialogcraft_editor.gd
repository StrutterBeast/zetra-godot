@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## DialogCraft (Zetra Green > Assets): dialogue, quests and game UI in one place, rebuilt on the Dialogic 2
## model. It is the planned replacement for the MMO and RPG templates (those stay until it is finished).
##
## Like Dialogic 2: timelines (written as text), characters with portraits, a glossary,
## variables, a history log and styles (the look of the dialogue UI). Quests and the quest tracker live
## here too. The top-bar Build button writes res://dialogcraft/dialogs.json, a runtime script and the
## dialogue box, and installs the autoload DialogCraft (same names as before, so existing games keep working). The files
## need no addon, so they export.
##
## Timeline text, one event per line (# starts a comment):
##   hero: Hello {player_name}!        a line of dialogue (no "name:" = narration)
##   - Yes | accept | gold >= 5        choice options (text | label | optional condition), one per line
##   label accept   jump accept   set gold += 5   if gold > 3 -> rich   signal door_open   wait 1.5
##   quest start find_key   quest complete find_key   quest report kill slime   style night   end

const OUT := "res://dialogcraft"
const DATA_PATH := "res://dialogcraft/dialogs.json"
const SRC := "res://addons/zetra_blue/dialogcraft/runtime/%s.gd.tpl"
const RUNTIME := ["dialog_runtime", "dialog_box"]
const OBJ_KINDS := ["kill", "collect", "talk", "reach", "custom"]

const DEFAULT_STYLE := {
	"panel_color": "#141824e6", "text_color": "#f2f4f8", "accent_color": "#8fd3ff",
	"font_size": 22, "box_height": 190, "box_position": "bottom", "chars_per_second": 45,
	"show_portrait": true, "history_key": "H", "quest_key": "J",
}
const DEFAULT_CHARS := "aoi | Aoi | #8fd3ff |\nelder | Elder | #ffd479 |\nnarrator | Narrator | #cccccc |"
const DEFAULT_VARS := "player_name = \"Traveller\"\ngold = 0"
const DEFAULT_QUESTS := "quest find_key | Find the key | The elder lost an old key near the well.\n  collect key 1\n  reward gold 25\n"
const DEFAULT_GLOSSARY := "well | The well | The old village well. The elder says something fell into it."
const DEFAULT_TIMELINE := "# Welcome. Press the Build button, then call DialogCraft.start(\"intro\") in your game.\naoi: Welcome to the village, {player_name}.\nelder: Could you find my old key? It fell into the well.\n- I will help | accept\n- Not now | decline\nlabel accept\nquest start find_key\nelder: Thank you! You will be paid {gold} gold... soon.\nend\nlabel decline\nelder: Come back when you are ready.\nend\n"

var _timelines: Dictionary = {}
var _order: Array = []
var _cur := ""
var _dirty := false
var _loading := false
var _style: Dictionary = {}
var _tl_list: ItemList
var _tl_text: TextEdit
var _new_id: LineEdit
var _chars: TextEdit
var _quests: TextEdit
var _gloss: TextEdit
var _vars: TextEdit
var _style_controls: Dictionary = {}
var _status: Label
var _log: TextEdit
var _pending := {}


func _get_id() -> String:
	return "dialogcraft"


func _get_title() -> String:
	return "DialogCraft"


func _get_icon_name() -> String:
	return "Script"


# --- data -------------------------------------------------------------------------------------------

func _load_data() -> void:
	_timelines = {"intro": DEFAULT_TIMELINE}
	_order = ["intro"]
	_style = DEFAULT_STYLE.duplicate()
	_pending = {"chars": DEFAULT_CHARS, "vars": DEFAULT_VARS, "quests": DEFAULT_QUESTS, "gloss": DEFAULT_GLOSSARY}
	if not FileAccess.file_exists(DATA_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	if not d.has("timeline_text") and d.get("timelines") is Dictionary:
		# Older DialogCraft file (events only): turn each timeline into text so it can be edited.
		var converted := {}
		for tid in (d["timelines"] as Dictionary):
			converted[tid] = _events_to_text(((d["timelines"][tid] as Dictionary).get("events", [])) as Array)
		d["timeline_text"] = converted
		d["order"] = d.get("order", converted.keys())
	if d.get("timeline_text") is Dictionary and not (d["timeline_text"] as Dictionary).is_empty():
		_timelines = d["timeline_text"]
		_order = d.get("order", _timelines.keys())
	if d.get("style") is Dictionary:
		for k in (d["style"] as Dictionary):
			_style[k] = d["style"][k]
	_pending = {
		"chars": String(d.get("characters_text", DEFAULT_CHARS)),
		"vars": String(d.get("variables_text", DEFAULT_VARS)),
		"quests": String(d.get("quests_text", DEFAULT_QUESTS)),
		"gloss": String(d.get("glossary_text", DEFAULT_GLOSSARY)),
	}
	for id in _timelines:
		if not _order.has(id):
			_order.append(id)


## Old events -> timeline text (used once, when an older dialogs.json is opened).
func _events_to_text(events: Array) -> String:
	var out: PackedStringArray = []
	for e in events:
		match String(e.get("type", "")):
			"say":
				out.append(("%s: %s" % [e.get("char", ""), e.get("text", "")]) if String(e.get("char", "")) != "" else String(e.get("text", "")))
			"choice":
				var opts: Array = e.get("options", [])
				if opts.is_empty() and e.has("options_text"):
					opts = parse_options_text(String(e["options_text"]))
				for o in opts:
					var line := "- %s | %s" % [o.get("text", ""), o.get("label", "")]
					if String(o.get("cond", "")) != "":
						line += " | " + String(o["cond"])
					out.append(line)
			"label", "jump":
				out.append("%s %s" % [e["type"], e.get("name", "") if e["type"] == "label" else e.get("label", "")])
			"set":
				out.append("set %s %s %s" % [e.get("var", ""), e.get("op", "="), e.get("value", "")])
			"if":
				out.append("if %s -> %s" % [e.get("cond", ""), e.get("label", "")])
			"signal":
				out.append(("signal %s %s" % [e.get("name", ""), e.get("arg", "")]).strip_edges())
			"wait":
				out.append("wait %s" % e.get("seconds", "1"))
			"quest":
				out.append(("quest %s %s %s" % [e.get("action", "start"), e.get("id", ""), e.get("target", "")]).strip_edges())
			"end":
				out.append("end")
	return "\n".join(out) + "\n"


func parse_options_text(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		if line.strip_edges() == "":
			continue
		var p := line.split("|")
		out.append({"text": p[0].strip_edges(), "label": p[1].strip_edges() if p.size() > 1 else "", "cond": p[2].strip_edges() if p.size() > 2 else ""})
	return out


func _write_project() -> bool:
	var tl_events := {}
	for id in _order:
		tl_events[id] = {"events": parse_timeline(String(_timelines.get(id, ""))).get("events", [])}
	var data := {
		"version": 1, "order": _order, "timeline_text": _timelines, "timelines": tl_events,
		"characters_text": _chars.text, "characters": parse_characters(_chars.text),
		"variables_text": _vars.text, "variables": parse_variables(_vars.text),
		"quests_text": _quests.text, "quests": parse_quests(_quests.text),
		"glossary_text": _gloss.text, "glossary": parse_glossary(_gloss.text),
		"style": _read_style(),
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(DATA_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % DATA_PATH)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	_dirty = false
	return true


func _save_changes() -> void:
	if _dirty and _chars != null:
		_write_project()


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _mark_dirty(_a = null) -> void:
	if not _loading:
		_dirty = true


# --- text formats -----------------------------------------------------------------------------------

## Turns timeline text into events. Returns {"events": [...], "errors": [...]}.
func parse_timeline(text: String) -> Dictionary:
	var events: Array = []
	var errors: PackedStringArray = []
	var options: Array = []
	var n := 0
	for raw in text.split("\n"):
		n += 1
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.begins_with("- "):
			var p := line.substr(2).split("|")
			options.append({"text": p[0].strip_edges(), "label": p[1].strip_edges() if p.size() > 1 else "", "cond": p[2].strip_edges() if p.size() > 2 else ""})
			continue
		if not options.is_empty():
			events.append({"type": "choice", "options": options})
			options = []
		var colon := line.find(":")
		if colon > 0 and line.substr(0, colon).is_valid_identifier():
			events.append({"type": "say", "char": line.substr(0, colon), "text": line.substr(colon + 1).strip_edges(), "line": n})
			continue
		var word := line.get_slice(" ", 0)
		var rest := line.substr(word.length()).strip_edges()
		match word:
			"label", "jump", "style":
				var ev := {"type": word, "line": n}
				ev["label" if word == "jump" else "name"] = rest
				events.append(ev)
			"set":
				var m := _split_set(rest)
				if m.is_empty():
					errors.append("line %d: use  set name = value  (or += / -=)" % n)
				else:
					events.append({"type": "set", "var": m[0], "op": m[1], "value": m[2], "line": n})
			"if":
				var parts := rest.split("->")
				if parts.size() != 2:
					errors.append("line %d: use  if condition -> label" % n)
				else:
					events.append({"type": "if", "cond": parts[0].strip_edges(), "label": parts[1].strip_edges(), "line": n})
			"signal":
				events.append({"type": "signal", "name": rest.get_slice(" ", 0), "arg": rest.substr(rest.get_slice(" ", 0).length()).strip_edges(), "line": n})
			"wait":
				events.append({"type": "wait", "seconds": rest if rest != "" else "1", "line": n})
			"quest":
				var q := rest.split(" ", false)
				if q.size() < 2 or not ["start", "complete", "report"].has(q[0]):
					errors.append("line %d: use  quest start|complete id  or  quest report kind target" % n)
				else:
					events.append({"type": "quest", "action": q[0], "id": q[1], "target": q[2] if q.size() > 2 else "", "line": n})
			"end":
				events.append({"type": "end", "line": n})
			_:
				events.append({"type": "say", "char": "", "text": line, "line": n})
	if not options.is_empty():
		events.append({"type": "choice", "options": options})
	return {"events": events, "errors": errors}


func _split_set(rest: String) -> Array:
	for op in ["+=", "-=", "="]:
		var at := rest.find(op)
		if at > 0:
			return [rest.substr(0, at).strip_edges(), op, rest.substr(at + op.length()).strip_edges()]
	return []


func parse_characters(text: String) -> Dictionary:
	var out := {}
	for line in text.split("\n"):
		var p := line.split("|")
		var id := p[0].strip_edges()
		if id == "":
			continue
		out[id] = {"name": p[1].strip_edges() if p.size() > 1 else id,
				"color": p[2].strip_edges() if p.size() > 2 else "#ffffff",
				"portrait": p[3].strip_edges() if p.size() > 3 else ""}
	return out


func parse_variables(text: String) -> Dictionary:
	var out := {}
	for line in text.split("\n"):
		var at := line.find("=")
		if at < 0:
			continue
		var key := line.substr(0, at).strip_edges()
		var raw := line.substr(at + 1).strip_edges()
		if key == "":
			continue
		var v = JSON.parse_string(raw)
		if v == null and raw != "null":
			v = raw
		if v is float and is_equal_approx(v, round(v)):
			v = int(v)
		out[key] = v
	return out


## quest id | Title | Description, then indented lines: kill slime 3 / reward gold 50 / prereq other / auto
func parse_quests(text: String) -> Dictionary:
	var out := {}
	var cur := ""
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		if line.begins_with("quest "):
			var p := line.substr(6).split("|")
			cur = p[0].strip_edges()
			if cur == "":
				continue
			out[cur] = {"title": p[1].strip_edges() if p.size() > 1 else cur, "desc": p[2].strip_edges() if p.size() > 2 else "",
					"objectives": [], "rewards": {}, "prereq": [], "auto": false}
			continue
		if cur == "":
			continue
		var w := line.split(" ", false)
		var q: Dictionary = out[cur]
		if w[0] == "reward" and w.size() >= 3:
			q["rewards"][w[1]] = int(w[2])
		elif w[0] == "prereq" and w.size() >= 2:
			(q["prereq"] as Array).append(w[1])
		elif w[0] == "auto":
			q["auto"] = true
		elif OBJ_KINDS.has(w[0]):
			(q["objectives"] as Array).append({"kind": w[0], "target": w[1] if w.size() > 1 else "*", "count": int(w[2]) if w.size() > 2 else 1})
	return out


## term / alias | Title | text      (one entry per line)
func parse_glossary(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		var p := line.split("|")
		var terms: Array = []
		for t in p[0].split("/"):
			if t.strip_edges() != "":
				terms.append(t.strip_edges())
		if terms.is_empty():
			continue
		out.append({"terms": terms, "title": p[1].strip_edges() if p.size() > 1 else terms[0], "text": p[2].strip_edges() if p.size() > 2 else ""})
	return out


# --- check ------------------------------------------------------------------------------------------

func _check() -> void:
	var errors: PackedStringArray = []
	var warnings: PackedStringArray = []
	var chars := parse_characters(_chars.text)
	var quests := parse_quests(_quests.text)
	for id in _order:
		var res := parse_timeline(String(_timelines.get(id, "")))
		for e in (res["errors"] as PackedStringArray):
			errors.append("[%s] %s" % [id, e])
		var labels := {}
		for ev in (res["events"] as Array):
			if String(ev.get("type", "")) == "label":
				labels[String(ev.get("name", ""))] = true
		for ev in (res["events"] as Array):
			var t := String(ev.get("type", ""))
			if t == "say" and String(ev.get("char", "")) != "" and not chars.has(String(ev["char"])):
				warnings.append("[%s] line %d: unknown character '%s'" % [id, int(ev.get("line", 0)), ev["char"]])
			if (t == "jump" or t == "if") and not labels.has(String(ev.get("label", ""))):
				errors.append("[%s] line %d: no label '%s'" % [id, int(ev.get("line", 0)), ev.get("label", "")])
			if t == "choice":
				for o in (ev["options"] as Array):
					if String(o.get("label", "")) != "" and not labels.has(String(o["label"])):
						errors.append("[%s] choice option '%s' jumps to missing label '%s'" % [id, o["text"], o["label"]])
			if t == "quest" and not quests.has(String(ev.get("id", ""))):
				errors.append("[%s] line %d: no quest '%s' (Quests tab)" % [id, int(ev.get("line", 0)), ev.get("id", "")])
	for qid in quests:
		for p in (quests[qid]["prereq"] as Array):
			if not quests.has(String(p)):
				errors.append("[quest %s] prerequisite '%s' does not exist" % [qid, p])
		if (quests[qid]["objectives"] as Array).is_empty():
			warnings.append("[quest %s] has no objectives, it completes at once" % qid)
	var lines: PackedStringArray = []
	for e in errors:
		lines.append("error: " + e)
	for w in warnings:
		lines.append("warning: " + w)
	_log.text = "No problems found." if lines.is_empty() else "\n".join(lines)
	_say("%d error(s), %d warning(s)." % [errors.size(), warnings.size()])
	_check_errors = errors.size()


var _check_errors := 0


# --- UI ---------------------------------------------------------------------------------------------

func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _text_tab(tabs: TabContainer, title: String, help: String, value: String) -> TextEdit:
	var box := VBoxContainer.new()
	box.name = title
	tabs.add_child(box)
	var l := Label.new()
	l.text = help
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var te := TextEdit.new()
	te.size_flags_vertical = Control.SIZE_EXPAND_FILL
	te.text = value
	te.text_changed.connect(_mark_dirty)
	box.add_child(te)
	return te


func _register() -> void:
	_load_data()
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_btn("Save", _save_pressed, "Write res://dialogcraft/dialogs.json now"))
	bar.add_child(_btn("Check", _check, "Look for broken jumps, unknown characters and quests"))
	bar.add_child(_btn("Build", _make_all, "Save, then write the runtime, the dialogue box and the DialogCraft autoload"))
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(_status)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)

	var tl := HSplitContainer.new()
	tl.name = "Timelines"
	tabs.add_child(tl)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 200
	tl.add_child(left)
	_tl_list = ItemList.new()
	_tl_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tl_list.item_selected.connect(_on_timeline_selected)
	left.add_child(_tl_list)
	_new_id = LineEdit.new()
	_new_id.placeholder_text = "new timeline id"
	left.add_child(_new_id)
	var row := HBoxContainer.new()
	row.add_child(_btn("Add", _add_timeline))
	row.add_child(_btn("Delete", _delete_timeline))
	left.add_child(row)
	_tl_text = TextEdit.new()
	_tl_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tl_text.text_changed.connect(_on_timeline_edited)
	tl.add_child(_tl_text)
	_refresh_timelines()

	_chars = _text_tab(tabs, "Characters", "One character per line:  id | Display name | #color | res://portrait.png (optional)", String(_pending["chars"]))
	_quests = _text_tab(tabs, "Quests", "quest id | Title | Description   then indented lines:  kill slime 3   collect key 1   talk elder   reach cave   reward gold 25   prereq other_quest   auto", String(_pending["quests"]))
	_gloss = _text_tab(tabs, "Glossary", "term / alias | Title | text.  Matching words in dialogue become links; hovering one shows the entry.", String(_pending["gloss"]))
	_vars = _text_tab(tabs, "Variables", "Starting values, one per line:  name = value   (numbers, true/false or \"text\"). Use {name} in dialogue.", String(_pending["vars"]))
	_build_style_tab(tabs)

	var lp := VBoxContainer.new()
	lp.name = "Problems"
	tabs.add_child(lp)
	_log = TextEdit.new()
	_log.editable = false
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lp.add_child(_log)


func _build_style_tab(tabs: TabContainer) -> void:
	var sc := ScrollContainer.new()
	sc.name = "UI Style"
	tabs.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	var help := Label.new()
	help.text = "The look of the dialogue box, history log, glossary pop-up and quest tracker."
	box.add_child(help)
	for key in ["panel_color", "text_color", "accent_color"]:
		var cp := ColorPickerButton.new()
		cp.edit_alpha = true
		cp.custom_minimum_size = Vector2(120, 28)
		cp.color = Color.from_string(String(_style[key]), Color.WHITE)
		cp.color_changed.connect(_mark_dirty)
		_style_row(box, key.replace("_", " ").capitalize(), cp, key)
	for spec in [["font_size", 12, 48], ["box_height", 100, 400], ["chars_per_second", 0, 200]]:
		var sb := SpinBox.new()
		sb.min_value = spec[1]
		sb.max_value = spec[2]
		sb.value = float(_style[spec[0]])
		sb.value_changed.connect(_mark_dirty)
		_style_row(box, String(spec[0]).replace("_", " ").capitalize() + ("  (0 = instant)" if spec[0] == "chars_per_second" else ""), sb, spec[0])
	var pos := OptionButton.new()
	pos.add_item("bottom")
	pos.add_item("top")
	pos.select(0 if String(_style["box_position"]) == "bottom" else 1)
	pos.item_selected.connect(_mark_dirty)
	_style_row(box, "Box position", pos, "box_position")
	var cb := CheckBox.new()
	cb.text = "Show portraits"
	cb.button_pressed = bool(_style["show_portrait"])
	cb.toggled.connect(_mark_dirty)
	_style_row(box, "", cb, "show_portrait")
	for key in ["history_key", "quest_key"]:
		var le := LineEdit.new()
		le.text = String(_style[key])
		le.custom_minimum_size.x = 80
		le.text_changed.connect(_mark_dirty)
		_style_row(box, ("History log key" if key == "history_key" else "Quest log key"), le, key)


func _style_row(box: VBoxContainer, label: String, control: Control, key: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 200
	row.add_child(l)
	row.add_child(control)
	box.add_child(row)
	_style_controls[key] = control


func _read_style() -> Dictionary:
	var out := DEFAULT_STYLE.duplicate()
	for key in _style_controls:
		var c = _style_controls[key]
		if c is ColorPickerButton:
			out[key] = "#" + (c as ColorPickerButton).color.to_html(true)
		elif c is SpinBox:
			out[key] = int((c as SpinBox).value)
		elif c is OptionButton:
			out[key] = (c as OptionButton).get_item_text((c as OptionButton).selected)
		elif c is CheckBox:
			out[key] = (c as CheckBox).button_pressed
		elif c is LineEdit:
			out[key] = (c as LineEdit).text.strip_edges()
	return out


# --- timelines list ---------------------------------------------------------------------------------

func _refresh_timelines() -> void:
	_tl_list.clear()
	for id in _order:
		_tl_list.add_item(String(id))
	if _order.is_empty():
		_cur = ""
		_tl_text.text = ""
		return
	if not _order.has(_cur):
		_cur = String(_order[0])
	_tl_list.select(_order.find(_cur))
	_loading = true
	_tl_text.text = String(_timelines.get(_cur, ""))
	_loading = false


func _on_timeline_selected(index: int) -> void:
	_cur = String(_order[index])
	_loading = true
	_tl_text.text = String(_timelines.get(_cur, ""))
	_loading = false


func _on_timeline_edited() -> void:
	if _loading or _cur == "":
		return
	_timelines[_cur] = _tl_text.text
	_dirty = true


func _add_timeline() -> void:
	var id := _new_id.text.strip_edges().to_snake_case()
	if id == "" or _timelines.has(id):
		_say("Type a new timeline id first.")
		return
	_timelines[id] = "narrator: ...\nend\n"
	_order.append(id)
	_cur = id
	_new_id.text = ""
	_dirty = true
	_refresh_timelines()


func _delete_timeline() -> void:
	if _cur == "":
		return
	_timelines.erase(_cur)
	_order.erase(_cur)
	_cur = ""
	_dirty = true
	_refresh_timelines()


# --- save / build -----------------------------------------------------------------------------------

func _save_pressed() -> void:
	if _write_project():
		_say("Saved %s" % DATA_PATH)


## The Build button: saves, checks, writes the runtime and the dialogue box and installs the autoload.
func _make_all() -> void:
	_check()
	if _check_errors > 0:
		_say("Fix the %d error(s) listed under Problems first." % _check_errors)
		return
	if not _write_project():
		return
	for name in RUNTIME:
		var src := FileAccess.get_file_as_string(SRC % name)
		if src == "":
			_say("Missing template %s" % (SRC % name))
			return
		var f := FileAccess.open("%s/%s.gd" % [OUT, name], FileAccess.WRITE)
		if f == null:
			_say("Could not write %s/%s.gd" % [OUT, name])
			return
		f.store_string(src)
		f.close()
	ProjectSettings.set_setting("autoload/DialogCraft", "*%s/dialog_runtime.gd" % OUT)
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Done: DialogCraft autoload, dialogue box, quests and glossary are in %s. If it is not listed in Project Settings, restart Godot once. Use DialogCraft.start(\"intro\")." % OUT)
