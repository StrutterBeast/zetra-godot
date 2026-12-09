@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Card Battler template. Source: templates/files/cards/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_cards", "title": "Card Battler", "icon": "Control", "preview": "cards",
		"folder": "res://templates/cards", "root_type": "Control",
		"blurb": "A deckbuilder in the style of roguelike card games. Draw five cards, spend three energy, and defeat a line of enemies that telegraph their next move. After each win pick one of three cards to add to your deck.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Card Battler"}, {"key": "HP", "label": "Your hit points", "type": "int", "default": 50, "min": 10, "max": 500}, {"key": "FIGHTS", "label": "Fights to win", "type": "int", "default": 6, "min": 1, "max": 20}],
		"files": [["cards/main.gd.tpl", "main.gd"]],
		"notes": "Add cards by editing CARDS in main.gd: name, energy cost, kind (attack, block, heal, draw, energy), amount, text.",
	}
