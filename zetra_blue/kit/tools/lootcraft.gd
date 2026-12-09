@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## LootCraft (Zetra Green > Bolt): loot tables with weights and a drop-rate preview.


func _spec() -> Dictionary:
	return {
		"id": "lootcraft", "title": "LootCraft", "icon": "Groups",
		"dir": "res://lootcraft", "file": "loot.json", "noun": "table", "label_key": "",
		"fields": [
			["entries", "Entries", "text", "gold | 50 | 1 | 5\npotion | 10 | 1 | 1", "One per line:  item | weight | min | max"],
			["rolls", "Rolls", "int", 1, "How many times the table is rolled."],
			["nothing_weight", "Nothing weight", "float", 0.0, "Weight of dropping nothing on a roll."],
		],
		"runtime": [["loot", "loot.gd"]],
		"autoload": ["Loot", "loot.gd"],
		"buttons": [["Preview rates", "_preview"]],
		"usage": "Use var drops = Loot.roll(\"goblin\"); each drop is {item, amount}.",
	}


func _entries(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		var p := line.split("|")
		if p[0].strip_edges() == "":
			continue
		out.append([p[0].strip_edges(), float(p[1].strip_edges()) if p.size() > 1 else 1.0, p])
	return out


func _preview() -> void:
	_write_back()
	var r := _current()
	if r.is_empty():
		_say("Select a table first.")
		return
	var entries := _entries(String(r.get("entries", "")))
	var nothing := float(r.get("nothing_weight", 0.0))
	var total := nothing
	for e in entries:
		total += float(e[1])
	if total <= 0.0:
		_say("Total weight is 0, so nothing can drop.")
		return
	var lines := PackedStringArray()
	for e in entries:
		lines.append("%s: %.1f%% per roll" % [e[0], float(e[1]) / total * 100.0])
	if nothing > 0.0:
		lines.append("nothing: %.1f%% per roll" % [nothing / total * 100.0])
	_say("Rolls: %d\n%s" % [int(r.get("rolls", 1)), "\n".join(lines)])


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	var items := _ids_from("res://itemcraft/items.json")
	for id in _order:
		var entries := _entries(String((_records[id] as Dictionary).get("entries", "")))
		if entries.is_empty():
			out.append("%s has no entries." % id)
		for e in entries:
			if float(e[1]) <= 0.0:
				out.append("%s: '%s' has weight 0." % [id, e[0]])
			if not items.is_empty() and not items.has(String(e[0])):
				out.append("%s: '%s' is not in ItemCraft." % [id, e[0]])
	return out
