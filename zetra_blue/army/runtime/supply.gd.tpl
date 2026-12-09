extends Node
## Supply (written by SupplyCraft, autoload "Supply"): resource pools per faction (ammo, fuel, rations, money...).
##     Supply.setup_faction("north")               # fills the pools with the start amounts
##     Supply.has("north", "ammo", 20)   Supply.spend("north", "ammo", 20)   Supply.add("north", "fuel", 50)
##     Supply.tick(delta)                          # call each frame or on a timer to apply regeneration
## Signals: changed(faction, resource, amount), ran_out(faction, resource). Saved with the SaveSystem.

signal changed(faction: String, resource: String, amount: float)
signal ran_out(faction: String, resource: String)

const DATA_PATH := "res://armycraft/supply/supply.json"

var defs: Dictionary = {}
var order: Array = []
var pools: Dictionary = {}


func _ready() -> void:
	add_to_group("persist")
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			defs = (parsed as Dictionary).get("records", {})
			order = (parsed as Dictionary).get("order", defs.keys())


func setup_faction(faction: String) -> void:
	var pool := {}
	for id in order:
		pool[id] = float((defs[id] as Dictionary).get("start", 0.0))
	pools[faction] = pool


func amount(faction: String, resource: String) -> float:
	return float((pools.get(faction, {}) as Dictionary).get(resource, 0.0))


func has(faction: String, resource: String, need: float) -> bool:
	return amount(faction, resource) >= need


func add(faction: String, resource: String, value: float) -> void:
	if not pools.has(faction):
		setup_faction(faction)
	var cap := float((defs.get(resource, {}) as Dictionary).get("max", 1e12))
	var pool: Dictionary = pools[faction]
	pool[resource] = clampf(amount(faction, resource) + value, 0.0, cap)
	changed.emit(faction, resource, float(pool[resource]))


func spend(faction: String, resource: String, value: float) -> bool:
	if not has(faction, resource, value):
		ran_out.emit(faction, resource)
		return false
	add(faction, resource, -value)
	return true


## Applies regeneration (per second). Pass a faction, or leave it empty for every faction.
func tick(delta: float, faction: String = "") -> void:
	var who: Array = pools.keys() if faction == "" else [faction]
	for f in who:
		for id in order:
			var change := float((defs[id] as Dictionary).get("regen", 0.0)) * delta
			if change != 0.0:
				add(String(f), String(id), change)


func save_data() -> Dictionary:
	return {"pools": pools}


func load_data(d: Dictionary) -> void:
	pools = d.get("pools", pools)
