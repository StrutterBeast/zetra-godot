@tool
extends RefCounted
## Small dialog toolkit for DotCraft: form dialogs, message boxes, searchable lists and tables. Static helpers that
## add a Window under `parent`, show it, and free it when it closes. Original code.


static func _free_on_close(d: Window) -> void:
	d.close_requested.connect(func(): d.queue_free())
	if d is AcceptDialog:
		(d as AcceptDialog).canceled.connect(func(): d.queue_free())
		(d as AcceptDialog).confirmed.connect(func(): d.queue_free.call_deferred())


## Form dialog. fields: [{id, label, type: text|number|option|check|color|multiline, default, options, hint, width}].
## on_ok receives a Dictionary id -> value (option also gives id + "_i" for the index).
static func ask(parent: Node, title: String, fields: Array, on_ok: Callable, ok_text: String = "OK", size: Vector2i = Vector2i(420, 0)) -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = ok_text
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	d.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	var getters := {}
	for f in fields:
		var typ := String(f.get("type", "text"))
		var id := String(f["id"])
		if typ != "check" and typ != "note":
			var l := Label.new()
			l.text = String(f.get("label", id))
			l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if typ == "multiline" else Control.SIZE_FILL
			grid.add_child(l)
		match typ:
			"note":
				var n := Label.new()
				n.text = String(f.get("label", ""))
				n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				n.custom_minimum_size.x = 380
				n.modulate = Color(1, 1, 1, 0.75)
				grid.add_child(Control.new())
				grid.add_child(n)
			"text", "number":
				var e := LineEdit.new()
				e.text = String(f.get("default", ""))
				e.custom_minimum_size.x = float(f.get("width", 220))
				e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if f.has("hint"):
					e.placeholder_text = String(f["hint"])
				e.text_submitted.connect(func(_t: String): d.get_ok_button().pressed.emit())
				grid.add_child(e)
				getters[id] = (func(): return e.text.to_float() if typ == "number" else e.text)
			"multiline":
				var te := TextEdit.new()
				te.text = String(f.get("default", ""))
				te.custom_minimum_size = Vector2(float(f.get("width", 320)), float(f.get("height", 120)))
				grid.add_child(te)
				getters[id] = (func(): return te.text)
			"option":
				var ob := OptionButton.new()
				var opts: Array = f.get("options", [])
				for o in opts:
					ob.add_item(String(o))
				var di := opts.find(f.get("default", opts[0] if not opts.is_empty() else ""))
				ob.select(maxi(0, di))
				ob.custom_minimum_size.x = float(f.get("width", 220))
				grid.add_child(ob)
				getters[id] = (func(): return ob.get_item_text(ob.selected) if ob.selected >= 0 else "")
				getters[id + "_i"] = (func(): return ob.selected)
			"check":
				var cb := CheckBox.new()
				cb.text = String(f.get("label", id))
				cb.button_pressed = bool(f.get("default", false))
				grid.add_child(Control.new())
				grid.add_child(cb)
				getters[id] = (func(): return cb.button_pressed)
			"color":
				var cp := ColorPickerButton.new()
				cp.color = Color.html(String(f.get("default", "#ffc7ce")))
				cp.edit_alpha = false
				cp.custom_minimum_size = Vector2(80, 26)
				grid.add_child(cp)
				getters[id] = (func(): return "#" + cp.color.to_html(false))
	d.confirmed.connect(func():
		var out := {}
		for k in getters.keys():
			out[k] = (getters[k] as Callable).call()
		on_ok.call(out))
	_free_on_close(d)
	parent.add_child(d)
	d.popup_centered(size)
	# Focus the first text field so typing starts straight away.
	for ch in grid.get_children():
		if ch is LineEdit or ch is TextEdit:
			(ch as Control).grab_focus.call_deferred()
			break
	return d


static func info(parent: Node, title: String, text: String, size: Vector2i = Vector2i(460, 0)) -> AcceptDialog:
	var d := AcceptDialog.new()
	d.title = title
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = float(size.x - 40)
	d.add_child(l)
	_free_on_close(d)
	parent.add_child(d)
	d.popup_centered(size)
	return d


## Searchable list. items: Array of String or [label, detail]. on_pick(index_in_items, label).
static func pick_list(parent: Node, title: String, items: Array, on_pick: Callable, ok_text: String = "Insert", size: Vector2i = Vector2i(460, 420)) -> ConfirmationDialog:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = ok_text
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	d.add_child(box)
	var search := LineEdit.new()
	search.placeholder_text = "Search"
	search.clear_button_enabled = true
	box.add_child(search)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size = Vector2(float(size.x - 40), float(size.y - 130))
	box.add_child(list)
	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.modulate = Color(1, 1, 1, 0.75)
	detail.custom_minimum_size.y = 36
	box.add_child(detail)
	var shown: Array = []
	var fill := func(q: String):
		list.clear()
		shown.clear()
		for i in items.size():
			var lab := String(items[i][0]) if items[i] is Array else String(items[i])
			if q == "" or lab.to_lower().contains(q.to_lower()):
				list.add_item(lab)
				shown.append(i)
		if list.item_count > 0:
			list.select(0)
			var it: Variant = items[shown[0]]
			detail.text = String(it[1]) if it is Array and it.size() > 1 else ""
	fill.call("")
	search.text_changed.connect(fill)
	list.item_selected.connect(func(i: int):
		var it: Variant = items[shown[i]]
		detail.text = String(it[1]) if it is Array and it.size() > 1 else "")
	var choose := func():
		var sel := list.get_selected_items()
		if sel.is_empty():
			return
		var idx: int = shown[sel[0]]
		var it: Variant = items[idx]
		on_pick.call(idx, String(it[0]) if it is Array else String(it))
	list.item_activated.connect(func(_i: int):
		choose.call()
		d.queue_free())
	d.confirmed.connect(choose)
	_free_on_close(d)
	parent.add_child(d)
	d.popup_centered(size)
	search.grab_focus.call_deferred()
	return d


## Read-only table with optional row activation. rows: Array of Arrays of String.
static func table(parent: Node, title: String, headers: Array, rows: Array, on_activate: Callable = Callable(), size: Vector2i = Vector2i(640, 400), footer: String = "") -> AcceptDialog:
	var d := AcceptDialog.new()
	d.title = title
	var box := VBoxContainer.new()
	d.add_child(box)
	var tree := Tree.new()
	tree.columns = headers.size()
	tree.column_titles_visible = true
	tree.hide_root = true
	tree.select_mode = Tree.SELECT_ROW
	tree.custom_minimum_size = Vector2(float(size.x - 40), float(size.y - 110))
	for i in headers.size():
		tree.set_column_title(i, String(headers[i]))
		tree.set_column_expand(i, true)
	var root := tree.create_item()
	for r in rows.size():
		var it := tree.create_item(root)
		var row: Array = rows[r]
		for i in row.size():
			it.set_text(i, String(row[i]))
		it.set_metadata(0, r)
	if on_activate.is_valid():
		tree.item_activated.connect(func():
			var s := tree.get_selected()
			if s != null:
				on_activate.call(int(s.get_metadata(0))))
	box.add_child(tree)
	if footer != "":
		var l := Label.new()
		l.text = footer
		l.modulate = Color(1, 1, 1, 0.7)
		box.add_child(l)
	_free_on_close(d)
	parent.add_child(d)
	d.popup_centered(size)
	return d
