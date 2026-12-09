extends VBoxContainer
## Shared node editor for the Shading, Compositing and Geometry Nodes tabs. A tab describes its node types
## (node_types / palette) and how to compute an output (eval_output); this script does the boxes, sockets,
## links, values, saving and loading.
##
## A node type is {"title": String, "inputs": [[name, kind, default], ...], "outputs": [[name, kind], ...]}.
## Kinds with a socket: float, int, color, vec3, geometry, image. Widget-only kinds: bool, text, "enum:a,b,c".

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const SOCKET_COLORS := {"float": Color(0.63, 0.63, 0.63), "int": Color(0.35, 0.6, 0.35), "color": Color(0.9, 0.8, 0.2),
		"vec3": Color(0.4, 0.4, 0.95), "geometry": Color(0.2, 0.85, 0.6), "image": Color(0.95, 0.55, 0.2)}
const SOCKET_IDS := {"float": 1, "int": 1, "color": 2, "vec3": 3, "geometry": 4, "image": 5}

var host
var graph: GraphEdit
var nodes := {}
var next_id := 1
var types := {}
var toolbar: HFlowContainer
var _palette: OptionButton
var _palette_types: Array = []
var _defer: Timer
var _depth := 0


# --- a tab overrides these ---------------------------------------------------------------------

func node_types() -> Dictionary:
	return {}


func palette() -> Array:
	return []


func build_toolbar(_bar: HFlowContainer) -> void:
	pass


func graph_changed() -> void:
	pass


func eval_output(_id: String, _out_name: String) -> Variant:
	return null


func socket_compatible(a: String, b: String) -> bool:
	if a == b:
		return true
	var numeric := ["float", "int", "color", "vec3"]
	return numeric.has(a) and numeric.has(b)


# --- building -------------------------------------------------------------------------------------

func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	types = node_types()
	toolbar = UI.flow(self)
	var names: Array = []
	for p in palette():
		names.append(String(p[0]))
		_palette_types.append(String(p[1]))
	_palette = UI.opt(toolbar, names)
	UI.btn(toolbar, "Add Node", _on_add)
	UI.btn(toolbar, "Delete Selected", _delete_selected)
	build_toolbar(toolbar)
	graph = GraphEdit.new()
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.custom_minimum_size = Vector2(300, 180)
	graph.right_disconnects = true
	graph.connection_request.connect(_on_connection_request)
	graph.disconnection_request.connect(_on_disconnection_request)
	graph.delete_nodes_request.connect(_on_delete_nodes)
	add_child(graph)
	_defer = Timer.new()
	_defer.one_shot = true
	_defer.wait_time = 0.35
	_defer.timeout.connect(_fire_changed)
	add_child(_defer)


func _on_add() -> void:
	if _palette_types.is_empty():
		return
	var offset := Vector2(60, 60) + Vector2(float(nodes.size() % 6) * 28.0, float(nodes.size() % 6) * 28.0)
	add_node(String(_palette_types[_palette.selected]), graph.scroll_offset + offset)
	request_change()


func add_node(type: String, pos: Vector2 = Vector2.ZERO, forced_id: String = "") -> String:
	if not types.has(type):
		return ""
	var spec: Dictionary = types[type]
	var id := forced_id
	if id == "":
		id = "n%d" % next_id
		next_id += 1
	elif id.begins_with("n") and id.substr(1).is_valid_int():
		next_id = maxi(next_id, int(id.substr(1)) + 1)
	var gn := GraphNode.new()
	gn.name = id
	gn.title = String(spec["title"])
	gn.position_offset = pos
	var rec := {"type": type, "node": gn, "in_ports": {}, "out_ports": {}, "in_names": [], "out_names": [],
			"in_kinds": [], "out_kinds": [], "widgets": {}, "kinds": {}}
	var row_index := 0
	for o in (spec.get("outputs", []) as Array):
		var kind := String(o[1])
		var l := Label.new()
		l.text = String(o[0])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gn.add_child(l)
		gn.set_slot(row_index, false, 0, Color.WHITE, true, int(SOCKET_IDS.get(kind, 1)), SOCKET_COLORS.get(kind, Color.WHITE))
		(rec["out_ports"] as Dictionary)[String(o[0])] = (rec["out_names"] as Array).size()
		(rec["out_names"] as Array).append(String(o[0]))
		(rec["out_kinds"] as Array).append(kind)
		row_index += 1
	for inp in (spec.get("inputs", []) as Array):
		var in_name := String(inp[0])
		var in_kind := String(inp[1])
		var row := HBoxContainer.new()
		var rl := Label.new()
		rl.text = in_name
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rl)
		gn.add_child(row)
		var has_socket := SOCKET_IDS.has(in_kind)
		gn.set_slot(row_index, has_socket, int(SOCKET_IDS.get(in_kind, 1)), SOCKET_COLORS.get(in_kind, Color.WHITE), false, 0, Color.WHITE)
		if has_socket:
			(rec["in_ports"] as Dictionary)[in_name] = (rec["in_names"] as Array).size()
			(rec["in_names"] as Array).append(in_name)
			(rec["in_kinds"] as Array).append(in_kind)
		var w: Control = _make_widget(in_kind, inp[2])
		if w != null:
			row.add_child(w)
			(rec["widgets"] as Dictionary)[in_name] = w
		(rec["kinds"] as Dictionary)[in_name] = in_kind
		row_index += 1
	graph.add_child(gn)
	nodes[id] = rec
	return id


