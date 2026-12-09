@tool
class_name VNStory
extends RefCounted
## Zetra Blue visual novel data model: load / save JSON, edit helpers and a validator.
## Used by the VN Builder tab (editor) and by VNPlayer (runtime).
##
## File format (JSON, version 1):
##   { "format": 1, "title": "...", "start": "<scene id>",
##     "characters": { "<id>": { "name": "...", "color": "#rrggbb", "expressions": { "<name>": "res://sprite.png" } } },
##     "scenes": [ { "id": "<scene id>", "events": [ { "type": "say", ... }, ... ] } ] }
##
## Event types and their fields:
##   say         who ("" = narration), expression, text (BBCode allowed)
##   background  path ("" = solid colour), color, transition ("none" | "fade")
##   show        who, expression, position ("left" | "center" | "right")
##   hide        who
##   choice      prompt, options: [ { text, goto } ]   (empty goto = continue after the choice)
##   jump        goto
##   music       path ("" = stop)
##   sfx         path
##   effect      kind ("shake" | "flash" | "fade_out" | "fade_in"), seconds   (new in 2.14)
##   wait        seconds
##   set         var, op ("=" | "+=" | "-=" | "toggle"), value   (variables, new in 1.5)
##   relationship who, kind ("love" | "trust" | "friendship" | "rivalry" | "jealousy" | "status"), op ("+=" | "-=" | "="), value
##               (kind "status": value is a status such as "dating" or "married"; see vn_relations.gd)  (new in 2.13)
##   return      (no fields: ends the story and goes back to the main menu)
##   if          cond, goto, else_goto   (jump to goto when cond is true, else_goto when false; empty = carry on)
## A choice option may also have "if": a condition; the option is hidden while it is false.
## Conditions: `name`, `!name`, `name == 3`, `name >= 2 and met_aoi`, `a or b`. Dialogue text can show a value with {name}.
## A scene that runs out of events ends the story, so finish every scene with a jump or a choice (or a last line, for an ending).

## A character may have: "relationship" (starting stats and status, see vn_relations.gd), "animations"
## ({expression: animation or blend shape name} for 3D models), "model_scale", "model_yaw", "model_height".
## An expression path ending in .glb .gltf .fbx .tscn or .scn is a 3D model instead of an image (see vn_model_view.gd).
## The story may have "menus": { "<screen>": { title, background, colours, labels } } (see vn_menus.gd).

const FORMAT_VERSION := 3
const EVENT_TYPES: Array[String] = ["say", "background", "show", "hide", "choice", "jump", "music", "sfx", "effect", "wait", "set", "if", "relationship", "return"]
const EFFECT_KINDS: Array[String] = ["shake", "flash", "fade_out", "fade_in"]
const LIBRARY_KINDS: Array[String] = ["background", "music", "sfx"]
const _Relations := preload("vn_relations.gd")
const MODEL_EXTENSIONS: Array[String] = ["glb", "gltf", "fbx", "tscn", "scn"]
const SET_OPS: Array[String] = ["=", "+=", "-=", "toggle"]
const POSITIONS: Array[String] = ["left", "center", "right"]
const TRANSITIONS: Array[String] = ["none", "fade"]

var title: String = "Untitled Visual Novel"
var start: String = ""
var characters: Dictionary = {}
var scenes: Array = []
var menus: Dictionary = {}
## Dialogue-screen styles from the builder's Customize Styles tab (new in 2.53.5):
## { "active": name, "sets": { name: { part: { setting: value } } } }. Empty until you customise something.
var styles: Dictionary = {}
## Asset library shown in the VN Builder's Backgrounds / Music / Sound FX tabs (new in 2.14):
## { "background": [paths], "music": [paths], "sfx": [paths] }. Files used by events are listed there too.
var library: Dictionary = {"background": [], "music": [], "sfx": []}


