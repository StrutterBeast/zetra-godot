@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## ItemCraft (Zetra Green > Assets): an item database with stats and crafting recipes.


func _spec() -> Dictionary:
	return {
		"id": "itemcraft", "title": "ItemCraft", "icon": "Object",
		"dir": "res://itemcraft", "file": "items.json", "noun": "item", "label_key": "name",
		"fields": [
			["name", "Name", "line", "New item"],
			["description", "Description", "text", ""],
			["type", "Type", "opt:weapon,armor,consumable,material,key,misc", "misc"],
			["icon", "Icon", "path", ""],
			["stack", "Stack size", "int", 99],
			["price", "Price", "int", 0],
			["stats", "Stats", "line", "", "Like attack=5, defense=2. Read with Items.stat(id, \"attack\")."],
			["recipe", "Recipe", "line", "", "What it takes to craft one, like iron:2, wood:1. Leave empty if it cannot be crafted."],
		],
		"runtime": [["items", "items.gd"]],
		"autoload": ["Items", "items.gd"],
		"usage": "Use Items.item_name(\"id\"), Items.stat(\"sword\", \"attack\"), Items.can_craft(\"sword\", inventory).",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		for k in _pairs(String((_records[id] as Dictionary).get("recipe", "")), ":"):
			if not _records.has(k):
				out.append("%s: the recipe needs '%s' which is not an item." % [id, k])
	return out
