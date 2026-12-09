@tool
extends "res://addons/zetra_blue/studio/sections_editor.gd"
## Terms of Service page, in the Zetra White tab. Shows docs/TERMS_OF_SERVICE.md one section at a time (see sections_editor.gd).


func _get_id() -> String:
	return "terms"


func _get_title() -> String:
	return "Terms of Service"


func _get_icon_name() -> String:
	return "Edit"


func _doc_file() -> String:
	return "TERMS_OF_SERVICE.md"
