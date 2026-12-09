@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## CellCraft (Zetra Purple > Biology): population and epidemic models with a live plot.
## Logistic growth, Lotka-Volterra (predator and prey) and SIR (epidemic). Integrated with RK4.

const SciPlot := preload("res://addons/zetra_blue/sci/sci_plot.gd")

var _model: OptionButton
var _box: GridContainer
var _params: Array = []        # SpinBox
var _duration: SpinBox
var _plot: Control
var _names: PackedStringArray = []


func _get_id() -> String:
	return "cellcraft"


func _get_title() -> String:
	return "CellCraft"


func _get_icon_name() -> String:
	return "Skeleton2D"


func _register() -> void:
	var r1 := _hflow()
	_model = OptionButton.new()
	_model.add_item("Logistic growth")
	_model.add_item("Predator and prey (Lotka-Volterra)")
	_model.add_item("Epidemic (SIR)")
	_model.item_selected.connect(_on_model)
	r1.add_child(_model)
	_label(r1, "Duration")
	_duration = _spin(r1, 50, 1, 5000, 1)
	_duration.value_changed.connect(_on_param)
	_box = GridContainer.new()
	_box.columns = 8
	add_child(_box)
	_plot = SciPlot.new()
	_plot.interactive = false
	add_child(_plot)
	_make_status()
	_on_model(0)


func _setup(names: PackedStringArray, values: Array) -> void:
	_names = names
	for c in _box.get_children():
		c.queue_free()
	_params = []
	for i in names.size():
		var l := Label.new()
		l.text = names[i]
		_box.add_child(l)
		var sb := SpinBox.new()
		sb.min_value = 0.0
		sb.max_value = 1000000.0
		sb.step = 0.001
		sb.value = float(values[i])
		sb.value_changed.connect(_on_param)
		_box.add_child(sb)
		_params.append(sb)


func _on_model(_i: int) -> void:
	if _model.selected == 0:
		_setup(PackedStringArray(["growth rate r", "capacity K", "start N0"]), [0.3, 1000.0, 10.0])
		_duration.value = 50
	elif _model.selected == 1:
		_setup(PackedStringArray(["prey growth", "predation", "predator gain", "predator death", "prey start", "predator start"]), [1.0, 0.1, 0.075, 1.5, 10.0, 5.0])
		_duration.value = 40
	else:
		_setup(PackedStringArray(["infection rate", "recovery rate", "population", "infected start"]), [0.3, 0.1, 1000.0, 1.0])
		_duration.value = 120
	_run()


func _on_param(_v: float) -> void:
	_run()


func _p(i: int) -> float:
	return (_params[i] as SpinBox).value


func _deriv(model: int, y: PackedFloat64Array) -> PackedFloat64Array:
	var d := PackedFloat64Array()
	d.resize(y.size())
	if model == 0:
		d[0] = _p(0) * y[0] * (1.0 - y[0] / maxf(_p(1), 1e-9))
	elif model == 1:
		d[0] = _p(0) * y[0] - _p(1) * y[0] * y[1]
		d[1] = _p(2) * y[0] * y[1] - _p(3) * y[1]
	else:
		var n := maxf(_p(2), 1e-9)
		d[0] = -_p(0) * y[0] * y[1] / n
		d[1] = _p(0) * y[0] * y[1] / n - _p(1) * y[1]
		d[2] = _p(1) * y[1]
	return d


func _axpy(y: PackedFloat64Array, k: PackedFloat64Array, h: float) -> PackedFloat64Array:
	var out := y.duplicate()
	for i in y.size():
		out[i] = y[i] + k[i] * h
	return out


func _run() -> void:
	if _plot == null or _params.is_empty():
		return
	var model := _model.selected
	var y := PackedFloat64Array()
	if model == 0:
		y = PackedFloat64Array([_p(2)])
	elif model == 1:
		y = PackedFloat64Array([_p(4), _p(5)])
	else:
		y = PackedFloat64Array([_p(2) - _p(3), _p(3), 0.0])
	var total := _duration.value
	var h := 0.02
	var steps := int(total / h)
	var every := maxi(1, steps / 600)
	var lines: Array = []
	for i in y.size():
		lines.append([])
	for s in steps + 1:
		if s % every == 0:
			for i in y.size():
				(lines[i] as Array).append(Vector2(s * h, y[i]))
		var k1 := _deriv(model, y)
		var k2 := _deriv(model, _axpy(y, k1, h * 0.5))
		var k3 := _deriv(model, _axpy(y, k2, h * 0.5))
		var k4 := _deriv(model, _axpy(y, k3, h))
		for i in y.size():
			y[i] += h / 6.0 * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i])
	var labels: Array = [["population"], ["prey", "predators"], ["susceptible", "infected", "recovered"]]
	var colors := [Color("5aa9ff"), Color("ff7a7a"), Color("6fe08a")]
	var series: Array = []
	for i in lines.size():
		series.append({"pts": PackedVector2Array(lines[i]), "color": colors[i], "style": "line", "label": labels[model][i]})
	_plot.series = series
	_plot.title = _model.get_item_text(model)
	_plot.x_label = "time"
	_plot.fit()
	if model == 2:
		var peak := 0.0
		for p in (lines[1] as Array):
			peak = maxf(peak, p.y)
		_say("Peak infected: %.0f. Basic reproduction number R0 = %.2f." % [peak, _p(0) / maxf(_p(1), 1e-9)])
	else:
		_say("Change a number and the plot updates.")
