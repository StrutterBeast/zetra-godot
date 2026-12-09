@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## GenCraft (Zetra Purple > Biology): Punnett squares for one or two genes.
## Write genotypes like Aa or AaBb. A capital letter is the dominant allele.

var _p1: LineEdit
var _p2: LineEdit
var _grid: GridContainer
var _ratio: Label


func _get_id() -> String:
	return "gencraft"


func _get_title() -> String:
	return "GenCraft"


func _get_icon_name() -> String:
	return "Groups"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Parent 1")
	_p1 = _edit(r1, "AaBb")
	_label(r1, "Parent 2")
	_p2 = _edit(r1, "AaBb")
	_btn(r1, "Make square", _make)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_grid = GridContainer.new()
	scroll.add_child(_grid)
	_ratio = Label.new()
	_ratio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_ratio)
	_make_status()
	_make()


## "AaBb" -> [["A","a"],["B","b"]] or null if it is not valid.
func _genes(g: String) -> Array:
	var t := g.strip_edges()
	if t.length() == 0 or t.length() % 2 != 0:
		return []
	var out: Array = []
	for i in range(0, t.length(), 2):
		var a := t[i]
		var b := t[i + 1]
		if a.to_lower() != b.to_lower() or not a.is_valid_identifier():
			return []
		out.append([a, b])
	return out


func _gametes(genes: Array) -> Array:
	var out: Array = [""]
	for pair in genes:
		var nxt: Array = []
		for g in out:
			nxt.append(String(g) + String(pair[0]))
			nxt.append(String(g) + String(pair[1]))
		out = nxt
	return out


func _combine(a: String, b: String) -> String:
	var out := ""
	for i in a.length():
		var x := a[i]
		var y := b[i]
		out += (x + y) if x <= y else (y + x)
	return out


func _phenotype(g: String) -> String:
	var out := ""
	for i in range(0, g.length(), 2):
		out += "dominant " if (g[i] == g[i].to_upper() or g[i + 1] == g[i + 1].to_upper()) else "recessive "
		out += g[i].to_upper() + "  "
	return out.strip_edges()


func _make() -> void:
	var a := _genes(_p1.text)
	var b := _genes(_p2.text)
	if a.is_empty() or b.is_empty() or a.size() != b.size() or a.size() > 2:
		_say("Use matching genotypes of one or two genes, like Aa and Aa, or AaBb and AaBb. Both parents need the same letters.")
		return
	for i in a.size():
		if String(a[i][0]).to_lower() != String(b[i][0]).to_lower():
			_say("Both parents must use the same letters for each gene.")
			return
	var ga := _gametes(a)
	var gb := _gametes(b)
	for c in _grid.get_children():
		c.queue_free()
	_grid.columns = gb.size() + 1
	_grid.add_child(Label.new())
	for g in gb:
		var l := Label.new()
		l.text = String(g)
		l.add_theme_color_override("font_color", Color("ffc857"))
		_grid.add_child(l)
	var geno := {}
	var pheno := {}
	for x in ga:
		var h := Label.new()
		h.text = String(x)
		h.add_theme_color_override("font_color", Color("ffc857"))
		_grid.add_child(h)
		for y in gb:
			var child := _combine(String(x), String(y))
			var cell := Label.new()
			cell.text = child
			cell.custom_minimum_size = Vector2(54, 28)
			_grid.add_child(cell)
			geno[child] = int(geno.get(child, 0)) + 1
			var ph := _phenotype(child)
			pheno[ph] = int(pheno.get(ph, 0)) + 1
	var total := ga.size() * gb.size()
	var lines := PackedStringArray()
	lines.append("Genotypes: " + ", ".join(_ratios(geno, total)))
	lines.append("Phenotypes: " + ", ".join(_ratios(pheno, total)))
	_ratio.text = "\n".join(lines)
	_say("%d offspring boxes." % total)


func _ratios(counts: Dictionary, total: int) -> PackedStringArray:
	var out := PackedStringArray()
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		out.append("%s %d/%d (%.1f%%)" % [k, counts[k], total, float(counts[k]) / total * 100.0])
	return out
