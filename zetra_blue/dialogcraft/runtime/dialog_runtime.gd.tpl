extends Node
## DialogCraft runtime (written by DialogCraft, installed as the autoload "DialogCraft").
## Data lives in res://dialogcraft/dialogs.json (edit it in DialogCraft, then press Build). From your game:
##     DialogCraft.start("intro")                  # play a timeline (optionally from a label: start("intro", "second_part"))
##     await DialogCraft.finished                  # wait until it is over
##     DialogCraft.variables["gold"]               # variables set by timelines (and by you)
## The dialogue box is added for you (history log, glossary pop-up, quest tracker included).
## Signals: started, finished, line_shown, choice_shown, signal_emitted (the "signal" event), style_changed.
## Quests:  quest_start("id")  quest_report("kill", "slime")  quest_complete("id")  quest_status("id")
##          signals quest_started, quest_updated, quest_ready, quest_completed(id, rewards)
## Everything is saved with the SaveSystem (this node is in the group "persist").

signal started(id: String)
signal finished(id: String)
signal line_shown(character_id: String, text: String)
signal choice_shown(options: Array)
signal signal_emitted(signal_name: String, arg: String)
signal style_changed(style_name: String)
signal advanced
signal choice_made(index: int)
signal quest_started(id: String)
signal quest_updated(id: String)
signal quest_ready(id: String)
signal quest_completed(id: String, rewards: Dictionary)

const DATA_PATH := "res://dialogcraft/dialogs.json"
const BOX_PATH := "res://dialogcraft/dialog_box.gd"
const HISTORY_MAX := 300

var timelines: Dictionary = {}
var characters: Dictionary = {}
var variables: Dictionary = {}
var quests: Dictionary = {}
var glossary: Array = []
var style: Dictionary = {}
var history: Array = []              # [{"who": id, "text": plain text}]
var quest_state: Dictionary = {}     # id -> "active" / "ready" / "completed"
var quest_progress: Dictionary = {}  # id -> [count per objective]
var running := false
var current_id := ""
var show_box := true

var _base_style: Dictionary = {}
var _events: Array = []
var _labels: Dictionary = {}
var _pos := 0


func _ready() -> void:
	add_to_group("persist")
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			var d: Dictionary = parsed
			timelines = d.get("timelines", {})
			characters = d.get("characters", {})
			variables = (d.get("variables", {}) as Dictionary).duplicate(true)
			quests = d.get("quests", {})
			glossary = d.get("glossary", [])
			_base_style = d.get("style", {})
			styles = d.get("styles", {})
			style = _base_style.duplicate()
	if show_box and ResourceLoader.exists(BOX_PATH):
		var box = load(BOX_PATH).new()
		box.name = "DialogBox"
		add_child(box)


func character(id: String) -> Dictionary:
	return characters.get(id, {"name": id, "color": "#ffffff", "portrait": ""})


## Play a timeline. Returns when it finishes (so you can `await DialogCraft.start("intro")`).
func start(id: String, label: String = "") -> void:
	if running:
		return
	if not timelines.has(id):
		push_warning("DialogCraft: no timeline called '%s'" % id)
		return
	running = true
	current_id = id
	_events = (timelines[id] as Dictionary).get("events", [])
	_labels = {}
	for i in _events.size():
		var e: Dictionary = _events[i]
		if String(e.get("type", "")) == "label":
			_labels[String(e.get("name", ""))] = i
	_pos = 0
	if label != "":
		_pos = int(_labels.get(label, 0))
	started.emit(id)
	while running and _pos < _events.size():
		var e: Dictionary = _events[_pos]
		_pos += 1
		await _run(e)
	running = false
	finished.emit(id)


func stop() -> void:
	running = false
	advanced.emit()
	choice_made.emit(-1)


## Called by the dialogue box when the player is done reading a line.
func advance() -> void:
	advanced.emit()


## Called by the dialogue box when the player picks a choice (index into the list of shown choices).
func choose(index: int) -> void:
	choice_made.emit(index)