func _make_widget(kind: String, def: Variant) -> Control:
	if kind == "float" or kind == "int":
		var s := SpinBox.new()
		s.min_value = -100000.0
		s.max_value = 100000.0
		s.step = 1.0 if kind == "int" else 0.01
		s.value = float(def) if def != null else 0.0
		s.custom_minimum_size = Vector2(80, 0)
		s.value_changed.connect(_on_widget)
		return s
	if kind == "color":
		var c := ColorPickerButton.new()
		c.color = (def as Color) if def is Color else Color.from_string(String(def), Color.WHITE)
		c.custom_minimum_size = Vector2(60, 24)
		c.color_changed.connect(_on_widget)
		return c
	if kind == "vec3":
		var box := HBoxContainer.new()
		var spins: Array = []
		var v: Vector3 = (def as Vector3) if def is Vector3 else Vector3.ZERO
		for a in 3:
			var s2 := SpinBox.new()
			s2.min_value = -100000.0
			s2.max_value = 100000.0
			s2.step = 0.05
			s2.value = v[a]
			s2.custom_minimum_size = Vector2(62, 0)
			s2.value_changed.connect(_on_widget)
			box.add_child(s2)
			spins.append(s2)
		box.set_meta("spins", spins)
		return box
	if kind.begins_with("enum:"):
		var o := OptionButton.new()
		for item in kind.substr(5).split(","):
			o.add_item(item)
		for k in o.item_count:
			if o.get_item_text(k) == String(def):
				o.select(k)
		o.item_selected.connect(_on_widget)
		return o
	if kind == "bool":
		var cb := CheckBox.new()
		cb.button_pressed = bool(def)
		cb.toggled.connect(_on_widget)
		return cb
	if kind == "text":
		var le := LineEdit.new()
		le.text = String(def) if def != null else ""
		le.custom_minimum_size = Vector2(110, 0)
		le.text_submitted.connect(_on_widget)
		return le
	return null


func _on_widget(_v: Variant = null) -> void:
	request_change()


# --- reading values -------------------------------------------------------------------------------

func widget_value(id: String, in_name: String) -> Variant:
	var rec: Dictionary = nodes.get(id, {})
	if rec.is_empty():
		return null
	var w: Variant = (rec["widgets"] as Dictionary).get(in_name)
	if w == null:
		return null
	if w is SpinBox:
		return (w as SpinBox).value
	if w is ColorPickerButton:
		return (w as ColorPickerButton).color
	if w is OptionButton:
		return (w as OptionButton).get_item_text((w as OptionButton).selected)
	if w is CheckBox:
		return (w as CheckBox).button_pressed
	if w is LineEdit:
		return (w as LineEdit).text
	if w is HBoxContainer and (w as HBoxContainer).has_meta("spins"):
		var sp: Array = (w as HBoxContainer).get_meta("spins")
		return Vector3((sp[0] as SpinBox).value, (sp[1] as SpinBox).value, (sp[2] as SpinBox).value)
	return null


## [from node id, output name] feeding an input, or [] when nothing is connected.
func link_to(id: String, in_name: String) -> Array:
	var rec: Dictionary = nodes.get(id, {})
	if rec.is_empty() or not (rec["in_ports"] as Dictionary).has(in_name):
		return []
	var port: int = int((rec["in_ports"] as Dictionary)[in_name])
	for c in graph.get_connection_list():
		var cd: Dictionary = c
		if String(cd["to_node"]) == id and int(cd["to_port"]) == port:
			var from_id := String(cd["from_node"])
			if nodes.has(from_id):
				return [from_id, String(((nodes[from_id] as Dictionary)["out_names"] as Array)[int(cd["from_port"])])]
	return []


## The value of an input: whatever is plugged in, or the node's own widget.
func eval_input(id: String, in_name: String) -> Variant:
	var l := link_to(id, in_name)
	if l.size() == 2 and _depth < 40:
		_depth += 1
		var v: Variant = eval_output(String(l[0]), String(l[1]))
		_depth -= 1
		return v
	return widget_value(id, in_name)


func find_type(type: String) -> String:
	for id in nodes:
		if String((nodes[id] as Dictionary)["type"]) == type:
			return String(id)
	return ""


# --- links ------------------------------------------------------------------------------------------

