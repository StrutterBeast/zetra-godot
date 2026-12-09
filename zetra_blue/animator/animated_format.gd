@tool
extends RefCounted
## The .animated file: a JSON state machine (parameters, states, transitions) like a Unity Animator
## Controller. Shared by the Animator editor (Zetra Green tab) and the AnimatedController node.
##
## {
##   "format": 1, "name": "Player", "default_state": "Idle",
##   "parameters":  [ {"name": "speed", "type": "float", "default": 0.0} ],      # bool | int | float | trigger
##   "states":      [ {"name": "Idle", "clip": "idle", "speed": 1.0, "pos": [40, 40]} ],
##   "transitions": [ {"from": "Idle", "to": "Run", "duration": 0.2, "exit_time": false,
##                     "conditions": [ {"param": "speed", "op": ">", "value": 0.1} ]} ]
## }

const FORMAT := 1
const OPS := ["==", "!=", ">", "<", ">=", "<="]
const TYPES := ["bool", "int", "float", "trigger"]


static func new_doc(doc_name: String = "Controller") -> Dictionary:
	return {
		"format": FORMAT, "name": doc_name, "default_state": "",
		"parameters": [], "states": [], "transitions": [],
	}


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var doc: Dictionary = parsed
	for key in ["parameters", "states", "transitions"]:
		if not doc.has(key) or typeof(doc[key]) != TYPE_ARRAY:
			doc[key] = []
	return doc


static func save_file(path: String, doc: Dictionary) -> Error:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(doc, "\t"))
	return OK


static func state_index(doc: Dictionary, state_name: String) -> int:
	var states: Array = doc.get("states", [])
	for i in states.size():
		if String((states[i] as Dictionary).get("name", "")) == state_name:
			return i
	return -1


## Problems a user should fix (empty array = fine).
static func validate(doc: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var states: Array = doc.get("states", [])
	if states.is_empty():
		out.append("No states yet.")
	var seen: Dictionary = {}
	for s in states:
		var n: String = String((s as Dictionary).get("name", ""))
		if n == "":
			out.append("A state has no name.")
		elif seen.has(n):
			out.append("Two states are called '%s'." % n)
		seen[n] = true
		if String((s as Dictionary).get("clip", "")) == "":
			out.append("State '%s' has no clip." % n)
	if not states.is_empty() and state_index(doc, String(doc.get("default_state", ""))) < 0:
		out.append("Default state is not set.")
	var params: Dictionary = {}
	for p in doc.get("parameters", []):
		params[String((p as Dictionary).get("name", ""))] = true
	for t in doc.get("transitions", []):
		var td: Dictionary = t
		if not seen.has(String(td.get("from", ""))) or not seen.has(String(td.get("to", ""))):
			out.append("A transition points at a missing state.")
		for c in td.get("conditions", []):
			if not params.has(String((c as Dictionary).get("param", ""))):
				out.append("Transition %s -> %s uses a missing parameter '%s'." % [td.get("from", ""), td.get("to", ""), (c as Dictionary).get("param", "")])
	return out


static func _expr(c: Dictionary, params_by_name: Dictionary) -> String:
	var pname: String = String(c.get("param", ""))
	var ptype: String = String((params_by_name.get(pname, {}) as Dictionary).get("type", "float"))
	var value = c.get("value", 0)
	if ptype == "bool" or ptype == "trigger":
		return pname if bool(value) else "not %s" % pname
	var op: String = String(c.get("op", ">"))
	if not OPS.has(op):
		op = ">"
	return "%s %s %s" % [pname, op, str(float(value))]


## Builds a real AnimationNodeStateMachine from the doc (assign it to AnimationTree.tree_root).
static func build_state_machine(doc: Dictionary) -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()
	var params_by_name: Dictionary = {}
	for p in doc.get("parameters", []):
		params_by_name[String((p as Dictionary).get("name", ""))] = p
	for s in doc.get("states", []):
		var sd: Dictionary = s
		var node := AnimationNodeAnimation.new()
		node.animation = StringName(String(sd.get("clip", "")))
		var pos_arr: Array = sd.get("pos", [0, 0])
		var pos := Vector2(float(pos_arr[0]), float(pos_arr[1])) if pos_arr.size() >= 2 else Vector2.ZERO
		sm.add_node(StringName(String(sd.get("name", ""))), node, pos)
	var default_state: String = String(doc.get("default_state", ""))
	if default_state != "" and state_index(doc, default_state) >= 0:
		var start := AnimationNodeStateMachineTransition.new()
		start.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		sm.add_transition(&"Start", StringName(default_state), start)
	for t in doc.get("transitions", []):
		var td: Dictionary = t
		if state_index(doc, String(td.get("from", ""))) < 0 or state_index(doc, String(td.get("to", ""))) < 0:
			continue
		var tr := AnimationNodeStateMachineTransition.new()
		tr.xfade_time = float(td.get("duration", 0.0))
		var conds: Array = td.get("conditions", [])
		if bool(td.get("exit_time", false)):
			tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
		if conds.is_empty():
			tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO if bool(td.get("exit_time", false)) else AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
		else:
			tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			var first: Dictionary = conds[0]
			var first_type: String = String((params_by_name.get(String(first.get("param", "")), {}) as Dictionary).get("type", "float"))
			if conds.size() == 1 and (first_type == "bool" or first_type == "trigger") and bool(first.get("value", true)):
				tr.advance_condition = StringName(String(first.get("param", "")))
			else:
				var parts := PackedStringArray()
				for c in conds:
					parts.append(_expr(c, params_by_name))
				tr.advance_expression = " and ".join(parts)
		sm.add_transition(StringName(String(td.get("from", ""))), StringName(String(td.get("to", ""))), tr)
	return sm
