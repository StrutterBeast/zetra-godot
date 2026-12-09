@tool
extends RefCounted
## PaintCraft export (original code): packs the composited channels into texture files.
## A texture recipe is four tokens for R, G, B, A:
##   br bg bb = base colour   ro = roughness   me = metallic   he = height   ao = occlusion (white)
##   er eg eb = emission      nx ny nz = normal map   1 / 0 = constants   "1-xx" = inverted xx

const PRESETS: Array = [
	{"id": "godot", "label": "Godot (albedo, roughness, metallic, normal, emission)", "tres": true, "files": [
		{"suffix": "albedo", "ch": ["br", "bg", "bb", "1"]},
		{"suffix": "roughness", "ch": ["ro", "ro", "ro", "1"]},
		{"suffix": "metallic", "ch": ["me", "me", "me", "1"]},
		{"suffix": "normal", "ch": ["nx", "ny", "nz", "1"]},
		{"suffix": "emission", "ch": ["er", "eg", "eb", "1"]},
	]},
	{"id": "generic", "label": "Generic (base, normal, roughness, metallic, height, emission)", "tres": false, "files": [
		{"suffix": "base", "ch": ["br", "bg", "bb", "1"]},
		{"suffix": "normal", "ch": ["nx", "ny", "nz", "1"]},
		{"suffix": "roughness", "ch": ["ro", "ro", "ro", "1"]},
		{"suffix": "metallic", "ch": ["me", "me", "me", "1"]},
		{"suffix": "height", "ch": ["he", "he", "he", "1"]},
		{"suffix": "emission", "ch": ["er", "eg", "eb", "1"]},
	]},
	{"id": "orm", "label": "glTF ORM (base, normal, occlusion-roughness-metallic, emission)", "tres": false, "files": [
		{"suffix": "base", "ch": ["br", "bg", "bb", "1"]},
		{"suffix": "normal", "ch": ["nx", "ny", "nz", "1"]},
		{"suffix": "orm", "ch": ["ao", "ro", "me", "1"]},
		{"suffix": "emission", "ch": ["er", "eg", "eb", "1"]},
	]},
	{"id": "unity", "label": "Unity (base, normal, metallic + smoothness in alpha, height)", "tres": false, "files": [
		{"suffix": "base", "ch": ["br", "bg", "bb", "1"]},
		{"suffix": "normal", "ch": ["nx", "ny", "nz", "1"]},
		{"suffix": "metal_smooth", "ch": ["me", "me", "me", "1-ro"]},
		{"suffix": "height", "ch": ["he", "he", "he", "1"]},
	]},
	{"id": "unreal", "label": "Unreal (base, DirectX normal, ORM)", "tres": false, "files": [
		{"suffix": "base", "ch": ["br", "bg", "bb", "1"]},
		{"suffix": "normal", "ch": ["nx", "1-ny", "nz", "1"]},
		{"suffix": "orm", "ch": ["ao", "ro", "me", "1"]},
	]},
]

## token -> [source image slot, byte offset]; slots 0..4 are the channels, 5 is the normal map.
const SOURCES := {
	"br": [0, 0], "bg": [0, 1], "bb": [0, 2],
	"ro": [1, 0], "me": [2, 0], "he": [3, 0],
	"er": [4, 0], "eg": [4, 1], "eb": [4, 2],
	"nx": [5, 0], "ny": [5, 1], "nz": [5, 2],
}


static func preset(id: String) -> Dictionary:
	for p in PRESETS:
		if String(p["id"]) == id:
			return p
	return PRESETS[0]


## Builds one texture from a recipe. finals = composited images (RGBA8), index 0..5. Null on missing input.
static func pack(finals: Array, recipe: Array) -> Image:
	var first: Image = null
	for img in finals:
		if img != null:
			first = img
			break
	if first == null:
		return null
	var w: int = first.get_width()
	var h: int = first.get_height()
	var n: int = w * h
	var cache: Dictionary = {}
	var planes: Array = []
	for token in recipe:
		var plane: PackedByteArray = _plane(cache, finals, String(token), n)
		if plane.size() != n:
			return null
		planes.append(plane)
	var out := PackedByteArray()
	out.resize(n * 4)
	for k in 4:
		var p: PackedByteArray = planes[k]
		for i in n:
			out[i * 4 + k] = p[i]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


static func _plane(cache: Dictionary, finals: Array, token: String, n: int) -> PackedByteArray:
	if cache.has(token):
		return cache[token]
	var out := PackedByteArray()
	out.resize(n)
	if token == "1" or token == "ao":
		out.fill(255)
	elif token == "0":
		out.fill(0)
	elif token.begins_with("1-"):
		var src: PackedByteArray = _plane(cache, finals, token.substr(2), n)
		if src.size() == n:
			for i in n:
				out[i] = 255 - src[i]
	elif SOURCES.has(token):
		var m: Array = SOURCES[token]
		var img: Image = finals[int(m[0])]
		if img == null:
			return PackedByteArray()
		var d: PackedByteArray = img.get_data()
		var comp: int = int(m[1])
		if d.size() < n * 4:
			return PackedByteArray()
		for i in n:
			out[i] = d[i * 4 + comp]
	else:
		return PackedByteArray()
	cache[token] = out
	return out


## Writes every texture of the preset. Returns the files written: [{suffix, path}], empty on failure.
static func export_preset(finals: Array, preset_id: String, folder: String, base_name: String) -> Array:
	var p: Dictionary = preset(preset_id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var written: Array = []
	for f in p["files"]:
		var img: Image = pack(finals, f["ch"])
		if img == null:
			return []
		var path: String = "%s/%s_%s.png" % [folder.trim_suffix("/"), base_name, String(f["suffix"])]
		if img.save_png(path) != OK:
			return []
		written.append({"suffix": String(f["suffix"]), "path": path})
	return written


## Text of a StandardMaterial3D .tres that uses the files written by the "godot" preset.
static func godot_material_text(written: Array) -> String:
	var ids: Dictionary = {}
	var ext: String = ""
	var n: int = 0
	for w in written:
		n += 1
		ids[String(w["suffix"])] = "%d_%s" % [n, String(w["suffix"])]
		ext += '[ext_resource type="Texture2D" path="%s" id="%s"]\n' % [String(w["path"]), ids[String(w["suffix"])]]
	var body: String = "[resource]\n"
	if ids.has("albedo"):
		body += 'albedo_texture = ExtResource("%s")\n' % ids["albedo"]
	if ids.has("metallic"):
		body += 'metallic = 1.0\nmetallic_texture = ExtResource("%s")\n' % ids["metallic"]
	if ids.has("roughness"):
		body += 'roughness = 1.0\nroughness_texture = ExtResource("%s")\n' % ids["roughness"]
	if ids.has("normal"):
		body += 'normal_enabled = true\nnormal_texture = ExtResource("%s")\n' % ids["normal"]
	if ids.has("emission"):
		body += 'emission_enabled = true\nemission_texture = ExtResource("%s")\n' % ids["emission"]
	return '[gd_resource type="StandardMaterial3D" load_steps=%d format=3]\n\n%s\n%s' % [n + 1, ext, body]
