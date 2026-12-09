@tool
extends "res://addons/zetra_blue/studio/sections_editor.gd"
## EULA page, in the Zetra White tab. Shows docs/EULA.md one section at a time (see sections_editor.gd).


func _get_id() -> String:
	return "eula"


func _get_title() -> String:
	return "EULA"


func _get_icon_name() -> String:
	return "Edit"


func _doc_file() -> String:
	return "EULA.md"
