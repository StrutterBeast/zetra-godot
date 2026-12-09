@tool
extends "res://addons/zetra_blue/studio/sections_editor.gd"
## Policies page, in the Zetra White tab. Shows docs/POLICIES.md one section at a time (see sections_editor.gd).


func _get_id() -> String:
	return "policies"


func _get_title() -> String:
	return "Policies"


func _get_icon_name() -> String:
	return "Edit"


func _doc_file() -> String:
	return "POLICIES.md"
