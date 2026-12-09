@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## UnitCraft (Zetra Purple > Math): unit converter for common science and engineering units.

# Each unit: [name, factor to the base unit]. Temperature is handled separately.
const TABLE := {
	"Length (m)": [["m", 1.0], ["km", 1000.0], ["cm", 0.01], ["mm", 0.001], ["um", 1e-6], ["nm", 1e-9], ["in", 0.0254], ["ft", 0.3048], ["yd", 0.9144], ["mile", 1609.344], ["nautical mile", 1852.0], ["light year", 9.4607e15], ["AU", 1.495978707e11]],
	"Mass (kg)": [["kg", 1.0], ["g", 0.001], ["mg", 1e-6], ["tonne", 1000.0], ["lb", 0.45359237], ["oz", 0.028349523125], ["stone", 6.35029318]],
	"Time (s)": [["s", 1.0], ["ms", 0.001], ["min", 60.0], ["hour", 3600.0], ["day", 86400.0], ["week", 604800.0], ["year (365.25 d)", 31557600.0]],
	"Speed (m/s)": [["m/s", 1.0], ["km/h", 0.277777778], ["mph", 0.44704], ["knot", 0.514444444], ["ft/s", 0.3048], ["Mach (343 m/s)", 343.0], ["c", 299792458.0]],
	"Force (N)": [["N", 1.0], ["kN", 1000.0], ["lbf", 4.4482216152605], ["kgf", 9.80665], ["dyne", 1e-5]],
	"Pressure (Pa)": [["Pa", 1.0], ["kPa", 1000.0], ["MPa", 1e6], ["bar", 1e5], ["atm", 101325.0], ["psi", 6894.757293], ["mmHg", 133.322387], ["torr", 133.322368]],
	"Energy (J)": [["J", 1.0], ["kJ", 1000.0], ["cal", 4.184], ["kcal", 4184.0], ["Wh", 3600.0], ["kWh", 3.6e6], ["eV", 1.602176634e-19], ["BTU", 1055.05585], ["ft lbf", 1.3558179483]],
	"Power (W)": [["W", 1.0], ["kW", 1000.0], ["MW", 1e6], ["hp (mechanical)", 745.69987158], ["BTU/h", 0.29307107]],
	"Area (m2)": [["m2", 1.0], ["cm2", 1e-4], ["km2", 1e6], ["hectare", 1e4], ["in2", 6.4516e-4], ["ft2", 0.09290304], ["acre", 4046.8564224]],
	"Volume (m3)": [["m3", 1.0], ["L", 0.001], ["mL", 1e-6], ["gal (US)", 0.003785411784], ["qt (US)", 0.000946352946], ["fl oz (US)", 2.95735295625e-5], ["ft3", 0.028316846592]],
	"Temperature": [["C", 1.0], ["K", 1.0], ["F", 1.0]],
	"Data": [["bit", 1.0], ["byte", 8.0], ["KB", 8000.0], ["MB", 8e6], ["GB", 8e9], ["KiB", 8192.0], ["MiB", 8388608.0], ["GiB", 8589934592.0]],
}

var _cat: OptionButton
var _val: SpinBox
var _from: OptionButton
var _to: OptionButton
var _out: Label
var _all: TextEdit


func _get_id() -> String:
	return "unitcraft"


func _get_title() -> String:
	return "UnitCraft"


func _get_icon_name() -> String:
	return "Object"


func _register() -> void:
	var r1 := _hflow()
	_cat = OptionButton.new()
	for k in TABLE:
		_cat.add_item(String(k))
	_cat.item_selected.connect(_on_cat)
	r1.add_child(_cat)
	_val = _spin(r1, 1.0, -1e15, 1e15, 0.001)
	_val.allow_greater = true
	_val.allow_lesser = true
	_val.value_changed.connect(_on_val)
	_from = OptionButton.new()
	_from.item_selected.connect(_on_pick)
	r1.add_child(_from)
	_label(r1, "to")
	_to = OptionButton.new()
	_to.item_selected.connect(_on_pick)
	r1.add_child(_to)
	_out = Label.new()
	_out.add_theme_font_size_override("font_size", 22)
	add_child(_out)
	_all = TextEdit.new()
	_all.editable = false
	_all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_all)
	_make_status()
	_say("Conversion factors are standard definitions; light years and the year use rounded values.")
	_on_cat(0)


func _units() -> Array:
	return TABLE[TABLE.keys()[_cat.selected]]


func _on_cat(_i: int) -> void:
	_from.clear()
	_to.clear()
	for u in _units():
		_from.add_item(String(u[0]))
		_to.add_item(String(u[0]))
	_to.select(mini(1, _to.item_count - 1))
	_update()


func _on_val(_v: float) -> void:
	_update()


func _on_pick(_i: int) -> void:
	_update()


func _convert(v: float, from_i: int, to_i: int) -> float:
	var units := _units()
	if TABLE.keys()[_cat.selected] == "Temperature":
		var c := v
		var f := String(units[from_i][0])
		if f == "K":
			c = v - 273.15
		elif f == "F":
			c = (v - 32.0) * 5.0 / 9.0
		var t := String(units[to_i][0])
		if t == "K":
			return c + 273.15
		if t == "F":
			return c * 9.0 / 5.0 + 32.0
		return c
	return v * float(units[from_i][1]) / float(units[to_i][1])


func _update() -> void:
	if _from.item_count == 0:
		return
	var r := _convert(_val.value, _from.selected, _to.selected)
	_out.text = "%s %s = %s %s" % [String.num(_val.value, 8), _from.get_item_text(_from.selected), _sig(r), _to.get_item_text(_to.selected)]
	var lines := PackedStringArray()
	for i in _from.item_count:
		lines.append("%s %s" % [_sig(_convert(_val.value, _from.selected, i)), _from.get_item_text(i)])
	_all.text = "\n".join(lines)


func _sig(v: float) -> String:
	if v == 0.0:
		return "0"
	if absf(v) >= 1e7 or absf(v) < 1e-4:
		var e := int(floor(log(absf(v)) / log(10.0)))
		return "%se%s%02d" % [String.num(v / pow(10.0, e), 6), "-" if e < 0 else "+", absi(e)]
	return String.num(v, 8 - int(floor(log(absf(v)) / log(10.0))) if absf(v) >= 1.0 else 8)
