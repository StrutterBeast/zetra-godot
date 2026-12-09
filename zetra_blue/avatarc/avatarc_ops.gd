@tool
extends RefCounted
## AvatarC operations: everything the AvatarC tab can do to an avatar, as plain functions.
## Each plan_*() function only PREPARES a Plan (nodes to add, properties to set); apply() performs
## it, with editor undo / redo when an EditorUndoRedoManager is given. That keeps the logic testable
## without the editor UI.
##
## Everything AvatarC creates lives in one child of the avatar root called "AvatarC" (so you can see
## it, delete it, or hide it in one go). Nodes it creates under there reach the skeleton with a
## relative path computed from the root.

const CONTAINER := "AvatarC"

const DYNAMIC_PRESETS := {
	"Hair": {"damping": 0.15, "elasticity": 0.08, "stiffness": 0.2, "inertia": 0.3, "radius": 0.02, "gravity": Vector3(0, -0.3, 0)},
	"Tail": {"damping": 0.12, "elasticity": 0.06, "stiffness": 0.1, "inertia": 0.2, "radius": 0.03, "gravity": Vector3(0, -0.4, 0)},
	"Ears": {"damping": 0.2, "elasticity": 0.15, "stiffness": 0.4, "inertia": 0.2, "radius": 0.015, "gravity": Vector3(0, -0.1, 0)},
	"Cloth / ribbon": {"damping": 0.1, "elasticity": 0.05, "stiffness": 0.05, "inertia": 0.1, "radius": 0.02, "gravity": Vector3(0, -0.5, 0)},
	"Soft / jiggle": {"damping": 0.25, "elasticity": 0.2, "stiffness": 0.5, "inertia": 0.0, "radius": 0.04, "gravity": Vector3(0, -0.1, 0)},
}

const SQUISH_PRESETS := {
	"Belly / soft": {"stretch": 1.0, "spring": 70.0, "damping": 7.0, "response": 1.0, "volume": 0.8, "max_deviation": 0.3},
	"Chest": {"stretch": 1.0, "spring": 110.0, "damping": 10.0, "response": 1.0, "volume": 0.7, "max_deviation": 0.15},
	"Cheeks / face": {"stretch": 0.8, "spring": 160.0, "damping": 12.0, "response": 1.0, "volume": 0.9, "max_deviation": 0.1},
	"Thigh": {"stretch": 0.8, "spring": 90.0, "damping": 9.0, "response": 1.0, "volume": 0.7, "max_deviation": 0.12},
	"Tail tip / floppy": {"stretch": 1.4, "spring": 60.0, "damping": 4.0, "response": 1.2, "volume": 0.8, "max_deviation": 0.4},
}

const FINGER_WORDS: PackedStringArray = ["thumb", "index", "middle", "ring", "little", "pinky", "finger", "toe"]
## role -> [name words, radius as a fraction of avatar height, capsule?]
const COLLIDER_ROLES := {
	"head": [["head"], 0.06, false],
	"chest": [["chest"], 0.065, true],
	"spine": [["spine"], 0.06, true],
	"hips": [["hips", "pelvis"], 0.07, true],
	"upper leg": [["upperleg", "thigh"], 0.04, true],
	"lower leg": [["lowerleg", "calf", "shin"], 0.03, true],
	"upper arm": [["upperarm"], 0.025, true],
	"lower arm": [["lowerarm", "forearm"], 0.02, true],
	"hand": [["hand"], 0.03, false],
}


class Plan extends RefCounted:
	var label := ""
	var adds: Array = []   # [parent, child]
	var sets: Array = []   # [object, property, new value, old value]
	var notes: PackedStringArray = PackedStringArray()
	var container: Node3D = null
	var fury: VRCFury = null
	var made := 0

	func is_empty() -> bool:
		return adds.is_empty() and sets.is_empty()


# --- finding things -----------------------------------------------------------------------------

static func find_skeleton(root: Node) -> Skeleton3D:
	return _find_first(root, func(n: Node) -> bool: return n is Skeleton3D) as Skeleton3D


