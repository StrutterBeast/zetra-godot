@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Base for the document pages in the Zetra White tab (EULA, Policies, Terms of Service). The sections of a
## docs/*.md file are listed on the left (each "## " heading is one section); click one and only that section
## is shown on the right, the same way the Overview page shows one module at a time.
## A page sets _doc_file() and the usual _get_id() / _get_title().

var _list: ItemList
var _viewer: RichTextLabel
var _sections: Array = []  # [title, text] per section, in the order of the file


## File inside docs/ that this page shows.
func _doc_file() -> String:
	return ""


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
	_viewer.text = "Pick a section on the left to read it."
	split.add_child(_viewer)

	_load_sections()


func _open(_extra = null) -> void:
	var keep := _list.get_selected_items()
	_load_sections()
	if keep.size() > 0 and int(keep[0]) < _list.item_count:
		_list.select(int(keep[0]))


func _load_sections() -> void:
	_sections.clear()
	_list.clear()
	var path := "res://addons/zetra_blue/docs/" + _doc_file()
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		_viewer.text = "docs/%s is missing. Reinstall Zetra Blue." % _doc_file()
		return
	var title := "Introduction"
	var body: PackedStringArray = PackedStringArray()
	var started := false
	for line in text.split("\n"):
		if line.begins_with("## "):
			if started and "\n".join(body).strip_edges() != "":
				_sections.append([title, "\n".join(body).strip_edges()])
			title = line.substr(3).strip_edges()
			body = PackedStringArray()
			started = true
		elif line.begins_with("# ") and not started:
			title = line.substr(2).strip_edges()
			started = true
		else:
			body.append(line)
	if "\n".join(body).strip_edges() != "":
		_sections.append([title, "\n".join(body).strip_edges()])
	for s in _sections:
		_list.add_item(String(s[0]))


func _on_selected(index: int) -> void:
	if index < 0 or index >= _sections.size():
		return
	var s: Array = _sections[index]
	_viewer.text = "%s\n\n%s" % [String(s[0]), String(s[1])]
