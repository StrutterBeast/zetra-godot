@tool
class_name VRCAvatarValidator
extends RefCounted
## Checks an avatar scene against VRChat's PC performance ranks and Unity's
## humanoid bone requirements. Edit LIMITS if VRChat changes them.

const RANKS: PackedStringArray = ["Excellent", "Good", "Medium", "Poor", "Very Poor"]

## Max value allowed for Excellent / Good / Medium / Poor. Above Poor = Very Poor.
## triangles, bones, skinned_meshes: checked against VRChat's creator docs
## (creators.vrchat.com, avatar performance ranking system) on 2026-10-24.
## meshes, materials: only the Medium value (16) was cross-checked on the VRChat wiki;
## the other columns are unverified, so double-check them before relying on them.
const LIMITS := {
	"triangles": [32000, 70000, 70000, 70000],
	"bones": [75, 150, 256, 400],
	"skinned_meshes": [1, 2, 8, 16],
	"meshes": [4, 8, 16, 24],
	"materials": [4, 8, 16, 32],
}

# Bone-name words -> humanoid part. Handles Mixamo, Rigify, VRM-style and Unity names.
## PhysBone limits per rank (Excellent / Good / Medium / Poor), from the VRChat wiki PhysBones page.
const PHYS_LIMITS := {
	"physbone_components": [4, 8, 16, 32],
	"physbone_transforms": [16, 64, 128, 256],
	"colliders": [4, 8, 16, 32],
}

const PARTS := {
	"hips": "Hips", "hip": "Hips", "pelvis": "Hips",
	"spine": "Spine", "head": "Head", "neck": "Neck", "eye": "Eye",
	"upperleg": "UpperLeg", "upleg": "UpperLeg", "thigh": "UpperLeg",
	"lowerleg": "LowerLeg", "leg": "LowerLeg", "calf": "LowerLeg", "shin": "LowerLeg",
	"foot": "Foot", "ankle": "Foot",
	"upperarm": "UpperArm", "uparm": "UpperArm", "arm": "UpperArm",
	"lowerarm": "LowerArm", "forearm": "LowerArm",
	"hand": "Hand", "wrist": "Hand",
}
const REQUIRED_CENTER: PackedStringArray = ["Hips", "Spine", "Head"]
const REQUIRED_SIDED: PackedStringArray = ["UpperLeg", "LowerLeg", "Foot", "UpperArm", "LowerArm", "Hand"]


static func rank_index(metric: String, value: int) -> int:
	var lim: Array = LIMITS.get(metric, PHYS_LIMITS.get(metric, []))
	for i in lim.size():
		if value <= int(lim[i]):
			return i
	return lim.size()


static func _classify(bone_name: String) -> Array:
	var lower := bone_name.to_lower().replace("mixamorig", "")
	var tokens := RegEx.create_from_string(r"[^a-z0-9]+").sub(lower, " ", true).strip_edges().split(" ", false)
	var side := ""
	var keep := PackedStringArray()
	for t in tokens:
		if t == "l" or t == "left":
			side = "Left"
		elif t == "r" or t == "right":
			side = "Right"
		else:
			keep.append(t)
	var base := "".join(keep)
	if base.begins_with("left"):
		side = "Left"
		base = base.substr(4)
	elif base.begins_with("right"):
		side = "Right"
		base = base.substr(5)
	base = RegEx.create_from_string(r"\d+$").sub(base, "")
	return [PARTS.get(base, ""), side]


static func missing_humanoid_bones(skel: Skeleton3D) -> Array[String]:
	var found := {}
	for b in skel.get_bone_count():
		var c := _classify(skel.get_bone_name(b))
		if c[0] != "":
			found[String(c[1]) + String(c[0])] = true
	var missing: Array[String] = []
	for part in REQUIRED_CENTER:
		if not found.has(part):
			missing.append(part)
	for part in REQUIRED_SIDED:
		for side in ["Left", "Right"]:
			if not found.has(side + part):
				missing.append(side + part)
	return missing


static func _subtree_count(skel: Skeleton3D, bone: int) -> int:
	var n := 1
	for k in skel.get_bone_children(bone):
		n += _subtree_count(skel, k)
	return n