## A small starter story that plays without any art or audio.
static func default_story() -> VNStory:
	var s := VNStory.new()
	s.title = "My Visual Novel"
	s.start = "start"
	s.characters = {
		"aoi": {"name": "Aoi", "color": "#8fd3ff", "expressions": {"neutral": "", "smile": ""}, "relationship": _Relations.default_block()},
	}
	s.scenes = [
		{"id": "start", "events": [
			{"type": "background", "path": "", "color": "#1b2233", "transition": "fade"},
			{"type": "show", "who": "aoi", "expression": "neutral", "position": "center"},
			{"type": "say", "who": "aoi", "expression": "smile", "text": "Welcome! This is your first scene. Click or press Enter to continue."},
			{"type": "say", "who": "", "expression": "", "text": "Edit this story in the [b]Visual Novel Builder[/b] tab."},
			{"type": "say", "who": "aoi", "expression": "neutral", "text": "Which way should we go?"},
			{"type": "choice", "prompt": "", "options": [
				{"text": "Take the left path", "goto": "left"},
				{"text": "Take the right path", "goto": "right"},
			]},
		]},
		{"id": "left", "events": [
			{"type": "background", "path": "", "color": "#2a1b33", "transition": "fade"},
			{"type": "say", "who": "aoi", "expression": "smile", "text": "The left path it is."},
			{"type": "relationship", "who": "aoi", "kind": "love", "op": "+=", "value": "5"},
			{"type": "jump", "goto": "end"},
		]},
		{"id": "right", "events": [
			{"type": "background", "path": "", "color": "#1b332a", "transition": "fade"},
			{"type": "say", "who": "aoi", "expression": "smile", "text": "The right path it is."},
			{"type": "jump", "goto": "end"},
		]},
		{"id": "end", "events": [
			{"type": "hide", "who": "aoi"},
			{"type": "say", "who": "", "expression": "", "text": "The end. Replace this with your own story."},
		]},
	]
	return s


static func new_event(type: String) -> Dictionary:
	match type:
		"say":
			return {"type": "say", "who": "", "expression": "", "text": "New line"}
		"background":
			return {"type": "background", "path": "", "color": "#000000", "transition": "fade"}
		"show":
			return {"type": "show", "who": "", "expression": "", "position": "center"}
		"hide":
			return {"type": "hide", "who": ""}
		"choice":
			return {"type": "choice", "prompt": "", "options": [{"text": "Option 1", "goto": ""}, {"text": "Option 2", "goto": ""}]}
		"jump":
			return {"type": "jump", "goto": ""}
		"music":
			return {"type": "music", "path": ""}
		"sfx":
			return {"type": "sfx", "path": ""}
		"effect":
			return {"type": "effect", "kind": "shake", "seconds": 0.5}
		"wait":
			return {"type": "wait", "seconds": 1.0}
		"set":
			return {"type": "set", "var": "", "op": "=", "value": "1"}
		"if":
			return {"type": "if", "cond": "", "goto": "", "else_goto": ""}
		"relationship":
			return {"type": "relationship", "who": "", "kind": "love", "op": "+=", "value": "5"}
		"return":
			return {"type": "return"}
	return {"type": type}


## True when an expression path points to a 3D model instead of an image.
static func is_model_path(path: String) -> bool:
	return MODEL_EXTENSIONS.has(path.get_extension().to_lower())


# --- Loading and saving ----------------------------------------------------------------------

## Returns { "story": VNStory or null, "error": String }.
static func try_load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"story": null, "error": "File not found: %s" % path}
	var json := JSON.new()
	var err := json.parse(FileAccess.get_file_as_string(path))
	if err != OK:
		return {"story": null, "error": "%s is not valid JSON (line %d: %s)" % [path, json.get_error_line(), json.get_error_message()]}
	if not (json.data is Dictionary):
		return {"story": null, "error": "%s: the top level must be a JSON object." % path}
	return {"story": from_dict(json.data), "error": ""}


static func load_file(path: String) -> VNStory:
	return try_load(path)["story"]