static func _find_first(node: Node, pred: Callable) -> Node:
	if pred.call(node):
		return node
	for c in node.get_children():
		var r: Node = _find_first(c, pred)
		if r != null:
			return r
	return null


static func collect(node: Node, pred: Callable, out: Array = []) -> Array:
	if pred.call(node):
		out.append(node)
	for c in node.get_children():
		collect(c, pred, out)
	return out


static func container_of(root: Node) -> Node3D:
	return root.get_node_or_null(CONTAINER) as Node3D


static func _container(root: Node, plan: Plan) -> Node3D:
	var c: Node3D = container_of(root)
	if c != null:
		return c
	if plan.container == null:
		plan.container = Node3D.new()
		plan.container.name = CONTAINER
		plan.adds.append([root, plan.container])
	return plan.container


## Path from a node that sits directly under the AvatarC container to a node somewhere under the root.
static func _up_to(root: Node, target: Node) -> NodePath:
	return NodePath("../../" + str(root.get_path_to(target)))


static func _unique(container: Node, plan: Plan, wanted: String) -> String:
	var base: String = wanted.validate_node_name()
	var name := base
	var n := 2
	while container.has_node(NodePath(name)) or _planned_name(plan, name):
		name = "%s_%d" % [base, n]
		n += 1
	return name


static func _planned_name(plan: Plan, name: String) -> bool:
	for a in plan.adds:
		if (a[1] as Node).name == name and a[0] == plan.container:
			return true
	return false


static func avatar_height(root: Node3D) -> float:
	var box := AABB()
	var first := true
	var inv: Transform3D = root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D.IDENTITY
	for n in collect(root, func(x: Node) -> bool: return x is MeshInstance3D):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = (inv * mi.global_transform) * mi.get_aabb() if mi.is_inside_tree() else mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.size.y if not first and box.size.y > 0.05 else 1.7


static func bone_length(skel: Skeleton3D, bone: int) -> float:
	var kids: PackedInt32Array = skel.get_bone_children(bone)
	if kids.is_empty():
		return 0.1
	return skel.get_bone_rest(kids[0]).origin.length()


# --- applying plans -----------------------------------------------------------------------------

static func apply(root: Node, plan: Plan, ur: EditorUndoRedoManager = null) -> void:
	if plan.is_empty():
		return
	if ur == null:
		for a in plan.adds:
			(a[0] as Node).add_child(a[1] as Node, true)
			(a[1] as Node).owner = root
		for s in plan.sets:
			(s[0] as Object).set(s[1], s[2])
		return
	ur.create_action(plan.label, UndoRedo.MERGE_DISABLE, root)
	for a in plan.adds:
		ur.add_do_method(a[0], "add_child", a[1], true)
		ur.add_do_method(a[1], "set_owner", root)
		ur.add_do_reference(a[1])
		ur.add_undo_method(a[0], "remove_child", a[1])
	for s in plan.sets:
		ur.add_do_property(s[0], s[1], s[2])
		ur.add_undo_property(s[0], s[1], s[3])
	ur.commit_action()


static func _record(plan: Plan, obj: Object, prop: String, value: Variant) -> void:
	plan.sets.append([obj, prop, value, obj.get(prop)])


## Public form of the above, for the editor UI.
static func record(plan: Plan, obj: Object, prop: String, value: Variant) -> void:
	_record(plan, obj, prop, value)


## Removes nodes (with undo when an undo manager is given).
static func remove_nodes(root: Node, nodes: Array, label: String, ur: EditorUndoRedoManager = null) -> void:
	if nodes.is_empty():
		return
	if ur == null:
		for n in nodes:
			(n as Node).get_parent().remove_child(n)
			(n as Node).free()
		return
	ur.create_action(label, UndoRedo.MERGE_DISABLE, root)
	for n in nodes:
		var parent: Node = (n as Node).get_parent()
		ur.add_do_method(parent, "remove_child", n)
		ur.add_undo_method(parent, "add_child", n, true)
		ur.add_undo_method(n, "set_owner", root)
		ur.add_undo_reference(n)
	ur.commit_action()


# --- dynamic bones ------------------------------------------------------------------------------