static func validate(root: Node, manifest: Dictionary = {}) -> Dictionary:
	var metrics := {"triangles": 0, "bones": 0, "skinned_meshes": 0, "meshes": 0, "materials": 0}
	var warnings: Array[String] = []

	for node in VRCBridge.find_all(root, "MeshInstance3D"):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		if mi.skin != null:
			metrics["skinned_meshes"] += 1
		else:
			metrics["meshes"] += 1
		for s in mi.mesh.get_surface_count():
			metrics["materials"] += 1
			var idx_len: int = mi.mesh.surface_get_array_index_len(s)
			var count: int = idx_len if idx_len > 0 else mi.mesh.surface_get_array_len(s)
			metrics["triangles"] += count / 3

	var skeletons := VRCBridge.find_all(root, "Skeleton3D")
	for sk in skeletons:
		metrics["bones"] += (sk as Skeleton3D).get_bone_count()

	var missing: Array[String] = []
	if skeletons.is_empty():
		warnings.append("No Skeleton3D found. VRChat needs a humanoid rig.")
	else:
		missing = missing_humanoid_bones(skeletons[0] as Skeleton3D)

	var ranks := {}
	var worst := 0
	for metric in LIMITS:
		var r := rank_index(metric, int(metrics[metric]))
		ranks[metric] = RANKS[r]
		worst = maxi(worst, r)

	# PhysBone-style counts from the manifest (VRChat ranks these too).
	var chain_roots: Array = []
	chain_roots.append_array(manifest.get("dynamic_bones", []))
	chain_roots.append_array(manifest.get("physbones", []))
	var transforms := 0
	if not skeletons.is_empty():
		var sk := skeletons[0] as Skeleton3D
		for e in chain_roots:
			if e is Dictionary:
				var idx := VRCBridge.find_bone(sk, String(e.get("rootTransform", e.get("m_Root", e.get("root", "")))))
				if idx >= 0:
					transforms += _subtree_count(sk, idx)
	metrics["physbone_components"] = chain_roots.size()
	metrics["physbone_transforms"] = transforms
	metrics["colliders"] = (manifest.get("colliders", []) as Array).size()

	# Visemes: do the mapped blend shapes exist on some mesh?
	var visemes: Dictionary = manifest.get("visemes", {})
	for v in visemes:
		var shape := String(visemes[v])
		var ok := false
		for node in VRCBridge.find_all(root, "MeshInstance3D"):
			var mi := node as MeshInstance3D
			if mi.mesh != null and mi.find_blend_shape_by_name(shape) >= 0:
				ok = true
				break
		if not ok:
			warnings.append("Viseme '%s' maps to blend shape '%s', which no mesh has." % [v, shape])

	var addons: Dictionary = manifest.get("unity_addons", {})
	if addons.get("gogoloco", false) and addons.get("gogoloco_nsfw", false):
		warnings.append("gogoloco and gogoloco_nsfw are both on. They conflict in Unity; pick one.")

	# PhysBone-style metrics also count toward the overall rank.
	for metric in PHYS_LIMITS:
		var pr := rank_index(metric, int(metrics[metric]))
		ranks[metric] = RANKS[pr]
		worst = maxi(worst, pr)

	return {
		"metrics": metrics,
		"ranks": ranks,
		"overall": RANKS[worst],
		"missing_bones": missing,
		"warnings": warnings,
	}


static func format(report: Dictionary) -> String:
	var m: Dictionary = report["metrics"]
	var r: Dictionary = report["ranks"]
	var lines: Array[String] = []
	lines.append("Overall (PC): %s" % report["overall"])
	lines.append("")
	for metric in LIMITS:
		lines.append("%s: %d  (%s)" % [metric.replace("_", " "), m[metric], r[metric]])
	lines.append("physbone-style chains: %d (%s), transforms: %d (%s), colliders: %d (%s)" % [m["physbone_components"], r["physbone_components"], m["physbone_transforms"], r["physbone_transforms"], m["colliders"], r["colliders"]])
	var missing: Array = report["missing_bones"]
	lines.append("")
	if missing.is_empty():
		lines.append("Humanoid bones: all required ones found.")
	else:
		lines.append("Humanoid bones not recognised: " + ", ".join(missing))
		lines.append("(Name matching is a heuristic; the Unity SDK has the final say.)")
	for w in report["warnings"]:
		lines.append("! " + String(w))
	return "\n".join(lines)