func _run(e: Dictionary) -> void:
	var t := String(e.get("type", ""))
	if t == "say":
		var plain := format(String(e.get("text", "")))
		history.append({"who": String(e.get("char", "")), "text": plain})
		if history.size() > HISTORY_MAX:
			history.pop_front()
		line_shown.emit(String(e.get("char", "")), plain)
		await advanced
	elif t == "choice":
		var shown: Array = []
		for o in (e.get("options", []) as Array):
			var cond := String(o.get("cond", ""))
			if cond == "" or bool(evaluate(cond)):
				shown.append(o)
		if shown.is_empty():
			return
		var texts: Array = []
		for o in shown:
			texts.append(format(String(o.get("text", ""))))
		choice_shown.emit(texts)
		var picked: int = await choice_made
		if picked >= 0 and picked < shown.size():
			history.append({"who": "", "text": "> " + String(texts[picked])})
			_goto(String((shown[picked] as Dictionary).get("label", "")))
	elif t == "jump":
		_goto(String(e.get("label", "")))
	elif t == "if":
		if bool(evaluate(String(e.get("cond", "")))):
			_goto(String(e.get("label", "")))
	elif t == "set":
		_do_set(e)
	elif t == "signal":
		signal_emitted.emit(String(e.get("name", "")), format(String(e.get("arg", ""))))
	elif t == "wait":
		await get_tree().create_timer(float(e.get("seconds", "1"))).timeout
	elif t == "quest":
		_do_quest(e)
	elif t == "style":
		set_style(String(e.get("name", "")))
	elif t == "end":
		_pos = _events.size()


func _goto(label: String) -> void:
	if label != "" and _labels.has(label):
		_pos = int(_labels[label])


func _do_set(e: Dictionary) -> void:
	var key := String(e.get("var", ""))
	if key == "":
		return
	var value = evaluate(String(e.get("value", "0")))
	var op := String(e.get("op", "="))
	if op == "+=":
		variables[key] = variables.get(key, 0) + value
	elif op == "-=":
		variables[key] = variables.get(key, 0) - value
	else:
		variables[key] = value


## Switches the look of the dialogue box. "" or "default" goes back to the style set in DialogCraft.
## Any other name overrides keys from a "style_<name>" entry: DialogCraft.styles["night"] = {...}.
var styles: Dictionary = {}

func set_style(style_name: String) -> void:
	style = _base_style.duplicate()
	if style_name != "" and style_name != "default" and styles.has(style_name):
		for k in (styles[style_name] as Dictionary):
			style[k] = styles[style_name][k]
	style_changed.emit(style_name)


# --- Quests ------------------------------------------------------------------------------------------

func quest_status(id: String) -> String:
	if not quests.has(id):
		return "unknown"
	if quest_state.has(id):
		return String(quest_state[id])
	return "available" if _prereq_met(id) else "locked"


func _prereq_met(id: String) -> bool:
	for p in (quests.get(id, {}) as Dictionary).get("prereq", []):
		if String(quest_state.get(String(p), "")) != "completed":
			return false
	return true


func quest_start(id: String) -> bool:
	if not quests.has(id):
		return false
	var s := quest_status(id)
	if s != "available":
		return false
	var counts: Array = []
	for o in (quests[id] as Dictionary).get("objectives", []):
		counts.append(0)
	quest_progress[id] = counts
	quest_state[id] = "active"
	quest_started.emit(id)
	_quest_check(id)
	return true


## Tell DialogCraft something happened: kind "kill" / "collect" / "talk" / "reach" / your own.
func quest_report(kind: String, target: String, amount: int = 1) -> void:
	for id in quest_state.keys():
		if String(quest_state[id]) != "active":
			continue
		var objectives: Array = (quests[id] as Dictionary).get("objectives", [])
		var counts: Array = quest_progress[id]
		var changed := false
		for i in objectives.size():
			var o: Dictionary = objectives[i]
			if String(o.get("kind", "")) != kind:
				continue
			var want := String(o.get("target", "*"))
			if want != "*" and target != "*" and want != target:
				continue
			var need := int(o.get("count", 1))
			if int(counts[i]) < need:
				counts[i] = mini(need, int(counts[i]) + amount)
				changed = true
		if changed:
			quest_updated.emit(String(id))
			_quest_check(String(id))


