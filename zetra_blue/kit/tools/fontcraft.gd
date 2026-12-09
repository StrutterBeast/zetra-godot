@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## FontCraft (Zetra Green > Assets): bitmap fonts from a picture grid, and font sets with fallbacks.


func _spec() -> Dictionary:
	return {
		"id": "fontcraft", "title": "FontCraft", "icon": "Font",
		"dir": "res://fontcraft", "file": "fonts.json", "noun": "font", "label_key": "",
		"fields": [
			["kind", "Kind", "opt:bitmap,fontset", "bitmap", "bitmap: a picture with a grid of letters. fontset: a font with fallback fonts."],
			["texture", "Picture (bitmap)", "path", "", "A PNG with the letters in a grid, left to right, top to bottom."],
			["cell_w", "Cell width", "int", 8],
			["cell_h", "Cell height", "int", 8],
			["columns", "Columns", "int", 16],
			["chars", "Letters in order", "text", " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~", "The characters of the grid, first cell first."],
			["advance", "Advance (bitmap)", "int", 8, "How far the cursor moves after each letter."],
			["base_font", "Base font (fontset)", "path", ""],
			["fallbacks", "Fallback fonts (fontset)", "text", "", "One font file per line, used for letters the base font lacks."],
		],
		"buttons": [["Create font", "_create"]],
		"usage": "Press Create font. A bitmap font writes a .fnt next to your picture; a font set writes res://fontcraft/<id>.tres.",
	}


func _create() -> void:
	_write_back()
	if not _records.has(_cur) or not _save_file():
		return
	var r := _current()
	if String(r.get("kind", "bitmap")) == "bitmap":
		_create_bitmap(r)
	else:
		_create_set(r)
	EditorInterface.get_resource_filesystem().scan()


func _create_bitmap(r: Dictionary) -> void:
	var tex := String(r.get("texture", ""))
	if tex == "" or not FileAccess.file_exists(tex):
		_say("Pick a picture first.")
		return
	var cw := maxi(1, int(r.get("cell_w", 8)))
	var chh := maxi(1, int(r.get("cell_h", 8)))
	var cols := maxi(1, int(r.get("columns", 16)))
	var letters := String(r.get("chars", ""))
	var img := Image.load_from_file(ProjectSettings.globalize_path(tex))
	if img == null:
		_say("Could not read the picture.")
		return
	var text := "info face=\"%s\" size=%d bold=0 italic=0 charset=\"\" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0\n" % [_cur, chh]
	text += "common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0\n" % [chh, chh, img.get_width(), img.get_height()]
	text += "page id=0 file=\"%s\"\n" % tex.get_file()
	text += "chars count=%d\n" % letters.length()
	for i in letters.length():
		text += "char id=%d x=%d y=%d width=%d height=%d xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15\n" % [letters.unicode_at(i), (i % cols) * cw, (i / cols) * chh, cw, chh, int(r.get("advance", cw))]
	var out := "%s/%s.fnt" % [tex.get_base_dir(), _cur]
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % out)
		return
	f.store_string(text)
	f.close()
	_say("Created %s. Godot imports it as a font you can use in themes and labels." % out)


func _create_set(r: Dictionary) -> void:
	var base := String(r.get("base_font", ""))
	if base == "" or not ResourceLoader.exists(base):
		_say("Pick a base font first.")
		return
	var fv := FontVariation.new()
	fv.base_font = load(base) as Font
	var fb: Array[Font] = []
	for line in String(r.get("fallbacks", "")).split("\n"):
		var p := line.strip_edges()
		if p != "" and ResourceLoader.exists(p):
			fb.append(load(p) as Font)
	fv.fallbacks = fb
	var out := "res://fontcraft/%s.tres" % _cur
	var err := ResourceSaver.save(fv, out)
	_say("Created %s." % out if err == OK else "Could not save the font (error %d)." % err)
