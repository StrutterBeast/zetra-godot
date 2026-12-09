extends Node
## Loot tables (written by LootCraft, autoload "Loot").
##     var drops: Array = Loot.roll("goblin")      # [{"item": "gold", "amount": 3}, ...]
## Each table has a number of rolls; every roll picks one entry by weight (or nothing).

const DATA_PATH := "res://lootcraft/loot.json"

var tables: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			tables = (parsed as Dictionary).get("records", {})


func roll(table_id: String) -> Array:
	var out: Array = []
	if not tables.has(table_id):
		push_warning("Loot: no table called '%s'" % table_id)
		return out
	var t: Dictionary = tables[table_id]
	var entries := parse_entries(String(t.get("entries", "")))
	var nothing := float(t.get("nothing_weight", 0.0))
	var total := nothing
	for e in entries:
		total += float(e["weight"])
	if total <= 0.0:
		return out
	for i in maxi(1, int(t.get("rolls", 1))):
		var r := rng.randf() * total
		for e in entries:
			r -= float(e["weight"])
			if r < 0.0:
				var lo := int(e["min"])
				var hi := maxi(lo, int(e["max"]))
				_add(out, String(e["item"]), rng.randi_range(lo, hi))
				break
	return out


func _add(list: Array, item: String, amount: int) -> void:
	for d in list:
		if String(d["item"]) == item:
			d["amount"] = int(d["amount"]) + amount
			return
	list.append({"item": item, "amount": amount})


## Lines like  gold | 50 | 1 | 5   (item | weight | min | max)
static func parse_entries(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		var p := line.split("|")
		if p[0].strip_edges() == "":
			continue
		out.append({"item": p[0].strip_edges(),
				"weight": float(p[1].strip_edges()) if p.size() > 1 else 1.0,
				"min": int(p[2].strip_edges()) if p.size() > 2 else 1,
				"max": int(p[3].strip_edges()) if p.size() > 3 else (int(p[2].strip_edges()) if p.size() > 2 else 1)})
	return out