static func from_dict(d: Dictionary) -> VNStory:
	var s := VNStory.new()
	s.title = String(d.get("title", s.title))
	s.start = String(d.get("start", ""))
	var raw_chars = d.get("characters", {})
	if raw_chars is Dictionary:
		for id in raw_chars.keys():
			var c = raw_chars[id]
			if not (c is Dictionary):
				continue
			if not (c.get("expressions") is Dictionary):
				c["expressions"] = {}
			c["name"] = String(c.get("name", String(id)))
			c["color"] = String(c.get("color", "#ffffff"))
			s.characters[String(id)] = c
	if d.get("menus") is Dictionary:
		s.menus = d["menus"]
	if d.get("styles") is Dictionary:
		s.styles = d["styles"]
	if d.get("library") is Dictionary:
		for k in LIBRARY_KINDS:
			var raw = (d["library"] as Dictionary).get(k, [])
			if raw is Array:
				for p in raw:
					if String(p) != "" and not (s.library[k] as Array).has(String(p)):
						(s.library[k] as Array).append(String(p))
	var raw_scenes = d.get("scenes", [])
	if raw_scenes is Array:
		for sc in raw_scenes:
			if not (sc is Dictionary):
				continue
			sc["id"] = String(sc.get("id", ""))
			var events: Array = []
			if sc.get("events") is Array:
				for e in sc["events"]:
					if e is Dictionary:
						events.append(e)
			sc["events"] = events
			s.scenes.append(sc)
	return s


func to_dict() -> Dictionary:
	var d := {
		"format": FORMAT_VERSION,
		"title": title,
		"start": start,
		"characters": characters,
		"menus": menus,
		"library": library,
		"scenes": scenes,
	}
	if not styles.is_empty():
		d["styles"] = styles   # only written once you have used Customize Styles, so older stories stay unchanged
	return d


