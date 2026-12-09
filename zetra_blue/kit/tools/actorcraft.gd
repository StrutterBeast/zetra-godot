@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## ActorCraft (Zetra Green > Assets): a stat sheet and behaviour picker that creates a character scene.


func _spec() -> Dictionary:
	return {
		"id": "actorcraft", "title": "ActorCraft", "icon": "CharacterBody2D",
		"dir": "res://actorcraft", "file": "actors.json", "noun": "actor", "label_key": "name",
		"fields": [
			["name", "Name", "line", "New actor"],
			["sprite", "Sprite", "path", "", "Optional picture. Without one a coloured box is used."],
			["color", "Box colour", "color", "#c0504d"],
			["width", "Width", "int", 32],
			["height", "Height", "int", 32],
			["hp", "Health", "int", 20],
			["attack", "Attack", "int", 3],
			["speed", "Speed", "float", 60.0],
			["behavior", "Behaviour", "opt:idle,wander,chase,flee", "wander"],
			["sight", "Sight range", "float", 200.0, "How close the player must be for chase or flee. The player is the node in the group 'player'."],
		],
		"runtime": [["actor", "actor.gd"]],
		"buttons": [["Create scene", "_create_scene"]],
		"usage": "Press Create scene to make res://actorcraft/<id>.tscn, then drop it into your levels.",
	}


func _create_scene() -> void:
	_write_back()
	if not _records.has(_cur):
		_say("Select an actor first.")
		return
	if not _save_file() or not _copy_file(KIT_SRC % "actor", "res://actorcraft/actor.gd"):
		return
	var r := _current()
	var w := int(r.get("width", 32))
	var h := int(r.get("height", 32))
	var sprite := String(r.get("sprite", ""))
	var has_tex := sprite != "" and ResourceLoader.exists(sprite)
	var text := "[gd_scene load_steps=%d format=3]\n\n" % (4 if has_tex else 3)
	text += "[ext_resource type=\"Script\" path=\"res://actorcraft/actor.gd\" id=\"1\"]\n"
	if has_tex:
		text += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2\"]\n" % sprite
	text += "\n[sub_resource type=\"RectangleShape2D\" id=\"1\"]\nsize = Vector2(%d, %d)\n\n" % [w, h]
	text += "[node name=\"%s\" type=\"CharacterBody2D\"]\nscript = ExtResource(\"1\")\nactor_id = \"%s\"\n\n" % [_cur.capitalize().replace(" ", ""), _cur]
	text += "[node name=\"Shape\" type=\"CollisionShape2D\" parent=\".\"]\nshape = SubResource(\"1\")\n\n"
	if has_tex:
		text += "[node name=\"Sprite\" type=\"Sprite2D\" parent=\".\"]\ntexture = ExtResource(\"2\")\n"
	else:
		text += "[node name=\"Body\" type=\"ColorRect\" parent=\".\"]\noffset_left = %d.0\noffset_top = %d.0\noffset_right = %d.0\noffset_bottom = %d.0\ncolor = Color(%s)\n" % [-w / 2, -h / 2, w / 2, h / 2, _color_text(String(r.get("color", "#c0504d")))]
	var f := FileAccess.open("res://actorcraft/%s.tscn" % _cur, FileAccess.WRITE)
	if f == null:
		_say("Could not write the scene.")
		return
	f.store_string(text)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Created res://actorcraft/%s.tscn. Rebuild after changing stats so actors.json is up to date (Save is enough)." % _cur)


func _color_text(html: String) -> String:
	var c := Color.from_string(html, Color.WHITE)
	return "%f, %f, %f, 1" % [c.r, c.g, c.b]
