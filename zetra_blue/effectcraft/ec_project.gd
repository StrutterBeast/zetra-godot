@tool
extends VBoxContainer
## The Project panel: compositions, folders and footage, with search and drag and drop.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")

var ed
var _tree: Tree
var _details: Label
var _thumb: TextureRect
var _search: LineEdit
var _collapsed: Dictionary = {}
var _selected := 0


func setup(editor) -> void:
	ed = editor
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	var head := _header("Project")
	add_child(head)
	var dpanel := PanelContainer.new()
	dpanel.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 8))
	dpanel.custom_minimum_size.y = 92
	add_child(dpanel)
	var dh := HBoxContainer.new()
	dpanel.add_child(dh)
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = Vector2(80, 64)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.visible = false
	dh.add_child(_thumb)
	_details = Label.new()
	_details.text = "Select an item to see its details"
	_details.add_theme_color_override("font_color", UI.MUTED)
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dh.add_child(_details)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 8, 4))
	add_child(sp)
	_search = LineEdit.new()
	_search.placeholder_text = "Search project"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: rebuild())
	sp.add_child(_search)
	_tree = Tree.new()
	_tree.columns = 4
	_tree.column_titles_visible = true
	_tree.set_column_title(0, "Name")
	_tree.set_column_title(1, "Type")
	_tree.set_column_title(2, "Size")
	_tree.set_column_title(3, "Frame Rate")
	_tree.set_column_expand(0, true)
	_tree.set_column_custom_minimum_width(0, 120)
	for c in [1, 2, 3]:
		_tree.set_column_expand(c, false)
	_tree.set_column_custom_minimum_width(1, 84)
	_tree.set_column_custom_minimum_width(2, 84)
	_tree.set_column_custom_minimum_width(3, 80)
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.allow_reselect = true
	_tree.item_selected.connect(_on_selected)
	_tree.item_activated.connect(_on_activated)
	_tree.item_collapsed.connect(func(it: TreeItem) -> void:
		_collapsed[int(it.get_metadata(0))] = it.collapsed)
	_tree.set_drag_forwarding(_drag, _can_drop, _drop)
	add_child(_tree)
	add_child(_build_footer())
	ed.project_changed.connect(rebuild)
	rebuild()


func _header(title: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 12, 6))
	var l := Label.new()
	l.text = title + "  ≡"
	l.add_theme_color_override("font_color", Color.WHITE)
	p.add_child(l)
	return p


func _build_footer() -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UI._sb(UI.BG1, Color(0, 0, 0, 0), 0, 0, 8, 4))
	var h := HBoxContainer.new()
	bg.add_child(h)
	var gear := MenuButton.new()
	gear.flat = true
	gear.text = "⚙"
	gear.tooltip_text = "Project menu"
	var pop := gear.get_popup()
	pop.add_item("Import File...", 0)
	pop.add_item("New Composition...", 1)
	pop.add_item("New Folder", 2)
	pop.add_separator()
	pop.add_item("Open Selected Composition", 3)
	pop.id_pressed.connect(_gear)
	h.add_child(gear)
	var bpc := Label.new()
	bpc.text = "8 bpc"
	bpc.add_theme_color_override("font_color", UI.MUTED)
	bpc.tooltip_text = "EffectCraft renders 8 bits per channel"
	h.add_child(bpc)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	var nf := UI.IcoBtn.new("folder", "New folder", Vector2(26, 26))
	nf.pressed.connect(func() -> void: ed.new_folder())
	h.add_child(nf)
	var nc := UI.IcoBtn.new("comp", "New composition", Vector2(26, 26))
	nc.pressed.connect(func() -> void: ed.new_comp_dialog())
	h.add_child(nc)
	var del := UI.IcoBtn.new("trash", "Delete the selected item", Vector2(26, 26))
	del.pressed.connect(func() -> void: ed.delete_item(_selected))
	h.add_child(del)
	return bg


func _gear(i: int) -> void:
	match i:
		0:
			ed.import_dialog()
		1:
			ed.new_comp_dialog()
		2:
			ed.new_folder()
		3:
			if _selected != 0:
				ed.open_item(_selected)


func rebuild() -> void:
	if _tree == null:
		return
	_tree.clear()
	var root := _tree.create_item()
	_fill(root, 0)
	var sel := _selected
	if sel != 0 and ed.doc.item(sel).is_empty():
		_selected = 0
		_show_details()


func _children_of(parent: int) -> Array:
	var out: Array = []
	var q := _search.text.strip_edges().to_lower() if _search != null else ""
	for it in ed.doc.items:
		if int(it["parent"]) == parent:
			if q != "" and String(it["type"]) != "folder" and String(it["name"]).to_lower().find(q) < 0:
				continue
			out.append(it)
	out.sort_custom(func(a, b) -> bool: return String(a["name"]).to_lower() < String(b["name"]).to_lower())
	return out


