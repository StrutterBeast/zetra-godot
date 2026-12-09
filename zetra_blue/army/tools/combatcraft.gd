@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## CombatCraft (Zetra Army > Balance): tune the abstract combat rules of your game and test the balance by
## simulating many battles between two groups of roster units. Game numbers only, not real-world data.

const TPL := "res://addons/zetra_blue/army/runtime/combat.gd.tpl"
const OUT_DIR := "res://armycraft/combat"
const DATA := "res://armycraft/combat/combat.json"
const ROSTER := "res://armycraft/roster/units.json"
const DEFAULT_MATRIX := "infantry armor 0.5\narmor infantry 1.2\nartillery infantry 1.3\nartillery armor 0.8\nair armor 1.4\nair infantry 1.1\ninfantry air 0.4"

var _matrix: TextEdit
var _armor_factor: SpinBox
var _min_damage: SpinBox
var _suppress: SpinBox
var _morale_dmg: SpinBox
var _rout: SpinBox
var _unit_a: OptionButton
var _unit_b: OptionButton
var _count_a: SpinBox
var _count_b: SpinBox
var _distance: SpinBox
var _cover_a: SpinBox
var _cover_b: SpinBox
var _runs: SpinBox
var _units: Dictionary = {}
var _order: Array = []


func _get_id() -> String:
	return "combatcraft"


func _get_title() -> String:
	return "CombatCraft"


func _get_icon_name() -> String:
	return "Skeleton2D"


func _register() -> void:
	_label(self, "Class vs class damage multipliers, one per line: attacker defender multiplier")
	_matrix = TextEdit.new()
	_matrix.custom_minimum_size = Vector2(0, 110)
	_matrix.text = DEFAULT_MATRIX
	add_child(_matrix)
	var r1 := _hflow()
	_label(r1, "Armor factor")
	_armor_factor = _spin(r1, 1.0, 0, 5, 0.05)
	_label(r1, "Min damage")
	_min_damage = _spin(r1, 1.0, 0, 100, 0.5)
	_label(r1, "Suppression per hit")
	_suppress = _spin(r1, 4.0, 0, 100, 0.5)
	_label(r1, "Morale loss per damage")
	_morale_dmg = _spin(r1, 0.5, 0, 10, 0.05)
	_label(r1, "Rout at morale")
	_rout = _spin(r1, 0.0, 0, 100, 1)
	_btn(r1, "Save rules", _save_rules)
	_btn(r1, "Install runtime", _install)
	_label(self, "Balance test: group A against group B (units come from RosterCraft)")
	var r2 := _hflow()
	_btn(r2, "Reload roster", _reload_roster)
	_unit_a = OptionButton.new()
	r2.add_child(_unit_a)
	_count_a = _spin(r2, 5, 1, 200)
	_label(r2, "vs")
	_unit_b = OptionButton.new()
	r2.add_child(_unit_b)
	_count_b = _spin(r2, 5, 1, 200)
	var r3 := _hflow()
	_label(r3, "Distance")
	_distance = _spin(r3, 80, 0, 5000, 5)
	_label(r3, "Cover A")
	_cover_a = _spin(r3, 0, 0, 0.9, 0.05)
	_label(r3, "Cover B")
	_cover_b = _spin(r3, 0, 0, 0.9, 0.05)
	_label(r3, "Battles")
	_runs = _spin(r3, 200, 1, 5000, 10)
	_btn(r3, "Simulate", _simulate)
	_make_status()
	_load_rules()
	_reload_roster()


func _rules() -> Dictionary:
	return {"matrix": _matrix.text, "armor_factor": _armor_factor.value, "min_damage": _min_damage.value,
			"suppression": _suppress.value, "morale_per_damage": _morale_dmg.value, "rout_morale": _rout.value}


func _load_rules() -> void:
	if not FileAccess.file_exists(DATA):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	_matrix.text = String(d.get("matrix", DEFAULT_MATRIX))
	_armor_factor.value = float(d.get("armor_factor", 1.0))
	_min_damage.value = float(d.get("min_damage", 1.0))
	_suppress.value = float(d.get("suppression", 4.0))
	_morale_dmg.value = float(d.get("morale_per_damage", 0.5))
	_rout.value = float(d.get("rout_morale", 0.0))


func _save_rules() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var f := FileAccess.open(DATA, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % DATA)
		return
	f.store_string(JSON.stringify(_rules(), "\t"))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved the rules to %s." % DATA)


