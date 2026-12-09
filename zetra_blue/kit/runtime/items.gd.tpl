extends Node
## Items (written by ItemCraft, autoload "Items"). Data lives in res://itemcraft/items.json.
##     Items.item_name("potion")   Items.stat("sword", "attack")   Items.of_type("weapon")
##     Items.can_craft("sword", inventory)   Items.craft("sword", inventory)
## An inventory is just a Dictionary of item id -> count.

const DATA_PATH := "res://itemcraft/items.json"

var items: Dictionary = {}
var order: Array = []


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			items = (parsed as Dictionary).get("records", {})
			order = (parsed as Dictionary).get("order", items.keys())


func has_item(id: String) -> bool:
	return items.has(id)


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func item_name(id: String) -> String:
	return String(get_item(id).get("name", id))


func icon(id: String) -> Texture2D:
	var p := String(get_item(id).get("icon", ""))
	if p != "" and ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


func price(id: String) -> int:
	return int(get_item(id).get("price", 0))


func max_stack(id: String) -> int:
	return maxi(1, int(get_item(id).get("stack", 1)))


func stats_of(id: String) -> Dictionary:
	var out := {}
	for k in _pairs(String(get_item(id).get("stats", ""))):
		var v: String = _pairs(String(get_item(id).get("stats", "")))[k]
		out[k] = float(v) if v.is_valid_float() else 0.0
	return out


func stat(id: String, key: String, fallback: float = 0.0) -> float:
	return float(stats_of(id).get(key, fallback))


func of_type(type_name: String) -> Array:
	var out: Array = []
	for id in order:
		if String((items[id] as Dictionary).get("type", "")) == type_name:
			out.append(id)
	return out


## item id -> amount needed. Empty when the item cannot be crafted.
func recipe(id: String) -> Dictionary:
	var out := {}
	var raw := _pairs(String(get_item(id).get("recipe", "")))
	for k in raw:
		out[k] = int(raw[k])
	return out


func can_craft(id: String, inventory: Dictionary) -> bool:
	var r := recipe(id)
	if r.is_empty():
		return false
	for k in r:
		if int(inventory.get(k, 0)) < int(r[k]):
			return false
	return true


func craft(id: String, inventory: Dictionary) -> bool:
	if not can_craft(id, inventory):
		return false
	var r := recipe(id)
	for k in r:
		inventory[k] = int(inventory[k]) - int(r[k])
	inventory[id] = int(inventory.get(id, 0)) + 1
	return true


func _pairs(text: String) -> Dictionary:
	var out := {}
	for p in text.replace("\n", ",").split(","):
		var bits := p.strip_edges().replace("=", ":").split(":")
		if bits[0].strip_edges() != "":
			out[bits[0].strip_edges()] = bits[1].strip_edges() if bits.size() > 1 else "1"
	return out