func save_file(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t") + "\n")
	f.close()
	return OK


# --- Lookups and edits -----------------------------------------------------------------------

func scene_index(id: String) -> int:
	for i in scenes.size():
		if String(scenes[i].get("id", "")) == id:
			return i
	return -1


func get_scene(id: String) -> Dictionary:
	var i := scene_index(id)
	if i < 0:
		return {}
	return scenes[i]


func scene_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for sc in scenes:
		out.append(String(sc.get("id", "")))
	return out


func unique_scene_id(base: String = "scene") -> String:
	var n := scenes.size() + 1
	while scene_index("%s_%d" % [base, n]) >= 0:
		n += 1
	return "%s_%d" % [base, n]


func unique_character_id(base: String = "character") -> String:
	var n := characters.size() + 1
	while characters.has("%s_%d" % [base, n]):
		n += 1
	return "%s_%d" % [base, n]


## Renames a scene and fixes every jump / choice that pointed at it. Returns false if the new id is empty or taken.
func rename_scene(old_id: String, new_id: String) -> bool:
	new_id = new_id.strip_edges()
	if new_id == "" or scene_index(new_id) >= 0:
		return false
	var i := scene_index(old_id)
	if i < 0:
		return false
	scenes[i]["id"] = new_id
	if start == old_id:
		start = new_id
	for sc in scenes:
		for e in sc["events"]:
			if String(e.get("type", "")) == "jump" and String(e.get("goto", "")) == old_id:
				e["goto"] = new_id
			elif String(e.get("type", "")) == "if":
				if String(e.get("goto", "")) == old_id:
					e["goto"] = new_id
				if String(e.get("else_goto", "")) == old_id:
					e["else_goto"] = new_id
			elif String(e.get("type", "")) == "choice":
				for opt in e.get("options", []):
					if String(opt.get("goto", "")) == old_id:
						opt["goto"] = new_id
	return true


## Renames a character (keeping the list order) and fixes every event that used it.
func rename_character(old_id: String, new_id: String) -> bool:
	new_id = new_id.strip_edges()
	if new_id == "" or characters.has(new_id) or not characters.has(old_id):
		return false
	var rebuilt := {}
	for id in characters.keys():
		rebuilt[new_id if String(id) == old_id else String(id)] = characters[id]
	characters = rebuilt
	for sc in scenes:
		for e in sc["events"]:
			if String(e.get("who", "")) == old_id:
				e["who"] = new_id
	return true


## Paths for one library kind ("background", "music" or "sfx"): the saved library plus every file an
## event uses. Returns { path: [scene ids that use it] } (an empty array = in the library but unused).
func library_usage(kind: String) -> Dictionary:
	var out := {}
	for p in library.get(kind, []):
		out[String(p)] = []
	var event_type := kind
	for sc in scenes:
		for e in sc["events"]:
			if String(e.get("type", "")) != event_type:
				continue
			var p := String(e.get("path", ""))
			if p == "":
				continue
			if not out.has(p):
				out[p] = []
			if not (out[p] as Array).has(String(sc["id"])):
				(out[p] as Array).append(String(sc["id"]))
	return out


## Every variable name set or tested by the story, with how many events touch it: { name: count }.
func variable_usage() -> Dictionary:
	var out := {}
	var re := RegEx.new()
	re.compile("[A-Za-z_][A-Za-z0-9_.]*")
	for sc in scenes:
		for e in sc["events"]:
			var t := String(e.get("type", ""))
			var names: Array = []
			if t == "set" and String(e.get("var", "")).strip_edges() != "":
				names.append(String(e.get("var", "")).strip_edges())
			elif t == "if":
				names.append_array(_cond_names(re, String(e.get("cond", ""))))
			elif t == "choice":
				for opt in e.get("options", []):
					names.append_array(_cond_names(re, String(opt.get("if", ""))))
			for n in names:
				out[n] = int(out.get(n, 0)) + 1
	return out


func _cond_names(re: RegEx, cond: String) -> Array:
	var out: Array = []
	for m in re.search_all(cond):
		var n := m.get_string()
		if n in ["and", "or", "true", "false"]:
			continue
		out.append(n)
	return out


func display_name(who: String) -> String:
	if who == "":
		return ""
	if characters.has(who):
		return String(characters[who].get("name", who))
	return who


# --- Validation ------------------------------------------------------------------------------

## Returns human readable problems. Lines start with "error:" (will break playback) or "warning:".
func validate() -> PackedStringArray:
	var out := PackedStringArray()
	var ids := {}
	if scenes.is_empty():
		out.append("error: the story has no scenes.")
	for sc in scenes:
		var id := String(sc.get("id", ""))
		if id == "":
			out.append("error: a scene has an empty id.")
		elif ids.has(id):
			out.append("error: scene id '%s' is used more than once." % id)
		ids[id] = true
	if not scenes.is_empty() and not ids.has(start):
		out.append("error: the start scene '%s' does not exist." % start)

	var edges := {}
	for sc in scenes:
		var id := String(sc.get("id", ""))
		var targets: Array[String] = []
		var events: Array = sc["events"]
		for n in events.size():
			var e: Dictionary = events[n]
			var where := "scene '%s', event %d" % [id, n + 1]
			var type := String(e.get("type", ""))
			if not EVENT_TYPES.has(type):
				out.append("error: %s has an unknown type '%s'." % [where, type])
				continue
			match type:
				"say":
					_check_who(out, where, String(e.get("who", "")), String(e.get("expression", "")))
					if String(e.get("text", "")).strip_edges() == "":
						out.append("warning: %s is a dialogue line with no text." % where)
				"show":
					var who := String(e.get("who", ""))
					if who == "":
						out.append("error: %s shows no character." % where)
					else:
						_check_who(out, where, who, String(e.get("expression", "")))
				"hide":
					var who2 := String(e.get("who", ""))
					if who2 == "":
						out.append("error: %s hides no character." % where)
					else:
						_check_who(out, where, who2, "")
				"jump":
					var g := String(e.get("goto", ""))
					if g == "":
						out.append("error: %s jumps nowhere." % where)
					elif not ids.has(g):
						out.append("error: %s jumps to missing scene '%s'." % [where, g])
					else:
						targets.append(g)
				"choice":
					var options: Array = e.get("options", [])
					if options.is_empty():
						out.append("error: %s is a choice with no options." % where)
					for opt in options:
						if String(opt.get("text", "")).strip_edges() == "":
							out.append("warning: %s has a choice option with no text." % where)
						if opt.has("if") and typeof(opt["if"]) != TYPE_STRING:
							out.append("error: %s has a choice option whose condition is not text." % where)
						var g2 := String(opt.get("goto", ""))
						if g2 != "" and not ids.has(g2):
							out.append("error: %s has an option going to missing scene '%s'." % [where, g2])
						elif g2 != "":
							targets.append(g2)
				"background":
					_check_file(out, where, String(e.get("path", "")))
				"music", "sfx":
					_check_file(out, where, String(e.get("path", "")))
				"wait":
					if float(e.get("seconds", 0.0)) < 0.0:
						out.append("warning: %s waits a negative time." % where)
				"set":
					if String(e.get("var", "")).strip_edges() == "":
						out.append("error: %s sets a variable with no name." % where)
					if not SET_OPS.has(String(e.get("op", "="))):
						out.append("error: %s has an unknown set operation '%s'." % [where, String(e.get("op", ""))])
				"relationship":
					var rwho := String(e.get("who", ""))
					var rkind := String(e.get("kind", ""))
					if rwho == "":
						out.append("error: %s changes a relationship but names no character." % where)
					elif not characters.has(rwho):
						out.append("error: %s uses unknown character '%s'." % [where, rwho])
					elif not _Relations.is_tracked(characters[rwho]):
						out.append("warning: %s changes the relationship of '%s', who does not track relationships (turn it on in the character)." % [where, rwho])
					if rkind != "status" and not _Relations.KINDS.has(rkind):
						out.append("error: %s has an unknown relationship kind '%s'." % [where, rkind])
					if rkind == "status" and not _Relations.STATUSES.has(String(e.get("value", ""))):
						out.append("error: %s sets an unknown relationship status '%s'." % [where, String(e.get("value", ""))])
					if rkind != "status" and not _Relations.OPS.has(String(e.get("op", "+="))):
						out.append("error: %s has an unknown relationship operation '%s'." % [where, String(e.get("op", ""))])
				"if":
					if String(e.get("cond", "")).strip_edges() == "":
						out.append("error: %s is an if with no condition." % where)
					var g3 := String(e.get("goto", ""))
					var g4 := String(e.get("else_goto", ""))
					if g3 == "" and g4 == "":
						out.append("warning: %s is an if that goes nowhere either way." % where)
					for gx in [g3, g4]:
						if gx != "" and not ids.has(gx):
							out.append("error: %s goes to missing scene '%s'." % [where, gx])
						elif gx != "":
							targets.append(gx)
		edges[id] = targets
		if events.is_empty():
			out.append("warning: scene '%s' is empty." % id)
		else:
			# Ending on a line of dialogue is how a story finishes. Anything else (a trailing hide,
			# wait, background ...) ends the story right after it, which is usually a mistake.
			var last := String(events[events.size() - 1].get("type", ""))
			var last_e: Dictionary = events[events.size() - 1]
			var if_ends_ok := last == "if" and String(last_e.get("else_goto", "")) != "" and String(last_e.get("goto", "")) != ""
			if last != "jump" and last != "choice" and last != "say" and last != "return" and not if_ends_ok:
				out.append("warning: scene '%s' ends on a '%s' event, so the story stops right after it. Finish with a line, a jump or a choice." % [id, last])

	# Scenes that can never be reached from the start scene.
	if ids.has(start):
		var seen := {start: true}
		var queue: Array[String] = [start]
		while not queue.is_empty():
			var cur: String = queue.pop_back()
			for t in edges.get(cur, []):
				if not seen.has(t):
					seen[t] = true
					queue.append(t)
		for sc in scenes:
			var sid := String(sc.get("id", ""))
			if sid != "" and not seen.has(sid):
				out.append("warning: scene '%s' cannot be reached from the start scene." % sid)

	for cid in characters.keys():
		for expr in characters[cid]["expressions"].keys():
			_check_file(out, "character '%s', expression '%s'" % [cid, expr], String(characters[cid]["expressions"][expr]))
	return out


func _check_who(out: PackedStringArray, where: String, who: String, expression: String) -> void:
	if who == "":
		return
	if not characters.has(who):
		out.append("error: %s uses unknown character '%s'." % [where, who])
		return
	if expression != "" and not characters[who]["expressions"].has(expression):
		out.append("warning: %s uses expression '%s' that '%s' does not have." % [where, expression, who])


func _check_file(out: PackedStringArray, where: String, path: String) -> void:
	if path != "" and not FileAccess.file_exists(path):
		out.append("warning: %s points to a file that does not exist: %s" % [where, path])


# --- Variables and conditions (shared by the player and the builder) ---------------------------

## "5" -> 5, "2.5" -> 2.5, "true"/"false" -> bool, "'text'" or "\"text\"" -> text, anything else stays text.
static func parse_value(raw) -> Variant:
	if typeof(raw) != TYPE_STRING:
		return raw
	var t: String = String(raw).strip_edges()
	if t == "true":
		return true
	if t == "false":
		return false
	if t.is_valid_int():
		return t.to_int()
	if t.is_valid_float():
		return t.to_float()
	if t.length() >= 2 and ((t.begins_with("'") and t.ends_with("'")) or (t.begins_with("\"") and t.ends_with("\""))):
		return t.substr(1, t.length() - 2)
	return t


## Applies a "set" event to the variable dictionary.
static func apply_set(vars: Dictionary, e: Dictionary) -> void:
	var var_name: String = String(e.get("var", "")).strip_edges()
	if var_name == "":
		return
	var op: String = String(e.get("op", "="))
	var value = parse_value(e.get("value", ""))
	match op:
		"toggle":
			vars[var_name] = not truthy(vars.get(var_name, false))
		"+=":
			vars[var_name] = _num(vars.get(var_name, 0)) + _num(value)
		"-=":
			vars[var_name] = _num(vars.get(var_name, 0)) - _num(value)
		_:
			vars[var_name] = value


static func _num(v) -> float:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v)
	if typeof(v) == TYPE_BOOL:
		return 1.0 if v else 0.0
	if typeof(v) == TYPE_STRING and String(v).is_valid_float():
		return String(v).to_float()
	return 0.0