static func plan_dynamic_chain(root: Node, skel: Skeleton3D, bone_name: String, preset: String, plan: Plan = null) -> Plan:
	if plan == null:
		plan = Plan.new()
		plan.label = "AvatarC: add Dynamic Bone"
	if skel.find_bone(bone_name) < 0:
		plan.notes.append("Bone '%s' not found." % bone_name)
		return plan
	var c: Node3D = _container(root, plan)
	var node := DynamicBone.new()
	node.name = _unique(c, plan, "DB_" + bone_name)
	node.skeleton_path = _up_to(root, skel)
	node.root_bone = bone_name
	var p: Dictionary = DYNAMIC_PRESETS.get(preset, DYNAMIC_PRESETS["Hair"])
	for k in p:
		node.set(k, p[k])
	plan.adds.append([c, node])
	plan.made += 1
	return plan


## Chains the Avatar Importer / VRC Bridge keyword search finds (tail, ear, hair, wing, ribbon).
static func plan_auto_chains(root: Node, skel: Skeleton3D) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: auto-detect Dynamic Bone chains"
	var have: PackedStringArray = PackedStringArray()
	for n in collect(root, func(x: Node) -> bool: return x is DynamicBone):
		have.append((n as DynamicBone).root_bone)
	for chain in VRCBridge.suggest_chains(root, skel):
		var b: String = String(chain["root"])
		if b in have:
			continue
		var lower := b.to_lower()
		var preset := "Hair"
		if lower.contains("tail"):
			preset = "Tail"
		elif lower.contains("ear"):
			preset = "Ears"
		elif lower.contains("ribbon") or lower.contains("wing") or lower.contains("cloth"):
			preset = "Cloth / ribbon"
		plan_dynamic_chain(root, skel, b, preset, plan)
	if plan.made == 0:
		plan.notes.append("No new tail / ear / hair / wing / ribbon chains found by name.")
	return plan


static func plan_squish(root: Node, skel: Skeleton3D, bone_name: String, preset: String, plan: Plan = null) -> Plan:
	if plan == null:
		plan = Plan.new()
		plan.label = "AvatarC: add Squish Bone"
	if skel.find_bone(bone_name) < 0:
		plan.notes.append("Bone '%s' not found." % bone_name)
		return plan
	var c: Node3D = _container(root, plan)
	var node := SquishBone.new()
	node.name = _unique(c, plan, "SQ_" + bone_name)
	node.skeleton_path = _up_to(root, skel)
	node.bone = bone_name
	var p: Dictionary = SQUISH_PRESETS.get(preset, SQUISH_PRESETS["Belly / soft"])
	for k in p:
		node.set(k, p[k])
	plan.adds.append([c, node])
	plan.made += 1
	return plan


# --- colliders ----------------------------------------------------------------------------------

## One collider on a bone. shape: {radius, height (0 = sphere), offset: Vector3, direction: Vector3 (bone-local, default +Y)}.
static func plan_collider(root: Node, skel: Skeleton3D, bone_name: String, shape: Dictionary, plan: Plan = null) -> Plan:
	if plan == null:
		plan = Plan.new()
		plan.label = "AvatarC: add collider"
	if skel.find_bone(bone_name) < 0:
		plan.notes.append("Bone '%s' not found." % bone_name)
		return plan
	var c: Node3D = _container(root, plan)
	var att := BoneAttachment3D.new()
	att.name = _unique(c, plan, "Col_" + bone_name)
	att.use_external_skeleton = true
	att.external_skeleton = _up_to(root, skel)
	att.bone_name = bone_name
	var col := DynamicBoneCollider.new()
	col.name = "Collider"
	col.radius = float(shape.get("radius", 0.08))
	col.height = float(shape.get("height", 0.0))
	col.inside_bounds = bool(shape.get("inside_bounds", false))
	var dir: Vector3 = shape.get("direction", Vector3.UP)
	var basis := Basis.IDENTITY
	if dir.length() > 1e-6 and not dir.normalized().is_equal_approx(Vector3.UP):
		basis = Basis(Quaternion(Vector3.UP, dir.normalized()))
	col.transform = Transform3D(basis, shape.get("offset", Vector3.ZERO))
	plan.adds.append([c, att])
	plan.adds.append([att, col])
	plan.made += 1
	return plan


