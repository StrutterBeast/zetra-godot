@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## GraphCraft (Zetra Purple > Math): plot functions with sliders for a, b and c.
## y=f(x): one function of x per line. Parametric: x(t); y(t) per line. Polar: r(t) per line (t is the angle).
## Uses Godot's expression syntax: sin(x), cos(x), sqrt(x), pow(x, 2), abs(x), exp(x), log(x), PI, TAU.

const COLORS := [Color("5aa9ff"), Color("ff7a7a"), Color("6fe08a"), Color("ffc857"), Color("c58bff")]
const SciPlot := preload("res://addons/zetra_blue/sci/sci_plot.gd")

var _mode: OptionButton
var _funcs: TextEdit
var _a: SpinBox
var _b: SpinBox
var _c: SpinBox
var _t0: SpinBox
var _t1: SpinBox
var _plot: Control


func _get_id() -> String:
	return "graphcraft"


func _get_title() -> String:
	return "GraphCraft"


func _get_icon_name() -> String:
	return "Curve2D"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Mode")
	_mode = OptionButton.new()
	_mode.add_item("y = f(x)")
	_mode.add_item("parametric")
	_mode.add_item("polar")
	_mode.item_selected.connect(_on_mode)
	r1.add_child(_mode)
	_label(r1, "a")
	_a = _spin(r1, 1.0, -1000, 1000, 0.1)
	_label(r1, "b")
	_b = _spin(r1, 1.0, -1000, 1000, 0.1)
	_label(r1, "c")
	_c = _spin(r1, 0.0, -1000, 1000, 0.1)
	_label(r1, "t from")
	_t0 = _spin(r1, 0.0, -1000, 1000, 0.1)
	_label(r1, "to")
	_t1 = _spin(r1, TAU, -1000, 1000, 0.1)
	for s in [_a, _b, _c, _t0, _t1]:
		(s as SpinBox).value_changed.connect(_on_param)
	_funcs = TextEdit.new()
	_funcs.custom_minimum_size = Vector2(0, 80)
	_funcs.text = "a * sin(b * x + c)\nx * x / 10"
	_funcs.text_changed.connect(_replot)
	add_child(_funcs)
	_plot = SciPlot.new()
	_plot.view_changed.connect(_replot)
	add_child(_plot)
	var r2 := _hflow()
	_btn(r2, "Reset view", _reset_view)
	_btn(r2, "Save points as CSV", _save_csv)
	_make_status()
	_replot()


func _on_mode(_i: int) -> void:
	if _mode.selected == 0:
		_funcs.text = "a * sin(b * x + c)\nx * x / 10"
		_reset_view()
	elif _mode.selected == 1:
		_funcs.text = "a * cos(t); a * sin(t)\n2 * cos(t) ; sin(2 * t)"
		_reset_view()
	else:
		_funcs.text = "a * (1 + cos(t))\n2 * sin(3 * t)"
		_reset_view()
	_replot()


func _on_param(_v: float) -> void:
	_replot()


func _reset_view() -> void:
	_plot.x_min = -10.0
	_plot.x_max = 10.0
	_plot.y_min = -6.0
	_plot.y_max = 6.0
	_plot.queue_redraw()
	_replot()


func _parse(src: String) -> Expression:
	var ex := Expression.new()
	if ex.parse(src, PackedStringArray(["x", "t", "a", "b", "c"])) != OK:
		return null
	return ex


func _replot() -> void:
	if _plot == null:
		return
	var series: Array = []
	var errors := PackedStringArray()
	var n := 0
	var mode := _mode.selected
	for line in _funcs.text.split("\n"):
		if line.strip_edges() == "":
			continue
		var parts := line.split(";") if mode == 1 else PackedStringArray([line])
		var exprs: Array = []
		for p in parts:
			var ex := _parse(p)
			if ex == null:
				errors.append("Cannot read: %s" % p.strip_edges())
			exprs.append(ex)
		if exprs.has(null) or (mode == 1 and exprs.size() < 2):
			continue
		var pts := PackedVector2Array()
		var steps := 700
		for i in steps + 1:
			var f := float(i) / float(steps)
			if mode == 0:
				var x: float = _plot.x_min + f * (_plot.x_max - _plot.x_min)
				var y = (exprs[0] as Expression).execute([x, x, _a.value, _b.value, _c.value])
				pts.append(Vector2(x, float(y) if (y is float or y is int) else NAN))
			else:
				var t := _t0.value + f * (_t1.value - _t0.value)
				var vals := [t, t, _a.value, _b.value, _c.value]
				if mode == 1:
					var px = (exprs[0] as Expression).execute(vals)
					var py = (exprs[1] as Expression).execute(vals)
					pts.append(Vector2(float(px), float(py)) if (px is float or px is int) and (py is float or py is int) else Vector2(NAN, NAN))
				else:
					var r = (exprs[0] as Expression).execute(vals)
					pts.append(Vector2(float(r) * cos(t), float(r) * sin(t)) if (r is float or r is int) else Vector2(NAN, NAN))
		series.append({"pts": pts, "color": COLORS[n % COLORS.size()], "label": line.strip_edges().substr(0, 24), "style": "line"})
		n += 1
	_plot.series = series
	_plot.queue_redraw()
	_say("\n".join(errors) if not errors.is_empty() else "Drag to pan, mouse wheel to zoom.")


func _save_csv() -> void:
	if _plot.series.is_empty():
		_say("Nothing to save.")
		return
	var f := FileAccess.open("res://graphcraft_points.csv", FileAccess.WRITE)
	if f == null:
		_say("Could not write the file.")
		return
	f.store_line("series,x,y")
	var i := 0
	for s in _plot.series:
		for p in (s["pts"] as PackedVector2Array):
			if is_finite(p.x) and is_finite(p.y):
				f.store_line("%d,%f,%f" % [i, p.x, p.y])
		i += 1
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved res://graphcraft_points.csv.")
