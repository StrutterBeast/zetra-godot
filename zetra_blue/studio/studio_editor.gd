@tool
extends VBoxContainer
## Base class for every editor hosted in the Zetra Blue main-screen tab.
## Same idea as DialogicEditor in Dialogic 2: the manager (studio_main.gd) registers editors,
## shows one at a time under the top bar, and calls these hooks.

## Set by the manager when the editor is registered.
var studio: Control


## Unique id used to open this editor: studio.open_editor("my_id").
func _get_id() -> String:
	return ""


## Text of the button in the top bar.
func _get_title() -> String:
	return "Editor"


## Name of a built-in editor icon for the top bar button (see the editor's icon list).
func _get_icon_name() -> String:
	return "Node"


## Called once, right after the editor was added to the tree. Build your UI here.
func _register() -> void:
	pass


## Called every time the editor is shown (tab opened, or the main screen became visible again).
func _open(_extra = null) -> void:
	pass


## Called when another editor replaces this one or the whole tab is hidden.
func _close() -> void:
	pass


## Called before _close() and whenever the project saves. Write unsaved work to disk here.
func _save_changes() -> void:
	pass