static func role_of(bone_name: String) -> String:
	var n: String = bone_name.to_lower()
	for sep in [".", ":", "-", " ", "_", "|"]:
		n = n.replace(sep, "")
	for w in FINGER_WORDS:
		if n.contains(w):
			return ""
	for role in COLLIDER_ROLES:
		for w in COLLIDER_ROLES[role][0]:
			if n.contains(w):
				return role
	return ""


## Head, spine, hips, legs, arms and hands: sized from the avatar height.
static func plan_default_colliders(root: Node3D, skel: Skeleton3D) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: add humanoid colliders"
	var height: float = avatar_height(root)
	var existing: PackedStringArray = PackedStringArray()
	var c0: Node3D = container_of(root)
	if c0 != null:
		for a in c0.get_children():
			if a is BoneAttachment3D:
				existing.append((a as BoneAttachment3D).bone_name)
	for b in skel.get_bone_count():
		var bn: String = skel.get_bone_name(b)
		if bn in existing:
			continue
		var role: String = role_of(bn)
		if role == "":
			continue
		var info: Array = COLLIDER_ROLES[role]
		var radius: float = float(info[1]) * height
		var shape := {"radius": radius, "height": 0.0}
		var kids: PackedInt32Array = skel.get_bone_children(b)
		if bool(info[2]) and not kids.is_empty():
			var to_child: Vector3 = skel.get_bone_rest(kids[0]).origin
			if to_child.length() > 0.01:
				shape["height"] = to_child.length() + radius * 2.0
				shape["offset"] = to_child * 0.5
				shape["direction"] = to_child.normalized()
		plan_collider(root, skel, bn, shape, plan)
	if plan.made == 0:
		plan.notes.append("No head / spine / leg / arm / hand bones recognised by name (or colliders already exist).")
	return plan


## Lists every collider explicitly on every Dynamic Bone (instead of the "all colliders" group).
static func plan_assign_colliders(root: Node) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: assign colliders"
	var c: Node3D = container_of(root)
	if c == null:
		plan.notes.append("No AvatarC container yet.")
		return plan
	var paths: Array[NodePath] = []
	for att in c.get_children():
		for col in att.get_children():
			if col is DynamicBoneCollider:
				paths.append(NodePath("../%s/%s" % [att.name, col.name]))
	# Dynamic Bones only: the body colliders are meant to push hair and tails away, not to squash a Squish Bone.
	for n in collect(c, func(x: Node) -> bool: return x is DynamicBone):
		_record(plan, n, "colliders", paths.duplicate())
		_record(plan, n, "use_collider_group", false)
		plan.made += 1
	return plan


# --- VRCFury toggles ----------------------------------------------------------------------------

static func fury_of(root: Node) -> VRCFury:
	return _find_first(root, func(n: Node) -> bool: return n is VRCFury) as VRCFury


static func _ensure_fury(root: Node, plan: Plan) -> VRCFury:
	var f: VRCFury = fury_of(root)
	if f != null:
		return f
	if plan.fury != null:
		return plan.fury
	f = VRCFury.new()
	plan.fury = f
	f.name = "VRCFury"
	f.avatar_name = String(root.name)
	plan.adds.append([root, f])
	return f


## One toggle. targets are nodes under the root; shapes {blendshape: value} drives blend shapes instead of visibility.
static func plan_toggle(root: Node, menu_path: String, targets: Array, shapes: Dictionary = {}, default_on: bool = false, plan: Plan = null) -> Plan:
	if plan == null:
		plan = Plan.new()
		plan.label = "AvatarC: add toggle"
	var f: VRCFury = _ensure_fury(root, plan)
	var paths: Array = []
	for t in targets:
		paths.append(NodePath("../" + str(root.get_path_to(t as Node))))
	var entry := {"menu_path": menu_path, "default_on": default_on, "targets": paths}
	if not shapes.is_empty():
		entry["blendshapes"] = shapes
	var arr: Array[Dictionary] = []
	arr.assign(_pending_toggles(plan, f))
	arr.append(entry)
	_replace_toggles(plan, f, arr)
	plan.made += 1
	return plan


