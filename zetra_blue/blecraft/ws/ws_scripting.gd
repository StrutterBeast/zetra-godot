extends VBoxContainer
## Scripting tab: write a Python script and run it inside your real Blender (through the Blender Bridge), on an
## empty scene or on one of the project's .blend files. Blender's text output appears below.
## Only scripts you write or open here are run. Scripts inside a .blend never run on their own (--disable-autoexec).

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const DIR := "res://blecraft_scripts"
const TEMPLATES := [
	["Hello: list objects", "import bpy\nprint('Blender', bpy.app.version_string)\nfor ob in bpy.data.objects:\n    print(ob.name, ob.type, tuple(round(v, 3) for v in ob.location))\n"],
	["Add a cube and save a .blend", "import bpy\nbpy.ops.mesh.primitive_cube_add(size=2, location=(0, 0, 1))\nbpy.context.active_object.name = 'ZetraCube'\nbpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)\nprint('saved', OUT_BLEND)\n"],
	["Export every mesh to .glb", "import bpy\nbpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB')\nprint('exported', OUT_GLB)\n"],
	["Scene statistics", "import bpy\nprint('objects', len(bpy.data.objects))\nprint('meshes', len(bpy.data.meshes))\nprint('materials', len(bpy.data.materials))\nprint('vertices', sum(len(m.vertices) for m in bpy.data.meshes))\n"],
]

var host
var _code: CodeEdit
var _blend: OptionButton
var _out: RichTextLabel
var _line: LineEdit
var _name: LineEdit
var _scripts: OptionButton
var _template: OptionButton


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(420, 0)
	var row := UI.flow(self)
	var names: Array = []
	for t in TEMPLATES:
		names.append(String(t[0]))
	_template = UI.opt(row, names)
	UI.btn(row, "Insert Template", _insert_template)
	UI.lbl(row, "Run on")
	_blend = UI.opt(row, ["(empty scene)"])
	UI.btn(row, "Refresh", _refresh_blends)
	UI.btn(row, "Run Script", _run)
	_code = CodeEdit.new()
	_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code.custom_minimum_size = Vector2(0, 180)
	_code.gutters_draw_line_numbers = true
	_code.indent_use_spaces = true
	_code.indent_size = 4
	_code.text = TEMPLATES[0][1]
	var hl := CodeHighlighter.new()
	hl.number_color = Color(0.7, 0.85, 0.55)
	hl.symbol_color = Color(0.85, 0.85, 0.85)
	hl.function_color = Color(0.5, 0.75, 1.0)
	for kw in ["import", "from", "def", "class", "for", "in", "if", "elif", "else", "while", "return", "try", "except", "with", "as", "print", "True", "False", "None", "and", "or", "not"]:
		hl.add_keyword_color(kw, Color(1.0, 0.55, 0.45))
	hl.add_color_region("#", "", Color(0.5, 0.6, 0.5), true)
	hl.add_color_region("'", "'", Color(0.9, 0.8, 0.5))
	hl.add_color_region("\"", "\"", Color(0.9, 0.8, 0.5))
	_code.syntax_highlighter = hl
	add_child(_code)
	var row2 := UI.flow(self)
	UI.lbl(row2, "One line")
	_line = UI.edit(row2, "", "bpy.data.objects.keys()")
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.btn(row2, "Evaluate", _eval_line)
	var row3 := UI.flow(self)
	_name = UI.edit(row3, "my_script")
	UI.btn(row3, "Save", _save)
	_scripts = UI.opt(row3, ["(saved scripts)"])
	UI.btn(row3, "Open", _open_saved)
	UI.lbl(self, "Info")
	_out = RichTextLabel.new()
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_out.custom_minimum_size = Vector2(0, 110)
	_out.scroll_following = true
	_out.selection_enabled = true
	add_child(_out)


func enter() -> void:
	_refresh_blends()
	_refresh_saved()
	host.ws_say("Scripting: write Python, press Run Script. It runs in your real Blender (File > Blender Bridge > Detect first).")


func _refresh_blends() -> void:
	_blend.clear()
	_blend.add_item("(empty scene)")
	for f in host.ws_blend_files():
		_blend.add_item(f)


func _refresh_saved() -> void:
	_scripts.clear()
	var d := DirAccess.open(DIR)
	var found: Array = []
	if d != null:
		for f in d.get_files():
			if f.ends_with(".py"):
				found.append(f)
	found.sort()
	if found.is_empty():
		_scripts.add_item("(no saved scripts)")
	for f in found:
		_scripts.add_item(String(f))


func _insert_template() -> void:
	_code.text = String(TEMPLATES[_template.selected][1])


func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var n := _name.text.strip_edges().to_snake_case()
	if n == "":
		n = "script"
	var f := FileAccess.open("%s/%s.py" % [DIR, n], FileAccess.WRITE)
	if f == null:
		host.ws_say("Could not save the script.")
		return
	f.store_string(_code.text)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_refresh_saved()
	host.ws_say("Saved %s/%s.py" % [DIR, n])


func _open_saved() -> void:
	var n := _scripts.get_item_text(_scripts.selected)
	if not n.ends_with(".py"):
		return
	_code.text = FileAccess.get_file_as_string("%s/%s" % [DIR, n])
	_name.text = n.get_basename()


func _eval_line() -> void:
	var expr := _line.text.strip_edges()
	if expr == "":
		return
	_run_code("import bpy\nprint(repr(" + expr + "))\n")


func _run() -> void:
	_run_code(_code.text)


func _run_code(code: String) -> void:
	if not host.ws_blender_ready():
		_out.text = "Blender is not set. Open File > Blender Bridge and press Detect first."
		return
	var tmp := OS.get_user_data_dir().path_join("blecraft_script.py")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		_out.text = "Could not write the temporary script."
		return
	f.store_string(code)
	f.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://blecraft_scripts/output"))
	var blend := ""
	if _blend.selected > 0:
		blend = _blend.get_item_text(_blend.selected)
	var cfg := {"mode": "script", "file": tmp,
			"out_blend": ProjectSettings.globalize_path("res://blecraft_scripts/output/result.blend"),
			"out_glb": ProjectSettings.globalize_path("res://blecraft_scripts/output/result.glb")}
	_out.text = "Running in Blender...\n"
	host.ws_run_blender(blend, cfg, "Run script", _done, _done)


func _done() -> void:
	var text := String(host.get("last_job_text"))
	var lines: Array = []
	for l in text.split("\n"):
		if not l.begins_with("ZETRA_JSON:"):
			lines.append(l)
	_out.text = "\n".join(PackedStringArray(lines)).strip_edges()
	EditorInterface.get_resource_filesystem().scan()
