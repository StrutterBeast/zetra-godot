@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## AvatarC = Avatar Construction (Zetra Green tab). One window for every avatar tool in Zetra Blue:
##
##   Build avatar     Avatar Importer: model -> playable avatar scene
##   Bones            Dynamic Bones (hair, tails, ears, cloth) and Squish Bones (soft squash and stretch)
##   Colliders        Dynamic Bone colliders on bones, a one-click humanoid set
##   Toggles          VRCFury: show / hide and blend-shape toggles, a toggle for every mesh
##   Locomotion       Gogo Loco (stances, flight, menu) and the Avatar Importer link
##   SPS              plugs and sockets
##   Unity / VRC      .unitypackage import (SPS importer or the VRC Bridge converter), VRC Rig,
##                    manifest, validator, export for Unity
##
## Optional drop-in like Blender / PaintCraft / LogoCraft: delete this file and the tab button goes.
## Open your avatar scene (for example <name>_player.tscn), pick bones in the tree on the left,
## press the buttons. Everything AvatarC adds goes under one "AvatarC" node and supports undo.
## The logic lives in avatarc_ops.gd; this file is the window.

const Ops := preload("res://addons/zetra_blue/avatarc/avatarc_ops.gd")
const AvatarBuilder := preload("res://addons/zetra_blue/avatar_importer/avatar_builder.gd")
const GogoModule := preload("res://addons/zetra_blue/gogo_loco/module.gd")
const MODEL_FILTER := "*.fbx, *.glb, *.gltf, *.blend"
const VRC_TOOL := "res://addons/zetra_blue/vrc_bridge/tools/unity2godot.py"
const AXES: PackedStringArray = ["+Z", "-Z", "+X", "-X", "+Y", "-Y"]

var _root: Node3D
var _root_id: int = 0
var _skel: Skeleton3D

var _status: Label
var _search: LineEdit
var _tree: Tree
var _summary: Label
var _log: RichTextLabel
var _timer: Timer
var _dialog: EditorFileDialog
var _dialog_cb: Callable
var _model_path: String = ""

var _db_preset: OptionButton
var _sq_preset: OptionButton
var _opt_off_springs: CheckBox
var _col_radius: SpinBox
var _col_height: SpinBox
var _col_fit: CheckBox
var _tog_list: ItemList
var _tog_name: LineEdit
var _tog_default: CheckBox
var _tog_shape: OptionButton
var _tog_value: SpinBox
var _tog_mesh: MeshInstance3D
var _loco_label: Label
var _loco_menu: CheckBox
var _loco_spins: Dictionary = {}
var _plug_axis: OptionButton
var _plug_channel: SpinBox
var _sock_axis: OptionButton
var _sock_offset: Array[SpinBox] = []


func _get_id() -> String:
	return "avatarc"


func _get_title() -> String:
	return "AvatarC"


func _get_icon_name() -> String:
	return "Skeleton3D"


# --- UI -----------------------------------------------------------------------------------------

func _register() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(_btn("Build avatar from model...", _on_build_avatar))
	top.add_child(_btn("Refresh", _refresh))
	top.add_child(VSeparator.new())
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	top.add_child(_status)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	# Left: bone tree and checklist
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(280, 0)
	split.add_child(left)
	var ll := Label.new()
	ll.text = "Skeleton   (D dynamic, S squish, C collider)"
	left.add_child(ll)
	_search = LineEdit.new()
	_search.placeholder_text = "search bones"
	_search.text_changed.connect(func(_t: String): _rebuild_tree())
	left.add_child(_search)
	_tree = Tree.new()
	_tree.columns = 2
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 46)
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_MULTI
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_tree)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_summary)

	# Right: tool tabs
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(360, 0)
	split.add_child(tabs)
	tabs.add_child(_tab_bones())
	tabs.add_child(_tab_colliders())
	tabs.add_child(_tab_toggles())
	tabs.add_child(_tab_loco())
	tabs.add_child(_tab_sps())
	tabs.add_child(_tab_unity())

	var lh := HBoxContainer.new()
	add_child(lh)
	var logl := Label.new()
	logl.text = "Log"
	logl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lh.add_child(logl)
	lh.add_child(_btn("Clear", func(): _log.clear()))
	_log = RichTextLabel.new()
	_log.custom_minimum_size = Vector2(0, 120)
	_log.scroll_following = true
	_log.selection_enabled = true
	add_child(_log)

	_dialog = EditorFileDialog.new()
	_dialog.file_selected.connect(func(p: String):
		if _dialog_cb.is_valid():
			_dialog_cb.call(p))
	_dialog.canceled.connect(func():
		if _dialog.title.begins_with("Optional"):
			_on_anims_skipped())
	_dialog.files_selected.connect(func(ps: PackedStringArray):
		if _dialog_cb.is_valid():
			_dialog_cb.call(ps))
	EditorInterface.get_base_control().add_child(_dialog)

	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_timer.start()
	_refresh()


