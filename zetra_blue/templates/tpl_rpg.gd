@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## RPG template: top-down tile world with NPCs, chests, turn-based battles, levels.


func _def() -> Dictionary:
	return {
		"preview": "rpg", "id": "tpl_rpg", "title": "RPG", "icon": "CharacterBody2D",
		"folder": "res://templates/rpg", "root_type": "Node2D",
		"blurb": "A top-down role-playing game you can play right away: walk a tile map with the arrow keys, talk to villagers (Enter), open chests, and fight monsters in turn-based battles. You earn XP, level up, collect gold and heal with potions. The map is a block of text near the top of main.gd, so you can redraw the world by typing.",
		"options": [
			{"key": "TITLE", "label": "Game title", "type": "string", "default": "My RPG"},
			{"key": "HERO", "label": "Hero name", "type": "string", "default": "Hero"},
			{"key": "HP", "label": "Starting HP", "type": "int", "default": 30, "min": 5, "max": 999},
			{"key": "ATTACK", "label": "Starting attack", "type": "int", "default": 6, "min": 1, "max": 99},
			{"key": "SPEED", "label": "Walk speed (tiles per second)", "type": "float", "default": 5.0, "min": 1, "max": 15, "step": 0.5},
		],
		"files": [["rpg/main.gd.tpl", "main.gd"]],
		"notes": "Controls: arrow keys move, Enter/Space talks and opens chests. Walk into a monster to fight. Map legend in main.gd: # wall, ~ water, T tree, . floor, P hero, N villager, E monster, C chest.",
	}
