@tool
class_name SpsUnityPackage
extends RefCounted
## Imports a Unity .unitypackage (a gzipped tar) into a Godot project.
##
##  * textures, models and audio Godot understands are copied across
##  * .mat files become StandardMaterial3D .tres files with textures re-linked
##  * everything else (scripts, shaders, prefabs, animations ...) is kept under
##    <package>/_unity_source/ with a .gdignore, so you can read it but Godot
##    does not try to compile or import it
##
## Paths inside the package are untrusted: anything that tries to leave the
## destination folder is rejected.

const UnityMaterial := preload("res://addons/zetra_blue/sps/importer/unity_material.gd")

const TEXTURE_EXT := ["png", "jpg", "jpeg", "tga", "bmp", "webp", "exr", "hdr", "svg", "dds"]
const MODEL_EXT := ["fbx", "obj", "gltf", "glb", "dae", "blend"]
const AUDIO_EXT := ["wav", "ogg", "mp3"]
const SOURCE_DIR := "_unity_source"
const MAX_NOTES_PER_MATERIAL := 6


## Returns a report Dictionary: ok, error, package, dest, imported (Array of paths),
## materials (Array of {path, shader, notes}), kept_as_source (Array), skipped (Array), warnings (Array).
static func import_package(package_path: String, dest_root: String = "res://unity_import", convert_materials: bool = true) -> Dictionary:
	var report := {
		"ok": false, "error": "", "package": package_path, "dest": "",
		"imported": [], "materials": [], "kept_as_source": [], "skipped": [], "warnings": [],
	}
	var entries := _load_entries(package_path, report)
	if entries.is_empty():
		if report["error"] == "":
			report["error"] = "The package has no assets in it."
		return report

	var stem := package_path.get_file().get_basename().validate_filename().strip_edges()
	if stem == "":
		stem = "unity_package"
	var dest := dest_root.trim_suffix("/") + "/" + stem
	report["dest"] = dest
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		report["error"] = "Could not create %s" % dest
		return report

	# Pass 1: decide where every asset goes and copy the plain ones.
	var guid_to_texture := {}
	var guid_to_shader_name := {}
	var materials: Array[Dictionary] = []
	var wrote_source := false

	for guid in entries:
		var entry: Dictionary = entries[guid]
		var asset: PackedByteArray = entry.get("asset", PackedByteArray())
		var unity_path: String = entry.get("pathname", "")
		if unity_path == "" or asset.is_empty():
			continue # folders only have a pathname and a meta
		var rel := _safe_relative(unity_path)
		if rel == "":
			report["skipped"].append("%s (unsafe or empty path)" % unity_path)
			continue
		if rel.begins_with("Assets/"):
			rel = rel.substr(7)
		var ext := rel.get_extension().to_lower()

		if ext == "mat":
			materials.append({"guid": guid, "rel": rel, "bytes": asset})
		elif ext in TEXTURE_EXT or ext in MODEL_EXT or ext in AUDIO_EXT:
			var out_path := dest + "/" + rel
			if _write_bytes(out_path, asset):
				report["imported"].append(out_path)
				if ext in TEXTURE_EXT:
					guid_to_texture[str(guid).to_lower()] = out_path
			else:
				report["skipped"].append("%s (could not write)" % unity_path)
		else:
			var src_path := dest + "/" + SOURCE_DIR + "/" + rel
			if _write_bytes(src_path, asset):
				report["kept_as_source"].append(src_path)
				wrote_source = true
				if ext == "shader":
					guid_to_shader_name[str(guid).to_lower()] = _shader_name(asset.get_string_from_utf8(), rel)
			else:
				report["skipped"].append("%s (could not write)" % unity_path)

	if wrote_source:
		_write_bytes(dest + "/" + SOURCE_DIR + "/.gdignore", PackedByteArray())

	# Pass 2: materials need the texture map from pass 1.
	for m in materials:
		var rel: String = m["rel"]
		if not convert_materials:
			var src_path := dest + "/" + SOURCE_DIR + "/" + rel
			_write_bytes(src_path, m["bytes"])
			report["kept_as_source"].append(src_path)
			continue
		var parsed := UnityMaterial.parse((m["bytes"] as PackedByteArray).get_string_from_utf8())
		if not parsed["valid"]:
			report["warnings"].append("%s is not text-serialised YAML (set Asset Serialization to Force Text in Unity and re-export)." % rel)
			continue
		var shader_name: String = guid_to_shader_name.get(parsed["shader_guid"], _builtin_shader_name(parsed["shader_guid"]))
		var result := UnityMaterial.to_tres(parsed, guid_to_texture, shader_name, rel.get_file().get_basename())
		var out_path := dest + "/" + rel.get_basename() + ".tres"
		if _write_bytes(out_path, (result["text"] as String).to_utf8_buffer()):
			var notes: PackedStringArray = result["notes"]
			report["materials"].append({
				"path": out_path,
				"shader": shader_name if shader_name != "" else "unknown shader",
				"notes": Array(notes).slice(0, MAX_NOTES_PER_MATERIAL),
			})
		else:
			report["skipped"].append("%s (could not write material)" % rel)

	report["ok"] = true
	return report