static func truthy(v) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING:
			return String(v) != "" and String(v) != "false"
	return v != null


## Evaluates a condition such as "gold >= 5 and met_aoi" or "!door_open". Empty means true.
## `or` binds looser than `and`. There are no brackets.
static func eval_condition(cond: String, vars: Dictionary) -> bool:
	var text: String = cond.strip_edges()
	if text == "":
		return true
	for or_part in text.split(" or "):
		var all_true := true
		for and_part in or_part.split(" and "):
			if not _eval_term(and_part.strip_edges(), vars):
				all_true = false
				break
		if all_true:
			return true
	return false


static func _eval_term(term: String, vars: Dictionary) -> bool:
	if term == "":
		return true
	for op in ["==", "!=", ">=", "<=", ">", "<"]:
		var at: int = term.find(op)
		if at <= 0:
			continue
		var name: String = term.substr(0, at).strip_edges()
		var right = parse_value(term.substr(at + op.length()).strip_edges())
		var default_left = 0
		if typeof(right) == TYPE_BOOL:
			default_left = false
		elif typeof(right) == TYPE_STRING:
			default_left = ""
		var left = vars.get(name, default_left)
		return _compare(left, right, op)
	if term.begins_with("!"):
		return not truthy(vars.get(term.substr(1).strip_edges(), false))
	return truthy(vars.get(term, false))


static func _compare(a, b, op: String) -> bool:
	var numeric: bool = (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT)
	if op == "==" or op == "!=":
		var same: bool
		if numeric:
			same = is_equal_approx(float(a), float(b))
		else:
			same = str(a) == str(b)
		return same if op == "==" else not same
	var x: float = _num(a)
	var y: float = _num(b)
	match op:
		">":
			return x > y
		"<":
			return x < y
		">=":
			return x >= y
		"<=":
			return x <= y
	return false


## Replaces {name} with the variable's value (unknown names stay as written).
static func interpolate(text: String, vars: Dictionary) -> String:
	if vars.is_empty() or text.find("{") < 0:
		return text
	var out: String = text
	for key in vars.keys():
		out = out.replace("{%s}" % String(key), str(vars[key]))
	return out
