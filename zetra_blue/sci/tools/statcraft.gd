@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## StatCraft (Zetra Purple > Math): load or paste CSV data, get summary statistics, a histogram,
## and a scatter plot with a least-squares line (slope, intercept, r squared).

const SciPlot := preload("res://addons/zetra_blue/sci/sci_plot.gd")

var _path: LineEdit
var _data: TextEdit
var _col: OptionButton
var _col2: OptionButton
var _bins: SpinBox
var _out: Label
var _plot: Control
var _header: PackedStringArray = []
var _cols: Array = []          # per column: PackedFloat64Array (NaN where not a number)


func _get_id() -> String:
	return "statcraft"


func _get_title() -> String:
	return "StatCraft"


func _get_icon_name() -> String:
	return "Node"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "CSV file")
	_path = _edit(r1, "", "res://data.csv")
	_btn(r1, "Load file", _load_file)
	_btn(r1, "Use pasted text", _parse_text)
	_data = TextEdit.new()
	_data.custom_minimum_size = Vector2(0, 90)
	_data.text = "x,y\n1,2.1\n2,3.9\n3,6.2\n4,7.8\n5,10.1\n6,12.2"
	add_child(_data)
	var r2 := _hflow()
	_label(r2, "Column")
	_col = OptionButton.new()
	_col.item_selected.connect(_on_col)
	r2.add_child(_col)
	_btn(r2, "Histogram", _histogram)
	_label(r2, "bins")
	_bins = _spin(r2, 8, 2, 100)
	_label(r2, "vs column")
	_col2 = OptionButton.new()
	r2.add_child(_col2)
	_btn(r2, "Scatter + fit", _scatter)
	_out = Label.new()
	_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_out)
	_plot = SciPlot.new()
	_plot.interactive = false
	add_child(_plot)
	_make_status()
	_parse_text()


func _load_file() -> void:
	if not FileAccess.file_exists(_path.text):
		_say("That file does not exist.")
		return
	_data.text = FileAccess.get_file_as_string(_path.text)
	_parse_text()


func _parse_text() -> void:
	_header = PackedStringArray()
	_cols = []
	var lines := _data.text.strip_edges().split("\n")
	if lines.is_empty() or lines[0] == "":
		_say("No data.")
		return
	var first := lines[0].split(",")
	var has_header := false
	for c in first:
		if not c.strip_edges().is_valid_float():
			has_header = true
	var start := 1 if has_header else 0
	for i in first.size():
		_header.append(first[i].strip_edges() if has_header else "col%d" % (i + 1))
		_cols.append(PackedFloat64Array())
	for li in range(start, lines.size()):
		var cells := lines[li].split(",")
		for i in first.size():
			var v := NAN
			if i < cells.size() and cells[i].strip_edges().is_valid_float():
				v = cells[i].strip_edges().to_float()
			(_cols[i] as PackedFloat64Array).append(v)
	_col.clear()
	_col2.clear()
	for h in _header:
		_col.add_item(h)
		_col2.add_item(h)
	if _header.size() > 1:
		_col2.select(1)
	_on_col(0)
	_say("%d rows, %d columns." % [lines.size() - start, _header.size()])


func _values(i: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if i < 0 or i >= _cols.size():
		return out
	for v in (_cols[i] as PackedFloat64Array):
		if is_finite(v):
			out.append(v)
	return out


func _on_col(_i: int) -> void:
	var v := _values(_col.selected)
	if v.is_empty():
		_out.text = "No numbers in this column."
		return
	var s := v.duplicate()
	s.sort()
	var n := s.size()
	var mean := 0.0
	for x in s:
		mean += x
	mean /= n
	var ss := 0.0
	for x in s:
		ss += (x - mean) * (x - mean)
	var sd := sqrt(ss / maxf(1.0, n - 1.0))
	_out.text = "n=%d  mean=%s  median=%s  std dev=%s  min=%s  Q1=%s  Q3=%s  max=%s" % [n, _f(mean), _f(_quant(s, 0.5)), _f(sd), _f(s[0]), _f(_quant(s, 0.25)), _f(_quant(s, 0.75)), _f(s[n - 1])]


func _quant(sorted: PackedFloat64Array, q: float) -> float:
	var pos := q * (sorted.size() - 1)
	var lo := int(floor(pos))
	var hi := mini(lo + 1, sorted.size() - 1)
	return lerpf(sorted[lo], sorted[hi], pos - lo)


func _f(v: float) -> String:
	return String.num(v, 4)


func _histogram() -> void:
	var v := _values(_col.selected)
	if v.is_empty():
		_say("Pick a column with numbers.")
		return
	var lo := v[0]
	var hi := v[0]
	for x in v:
		lo = minf(lo, x)
		hi = maxf(hi, x)
	var nb := int(_bins.value)
	var width := maxf((hi - lo) / nb, 1e-9)
	var counts := PackedFloat64Array()
	counts.resize(nb)
	for x in v:
		counts[mini(nb - 1, int((x - lo) / width))] += 1.0
	var pts := PackedVector2Array()
	for i in nb:
		pts.append(Vector2(lo + (i + 0.5) * width, counts[i]))
	_plot.bar_width = width
	_plot.series = [{"pts": pts, "color": Color("5aa9ff"), "style": "bars", "label": _header[_col.selected]}]
	_plot.title = "Histogram"
	_plot.fit()


func _scatter() -> void:
	var xi := _col.selected
	var yi := _col2.selected
	var xs: PackedFloat64Array = _cols[xi]
	var ys: PackedFloat64Array = _cols[yi]
	var pts := PackedVector2Array()
	var n := 0
	var sx := 0.0
	var sy := 0.0
	for i in mini(xs.size(), ys.size()):
		if is_finite(xs[i]) and is_finite(ys[i]):
			pts.append(Vector2(xs[i], ys[i]))
			sx += xs[i]
			sy += ys[i]
			n += 1
	if n < 2:
		_say("Need at least two rows with numbers in both columns.")
		return
	var mx := sx / n
	var my := sy / n
	var sxx := 0.0
	var sxy := 0.0
	var syy := 0.0
	for p in pts:
		sxx += (p.x - mx) * (p.x - mx)
		sxy += (p.x - mx) * (p.y - my)
		syy += (p.y - my) * (p.y - my)
	if sxx < 1e-12:
		_say("All x values are the same, so no line can be fitted.")
		return
	var slope := sxy / sxx
	var icpt := my - slope * mx
	var r2 := (sxy * sxy) / (sxx * syy) if syy > 1e-12 else 1.0
	var x0 := pts[0].x
	var x1 := pts[0].x
	for p in pts:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	_plot.series = [{"pts": pts, "color": Color("5aa9ff"), "style": "points", "label": "data"},
			{"pts": PackedVector2Array([Vector2(x0, icpt + slope * x0), Vector2(x1, icpt + slope * x1)]), "color": Color("ff7a7a"), "style": "line", "label": "y = %sx + %s" % [_f(slope), _f(icpt)]}]
	_plot.title = "Scatter and least-squares line"
	_plot.fit()
	_say("slope = %s, intercept = %s, r squared = %s (n = %d)" % [_f(slope), _f(icpt), _f(r2), n])
