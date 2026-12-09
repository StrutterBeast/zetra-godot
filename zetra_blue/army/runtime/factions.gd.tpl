extends Node
## Factions (written by FactionCraft, autoload "Factions").
##     Factions.color("north")       Factions.relation("north", "south")  # "ally", "enemy" or "neutral"
##     Factions.is_hostile("north", "south")

const DATA_PATH := "res://armycraft/factions/factions.json"

var factions: Dictionary = {}
var order: Array = []


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			factions = (parsed as Dictionary).get("records", {})
			order = (parsed as Dictionary).get("order", factions.keys())


func faction_name(id: String) -> String:
	return String((factions.get(id, {}) as Dictionary).get("name", id))


func color(id: String) -> Color:
	return Color.from_string(String((factions.get(id, {}) as Dictionary).get("color", "#888888")), Color.GRAY)


func doctrine(id: String) -> String:
	return String((factions.get(id, {}) as Dictionary).get("doctrine", ""))


func start_resources(id: String) -> Dictionary:
	var out := {}
	for p in String((factions.get(id, {}) as Dictionary).get("resources", "")).split(","):
		var bits := p.strip_edges().split(":")
		if bits[0] != "":
			out[bits[0]] = float(bits[1]) if bits.size() > 1 else 0.0
	return out


## "ally", "enemy" or "neutral". The same faction is always an ally.
func relation(a: String, b: String) -> String:
	if a == b:
		return "ally"
	for p in String((factions.get(a, {}) as Dictionary).get("relations", "")).split(","):
		var bits := p.strip_edges().split(":")
		if bits.size() == 2 and bits[0] == b:
			return bits[1]
	return "neutral"


func is_hostile(a: String, b: String) -> bool:
	return relation(a, b) == "enemy" or relation(b, a) == "enemy"
