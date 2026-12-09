@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Textures (Zetra Green tab): a Unity-style drag and drop texture browser.
##  - Browse project folders as a thumbnail grid.
##  - Drag a thumbnail onto any texture slot in Godot's Inspector (it uses the same drag data as the FileSystem dock),
##    or onto the Albedo / Normal / Roughness / Metallic / Emission / AO slots on this page to build a material.
##  - Drop image files from your computer onto this tab to copy them into the current folder.
##  - Apply the material to the selected node(s), or save it as a .tres.

const IMAGE_EXT := ["png", "jpg", "jpeg", "webp", "tga", "bmp", "svg", "exr", "hdr"]
const SLOTS := ["Albedo", "Normal", "Roughness", "Metallic", "Emission", "AO"]
const MAX_ITEMS := 400

var _folder: String = "res://"
var _path_edit: LineEdit
var _filter: LineEdit
var _size: HSlider
var _grid: ItemList
var _material := StandardMaterial3D.new()
var _slot_rects: Dictionary = {}
var _name_edit: LineEdit
var _msg: Label


func _get_id() -> String:
	return "textures"


func _get_title() -> String:
	return "Textures"


func _get_icon_name() -> String:
	return "ImageTexture"


func _register() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(_btn("Up", _on_up))
	_path_edit = LineEdit.new()
	_path_edit.text = _folder
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_edit.text_submitted.connect(_on_path_submitted)
	top.add_child(_path_edit)
	top.add_child(_btn("Refresh", _refresh))
	_filter = LineEdit.new()
	_filter.placeholder_text = "filter"
	_filter.custom_minimum_size = Vector2(140, 0)
	_filter.text_changed.connect(func(_t: String): _refresh())
	top.add_child(_filter)
	_size = HSlider.new()
	_size.min_value = 48
	_size.max_value = 192
	_size.step = 8
	_size.value = 96
	_size.custom_minimum_size = Vector2(110, 0)
	_size.value_changed.connect(func(_v: float): _refresh())
	top.add_child(_size)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	_grid = ItemList.new()
	_grid.icon_mode = ItemList.ICON_MODE_TOP
	_grid.max_columns = 0
	_grid.same_column_width = true
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.item_activated.connect(_on_item_activated)
	_grid.set_drag_forwarding(_grid_get_drag, Callable(), Callable())
	split.add_child(_grid)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(260, 0)
	split.add_child(side)
	var h := Label.new()
	h.text = "Material  (drop textures on the slots)"
	side.add_child(h)
	var slot_grid := GridContainer.new()
	slot_grid.columns = 2
	side.add_child(slot_grid)
	for slot in SLOTS:
		slot_grid.add_child(_make_slot(String(slot)))
	_name_edit = LineEdit.new()
	_name_edit.text = "new_material"
	side.add_child(_name_edit)
	side.add_child(_btn("Save material (.tres) in this folder", _on_save_material))
	side.add_child(_btn("Apply to selected node(s)", _on_apply))
	side.add_child(_btn("Clear slots", _on_clear))

	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_msg)

	var win: Window = get_window()
	if win != null:
		win.files_dropped.connect(_on_os_files)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_on_fs_changed)
	_refresh()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _open(_extra = null) -> void:
	_refresh()


func _say(t: String) -> void:
	if _msg != null:
		_msg.text = t


# --- grid -------------------------------------------------------------------------------------

func _is_image(path: String) -> bool:
	return IMAGE_EXT.has(path.get_extension().to_lower())


func _refresh() -> void:
	if _grid == null:
		return
	_grid.clear()
	_path_edit.text = _folder
	var sz: int = int(_size.value)
	_grid.fixed_icon_size = Vector2i(sz, sz)
	var filter: String = _filter.text.strip_edges().to_lower()
	var dir: DirAccess = DirAccess.open(_folder)
	if dir == null:
		_say("Cannot open %s." % _folder)
		return
	var theme: Theme = EditorInterface.get_editor_theme()
	var folder_icon: Texture2D = theme.get_icon("Folder", "EditorIcons") if theme != null and theme.has_icon("Folder", "EditorIcons") else null
	var dirs: PackedStringArray = dir.get_directories()
	dirs.sort()
	for d in dirs:
		if String(d).begins_with("."):
			continue
		var i: int = _grid.add_item(String(d), folder_icon)
		_grid.set_item_metadata(i, {"dir": _folder.path_join(String(d))})
	var files: PackedStringArray = dir.get_files()
	files.sort()
	var count: int = 0
	for f in files:
		var fs: String = String(f)
		if not _is_image(fs) or (filter != "" and not fs.to_lower().contains(filter)):
			continue
		if count >= MAX_ITEMS:
			_say("Showing the first %d images. Use the filter to narrow down." % MAX_ITEMS)
			break
		var p: String = _folder.path_join(fs)
		var i2: int = _grid.add_item(fs, _thumb(p))
		_grid.set_item_metadata(i2, {"file": p})
		_grid.set_item_tooltip(i2, p)
		count += 1


func _load_texture(p: String) -> Texture2D:
	if ResourceLoader.exists(p):
		var r: Resource = ResourceLoader.load(p)
		if r is Texture2D:
			return r
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(p))
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null


