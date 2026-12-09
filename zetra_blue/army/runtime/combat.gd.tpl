extends Node
## Combat (written by CombatCraft, autoload "Combat"): the abstract damage model your game and the balance
## simulator both use. These are game rules, not a model of real weapons.
##     var r: Dictionary = Combat.attack(attacker_state, defender_state, distance, cover)
##     # r = {"hit": bool, "damage": float}; the defender's hp and morale are already reduced
## Rules file: res://armycraft/combat/combat.json (edit it in CombatCraft).

const DATA_PATH := "res://armycraft/combat/combat.json"
const ROSTER_PATH := "res://armycraft/roster/units.json"

var rules: Dictionary = {}
var units: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			configure(parsed as Dictionary, _load_units())


func _load_units() -> Dictionary:
	if FileAccess.file_exists(ROSTER_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(ROSTER_PATH))
		if parsed is Dictionary:
			return (parsed as Dictionary).get("records", {})
	return {}


func configure(rule_data: Dictionary, unit_data: Dictionary) -> void:
	rules = rule_data
	units = unit_data


## Damage multiplier of an attacker class against a defender class (1.0 if the table has no entry).
func class_multiplier(attacker_class: String, defender_class: String) -> float:
	for line in String(rules.get("matrix", "")).split("\n"):
		var p := line.replace(",", " ").split(" ", false)
		if p.size() >= 3 and p[0] == attacker_class and p[1] == defender_class:
			return float(p[2])
	return 1.0


func hit_chance(attacker: Dictionary, distance: float, cover: float) -> float:
	var u: Dictionary = units.get(String(attacker.get("id", "")), {})
	var reach := float(u.get("range", 100.0))
	if distance > reach:
		return 0.0
	var range_factor := 1.0 if distance <= reach * 0.5 else lerpf(1.0, 0.5, (distance - reach * 0.5) / maxf(reach * 0.5, 0.001))
	var morale_factor := lerpf(0.5, 1.0, clampf(float(attacker.get("morale", 100.0)) / 100.0, 0.0, 1.0))
	return clampf(float(u.get("accuracy", 0.6)) * range_factor * (1.0 - cover) * morale_factor, 0.03, 0.97)


func attack(attacker: Dictionary, defender: Dictionary, distance: float, cover: float = 0.0) -> Dictionary:
	var out := {"hit": false, "damage": 0.0}
	var au: Dictionary = units.get(String(attacker.get("id", "")), {})
	var du: Dictionary = units.get(String(defender.get("id", "")), {})
	if rng.randf() > hit_chance(attacker, distance, cover):
		return out
	var raw := float(au.get("attack", 5.0)) * class_multiplier(String(au.get("class", "")), String(du.get("class", "")))
	var dmg := maxf(float(rules.get("min_damage", 1.0)), raw - float(du.get("armor", 0.0)) * float(rules.get("armor_factor", 1.0)))
	defender["hp"] = float(defender.get("hp", 0.0)) - dmg
	defender["morale"] = float(defender.get("morale", 100.0)) - float(rules.get("suppression", 4.0)) - dmg * float(rules.get("morale_per_damage", 0.5))
	out["hit"] = true
	out["damage"] = dmg
	return out


func is_out(state: Dictionary) -> bool:
	return float(state.get("hp", 0.0)) <= 0.0 or float(state.get("morale", 100.0)) <= float(rules.get("rout_morale", 0.0))
