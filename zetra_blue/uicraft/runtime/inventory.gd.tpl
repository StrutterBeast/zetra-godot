extends CanvasLayer
## Inventory (written by UICraft, installed as the autoload "Inventory").
##
## In your game:
##     Inventory.add_item("potion", 3)        # returns how many did not fit
##     Inventory.remove_item("potion", 1)     # true when it was there
##     Inventory.count("potion")   Inventory.has_item("key")   Inventory.clear()
##     Inventory.item_used.connect(func(id): ...)   # the player pressed Use on an item
##     Inventory.open()   Inventory.close()   Inventory.toggle()
## The items themselves (name, picture, stack size, description) are the ones you listed in UICraft > Inventory.
## It saves with SaveSystem on its own. The key (action name in the Input Map, default "inventory", or the I key)
## opens it while a game is running.

signal changed
signal item_used(id: String)
signal opened
signal closed

const CONFIG_PATH := "res://uicraft/ui_config.json"
const THEME_PATH := "res://uicraft/ui_theme.tres"

var slots: Array = []          # one entry per slot: {} (empty) or {"id": String, "count": int}
var items: Dictionary = {}     # id -> {name, icon, stack, desc, usable}
var cfg: Dictionary = {}
var _root: Control
var _grid: GridContainer
var _detail: Label
var _use_btn: Button
var _drop_btn: Button
var _selected := -1


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("persist")
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			cfg = parsed
	for e in cfg.get("inv_items", []):
		if e is Dictionary and String((e as Dictionary).get("id", "")) != "":
			items[String((e as Dictionary)["id"])] = e
	_resize(int(cfg.get("inv_slots", 20)))


func _resize(n: int) -> void:
	while slots.size() < n:
		slots.append({})
	while slots.size() > n:
		slots.pop_back()


# --- data -------------------------------------------------------------------------------------------

func item_name(id: String) -> String:
	return String((items.get(id, {}) as Dictionary).get("name", id))


func _stack_of(id: String) -> int:
	return maxi(1, int((items.get(id, {}) as Dictionary).get("stack", 99)))


## Puts `amount` of an item in. Returns how many did not fit.
func add_item(id: String, amount: int = 1) -> int:
	var left := amount
	for s in slots:
		if left <= 0:
			break
		var d: Dictionary = s
		if not d.is_empty() and String(d["id"]) == id and int(d["count"]) < _stack_of(id):
			var put := mini(left, _stack_of(id) - int(d["count"]))
			d["count"] = int(d["count"]) + put
			left -= put
	for i in slots.size():
		if left <= 0:
			break
		if (slots[i] as Dictionary).is_empty():
			var put2 := mini(left, _stack_of(id))
			slots[i] = {"id": id, "count": put2}
			left -= put2
	if left != amount:
		_changed()
	return left


func count(id: String) -> int:
	var n := 0
	for s in slots:
		if not (s as Dictionary).is_empty() and String((s as Dictionary)["id"]) == id:
			n += int((s as Dictionary)["count"])
	return n


func has_item(id: String, amount: int = 1) -> bool:
	return count(id) >= amount


func remove_item(id: String, amount: int = 1) -> bool:
	if count(id) < amount:
		return false
	var left := amount
	for i in range(slots.size() - 1, -1, -1):
		if left <= 0:
			break
		var d: Dictionary = slots[i]
		if not d.is_empty() and String(d["id"]) == id:
			var take := mini(left, int(d["count"]))
			d["count"] = int(d["count"]) - take
			left -= take
			if int(d["count"]) <= 0:
				slots[i] = {}
	_changed()
	return true


func clear() -> void:
	for i in slots.size():
		slots[i] = {}
	_changed()


func _changed() -> void:
	changed.emit()
	if is_open():
		_refresh()


func save_data() -> Dictionary:
	return {"slots": slots.duplicate(true)}


func load_data(d: Dictionary) -> void:
	var saved: Array = d.get("slots", [])
	for i in slots.size():
		slots[i] = (saved[i] as Dictionary).duplicate() if i < saved.size() and saved[i] is Dictionary else {}
	_changed()


# --- screen -----------------------------------------------------------------------------------------