func _thumb(p: String) -> Texture2D:
	return _load_texture(p)


func _on_up() -> void:
	if _folder == "res://":
		return
	var parent: String = _folder.get_base_dir()
	_folder = parent if parent.begins_with("res://") else "res://"
	_refresh()


func _on_path_submitted(t: String) -> void:
	var p: String = t.strip_edges()
	if DirAccess.dir_exists_absolute(p):
		_folder = p
		_refresh()
	else:
		_say("No such folder: %s" % p)


func _on_item_activated(i: int) -> void:
	var meta: Dictionary = _grid.get_item_metadata(i)
	if meta.has("dir"):
		_folder = String(meta["dir"])
		_refresh()
	elif meta.has("file"):
		_set_slot("Albedo", String(meta["file"]))


# --- drag out of the grid ------------------------------------------------------------------------

func _grid_get_drag(at: Vector2) -> Variant:
	var i: int = _grid.get_item_at_position(at, true)
	if i < 0:
		return null
	var meta: Dictionary = _grid.get_item_metadata(i)
	if not meta.has("file"):
		return null
	var p: String = String(meta["file"])
	var preview := TextureRect.new()
	preview.texture = _grid.get_item_icon(i)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(64, 64)
	_grid.set_drag_preview(preview)
	# Same shape as the FileSystem dock, so it works on Inspector texture slots too.
	return {"type": "files", "files": PackedStringArray([p])}


# --- material slots ---------------------------------------------------------------------------------

func _make_slot(slot: String) -> Control:
	var box := VBoxContainer.new()
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(112, 112)
	panel.tooltip_text = "Drop a texture here"
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rect)
	panel.set_drag_forwarding(Callable(), _slot_can_drop.bind(slot), _slot_drop.bind(slot))
	_slot_rects[slot] = rect
	box.add_child(panel)
	var l := Label.new()
	l.text = slot
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return box


func _dropped_image(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return ""
	var d: Dictionary = data
	if String(d.get("type", "")) != "files":
		return ""
	var files: Variant = d.get("files", [])
	if (files is PackedStringArray or files is Array) and files.size() > 0 and _is_image(String(files[0])):
		return String(files[0])
	return ""


func _slot_can_drop(_at: Vector2, data: Variant, _slot: String) -> bool:
	return _dropped_image(data) != ""


func _slot_drop(_at: Vector2, data: Variant, slot: String) -> void:
	var p: String = _dropped_image(data)
	if p != "":
		_set_slot(slot, p)


func _set_slot(slot: String, path: String) -> void:
	var tex: Texture2D = _load_texture(path)
	if tex == null:
		_say("Could not load %s (is it imported yet?)." % path)
		return
	match slot:
		"Albedo":
			_material.albedo_texture = tex
		"Normal":
			_material.normal_enabled = true
			_material.normal_texture = tex
		"Roughness":
			_material.roughness_texture = tex
		"Metallic":
			_material.metallic_texture = tex
		"Emission":
			_material.emission_enabled = true
			_material.emission_texture = tex
		"AO":
			_material.ao_enabled = true
			_material.ao_texture = tex
	(_slot_rects[slot] as TextureRect).texture = tex
	_say("%s = %s" % [slot, path.get_file()])


func _on_clear() -> void:
	_material = StandardMaterial3D.new()
	for slot in _slot_rects:
		(_slot_rects[slot] as TextureRect).texture = null
	_say("Cleared.")


func _on_save_material() -> void:
	var n: String = _name_edit.text.strip_edges().validate_filename()
	if n == "":
		n = "new_material"
	var p: String = _folder.path_join(n + ".tres")
	var err: Error = ResourceSaver.save(_material, p)
	if err != OK:
		_say("Could not save %s (error %d)." % [p, err])
		return
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved %s." % p)


func _on_apply() -> void:
	var nodes: Array = EditorInterface.get_selection().get_selected_nodes()
	var done: int = 0
	for n in nodes:
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					mi.set_surface_override_material(s, _material)
				done += 1
		elif n is GeometryInstance3D:
			(n as GeometryInstance3D).material_override = _material
			done += 1
	if done == 0:
		_say("Select a MeshInstance3D (or other 3D visual node) in the scene first.")
		return
	EditorInterface.mark_scene_as_unsaved()
	_say("Applied to %d node(s)." % done)


# --- files dropped from the computer ----------------------------------------------------------------------

func _on_os_files(files: PackedStringArray) -> void:
	if not is_visible_in_tree():
		return
	var copied: int = 0
	for f in files:
		var src: String = String(f)
		if not _is_image(src):
			continue
		var dst: String = _folder.path_join(src.get_file())
		if FileAccess.file_exists(dst):
			continue
		if DirAccess.copy_absolute(src, ProjectSettings.globalize_path(dst)) == OK:
			copied += 1
	if copied > 0:
		EditorInterface.get_resource_filesystem().scan()
		_say("Copied %d image(s) into %s." % [copied, _folder])


func _on_fs_changed() -> void:
	if is_visible_in_tree():
		_refresh()
