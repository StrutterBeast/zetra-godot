@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Blockgame template: a first-person voxel sandbox (break and place blocks) in 3D.


func _def() -> Dictionary:
	return {
		"preview": "block", "id": "tpl_blockgame", "title": "Blockgame", "icon": "GridMap",
		"folder": "res://templates/blockgame", "root_type": "Node3D",
		"blurb": "A first-person block-building sandbox. A hilly world made of cubes is generated when you press play (grass, dirt, stone, sand, wood, leaves, with trees). Walk, jump, break blocks with the left mouse button and place them with the right. Blocks are coloured, so no textures are needed; the world builds in chunks and only the chunk you change is rebuilt.",
		"options": [
			{"key": "TITLE", "label": "Game title", "type": "string", "default": "My Blockgame"},
			{"key": "CHUNKS", "label": "World size (chunks per side)", "type": "int", "default": 4, "min": 2, "max": 12, "tip": "Each chunk is 16x16 blocks. 4 = 64x64 blocks. Larger worlds take longer to generate."},
			{"key": "SEED", "label": "World seed", "type": "int", "default": 12345, "min": 0, "max": 999999999},
			{"key": "HILLS", "label": "Hill height", "type": "int", "default": 10, "min": 0, "max": 20},
			{"key": "TREES", "label": "Trees", "type": "bool", "default": true},
			{"key": "SPEED", "label": "Walk speed", "type": "float", "default": 5.5, "min": 1, "max": 20, "step": 0.5},
		],
		"files": [["blockgame/main.gd.tpl", "main.gd"]],
		"notes": "Controls: WASD move, Space jump, mouse look (click the window first), left click break, right click place, 1-6 or mouse wheel choose a block, F5 save the world, F9 load it, Esc free the mouse.\nWorlds are saved to user://blockgame.save.",
	}
