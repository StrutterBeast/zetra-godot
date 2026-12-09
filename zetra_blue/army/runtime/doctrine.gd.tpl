extends Node
## Doctrine (written by DoctrineCraft, autoload "Doctrine"): rule-based unit AI.
##     var action: String = Doctrine.decide("cautious", {"hp_pct": 40, "morale": 55, "enemy_dist": 120, "in_cover": false})
## Rules are checked from the top and the first true one wins. The names used in conditions are the keys
## of the state dictionary you pass in. "else" always matches. No match returns "hold".

const DATA_PATH := "res://armycraft/doctrine/doctrine.json"

var doctrines: Dictionary = {}


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			doctrines = (parsed as Dictionary).get("records", {})


func decide(id: String, state: Dictionary) -> String:
	for line in String((doctrines.get(id, {}) as Dictionary).get("rules", "")).split("\n"):
		var t := line.strip_edges()
		if t == "" or t.begins_with("#"):
			continue
		var at := t.find("->")
		if at < 0:
			continue
		var cond := t.substr(0, at).strip_edges()
		var action := t.substr(at + 2).strip_edges()
		if cond == "else" or _check(cond, state):
			return action
	return "hold"


func _check(cond: String, state: Dictionary) -> bool:
	var ex := Expression.new()
	if ex.parse(cond, PackedStringArray(state.keys())) != OK:
		return false
	var r = ex.execute(state.values(), self)
	return not ex.has_execute_failed() and bool(r)