func _quest_check(id: String) -> void:
	var objectives: Array = (quests[id] as Dictionary).get("objectives", [])
	var counts: Array = quest_progress.get(id, [])
	for i in objectives.size():
		if int(counts[i]) < int((objectives[i] as Dictionary).get("count", 1)):
			return
	if bool((quests[id] as Dictionary).get("auto", false)):
		quest_complete(id)
	elif String(quest_state.get(id, "")) == "active":
		quest_state[id] = "ready"
		quest_ready.emit(id)


func quest_complete(id: String) -> bool:
	if not quests.has(id) or not ["active", "ready"].has(quest_status(id)):
		return false
	quest_state[id] = "completed"
	var rewards: Dictionary = (quests[id] as Dictionary).get("rewards", {})
	for key in rewards:
		variables[key] = variables.get(key, 0) + int(rewards[key])
	quest_completed.emit(id, rewards)
	return true


## Lines like "Kill slime 1/3" for the tracker and the quest log.
func quest_lines(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var objectives: Array = (quests.get(id, {}) as Dictionary).get("objectives", [])
	var counts: Array = quest_progress.get(id, [])
	for i in objectives.size():
		var o: Dictionary = objectives[i]
		var have := int(counts[i]) if i < counts.size() else 0
		out.append("%s %s %d/%d" % [String(o.get("kind", "")).capitalize(), String(o.get("target", "")), have, int(o.get("count", 1))])
	return out


func _do_quest(e: Dictionary) -> void:
	var id := String(e.get("id", ""))
	if not quests.has(id):
		# Not one of ours: hand it to a QuestCraft QuestLog autoload when the project has one.
		var ql := get_node_or_null("/root/QuestLog")
		if ql != null:
			var action := String(e.get("action", "start"))
			if action == "report":
				ql.call("report", id, String(e.get("target", "")))
			else:
				ql.call(action, id)
		else:
			push_warning("DialogCraft: no quest called '%s'" % id)
		return
	match String(e.get("action", "start")):
		"start":
			quest_start(id)
		"complete":
			quest_complete(id)
		_:
			quest_report(id, String(e.get("target", "*")))


# --- Glossary ----------------------------------------------------------------------------------------

## Wraps glossary words in [url=index] links (the dialogue box shows the entry on hover).
func link_terms(text: String, color: String = "#8fd3ff") -> String:
	for i in glossary.size():
		for term in (glossary[i] as Dictionary).get("terms", []):
			var t := String(term)
			if t == "":
				continue
			var from := 0
			while true:
				var at := text.findn(t, from)
				if at < 0:
					break
				var inside_tag := text.rfind("[", at) > text.rfind("]", at)
				var inside_link := text.rfind("[url=", at) > text.rfind("[/url]", at)
				if inside_tag or inside_link:
					from = at + t.length()
					continue
				var rep := "[url=%d][color=%s]%s[/color][/url]" % [i, color, text.substr(at, t.length())]
				text = text.substr(0, at) + rep + text.substr(at + t.length())
				from = at + rep.length()
	return text


# --- Expressions and saving ---------------------------------------------------------------------------

## Evaluates a small expression using the variables, like  gold >= 10 and met_elder  . Returns null on error.
func evaluate(source: String):
	var src := source.strip_edges()
	if src == "":
		return null
	var ex := Expression.new()
	if ex.parse(src, PackedStringArray(variables.keys())) != OK:
		push_warning("DialogCraft: cannot read expression '%s'" % src)
		return null
	var result = ex.execute(variables.values(), self)
	if ex.has_execute_failed():
		push_warning("DialogCraft: expression failed '%s'" % src)
		return null
	return result


## Replaces {name} with the value of the variable name.
func format(text: String) -> String:
	for key in variables:
		text = text.replace("{%s}" % key, str(variables[key]))
	return text


func save_data() -> Dictionary:
	return {"variables": variables, "quest_state": quest_state, "quest_progress": quest_progress, "history": history}


func load_data(d: Dictionary) -> void:
	variables = d.get("variables", variables)
	quest_state = d.get("quest_state", quest_state)
	quest_progress = d.get("quest_progress", quest_progress)
	history = d.get("history", history)