func _on_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	var fr: Dictionary = nodes.get(String(from_node), {})
	var tr: Dictionary = nodes.get(String(to_node), {})
	if fr.is_empty() or tr.is_empty() or String(from_node) == String(to_node):
		return
	var fk := String((fr["out_kinds"] as Array)[from_port])
	var tk := String((tr["in_kinds"] as Array)[to_port])
	if not socket_compatible(fk, tk):
		host.ws_say("These sockets do not fit: %s cannot go into %s." % [fk, tk])
		return
	for c in graph.get_connection_list():
		var cd: Dictionary = c
		if String(cd["to_node"]) == String(to_node) and int(cd["to_port"]) == to_port:
			graph.disconnect_node(cd["from_node"], int(cd["from_port"]), cd["to_node"], int(cd["to_port"]))
	graph.connect_node(from_node, from_port, to_node, to_port)
	request_change()


func _on_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	graph.disconnect_node(from_node, from_port, to_node, to_port)
	request_change()


func _on_delete_nodes(names: Array) -> void:
	for n in names:
		remove_node(String(n))
	request_change()


func _delete_selected() -> void:
	var doomed: Array = []
	for id in nodes:
		if ((nodes[id] as Dictionary)["node"] as GraphNode).selected:
			doomed.append(String(id))
	for id in doomed:
		remove_node(id)
	request_change()


func remove_node(id: String) -> void:
	if not nodes.has(id):
		return
	for c in graph.get_connection_list():
		var cd: Dictionary = c
		if String(cd["from_node"]) == id or String(cd["to_node"]) == id:
			graph.disconnect_node(cd["from_node"], int(cd["from_port"]), cd["to_node"], int(cd["to_port"]))
	var gn := (nodes[id] as Dictionary)["node"] as GraphNode
	nodes.erase(id)
	gn.get_parent().remove_child(gn)
	gn.queue_free()


func clear_graph() -> void:
	graph.clear_connections()
	for id in nodes.keys():
		var gn := (nodes[id] as Dictionary)["node"] as GraphNode
		gn.get_parent().remove_child(gn)
		gn.queue_free()
	nodes = {}
	next_id = 1


func request_change() -> void:
	if _defer != null and _defer.is_inside_tree():
		_defer.start()


func _fire_changed() -> void:
	sync_widgets()
	graph_changed()


## Hides the value boxes of inputs that have something plugged in, like Blender does.
func sync_widgets() -> void:
	for id in nodes:
		var rec: Dictionary = nodes[id]
		for in_name in (rec["widgets"] as Dictionary):
			var w := (rec["widgets"] as Dictionary)[in_name] as Control
			if (rec["in_ports"] as Dictionary).has(in_name):
				w.visible = link_to(String(id), String(in_name)).is_empty()


# --- saving and loading ----------------------------------------------------------------------------

func to_data() -> Dictionary:
	var out_nodes: Array = []
	for id in nodes:
		var rec: Dictionary = nodes[id]
		var gn := rec["node"] as GraphNode
		var vals := {}
		for in_name in (rec["widgets"] as Dictionary):
			var v: Variant = widget_value(String(id), String(in_name))
			if v is Color:
				vals[in_name] = (v as Color).to_html(true)
			elif v is Vector3:
				vals[in_name] = [(v as Vector3).x, (v as Vector3).y, (v as Vector3).z]
			else:
				vals[in_name] = v
		out_nodes.append({"id": id, "type": rec["type"], "x": gn.position_offset.x, "y": gn.position_offset.y, "vals": vals})
	var links: Array = []
	for c in graph.get_connection_list():
		var cd: Dictionary = c
		links.append([String(cd["from_node"]), int(cd["from_port"]), String(cd["to_node"]), int(cd["to_port"])])
	return {"nodes": out_nodes, "links": links}


func from_data(d: Dictionary) -> void:
	clear_graph()
	for nd in (d.get("nodes", []) as Array):
		var n: Dictionary = nd
		var id := add_node(String(n["type"]), Vector2(float(n.get("x", 0)), float(n.get("y", 0))), String(n["id"]))
		if id == "":
			continue
		var vals: Dictionary = n.get("vals", {})
		var rec: Dictionary = nodes[id]
		for in_name in vals:
			var w: Variant = (rec["widgets"] as Dictionary).get(in_name)
			var v: Variant = vals[in_name]
			if w is SpinBox:
				(w as SpinBox).set_value_no_signal(float(v))
			elif w is ColorPickerButton:
				(w as ColorPickerButton).color = Color.from_string(String(v), Color.WHITE)
			elif w is OptionButton:
				for k in (w as OptionButton).item_count:
					if (w as OptionButton).get_item_text(k) == String(v):
						(w as OptionButton).select(k)
			elif w is CheckBox:
				(w as CheckBox).set_pressed_no_signal(bool(v))
			elif w is LineEdit:
				(w as LineEdit).text = String(v)
			elif w is HBoxContainer and (w as HBoxContainer).has_meta("spins"):
				var arr: Array = v
				var sp: Array = (w as HBoxContainer).get_meta("spins")
				for a in 3:
					(sp[a] as SpinBox).set_value_no_signal(float(arr[a]))
	for l in (d.get("links", []) as Array):
		var la: Array = l
		if nodes.has(String(la[0])) and nodes.has(String(la[2])):
			graph.connect_node(String(la[0]), int(la[1]), String(la[2]), int(la[3]))
	sync_widgets()