static func _pending_toggles(plan: Plan, f: VRCFury) -> Array:
	for s in plan.sets:
		if s[0] == f and s[1] == "toggles":
			return s[2]
	return f.toggles


static func _replace_toggles(plan: Plan, f: VRCFury, arr: Array[Dictionary]) -> void:
	for s in plan.sets:
		if s[0] == f and s[1] == "toggles":
			s[2] = arr
			return
	plan.sets.append([f, "toggles", arr, f.toggles.duplicate()])


## One show / hide toggle per MeshInstance3D that is not the body skin (outfits, props, hair...).
static func plan_quick_toggles(root: Node) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: toggles for every mesh"
	var have: PackedStringArray = PackedStringArray()
	var f0: VRCFury = fury_of(root)
	if f0 != null:
		for t in f0.toggles:
			have.append(String(t.get("menu_path", "")))
	for n in collect(root, func(x: Node) -> bool: return x is MeshInstance3D):
		var path := "Toggles/" + String(n.name)
		if path in have:
			continue
		plan_toggle(root, path, [n], {}, true, plan)
	if plan.made == 0:
		plan.notes.append("No meshes without a toggle found.")
	return plan


# --- Gogo Loco ----------------------------------------------------------------------------------

static func has_avatar_controller(root: Node) -> bool:
	return "animation_sources" in root


static func gogo_of(root: Node) -> GogoLoco:
	return _find_first(root, func(n: Node) -> bool: return n is GogoLoco) as GogoLoco


static func plan_gogo(root: Node, with_menu: bool = true) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: add Gogo Loco"
	if gogo_of(root) != null:
		plan.notes.append("This avatar already has a GogoLoco node.")
		return plan
	var body := root as CharacterBody3D
	if body == null:
		plan.notes.append("Gogo Loco needs the avatar root to be a CharacterBody3D (build the avatar with 'Build avatar from model' first).")
		return plan
	var shape_node := _find_first(root, func(n: Node) -> bool: return n is CollisionShape3D) as CollisionShape3D
	var head: Node3D = root.get_node_or_null("CameraPivot") as Node3D
	if head == null:
		head = _find_first(root, func(n: Node) -> bool: return n is Camera3D and n.get_parent() is Node3D and n.get_parent() != root) as Node3D
		if head != null:
			head = head.get_parent() as Node3D
	if shape_node == null or not (shape_node.shape is CapsuleShape3D):
		plan.notes.append("No CollisionShape3D with a CapsuleShape3D found on the root: stances will not resize the body.")
	var loco := GogoLoco.new()
	loco.name = "GogoLoco"
	loco.body = body
	loco.collision_shape = shape_node
	loco.head = head
	loco.stand_height = avatar_height(root as Node3D) if root is Node3D else 1.7
	loco.crouch_height = loco.stand_height * 0.6
	loco.prone_height = loco.stand_height * 0.28
	loco.sit_height = loco.stand_height * 0.5
	if has_avatar_controller(root):
		var link := AvatarCLink.new()
		link.name = "AvatarCLink"
		plan.adds.append([root, link])
		plan.notes.append("Added AvatarCLink: Gogo Loco now moves the body; the Avatar Importer controller keeps mouse look and animation.")
	plan.adds.append([root, loco])
	if with_menu:
		var layer := CanvasLayer.new()
		layer.name = "GogoMenuLayer"
		var menu := GogoLocoMenu.new()
		menu.name = "GogoLocoMenu"
		menu.loco = loco
		plan.adds.append([root, layer])
		plan.adds.append([layer, menu])
	plan.made = 1
	return plan


# --- SPS ----------------------------------------------------------------------------------------