func _playing() -> bool:
	var save := get_node_or_null("/root/SaveSystem")
	var pause := get_node_or_null("/root/PauseMenu")
	return (save != null and bool(save.get("playing"))) or (pause != null and bool(pause.get("enabled")))


func _unhandled_input(event: InputEvent) -> void:
	if not _playing():
		return
	var action := String(cfg.get("inv_action", "inventory"))
	var hit := false
	if InputMap.has_action(action):
		hit = event.is_action_pressed(action)
	elif event is InputEventKey:
		var k := event as InputEventKey
		hit = k.pressed and not k.echo and k.physical_keycode == KEY_I
	if not hit:
		return
	var pause := get_node_or_null("/root/PauseMenu")
	if pause != null and bool(pause.call("is_open")):
		return
	get_viewport().set_input_as_handled()
	toggle()


func is_open() -> bool:
	return is_instance_valid(_root)


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open():
		return
	if bool(cfg.get("inv_pause", true)):
		get_tree().paused = true
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(THEME_PATH):
		holder.theme = load(THEME_PATH) as Theme
	add_child(holder)
	_root = holder
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := Label.new()
	head.text = tr("INV_TITLE") if tr("INV_TITLE") != "INV_TITLE" else "Inventory"
	head.add_theme_font_size_override("font_size", 28)
	box.add_child(head)
	_grid = GridContainer.new()
	_grid.columns = maxi(1, int(cfg.get("inv_columns", 5)))
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(0, 54)
	box.add_child(_detail)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_use_btn = Button.new()
	_use_btn.text = "Use"
	_use_btn.pressed.connect(_use_selected)
	row.add_child(_use_btn)
	_drop_btn = Button.new()
	_drop_btn.text = "Drop one"
	_drop_btn.pressed.connect(_drop_selected)
	row.add_child(_drop_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(close)
	row.add_child(close_btn)
	_selected = -1
	_refresh()
	opened.emit()


func close() -> void:
	if not is_open():
		return
	_root.queue_free()
	_root = null
	if bool(cfg.get("inv_pause", true)):
		var pause := get_node_or_null("/root/PauseMenu")
		if pause == null or not bool(pause.call("is_open")):
			get_tree().paused = false
	closed.emit()


func _refresh() -> void:
	for c in _grid.get_children():
		c.queue_free()
	for i in slots.size():
		var s: Dictionary = slots[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(72, 72)
		b.toggle_mode = true
		b.button_pressed = i == _selected
		if not s.is_empty():
			var id := String(s["id"])
			var def: Dictionary = items.get(id, {})
			var icon_path := String(def.get("icon", ""))
			if icon_path != "" and ResourceLoader.exists(icon_path):
				b.icon = load(icon_path) as Texture2D
				b.expand_icon = true
			else:
				b.text = item_name(id).left(6)
			b.tooltip_text = item_name(id)
			if int(s["count"]) > 1:
				var n := Label.new()
				n.text = str(int(s["count"]))
				n.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
				n.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				n.grow_vertical = Control.GROW_DIRECTION_BEGIN
				n.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_child(n)
		var idx := i
		b.pressed.connect(func() -> void:
			_selected = idx
			_refresh())
		_grid.add_child(b)
	var cur: Dictionary = slots[_selected] if _selected >= 0 and _selected < slots.size() else {}
	if cur.is_empty():
		_detail.text = "Select an item."
		_use_btn.disabled = true
		_drop_btn.disabled = true
	else:
		var did := String(cur["id"])
		var dd: Dictionary = items.get(did, {})
		_detail.text = "%s\n%s" % [item_name(did), String(dd.get("desc", ""))]
		_use_btn.disabled = not bool(dd.get("usable", false))
		_drop_btn.disabled = false


func _use_selected() -> void:
	if _selected < 0 or (slots[_selected] as Dictionary).is_empty():
		return
	var id := String((slots[_selected] as Dictionary)["id"])
	item_used.emit(id)
	if bool((items.get(id, {}) as Dictionary).get("consume", true)):
		remove_item(id, 1)


func _drop_selected() -> void:
	if _selected < 0 or (slots[_selected] as Dictionary).is_empty():
		return
	remove_item(String((slots[_selected] as Dictionary)["id"]), 1)
