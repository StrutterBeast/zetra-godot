@tool
class_name VRCManifest
extends RefCounted
## The JSON file that ties everything together. One per avatar, saved next to the
## avatar scene as <scene>.vrcbridge.json. See README.md for the full schema.

const FORMAT := "vrc_bridge/1"
## Gogo Loco is by franada, distributed free on Gumroad (not an open-source GitHub repo).
const GOGOLOCO_REPO := "https://franadavrc.gumroad.com/"
## Community fork, on GitHub.
const GOGOLOCO_NSFW_REPO := "https://github.com/LastationVRChat/NSFW-GoLoco"


static func template(avatar_name: String) -> Dictionary:
	return {
		"format": FORMAT,
		"avatar": avatar_name,
		# Unity-side add-ons. These can't run in Godot; they're recorded for the Unity handoff.
		"unity_addons": {
			"gogoloco": false,
			"gogoloco_nsfw": false,
			"vrcfury": true,
			"modular_avatar": false,
		},
		"dynamic_bones": [],  # Unity DynamicBone fields (m_Root, m_Damping, ...)
		"physbones": [],  # PhysBone fields (rootTransform, pull, spring, ...)
		"colliders": [],  # {id, bone, radius, height, inside_bounds, offset}
		"shaders": {},  # material or mesh name -> .gdshader or Unity .shader path
		"toggles": [],  # {name, type: visibility|blendshape, mesh, blendshape}
		"visemes": {},  # VRChat viseme name -> blend shape name
	}


static func load_file(path: String) -> Dictionary:
	var base := template("")
	if path == "" or not FileAccess.file_exists(path):
		return base
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for key in parsed:
			base[key] = parsed[key]
		return base
	push_warning("[VRC Bridge] '%s' isn't valid JSON; using an empty manifest." % path)
	return base


static func save(path: String, data: Dictionary) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return OK


## Everything the Unity side needs, in one file: the model, the add-on flags,
## the physics/toggle/viseme data and the validator's numbers.
static func export_for_unity(manifest: Dictionary, report: Dictionary, model_path: String) -> Dictionary:
	var addons: Dictionary = manifest.get("unity_addons", {})
	var packages := {}
	if addons.get("gogoloco", false):
		packages["gogoloco"] = GOGOLOCO_REPO
	if addons.get("gogoloco_nsfw", false):
		packages["gogoloco_nsfw"] = GOGOLOCO_NSFW_REPO
	return {
		"format": FORMAT,
		"avatar": manifest.get("avatar", ""),
		"model": model_path,
		"unity_addons": addons,
		"unity_package_sources": packages,
		"dynamic_bones": manifest.get("dynamic_bones", []),
		"physbones": manifest.get("physbones", []),
		"colliders": manifest.get("colliders", []),
		"toggles": manifest.get("toggles", []),
		"visemes": manifest.get("visemes", {}),
		"stats": report.get("metrics", {}),
		"overall_rank": report.get("overall", ""),
	}
