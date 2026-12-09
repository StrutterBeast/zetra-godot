extends Node
## Roster (written by RosterCraft, autoload "Roster"): your unit types. Data is in res://armycraft/roster/units.json.
##     Roster.stat("rifle_squad", "hp")      Roster.of_class("armor")      Roster.of_faction("north")
##     var state: Dictionary = Roster.make_state("rifle_squad")   # a live copy: hp, morale, ammo...
## These are game numbers for your own balance, not real-world data.

const DATA_PATH := "res://armycraft/roster/units.json"

var units: Dictionary = {}
var order: Array = []


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			units = (parsed as Dictionary).get("records", {})
			order = (parsed as Dictionary).get("order", units.keys())


func has_unit(id: String) -> bool:
	return units.has(id)


func get_unit(id: String) -> Dictionary:
	return units.get(id, {})


func unit_name(id: String) -> String:
	return String(get_unit(id).get("name", id))


func stat(id: String, key: String, fallback = 0.0):
	return get_unit(id).get(key, fallback)


func of_class(unit_class: String) -> Array:
	var out: Array = []
	for id in order:
		if String((units[id] as Dictionary).get("class", "")) == unit_class:
			out.append(id)
	return out


func of_faction(faction: String) -> Array:
	var out: Array = []
	for id in order:
		if String((units[id] as Dictionary).get("faction", "")) == faction:
			out.append(id)
	return out


func has_tag(id: String, tag: String) -> bool:
	for t in String(get_unit(id).get("tags", "")).split(","):
		if t.strip_edges() == tag:
			return true
	return false


## A fresh runtime state for one unit (hp, morale, ammo and what it is).
func make_state(id: String) -> Dictionary:
	var u := get_unit(id)
	return {"id": id, "hp": float(u.get("hp", 10)), "max_hp": float(u.get("hp", 10)), "morale": float(u.get("morale", 100)),
			"ammo": float(u.get("ammo", 100)), "class": String(u.get("class", "")), "faction": String(u.get("faction", ""))}
