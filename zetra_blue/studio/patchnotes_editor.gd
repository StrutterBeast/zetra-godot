@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Patch notes page, in the Zetra White (miscellaneous) tab. Every version is listed on the left; click one and
## only that version is shown on the right, the same way the Overview page shows one module at a time.
## The text comes from docs/PATCH_NOTES.md: each "## vX.Y.Z" heading starts a version.

const NOTES_PATH := "res://addons/zetra_blue/docs/PATCH_NOTES.md"

var _list: ItemList
var _viewer: RichTextLabel
var _versions: Array = []  # [title, text] per version, newest first (the order of the file)


func _get_id() -> String:
	return "patchnotes"


func _get_title() -> String:
	return "Patch notes"


func _get_icon_name() -> String:
	return "Edit"


func _register() -> void:
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	split.add_child(left)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_selected)
	left.add_child(_list)

	_viewer = RichTextLabel.new()
	_viewer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewer.selection_enabled = true
	_viewer.text = "Pick a version on the left to read what changed in it."
	split.add_child(_viewer)

	_load_versions()


func _open(_extra = null) -> void:
	# Reload so the list is current after the plugin was updated, and keep the selected version.
	var keep := _list.get_selected_items()
	_load_versions()
	if keep.size() > 0 and int(keep[0]) < _list.item_count:
		_list.select(int(keep[0]))


func _load_versions() -> void:
	_versions.clear()
	_list.clear()
	var text := FileAccess.get_file_as_string(NOTES_PATH)
	if text == "":
		_viewer.text = "docs/PATCH_NOTES.md is missing. Reinstall Zetra Blue."
		return
	var title := ""
	var body: PackedStringArray = PackedStringArray()
	for line in text.split("\n"):
		if line.begins_with("## "):
			if title != "":
				_versions.append([title, "\n".join(body).strip_edges()])
			title = line.substr(3).strip_edges()
			body = PackedStringArray()
		elif title != "":
			body.append(line)
	if title != "":
		_versions.append([title, "\n".join(body).strip_edges()])
	for v in _versions:
		_list.add_item(String(v[0]))


func _on_selected(index: int) -> void:
	if index < 0 or index >= _versions.size():
		return
	var v: Array = _versions[index]
	_viewer.text = "%s\n\n%s" % [String(v[0]), String(v[1])]