func _fill(parent_ti: TreeItem, parent_id: int) -> void:
	for it in _children_of(parent_id):
		var ti := _tree.create_item(parent_ti)
		var id := int(it["id"])
		ti.set_metadata(0, id)
		ti.set_text(0, String(it["name"]))
		ti.set_text(1, {"comp": "Composition", "folder": "Folder", "footage": "Image" }.get(String(it["type"]), "Item") if String(it.get("kind", "")) != "audio" else "Audio")
		var lc: Color = Doc.LABELS[int(it.get("label", 0))][1]
		ti.set_custom_color(1, UI.MUTED)
		ti.set_custom_color(2, UI.MUTED)
		ti.set_custom_color(3, UI.MUTED)
		ti.set_icon(0, _icon_for(String(it["type"]), lc))
		ti.set_icon_max_width(0, 16)
		if String(it["type"]) == "comp":
			ti.set_text(2, "%d x %d" % [int(it["w"]), int(it["h"])])
			ti.set_text(3, "%s" % [("%.2f" % float(it["fps"])).trim_suffix("0").trim_suffix(".0")])
		if String(it["type"]) == "folder":
			_fill(ti, id)
			ti.collapsed = bool(_collapsed.get(id, false)) and _search.text == ""
		if id == _selected:
			ti.select(0)


var _icon_cache: Dictionary = {}


func _icon_for(type: String, col: Color) -> Texture2D:
	var key := "%s%s" % [type, col.to_html()]
	if _icon_cache.has(key):
		return _icon_cache[key]
	var vp := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var c := col.lightened(0.15)
	match type:
		"comp":
			for y in range(3, 13):
				for x in range(2, 14):
					var border := x == 2 or x == 13 or y == 3 or y == 12 or y == 6 or x == 6
					if border:
						vp.set_pixel(x, y, c)
		"folder":
			for y in range(4, 13):
				for x in range(1, 15):
					if y == 4 and x > 6:
						continue
					vp.set_pixel(x, y, c)
		_:
			for y in range(3, 13):
				for x in range(2, 14):
					vp.set_pixel(x, y, c if (x + y) % 3 != 0 else c.darkened(0.3))
	var tex := ImageTexture.create_from_image(vp)
	_icon_cache[key] = tex
	return tex


func select_id(id: int) -> void:
	_selected = id
	rebuild()
	_show_details()


func _on_selected() -> void:
	var it := _tree.get_selected()
	if it == null:
		return
	_selected = int(it.get_metadata(0))
	_show_details()


func _on_activated() -> void:
	var it := _tree.get_selected()
	if it != null:
		ed.open_item(int(it.get_metadata(0)))


func _show_details() -> void:
	_thumb.visible = false
	var it: Dictionary = ed.doc.item(_selected) if _selected != 0 else {}
	if it.is_empty():
		_details.text = "Select an item to see its details"
		_details.add_theme_color_override("font_color", UI.MUTED)
		_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	_details.add_theme_color_override("font_color", UI.TEXT)
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	match String(it["type"]):
		"comp":
			_details.text = "%s\n%d x %d  (1.00)\nΔ %s,  %s fps" % [it["name"], int(it["w"]), int(it["h"]), Doc.timecode(float(it["dur"]), float(it["fps"])), ("%.2f" % float(it["fps"])).trim_suffix("0").trim_suffix(".0")]
		"folder":
			_details.text = "%s\nFolder, %d items" % [it["name"], _children_of(int(it["id"])).size()]
		_:
			var tex: Texture2D = ed.doc.texture_for(String(it["path"])) if String(it.get("kind", "image")) == "image" else null
			if tex != null:
				_thumb.texture = tex
				_thumb.visible = true
				_details.text = "%s\n%d x %d" % [it["name"], int(tex.get_width()), int(tex.get_height())]
			else:
				_details.text = "%s\n%s" % [it["name"], it["path"]]


# --- drag and drop ------------------------------------------------------------------------------------------------

func _drag(_pos: Vector2):
	var it := _tree.get_selected()
	if it == null:
		return null
	var id := int(it.get_metadata(0))
	var pv := Label.new()
	pv.text = "  " + it.get_text(0)
	_tree.set_drag_preview(pv)
	return {"ec_item": id}


func _can_drop(pos: Vector2, data) -> bool:
	if not (data is Dictionary and data.has("ec_item")):
		return false
	var target := _tree.get_item_at_position(pos)
	if target == null:
		return true
	var tid := int(target.get_metadata(0))
	var t: Dictionary = ed.doc.item(tid)
	return String(t["type"]) == "folder" and not ed.doc.is_inside(tid, int(data["ec_item"]))


func _drop(pos: Vector2, data) -> void:
	var target := _tree.get_item_at_position(pos)
	var pid := 0
	if target != null:
		pid = int(target.get_metadata(0))
	ed.move_item(int(data["ec_item"]), pid)
