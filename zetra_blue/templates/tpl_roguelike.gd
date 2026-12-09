@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Roguelike Dungeon template. Source: templates/files/roguelike/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_roguelike", "title": "Roguelike Dungeon", "icon": "Node2D", "preview": "roguelike",
		"folder": "res://templates/roguelike", "root_type": "Node2D",
		"blurb": "A turn-based dungeon crawler with a new dungeon every run. Explore rooms and corridors, fight monsters by walking into them, drink potions, and descend. You see only what is near you; the world remembers where you have been.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Dungeon Crawl"}, {"key": "WIDTH", "label": "Map width (tiles)", "type": "int", "default": 48, "min": 30, "max": 56}, {"key": "HEIGHT", "label": "Map height (tiles)", "type": "int", "default": 28, "min": 18, "max": 30}, {"key": "SIGHT", "label": "Sight range", "type": "int", "default": 6, "min": 2, "max": 12}, {"key": "HP", "label": "Hit points", "type": "int", "default": 20, "min": 5, "max": 300}],
		"files": [["roguelike/main.gd.tpl", "main.gd"]],
		"notes": "Controls: arrow keys or WASD move and attack, Space waits, Enter restarts after dying.",
	}