## A plug made from a mesh instance in the avatar: the new SpsPlug uses the same mesh and place, and the original is hidden.
static func plan_sps_plug(root: Node, source: MeshInstance3D, axis: int, channel_mask: int = 1) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: add SPS plug"
	if source == null or source.mesh == null:
		plan.notes.append("Pick a MeshInstance3D with a mesh to turn into a plug.")
		return plan
	var c: Node3D = _container(root, plan)
	var plug := SpsPlug.new()
	plug.name = _unique(c, plan, "Plug_" + String(source.name))
	plug.mesh = source.mesh
	plug.mesh_axis = axis as SpsPlug.Axis
	plug.channel_mask = channel_mask
	plug.transform = root.global_transform.affine_inverse() * source.global_transform if root is Node3D and source.is_inside_tree() else source.transform
	plan.adds.append([c, plug])
	_record(plan, source, "visible", false)
	plan.made = 1
	plan.notes.append("The original mesh '%s' is hidden; the plug keeps its mesh, origin and axis. The plug needs its mesh origin at the base." % source.name)
	return plan


## A socket at a bone (or at the root when bone_name is empty), optionally stretching a body mesh.
static func plan_sps_socket(root: Node, skel: Skeleton3D, bone_name: String, body_mesh: MeshInstance3D, axis: int, offset: Vector3 = Vector3.ZERO) -> Plan:
	var plan := Plan.new()
	plan.label = "AvatarC: add SPS socket"
	var c: Node3D = _container(root, plan)
	var socket := SpsSocket.new()
	socket.name = "Socket"
	socket.inward_axis = axis as SpsSocket.Axis
	socket.body_mesh = body_mesh
	socket.position = offset
	if bone_name != "" and skel != null and skel.find_bone(bone_name) >= 0:
		var att := BoneAttachment3D.new()
		att.name = _unique(c, plan, "Socket_" + bone_name)
		att.use_external_skeleton = true
		att.external_skeleton = _up_to(root, skel)
		att.bone_name = bone_name
		plan.adds.append([c, att])
		plan.adds.append([att, socket])
	else:
		socket.name = _unique(c, plan, "Socket")
		plan.adds.append([c, socket])
	plan.made = 1
	return plan


# --- checklist ----------------------------------------------------------------------------------

static func summary(root: Node) -> Dictionary:
	var skel: Skeleton3D = find_skeleton(root)
	var fury: VRCFury = fury_of(root)
	var manifest := ""
	if root.scene_file_path != "":
		manifest = root.scene_file_path.get_basename() + ".vrcbridge.json"
	return {
		"skeleton": skel.name if skel != null else "",
		"bones": skel.get_bone_count() if skel != null else 0,
		"dynamic": collect(root, func(x: Node) -> bool: return x is DynamicBone).size(),
		"squish": collect(root, func(x: Node) -> bool: return x is SquishBone).size(),
		"colliders": collect(root, func(x: Node) -> bool: return x is DynamicBoneCollider).size(),
		"toggles": fury.toggles.size() if fury != null else -1,
		"gogo": gogo_of(root) != null,
		"plugs": collect(root, func(x: Node) -> bool: return x is SpsPlug).size(),
		"sockets": collect(root, func(x: Node) -> bool: return x is SpsSocket).size(),
		"rig": root.find_child("VRCRig", true, false) != null,
		"manifest": manifest != "" and FileAccess.file_exists(manifest),
		"controller": has_avatar_controller(root),
	}


## bone name -> {"dyn": bool, "squish": bool, "col": bool}, for the marks in the bone tree.
static func bone_marks(root: Node) -> Dictionary:
	var out: Dictionary = {}
	for n in collect(root, func(x: Node) -> bool: return x is DynamicBone or x is SquishBone or x is BoneAttachment3D):
		var b := ""
		var key := ""
		if n is DynamicBone:
			b = (n as DynamicBone).root_bone
			key = "dyn"
		elif n is SquishBone:
			b = (n as SquishBone).bone
			key = "squish"
		else:
			var att := n as BoneAttachment3D
			if att.get_child_count() > 0 and att.get_child(0) is DynamicBoneCollider:
				b = att.bone_name
				key = "col"
		if b == "":
			continue
		var m: Dictionary = out.get(b, {})
		m[key] = true
		out[b] = m
	return out