func _install() -> void:
	_save_rules()
	var src := FileAccess.open(TPL, FileAccess.READ)
	if src == null:
		_say("Missing the runtime template. Reinstall the addon.")
		return
	var text := src.get_as_text()
	src.close()
	var dst := FileAccess.open("%s/combat.gd" % OUT_DIR, FileAccess.WRITE)
	if dst == null:
		_say("Could not write into %s" % OUT_DIR)
		return
	dst.store_string(text)
	dst.close()
	ProjectSettings.set_setting("autoload/Combat", "*%s/combat.gd" % OUT_DIR)
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Installed Combat into %s. Use Combat.attack(attacker, defender, distance, cover). If the autoload is missing, restart Godot once." % OUT_DIR)


func _reload_roster() -> void:
	_units = {}
	_order = []
	if FileAccess.file_exists(ROSTER):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(ROSTER))
		if parsed is Dictionary:
			_units = (parsed as Dictionary).get("records", {})
			_order = (parsed as Dictionary).get("order", _units.keys())
	_unit_a.clear()
	_unit_b.clear()
	for id in _order:
		var label := "%s (%s)" % [String((_units[id] as Dictionary).get("name", id)), id]
		_unit_a.add_item(label)
		_unit_b.add_item(label)
	if _order.size() > 1:
		_unit_b.select(1)
	_say("%d unit(s) from RosterCraft." % _order.size() if not _order.is_empty() else "No units yet. Build some in RosterCraft first.")


func _simulate() -> void:
	if _order.is_empty():
		_say("No units yet. Build some in RosterCraft first.")
		return
	var scr := GDScript.new()
	scr.source_code = FileAccess.get_file_as_string(TPL)
	if scr.reload() != OK:
		_say("Could not load the combat runtime template.")
		return
	var sim: Object = scr.new()
	sim.call("configure", _rules(), _units)
	var a_id := String(_order[_unit_a.selected])
	var b_id := String(_order[_unit_b.selected])
	var runs := int(_runs.value)
	var wins_a := 0
	var wins_b := 0
	var draws := 0
	var left_a := 0.0
	var left_b := 0.0
	var rounds_total := 0
	for n in runs:
		var team_a: Array = []
		var team_b: Array = []
		for i in int(_count_a.value):
			team_a.append(_state(a_id))
		for i in int(_count_b.value):
			team_b.append(_state(b_id))
		var rounds := 0
		while rounds < 300 and _alive(sim, team_a) > 0 and _alive(sim, team_b) > 0:
			_volley(sim, team_a, team_b, _cover_b.value)
			_volley(sim, team_b, team_a, _cover_a.value)
			rounds += 1
		var la := _alive(sim, team_a)
		var lb := _alive(sim, team_b)
		rounds_total += rounds
		left_a += la
		left_b += lb
		if la > 0 and lb == 0:
			wins_a += 1
		elif lb > 0 and la == 0:
			wins_b += 1
		else:
			draws += 1
	if sim is Node:
		(sim as Node).free()
	_say("%d battles, %s x%d vs %s x%d at distance %d\nA wins %.0f%%   B wins %.0f%%   draws/stalemates %.0f%%\nAverage survivors: A %.1f, B %.1f   Average rounds: %.1f" % [
			runs, a_id, int(_count_a.value), b_id, int(_count_b.value), int(_distance.value),
			100.0 * wins_a / runs, 100.0 * wins_b / runs, 100.0 * draws / runs, left_a / runs, left_b / runs, float(rounds_total) / runs])


func _state(id: String) -> Dictionary:
	var u: Dictionary = _units.get(id, {})
	return {"id": id, "hp": float(u.get("hp", 10)), "morale": float(u.get("morale", 100)), "ammo": float(u.get("ammo", 100))}


func _alive(sim: Object, team: Array) -> int:
	var n := 0
	for s in team:
		if not bool(sim.call("is_out", s)):
			n += 1
	return n


func _volley(sim: Object, from_team: Array, to_team: Array, cover: float) -> void:
	var targets: Array = []
	for s in to_team:
		if not bool(sim.call("is_out", s)):
			targets.append(s)
	if targets.is_empty():
		return
	for s in from_team:
		if bool(sim.call("is_out", s)):
			continue
		var t: Dictionary = targets[randi() % targets.size()]
		sim.call("attack", s, t, _distance.value, cover)