static func format_report(report: Dictionary) -> String:
	if not report["ok"]:
		return "Import failed: %s" % report["error"]
	var lines := PackedStringArray()
	lines.append("Imported %s" % report["package"].get_file())
	lines.append("Into %s" % report["dest"])
	lines.append("")
	lines.append("%d textures / models / audio copied" % report["imported"].size())
	lines.append("%d materials converted to StandardMaterial3D" % report["materials"].size())
	lines.append("%d files kept for reference under %s/ (scripts, shaders, prefabs, animations ...)" % [report["kept_as_source"].size(), SOURCE_DIR])
	if not report["skipped"].is_empty():
		lines.append("%d skipped" % report["skipped"].size())
		for s in report["skipped"]:
			lines.append("  - " + s)
	for w in report["warnings"]:
		lines.append("Warning: " + w)
	var shown := 0
	for m in report["materials"]:
		if m["notes"].is_empty() and m["shader"] == "unknown shader":
			continue
		if shown == 0:
			lines.append("")
			lines.append("Material notes:")
		shown += 1
		if shown > 25:
			lines.append("  ... and more")
			break
		lines.append("  %s  (%s)" % [m["path"].get_file(), m["shader"]])
		for n in m["notes"]:
			lines.append("    - " + n)
	lines.append("")
	lines.append("Not converted: prefabs, scenes, scripts, animations, custom shaders. Their files are in %s/." % SOURCE_DIR)
	return "\n".join(lines)


# ---------------------------------------------------------------------------
# Reading the package
# ---------------------------------------------------------------------------

## guid -> {"pathname": String, "asset": PackedByteArray}
static func _load_entries(package_path: String, report: Dictionary) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(package_path)
	if raw.is_empty():
		report["error"] = "Could not read %s" % package_path
		return {}
	var tar := PackedByteArray()
	if raw.size() > 2 and raw[0] == 0x1f and raw[1] == 0x8b:
		tar = raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	else:
		tar = raw # already a plain tar
	raw = PackedByteArray()
	if tar.is_empty():
		report["error"] = "Could not decompress the package. It may be damaged, or too large to hold in memory (about 2 GB)."
		return {}

	var files := _read_tar(tar)
	var entries := {}
	for f in files:
		var name: String = f["name"].trim_prefix("./")
		var slash := name.find("/")
		if slash <= 0:
			continue
		var guid := name.substr(0, slash)
		var leaf := name.substr(slash + 1)
		if not entries.has(guid):
			entries[guid] = {}
		if leaf == "pathname":
			var text: String = (f["data"] as PackedByteArray).get_string_from_utf8()
			entries[guid]["pathname"] = text.split("\n")[0].strip_edges()
		elif leaf == "asset":
			entries[guid]["asset"] = f["data"]
	return entries


## Minimal tar reader: regular files, GNU long names and pax path records.
static func _read_tar(data: PackedByteArray) -> Array[Dictionary]:
	var files: Array[Dictionary] = []
	var pos := 0
	var long_name := ""
	var pax_path := ""
	var total := data.size()
	while pos + 512 <= total:
		var header := data.slice(pos, pos + 512)
		if _is_zero(header):
			break
		var name := _cstring(header, 0, 100)
		var size := _octal(header, 124, 12)
		var kind := char(header[156]) if header[156] != 0 else "0"
		if _cstring(header, 257, 5) == "ustar":
			var prefix := _cstring(header, 345, 155)
			if prefix != "":
				name = prefix + "/" + name
		pos += 512
		var end := pos + size
		if end > total:
			break
		var content := data.slice(pos, end)
		pos += ((size + 511) / 512) * 512

		match kind:
			"L":
				var cut := content.size()
				while cut > 0 and content[cut - 1] == 0:
					cut -= 1
				long_name = content.slice(0, cut).get_string_from_utf8()
			"x":
				for record in content.get_string_from_utf8().split("\n", false):
					var eq := record.find("path=")
					if eq != -1:
						pax_path = record.substr(eq + 5)
			"g", "K":
				pass
			"0":
				if long_name != "":
					name = long_name
				elif pax_path != "":
					name = pax_path
				long_name = ""
				pax_path = ""
				files.append({"name": name, "data": content})
			_:
				long_name = ""
				pax_path = ""
	return files


static func _is_zero(bytes: PackedByteArray) -> bool:
	for b in bytes:
		if b != 0:
			return false
	return true


static func _cstring(bytes: PackedByteArray, start: int, length: int) -> String:
	var end := start
	while end < start + length and bytes[end] != 0:
		end += 1
	return bytes.slice(start, end).get_string_from_utf8()


static func _octal(bytes: PackedByteArray, start: int, length: int) -> int:
	var value := 0
	for i in range(start, start + length):
		var b := bytes[i]
		if b >= 48 and b <= 55:
			value = value * 8 + (b - 48)
		elif b == 0 or b == 32:
			if value > 0:
				break
	return value


# ---------------------------------------------------------------------------
# Paths and files
# ---------------------------------------------------------------------------

## Cleans a Unity path. Returns "" for anything that tries to climb out of the folder.
static func _safe_relative(path: String) -> String:
	var parts := PackedStringArray()
	for segment in path.replace("\\", "/").split("/"):
		if segment == "" or segment == ".":
			continue
		if segment == "..":
			return ""
		var clean := segment.validate_filename()
		if clean == "" or clean == "." or clean == "..":
			return ""
		parts.append(clean)
	return "/".join(parts)


static func _write_bytes(res_path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(res_path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(res_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true


static func _shader_name(source: String, fallback_path: String) -> String:
	var rx := RegEx.create_from_string('Shader\\s+"([^"]+)"')
	var m := rx.search(source)
	return m.get_string(1) if m != null else fallback_path.get_file().get_basename()


## Unity's built-in shaders all share the all-zero-prefixed GUIDs.
static func _builtin_shader_name(guid: String) -> String:
	if guid.begins_with("0000000000000000f"):
		return "Unity built-in (Standard family)"
	if guid.begins_with("0000000000000000e"):
		return "Unity built-in"
	return ""
