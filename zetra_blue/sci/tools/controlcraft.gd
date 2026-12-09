@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## ControlCraft (Zetra Purple > Engineering): tune a PID controller on a second-order plant and see the step response.
## Plant:  y'' + 2 zeta wn y' + wn^2 y = K wn^2 u.  Controller: u = Kp e + Ki (integral of e) + Kd (de/dt), derivative taken on the output.
## The numbers (overshoot, rise time, settling time) are measured from the simulation.

const SciPlot := preload("res://addons/zetra_blue/sci/sci_plot.gd")

var _kp: SpinBox
var _ki: SpinBox
var _kd: SpinBox
var _gain: SpinBox
var _wn: SpinBox
var _zeta: SpinBox
var _dur: SpinBox
var _limit: SpinBox
var _plot: Control


func _get_id() -> String:
	return "controlcraft"


func _get_title() -> String:
	return "ControlCraft"


func _get_icon_name() -> String:
	return "Curve2D"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Plant: gain K")
	_gain = _spin(r1, 1.0, 0.01, 1000, 0.1)
	_label(r1, "wn")
	_wn = _spin(r1, 2.0, 0.1, 100, 0.1)
	_label(r1, "zeta")
	_zeta = _spin(r1, 0.3, 0.0, 5, 0.05)
	var r2 := _hflow()
	_label(r2, "PID: Kp")
	_kp = _spin(r2, 2.0, 0, 1000, 0.1)
	_label(r2, "Ki")
	_ki = _spin(r2, 1.0, 0, 1000, 0.1)
	_label(r2, "Kd")
	_kd = _spin(r2, 0.2, 0, 1000, 0.05)
	_label(r2, "Output limit (0 = none)")
	_limit = _spin(r2, 0.0, 0, 1000, 0.5)
	_label(r2, "Seconds")
	_dur = _spin(r2, 12, 1, 200, 1)
	for s in [_gain, _wn, _zeta, _kp, _ki, _kd, _limit, _dur]:
		(s as SpinBox).value_changed.connect(_on_param)
	var r3 := _hflow()
	_btn(r3, "P only", _preset.bind(1.0, 0.0, 0.0))
	_btn(r3, "PI", _preset.bind(1.0, 0.8, 0.0))
	_btn(r3, "PID", _preset.bind(2.0, 1.0, 0.3))
	_plot = SciPlot.new()
	_plot.interactive = false
	add_child(_plot)
	_make_status()
	_run()


func _preset(p: float, i: float, d: float) -> void:
	_kp.value = p
	_ki.value = i
	_kd.value = d


func _on_param(_v: float) -> void:
	_run()


func _run() -> void:
	if _plot == null or _dur == null:
		return
	var dt := 0.001
	var steps := int(_dur.value / dt)
	var every := maxi(1, steps / 800)
	var y := 0.0
	var v := 0.0
	var integ := 0.0
	var wn := _wn.value
	var z := _zeta.value
	var pts_y := PackedVector2Array()
	var pts_u := PackedVector2Array()
	var peak := 0.0
	var t10 := -1.0
	var t90 := -1.0
	var last_out := -1.0
	var lim := _limit.value
	for s in steps + 1:
		var e := 1.0 - y
		var u := _kp.value * e + _ki.value * integ - _kd.value * v
		var sat := lim > 0.0 and absf(u) > lim
		if sat:
			u = clampf(u, -lim, lim)
		else:
			integ += e * dt
		var acc := wn * wn * (_gain.value * u - y) - 2.0 * z * wn * v
		v += acc * dt
		y += v * dt
		var t := s * dt
		if s % every == 0:
			pts_y.append(Vector2(t, y))
			pts_u.append(Vector2(t, u))
		if absf(y) > 1e6:
			_say("The loop is unstable: the output grows without limit. Lower Kp, Ki or Kd.")
			break
		peak = maxf(peak, y)
		if t10 < 0.0 and y >= 0.1:
			t10 = t
		if t90 < 0.0 and y >= 0.9:
			t90 = t
		if absf(y - 1.0) > 0.02:
			last_out = t
	_plot.series = [
		{"pts": PackedVector2Array([Vector2(0, 1), Vector2(_dur.value, 1)]), "color": Color(1, 1, 1, 0.5), "style": "line", "label": "setpoint", "width": 1.5},
		{"pts": pts_y, "color": Color("5aa9ff"), "style": "line", "label": "output"},
		{"pts": pts_u, "color": Color("ffc857"), "style": "line", "label": "controller output"}]
	_plot.title = "Step response"
	_plot.x_label = "time (s)"
	_plot.fit()
	if absf(y) < 1e6:
		var os := maxf(0.0, (peak - 1.0) * 100.0)
		var settle := "not settled in this time" if last_out >= _dur.value - 0.05 else "%.2f s" % (last_out + dt if last_out >= 0.0 else 0.0)
		_say("Overshoot %.1f%%   Rise time (10-90%%) %s   Settling time (2%%) %s   Final value %.3f" % [os, ("%.2f s" % (t90 - t10)) if t10 >= 0.0 and t90 >= 0.0 else "never", settle, y])