func _exit_tree() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _spin(lo: float, hi: float, step: float, value: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _row(parent: Control, text: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(110, 0)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	parent.add_child(h)


func _page(tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	box.set_meta("scroll", scroll)
	return box


func _finish(box: VBoxContainer) -> Control:
	return box.get_meta("scroll") as Control


func _head(box: Control, text: String) -> void:
	box.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	box.add_child(l)


func _tab_bones() -> Control:
	var b := _page("Bones")
	_head(b, "Dynamic Bones (hair, tails, ears, cloth)")
	b.add_child(_label("Select the first bone of a chain in the tree; the chain follows its children."))
	_db_preset = OptionButton.new()
	for k in Ops.DYNAMIC_PRESETS:
		_db_preset.add_item(String(k))
	_row(b, "Preset", _db_preset)
	b.add_child(_btn("Add Dynamic Bone to selected bone(s)", _on_add_dynamic))
	b.add_child(_btn("Auto-detect chains (tail / ear / hair / wing / ribbon)", _on_auto_chains))
	_opt_off_springs = CheckBox.new()
	_opt_off_springs.text = "Turn off Avatar Importer's own spring bones"
	_opt_off_springs.button_pressed = true
	b.add_child(_opt_off_springs)
	_head(b, "Squish Bones (soft squash and stretch)")
	b.add_child(_label("Spring-driven: the bone gets longer or shorter as the body accelerates and settles with a wobble, keeping its volume. Good for belly, chest, cheeks, thighs, floppy tips."))
	_sq_preset = OptionButton.new()
	for k in Ops.SQUISH_PRESETS:
		_sq_preset.add_item(String(k))
	_row(b, "Preset", _sq_preset)
	b.add_child(_btn("Add Squish Bone to selected bone(s)", _on_add_squish))
	_head(b, "Remove")
	b.add_child(_btn("Remove AvatarC bones / colliders on selected bone(s)", _on_remove_selected))
	b.add_child(_btn("Remove everything AvatarC added (the AvatarC node)", _on_remove_all))
	return _finish(b)


func _tab_colliders() -> Control:
	var b := _page("Colliders")
	b.add_child(_label("Colliders stop Dynamic Bones from sinking into the body. They follow a bone. By default every collider affects every Dynamic Bone."))
	b.add_child(_btn("Add humanoid set (head, spine, hips, legs, arms, hands)", _on_default_colliders))
	_head(b, "Single collider on selected bone(s)")
	_col_radius = _spin(0.005, 1.0, 0.005, 0.06)
	_row(b, "Radius (m)", _col_radius)
	_col_height = _spin(0.0, 3.0, 0.01, 0.0)
	_row(b, "Height (0 = sphere)", _col_height)
	_col_fit = CheckBox.new()
	_col_fit.text = "Fit the capsule along the bone to its first child"
	_col_fit.button_pressed = true
	b.add_child(_col_fit)
	b.add_child(_btn("Add collider", _on_add_collider))
	_head(b, "Assign")
	b.add_child(_label("Optional: list the colliders on each Dynamic Bone instead of using all of them."))
	b.add_child(_btn("Assign all colliders to all Dynamic Bones", _on_assign_colliders))
	return _finish(b)


func _tab_toggles() -> Control:
	var b := _page("Toggles")
	b.add_child(_label("VRCFury-style toggles: outfits, props and expressions that the player switches on and off."))
	b.add_child(_btn("Add VRCFury node", _on_add_fury))
	b.add_child(_btn("Toggle for every mesh in the avatar", _on_quick_toggles))
	_head(b, "Toggles")
	_tog_list = ItemList.new()
	_tog_list.custom_minimum_size = Vector2(0, 110)
	b.add_child(_tog_list)
	var row := HBoxContainer.new()
	b.add_child(row)
	row.add_child(_btn("Flip in editor", _on_flip_toggle))
	row.add_child(_btn("Remove", _on_remove_toggle))
	_head(b, "New toggle from the nodes selected in the scene tree")
	_tog_name = LineEdit.new()
	_tog_name.placeholder_text = "Menu path, e.g. Outfit/Hat"
	_row(b, "Menu path", _tog_name)
	_tog_default = CheckBox.new()
	_tog_default.text = "On by default"
	b.add_child(_tog_default)
	b.add_child(_btn("Show / hide toggle for selected node(s)", _on_add_toggle))
	_head(b, "Blend shape toggle (selected MeshInstance3D)")
	b.add_child(_btn("Read blend shapes of selected mesh", _on_read_shapes))
	_tog_shape = OptionButton.new()
	_row(b, "Blend shape", _tog_shape)
	_tog_value = _spin(0.0, 1.0, 0.05, 1.0)
	_row(b, "Value when on", _tog_value)
	b.add_child(_btn("Add blend shape toggle", _on_add_shape_toggle))
	return _finish(b)


func _tab_loco() -> Control:
	var b := _page("Locomotion")
	b.add_child(_label("Gogo Loco: stances (crouch, prone, sit), flight, lock, tuning sliders and the in-game menu (M)."))
	_loco_label = _label("")
	b.add_child(_loco_label)
	_loco_menu = CheckBox.new()
	_loco_menu.text = "Add the in-game menu"
	_loco_menu.button_pressed = true
	b.add_child(_loco_menu)
	b.add_child(_btn("Add Gogo Loco to this avatar", _on_add_gogo))
	b.add_child(_btn("Install default key bindings", _on_install_keys))
	_head(b, "Tuning (applies to the GogoLoco node)")
	for item in [["walk_speed", "Walk speed", 0.5, 12.0, 0.1], ["run_speed", "Run speed", 0.5, 20.0, 0.1], ["jump_velocity", "Jump velocity", 1.0, 15.0, 0.1], ["fly_speed", "Fly speed", 0.5, 30.0, 0.5], ["stand_height", "Stand height", 0.3, 4.0, 0.01]]:
		var sp := _spin(float(item[2]), float(item[3]), float(item[4]), 1.0)
		sp.value_changed.connect(_on_loco_tune.bind(String(item[0])))
		_loco_spins[String(item[0])] = sp
		_row(b, String(item[1]), sp)
	return _finish(b)


func _tab_sps() -> Control:
	var b := _page("SPS")
	b.add_child(_label("SPS plugs and sockets: a plug bends toward a nearby socket and a socket stretches the body mesh around it. Channels pair them (1 to 8)."))
	_head(b, "Plug: from the MeshInstance3D selected in the scene tree")
	_plug_axis = OptionButton.new()
	for a in AXES:
		_plug_axis.add_item(a)
	_row(b, "Plug runs along", _plug_axis)
	_plug_channel = _spin(1, 255, 1, 1)
	_row(b, "Channel mask", _plug_channel)
	b.add_child(_btn("Make plug from selected mesh", _on_add_plug))
	_head(b, "Socket: at the selected bone")
	_sock_axis = OptionButton.new()
	for a in AXES:
		_sock_axis.add_item(a)
	_row(b, "Points inward along", _sock_axis)
	for axis_name in ["X", "Y", "Z"]:
		var sp := _spin(-1.0, 1.0, 0.005, 0.0)
		_sock_offset.append(sp)
		_row(b, "Offset " + axis_name + " (m)", sp)
	b.add_child(_label("To stretch a body mesh, also select that MeshInstance3D in the scene tree."))
	b.add_child(_btn("Add socket at selected bone", _on_add_socket))
	_head(b, "Import")
	b.add_child(_btn("Import Unity package with the SPS importer...", _on_import_sps))
	return _finish(b)


func _tab_unity() -> Control:
	var b := _page("Unity / VRC")
	b.add_child(_label("Bring VRChat / Unity avatar content over, and hand an avatar back."))
	_head(b, "Import a .unitypackage")
	b.add_child(_btn("SPS importer (built in, no Python needed)...", _on_import_sps))
	b.add_child(_btn("VRC Bridge converter (needs Python 3, also reads dynamic bones)...", _on_import_vrc))
	_head(b, "VRC Bridge")
	b.add_child(_btn("Add VRC Rig + manifest to this avatar", _on_add_rig))
	b.add_child(_btn("Validate avatar (ranks, humanoid bones, limits)", _on_validate))
	b.add_child(_btn("Export for Unity (.glb + manifest)", _on_export_unity))
	return _finish(b)


# --- state --------------------------------------------------------------------------------------

func _open(_extra = null) -> void:
	_refresh()


func _poll() -> void:
	if not is_visible_in_tree():
		return
	var r := EditorInterface.get_edited_scene_root()
	var id: int = r.get_instance_id() if r != null else 0
	if id != _root_id:
		_refresh()


func _say(text: String) -> void:
	print("[AvatarC] ", text)
	if _log != null:
		_log.add_text(text + "\n")


func _undo() -> EditorUndoRedoManager:
	return EditorInterface.get_editor_undo_redo()


func _refresh() -> void:
	var r := EditorInterface.get_edited_scene_root()
	_root = r as Node3D
	_root_id = r.get_instance_id() if r != null else 0
	_skel = Ops.find_skeleton(_root) if _root != null else null
	if _root == null:
		_status.text = "Open your avatar scene (for example <name>_player.tscn) in the editor, or press Build avatar from model."
	elif _skel == null:
		_status.text = "%s: no Skeleton3D found in this scene." % _root.name
	else:
		_status.text = "%s   |   skeleton %s, %d bones" % [_root.name, _skel.name, _skel.get_bone_count()]
	_rebuild_tree()
	_update_summary()
	_refresh_toggles()
	_refresh_loco()


func _rebuild_tree() -> void:
	_tree.clear()
	if _skel == null:
		return
	var marks: Dictionary = Ops.bone_marks(_root)
	var filter: String = _search.text.strip_edges().to_lower()
	var top: TreeItem = _tree.create_item()
	if filter != "":
		for b in _skel.get_bone_count():
			var bn: String = _skel.get_bone_name(b)
			if bn.to_lower().contains(filter):
				_add_item(top, bn, marks)
		return
	for b in _skel.get_parentless_bones():
		_add_branch(top, b, marks)


func _add_branch(parent: TreeItem, bone: int, marks: Dictionary) -> void:
	var item: TreeItem = _add_item(parent, _skel.get_bone_name(bone), marks)
	for k in _skel.get_bone_children(bone):
		_add_branch(item, k, marks)


func _add_item(parent: TreeItem, bone_name: String, marks: Dictionary) -> TreeItem:
	var item: TreeItem = _tree.create_item(parent)
	item.set_text(0, bone_name)
	item.set_metadata(0, bone_name)
	var m: Dictionary = marks.get(bone_name, {})
	item.set_text(1, ("D" if m.has("dyn") else "") + ("S" if m.has("squish") else "") + ("C" if m.has("col") else ""))
	item.set_custom_color(1, Color(0.4, 0.8, 1.0))
	return item


func _selected_bones() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var it: TreeItem = _tree.get_next_selected(null)
	while it != null:
		out.append(String(it.get_metadata(0)))
		it = _tree.get_next_selected(it)
	return out


func _selected_nodes() -> Array:
	var out: Array = []
	if _root == null:
		return out
	for n in EditorInterface.get_selection().get_selected_nodes():
		if n == _root or _root.is_ancestor_of(n):
			out.append(n)
	return out


func _update_summary() -> void:
	if _root == null:
		_summary.text = ""
		return
	var s: Dictionary = Ops.summary(_root)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Dynamic Bones: %d    Squish Bones: %d" % [int(s["dynamic"]), int(s["squish"])])
	lines.append("Colliders: %d" % int(s["colliders"]))
	lines.append("Toggles: %s" % ("no VRCFury" if int(s["toggles"]) < 0 else str(int(s["toggles"]))))
	lines.append("Gogo Loco: %s" % ("yes" if bool(s["gogo"]) else "no"))
	lines.append("SPS plugs %d, sockets %d" % [int(s["plugs"]), int(s["sockets"])])
	lines.append("VRC Rig: %s, manifest: %s" % ["yes" if bool(s["rig"]) else "no", "yes" if bool(s["manifest"]) else "no"])
	_summary.text = "\n".join(lines)


## Runs a plan with undo and reports what it did.
func _run(plan: Ops.Plan) -> void:
	if _root == null:
		_say("Open an avatar scene first.")
		return
	for n in plan.notes:
		_say(n)
	if plan.is_empty():
		return
	Ops.apply(_root, plan, _undo())
	_say("%s: %d item(s)." % [plan.label.trim_prefix("AvatarC: "), plan.made])
	_rebuild_tree()
	_update_summary()
	_refresh_toggles()
	_refresh_loco()


func _need_skeleton() -> bool:
	if _root == null or _skel == null:
		_say("Open an avatar scene that has a Skeleton3D first.")
		return false
	return true


func _need_bones() -> PackedStringArray:
	var sel: PackedStringArray = _selected_bones()
	if sel.is_empty():
		_say("Select one or more bones in the tree first.")
	return sel


# --- bones --------------------------------------------------------------------------------------

func _maybe_disable_springs(plan: Ops.Plan) -> void:
	if _opt_off_springs.button_pressed and Ops.has_avatar_controller(_root) and bool(_root.get("spring_bones")):
		Ops.record(plan, _root, "spring_bones", false)
		plan.notes.append("Avatar Importer's own spring bones are turned off so they do not fight the Dynamic Bones.")


func _on_add_dynamic() -> void:
	if not _need_skeleton():
		return
	var sel: PackedStringArray = _need_bones()
	if sel.is_empty():
		return
	var plan: Ops.Plan = Ops.Plan.new()
	plan.label = "AvatarC: add Dynamic Bones"
	var preset: String = _db_preset.get_item_text(_db_preset.selected)
	for b in sel:
		Ops.plan_dynamic_chain(_root, _skel, b, preset, plan)
	_maybe_disable_springs(plan)
	_run(plan)


func _on_auto_chains() -> void:
	if not _need_skeleton():
		return
	var plan: Ops.Plan = Ops.plan_auto_chains(_root, _skel)
	_maybe_disable_springs(plan)
	_run(plan)


func _on_add_squish() -> void:
	if not _need_skeleton():
		return
	var sel: PackedStringArray = _need_bones()
	if sel.is_empty():
		return
	var plan: Ops.Plan = Ops.Plan.new()
	plan.label = "AvatarC: add Squish Bones"
	var preset: String = _sq_preset.get_item_text(_sq_preset.selected)
	for b in sel:
		Ops.plan_squish(_root, _skel, b, preset, plan)
	_run(plan)


func _on_remove_selected() -> void:
	var c: Node3D = Ops.container_of(_root) if _root != null else null
	var sel: PackedStringArray = _need_bones()
	if c == null or sel.is_empty():
		return
	var victims: Array = []
	for n in c.get_children():
		if (n is DynamicBone and (n as DynamicBone).root_bone in sel) or (n is SquishBone and (n as SquishBone).bone in sel) or (n is BoneAttachment3D and (n as BoneAttachment3D).bone_name in sel):
			victims.append(n)
	Ops.remove_nodes(_root, victims, "AvatarC: remove from bones", _undo())
	_say("Removed %d node(s)." % victims.size())
	_rebuild_tree()
	_update_summary()


func _on_remove_all() -> void:
	var c: Node3D = Ops.container_of(_root) if _root != null else null
	if c == null:
		_say("Nothing to remove.")
		return
	Ops.remove_nodes(_root, [c], "AvatarC: remove everything", _undo())
	_say("Removed the AvatarC node and everything in it (undo brings it back).")
	_rebuild_tree()
	_update_summary()


# --- colliders ----------------------------------------------------------------------------------

func _on_default_colliders() -> void:
	if _need_skeleton():
		_run(Ops.plan_default_colliders(_root, _skel))


func _on_add_collider() -> void:
	if not _need_skeleton():
		return
	var sel: PackedStringArray = _need_bones()
	if sel.is_empty():
		return
	var plan: Ops.Plan = Ops.Plan.new()
	plan.label = "AvatarC: add colliders"
	for bn in sel:
		var shape := {"radius": _col_radius.value, "height": _col_height.value}
		var b: int = _skel.find_bone(bn)
		var kids: PackedInt32Array = _skel.get_bone_children(b)
		if _col_fit.button_pressed and not kids.is_empty():
			var to_child: Vector3 = _skel.get_bone_rest(kids[0]).origin
			if to_child.length() > 0.01:
				shape["height"] = maxf(_col_height.value, to_child.length() + _col_radius.value * 2.0)
				shape["offset"] = to_child * 0.5
				shape["direction"] = to_child.normalized()
		Ops.plan_collider(_root, _skel, bn, shape, plan)
	_run(plan)


func _on_assign_colliders() -> void:
	if _root != null:
		_run(Ops.plan_assign_colliders(_root))


# --- toggles ------------------------------------------------------------------------------------

func _refresh_toggles() -> void:
	if _tog_list == null:
		return
	_tog_list.clear()
	var f: VRCFury = Ops.fury_of(_root) if _root != null else null
	if f == null:
		return
	for t in f.toggles:
		var d: Dictionary = t
		var kind: String = "blend shape" if d.has("blendshapes") else "show / hide"
		_tog_list.add_item("%s   (%s)" % [String(d.get("menu_path", "?")), kind])


func _on_add_fury() -> void:
	if _root == null:
		_say("Open an avatar scene first.")
		return
	if Ops.fury_of(_root) != null:
		_say("This avatar already has a VRCFury node.")
		return
	var plan: Ops.Plan = Ops.Plan.new()
	plan.label = "AvatarC: add VRCFury"
	var f := VRCFury.new()
	f.name = "VRCFury"
	f.avatar_name = String(_root.name)
	plan.adds.append([_root, f])
	plan.made = 1
	_run(plan)


func _on_quick_toggles() -> void:
	if _root != null:
		_run(Ops.plan_quick_toggles(_root))


func _on_add_toggle() -> void:
	var nodes: Array = []
	for n in _selected_nodes():
		if n != _root and n is Node3D:
			nodes.append(n)
	if nodes.is_empty():
		_say("Select the node(s) to show / hide in the scene tree (not the root).")
		return
	var path: String = _tog_name.text.strip_edges()
	if path == "":
		path = "Toggles/" + String((nodes[0] as Node).name)
	_run(Ops.plan_toggle(_root, path, nodes, {}, _tog_default.button_pressed))


func _on_read_shapes() -> void:
	_tog_shape.clear()
	_tog_mesh = null
	for n in _selected_nodes():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			if mi.mesh.get_blend_shape_count() > 0:
				_tog_mesh = mi
				for i in mi.mesh.get_blend_shape_count():
					_tog_shape.add_item(String(mi.mesh.get_blend_shape_name(i)))
				_say("Found %d blend shape(s) on %s." % [mi.mesh.get_blend_shape_count(), mi.name])
				return
	_say("Select a MeshInstance3D that has blend shapes in the scene tree.")


func _on_add_shape_toggle() -> void:
	if _tog_mesh == null or _tog_shape.item_count == 0 or not is_instance_valid(_tog_mesh):
		_say("Press 'Read blend shapes of selected mesh' first.")
		return
	var shape: String = _tog_shape.get_item_text(_tog_shape.selected)
	var path: String = _tog_name.text.strip_edges()
	if path == "":
		path = "Expressions/" + shape
	_run(Ops.plan_toggle(_root, path, [_tog_mesh], {shape: _tog_value.value}, _tog_default.button_pressed))


func _on_flip_toggle() -> void:
	var f: VRCFury = Ops.fury_of(_root) if _root != null else null
	var sel: PackedInt32Array = _tog_list.get_selected_items()
	if f == null or sel.is_empty():
		return
	var d: Dictionary = f.toggles[sel[0]]
	f.flip_toggle(String(d.get("menu_path", "")))
	_say("Flipped %s for a quick look (it is not saved as the default)." % String(d.get("menu_path", "")))


func _on_remove_toggle() -> void:
	var f: VRCFury = Ops.fury_of(_root) if _root != null else null
	var sel: PackedInt32Array = _tog_list.get_selected_items()
	if f == null or sel.is_empty():
		return
	var arr: Array[Dictionary] = []
	arr.assign(f.toggles)
	arr.remove_at(sel[0])
	var ur := _undo()
	ur.create_action("AvatarC: remove toggle", UndoRedo.MERGE_DISABLE, _root)
	ur.add_do_property(f, "toggles", arr)
	ur.add_undo_property(f, "toggles", f.toggles.duplicate())
	ur.commit_action()
	_refresh_toggles()
	_update_summary()


# --- locomotion ---------------------------------------------------------------------------------

func _refresh_loco() -> void:
	if _loco_label == null:
		return
	var g: GogoLoco = Ops.gogo_of(_root) if _root != null else null
	if _root == null:
		_loco_label.text = "No avatar open."
	elif g != null:
		_loco_label.text = "Gogo Loco is on this avatar. Keys: WASD, Space, Shift, C crouch, Z prone, X sit, F fly, L lock, M menu."
	elif _root is CharacterBody3D:
		_loco_label.text = "Ready to add. The avatar root is a CharacterBody3D%s." % (" made by Avatar Importer (AvatarC links the two controllers)" if Ops.has_avatar_controller(_root) else "")
	else:
		_loco_label.text = "The avatar root is not a CharacterBody3D. Use 'Build avatar from model' first."
	for prop in _loco_spins:
		var sp: SpinBox = _loco_spins[prop]
		sp.set_value_no_signal(float(g.get(prop)) if g != null else sp.value)
		sp.editable = g != null


func _on_add_gogo() -> void:
	if _root == null:
		_say("Open an avatar scene first.")
		return
	_run(Ops.plan_gogo(_root, _loco_menu.button_pressed))


func _on_install_keys() -> void:
	GogoModule.install_default_inputs()
	_say("Gogo Loco key bindings are in the Input Map (existing ones were left alone).")


func _on_loco_tune(value: float, prop: String) -> void:
	var g: GogoLoco = Ops.gogo_of(_root) if _root != null else null
	if g == null:
		return
	var ur := _undo()
	ur.create_action("AvatarC: Gogo Loco " + prop, UndoRedo.MERGE_ENDS, _root)
	ur.add_do_property(g, prop, value)
	ur.add_undo_property(g, prop, g.get(prop))
	ur.commit_action()


# --- SPS ----------------------------------------------------------------------------------------

func _on_add_plug() -> void:
	if _root == null:
		_say("Open an avatar scene first.")
		return
	for n in _selected_nodes():
		if n is MeshInstance3D:
			_run(Ops.plan_sps_plug(_root, n as MeshInstance3D, _plug_axis.selected, int(_plug_channel.value)))
			return
	_say("Select the MeshInstance3D that should become a plug in the scene tree.")


func _on_add_socket() -> void:
	if _root == null:
		_say("Open an avatar scene first.")
		return
	var sel: PackedStringArray = _selected_bones()
	var bone: String = sel[0] if not sel.is_empty() else ""
	var body: MeshInstance3D = null
	for n in _selected_nodes():
		if n is MeshInstance3D:
			body = n as MeshInstance3D
			break
	var offset := Vector3(_sock_offset[0].value, _sock_offset[1].value, _sock_offset[2].value)
	_run(Ops.plan_sps_socket(_root, _skel, bone, body, _sock_axis.selected, offset))


# --- files: avatar, packages --------------------------------------------------------------------

func _pick(mode: int, access: int, title: String, filters: Array, cb: Callable) -> void:
	_dialog.clear_filters()
	for f in filters:
		_dialog.add_filter(String(f[0]), String(f[1]))
	_dialog.access = access as EditorFileDialog.Access
	_dialog.file_mode = mode as EditorFileDialog.FileMode
	_dialog.title = title
	_dialog_cb = cb
	_dialog.popup_centered_ratio(0.7)


func _on_build_avatar() -> void:
	_model_path = ""
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, EditorFileDialog.ACCESS_RESOURCES, "Pick the avatar model (FBX / GLB / GLTF / BLEND)", [[MODEL_FILTER, "3D models"]], _on_model_picked)


func _on_model_picked(path: String) -> void:
	_model_path = path
	_dialog.current_dir = path.get_base_dir()
	# Optional animation files next; Cancel skips straight to building.
	(func():
		_pick(EditorFileDialog.FILE_MODE_OPEN_FILES, EditorFileDialog.ACCESS_RESOURCES, "Optional: pick extra animation files (Cancel to skip)", [[MODEL_FILTER, "Animation files"]], _on_anims_picked)).call_deferred()


func _on_anims_picked(paths: PackedStringArray) -> void:
	_build_avatar(paths)


func _on_anims_skipped() -> void:
	if _model_path != "":
		_build_avatar(PackedStringArray())


func _build_avatar(anims: PackedStringArray) -> void:
	var model: String = _model_path
	_model_path = ""
	if model == "":
		return
	var cleaned: PackedStringArray = PackedStringArray()
	for p in anims:
		if p != model:
			cleaned.append(p)
	var result: Dictionary = AvatarBuilder.build(model, cleaned)
	_say(String(result.get("message", "Done.")))
	if result.get("ok", false):
		EditorInterface.get_resource_filesystem().scan()
		await get_tree().create_timer(0.5).timeout
		EditorInterface.open_scene_from_path(String(result["avatar_path"]))
		await get_tree().create_timer(0.5).timeout
		_refresh()


func _on_import_sps() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, EditorFileDialog.ACCESS_FILESYSTEM, "Choose a Unity package", [["*.unitypackage", "Unity package"]], func(pkg: String):
		await get_tree().process_frame
		var report: Dictionary = SpsUnityPackage.import_package(pkg, "res://unity_import", true)
		_say(SpsUnityPackage.format_report(report))
		EditorInterface.get_resource_filesystem().scan())


func _on_import_vrc() -> void:
	_pick(EditorFileDialog.FILE_MODE_OPEN_FILE, EditorFileDialog.ACCESS_FILESYSTEM, "Pick a Unity package (.unitypackage)", [["*.unitypackage", "Unity packages"]], _import_vrc_package)


## Runs vrc_bridge/tools/unity2godot.py (needs Python 3 on PATH; no Unity needed).
func _import_vrc_package(pkg: String) -> void:
	var script: String = ProjectSettings.globalize_path(VRC_TOOL)
	var project: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var out: Array = []
	var code: int = -1
	for exe in ["python3", "python", "py"]:
		out.clear()
		code = OS.execute(exe, [script, pkg, project], out, true)
		if code == 0:
			break
	var text: String = "\n".join(PackedStringArray(out))
	if code != 0:
		_say("The Unity package converter did not run (exit code %d). It needs Python 3 on your PATH.\n%s" % [code, text])
		return
	var json_start: int = text.find("{")
	var report: Variant = JSON.parse_string(text.substr(json_start)) if json_start >= 0 else null
	EditorInterface.get_resource_filesystem().scan()
	if not (report is Dictionary):
		_say("Converted, but the report could not be read:\n" + text)
		return
	var r: Dictionary = report
	var msg := "Imported %s file(s), %s material(s). Dynamic bones: %s, PhysBones: %s, visemes: %s.\nModel: %s\nManifest: %s\nNext: let Godot import, press 'Build avatar from model' on the model, then 'Add VRC Rig' (it uses this manifest)." % [r.get("files", 0), r.get("materials", 0), r.get("dynamic_bones", 0), r.get("physbones", 0), r.get("visemes", 0), r.get("model", "(none found)"), r.get("manifest", "")]
	var warns: Array = r.get("warnings", [])
	if not warns.is_empty():
		msg += "\nNotes:\n- " + "\n- ".join(PackedStringArray(warns))
	_say(msg)


# --- VRC Bridge ---------------------------------------------------------------------------------

func _manifest_path() -> String:
	return _root.scene_file_path.get_basename() + ".vrcbridge.json"


func _need_saved_scene() -> bool:
	if _root == null:
		_say("Open your avatar scene first.")
		return false
	if _root.scene_file_path == "":
		_say("Save the scene first, so the manifest can be placed next to it.")
		return false
	return true


func _on_add_rig() -> void:
	if not _need_saved_scene():
		return
	if _root.find_child("VRCRig", true, false) != null:
		_say("This scene already has a VRCRig. Edit %s to change what it does." % _manifest_path())
		return
	var path: String = _manifest_path()
	var manifest: Dictionary
	if FileAccess.file_exists(path):
		manifest = VRCManifest.load_file(path)
		_say("Used your existing manifest.")
	else:
		manifest = VRCManifest.template(String(_root.name))
		var entries: Array = manifest["dynamic_bones"]
		if _skel != null:
			for c in VRCBridge.suggest_chains(_root, _skel):
				entries.append({"m_Root": c["root"], "m_Damping": 0.1, "m_Elasticity": 0.1, "m_Stiffness": 0.1, "m_Inert": 0.0, "m_Radius": 0.02, "m_Gravity": [0, -0.2, 0]})
		_say("Created a manifest with %d suggested chain(s)." % entries.size())
	var warns: Array[String] = VRCBridge.bake_shaders(manifest, _root.scene_file_path.get_base_dir())
	VRCManifest.save(path, manifest)
	var rig := VRCRig.new()
	rig.name = "VRCRig"
	rig.manifest_path = path
	var plan: Ops.Plan = Ops.Plan.new()
	plan.label = "AvatarC: add VRC Rig"
	plan.adds.append([_root, rig])
	plan.made = 1
	_run(plan)
	EditorInterface.get_resource_filesystem().scan()
	for w in warns:
		_say("Shader note: " + String(w))
	_say("Plugin status:\n" + VRCBridge.status_text())


func _on_validate() -> void:
	if _root == null:
		_say("Open your avatar scene first.")
		return
	var manifest: Dictionary = VRCManifest.load_file(_manifest_path()) if _root.scene_file_path != "" else {}
	var report: Dictionary = VRCAvatarValidator.validate(_root, manifest)
	_say(VRCAvatarValidator.format(report))


func _on_export_unity() -> void:
	if not _need_saved_scene():
		return
	var manifest: Dictionary = VRCManifest.load_file(_manifest_path())
	var report: Dictionary = VRCAvatarValidator.validate(_root, manifest)
	var source: Node = _root
	var holder := _root.get_node_or_null("Model")
	if holder != null and holder.get_child_count() > 0:
		source = holder.get_child(0)
	var base: String = _root.scene_file_path.get_basename()
	var glb_path: String = base + "_vrc.glb"
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: int = doc.append_from_scene(source, state)
	if err == OK:
		err = doc.write_to_filesystem(state, glb_path)
	if err != OK:
		_say("glTF export failed (error %d). The manifest was not written." % err)
		return
	var unity_path: String = base + ".vrc_unity.json"
	var data: Dictionary = VRCManifest.export_for_unity(manifest, report, glb_path)
	if VRCManifest.save(unity_path, data) != OK:
		_say("The glTF was saved to %s, but the Unity manifest could not be written." % glb_path)
		return
	EditorInterface.get_resource_filesystem().scan()
	_say("Exported %s and %s. Overall rank (PC): %s. Open both in a Unity project that has the VRChat SDK." % [glb_path, unity_path, report["overall"]])
