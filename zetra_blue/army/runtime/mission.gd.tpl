extends Node
## Mission (written by MissionCraft, autoload "Mission"): objectives, reinforcement waves and win/lose rules.
##     Mission.start("hold_the_bridge")
##     Mission.report("destroy", "bridge_guard", 1)       # tell it what happened; matching objectives advance
## Signals: briefing(text), objective_added(id, text), objective_done(id), spawn_requested(unit, count, faction, marker),
##          signal_emitted(name), mission_won(id), mission_lost(id, reason).
## It never spawns anything itself: connect to spawn_requested and place your own units.

signal briefing(text: String)
signal objective_added(id: String, text: String)
signal objective_done(id: String)
signal spawn_requested(unit: String, count: int, faction: String, marker: String)
signal signal_emitted(signal_name: String)
signal mission_won(id: String)
signal mission_lost(id: String, reason: String)

const DATA_PATH := "res://armycraft/missions/missions.json"

var missions: Dictionary = {}
var current := ""
var running := false
var elapsed := 0.0
var objectives: Dictionary = {}

var _waves: Array = []
var _win_rules: Array = []
var _lose_rules: Array = []


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			missions = (parsed as Dictionary).get("timelines", {})


func start(id: String) -> void:
	if not missions.has(id):
		push_warning("Mission: no mission called '%s'" % id)
		return
	current = id
	running = true
	elapsed = 0.0
	objectives = {}
	_waves = []
	_win_rules = []
	_lose_rules = []
	for e in ((missions[id] as Dictionary).get("events", []) as Array):
		var t := String((e as Dictionary).get("type", ""))
		if t == "briefing":
			briefing.emit(String(e.get("text", "")))
		elif t == "objective":
			var oid := String(e.get("id", ""))
			objectives[oid] = {"kind": String(e.get("kind", "destroy")), "target": String(e.get("target", "")), "need": maxi(1, int(String(e.get("amount", "1")))),
					"have": 0, "optional": String(e.get("optional", "no")) == "yes", "text": String(e.get("text", oid)), "done": false}
			objective_added.emit(oid, String(e.get("text", oid)))
		elif t == "wave":
			_waves.append({"time": float(String(e.get("time", "0"))), "unit": String(e.get("unit", "")), "count": int(String(e.get("count", "1"))),
					"faction": String(e.get("faction", "")), "marker": String(e.get("marker", "")), "sent": false})
		elif t == "win":
			_win_rules.append(String(e.get("condition", "all_objectives")))
		elif t == "lose":
			_lose_rules.append({"kind": String(e.get("kind", "time_limit")), "value": float(String(e.get("value", "0")))})


func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	for w in _waves:
		if not bool(w["sent"]) and elapsed >= float(w["time"]):
			w["sent"] = true
			spawn_requested.emit(String(w["unit"]), int(w["count"]), String(w["faction"]), String(w["marker"]))
	for r in _lose_rules:
		if String(r["kind"]) == "time_limit" and float(r["value"]) > 0.0 and elapsed >= float(r["value"]):
			_end(false, "time ran out")
			return


## Tell the mission what happened. kind: capture, destroy, defend, reach, survive or any word you use in an objective.
func report(kind: String, target: String, amount: int = 1) -> void:
	if not running:
		return
	for oid in objectives:
		var o: Dictionary = objectives[oid]
		if bool(o["done"]) or String(o["kind"]) != kind:
			continue
		if String(o["target"]) == target or String(o["target"]) == "*":
			o["have"] = mini(int(o["need"]), int(o["have"]) + amount)
			if int(o["have"]) >= int(o["need"]):
				o["done"] = true
				objective_done.emit(String(oid))
	_check_win()


func fail_objective(oid: String) -> void:
	if objectives.has(oid) and not bool((objectives[oid] as Dictionary)["optional"]):
		_end(false, "objective failed: %s" % oid)


func report_units_lost(percent: float) -> void:
	for r in _lose_rules:
		if String(r["kind"]) == "units_lost_percent" and percent >= float(r["value"]):
			_end(false, "too many units lost")
			return


func emit_custom(signal_name: String) -> void:
	signal_emitted.emit(signal_name)


func _check_win() -> void:
	for rule in _win_rules:
		if rule == "all_objectives":
			var all_done := true
			for oid in objectives:
				var o: Dictionary = objectives[oid]
				if not bool(o["optional"]) and not bool(o["done"]):
					all_done = false
			if all_done and not objectives.is_empty():
				_end(true, "")
				return
		elif objectives.has(rule) and bool((objectives[rule] as Dictionary)["done"]):
			_end(true, "")
			return


func _end(won: bool, reason: String) -> void:
	if not running:
		return
	running = false
	if won:
		mission_won.emit(current)
	else:
		mission_lost.emit(current, reason)
