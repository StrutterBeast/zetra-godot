@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## MMO template: a server-authoritative multiplayer starter (Godot ENet). Host, join or run a dedicated server.


func _def() -> Dictionary:
	return {
		"preview": "mmo", "id": "tpl_mmo", "title": "MMO", "icon": "MultiplayerSpawner",
		"folder": "res://templates/mmo", "root_type": "Node2D",
		"blurb": "A small online world. One program is the server (it owns every position, monster and hit), everyone else joins it over the network. Log in with a name and password (the first login creates your account; progress is saved on the server). The world has four zones with tougher monsters, loot, two skills, and each player is only sent what is near them. Run it as Host (play and serve at once), Join (connect to someone), or as a dedicated server with no window.",
		"options": [
			{"key": "TITLE", "label": "Game title", "type": "string", "default": "My MMO"},
			{"key": "PORT", "label": "Server port", "type": "int", "default": 7777, "min": 1024, "max": 65535, "tip": "UDP port. Forward it on your router if friends join from outside your network."},
			{"key": "MAX_PLAYERS", "label": "Max players", "type": "int", "default": 32, "min": 2, "max": 500},
			{"key": "WORLD_SIZE", "label": "World size (pixels)", "type": "int", "default": 2400, "min": 600, "max": 20000, "step": 100},
			{"key": "MOBS", "label": "Monsters", "type": "int", "default": 12, "min": 0, "max": 200},
			{"key": "SPEED", "label": "Player speed", "type": "float", "default": 220.0, "min": 50, "max": 800, "step": 10},
		],
		"files": [["mmo/main.gd.tpl", "main.gd"], ["mmo/README.md.tpl", "README.md"]],
		"notes": "Test it: Debug > Customize Run Instances... and run 2 instances, then Host in one and Join (127.0.0.1) in the other.\nDedicated server: godot --headless --path <project> res://templates/mmo/main.tscn -- --server\nControls: WASD move, Space attack, Q fireball, E heal, 1 potion, Enter chat. Passwords are not encrypted on the wire yet; see README.md in the created folder before going public.",
	}
