extends Node
## QuestLog (written by QuestCraft, installed as the autoload "QuestLog").
## Quests live in res://questcraft/quests.json (edit them in QuestCraft). From your game:
##     QuestLog.start("find_key")                      # begin a quest (checks its prerequisites)
##     QuestLog.report("kill", "slime")                # a slime died: advances every matching objective
##     QuestLog.report("collect", "herb", 3)           # picked up 3 herbs
##     QuestLog.status("find_key")                     # "locked", "available", "active", "ready", "completed"
##     QuestLog.complete("find_key")                   # hand in (done for you when the quest is auto-complete)
## Listen to: quest_started, quest_updated, quest_ready, quest_completed(id, rewards).
## Reward amounts are only reported, you decide what gold or items mean: connect to quest_completed.
## The log saves itself with the SaveSystem (it is in the group "persist").

signal quest_started(id: String)
signal quest_updated(id: String)
signal quest_ready(id: String)
signal quest_completed(id: String, rewards: Dictionary)

const DATA_PATH := "res://questcraft/quests.json"

var quests: Dictionary = {}       # id -> definition from the editor
var state: Dictionary = {}        # id -> "active" / "ready" / "completed"
var progress: Dictionary = {}     # id -> [count per objective]


func _ready() -> void:
	add_to_group("persist")
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary and (parsed as Dictionary).get("quests") is Dictionary:
			quests = (parsed as Dictionary)["quests"]


func has_quest(id: String) -> bool:
	return quests.has(id)


func title_of(id: String) -> String:
	return String((quests.get(id, {}) as Dictionary).get("title", id))


func status(id: String) -> String:
	if not quests.has(id):
		return "unknown"
	if state.has(id):
		return String(state[id])
	return "available" if prerequisites_met(id) else "locked"


func prerequisites_met(id: String) -> bool:
	for p in (quests.get(id, {}) as Dictionary).get("prereq", []):
		if String(state.get(String(p), "")) != "completed":
			return false
	return true


func start(id: String) -> bool:
	if not quests.has(id):
		push_warning("QuestLog: no quest called '%s'" % id)
		return false
	var s := status(id)
	var repeatable := bool((quests[id] as Dictionary).get("repeatable", false))
	if s == "active" or s == "ready" or s == "locked" or (s == "completed" and not repeatable):
		return false
	var objectives: Array = (quests[id] as Dictionary).get("objectives", [])
	var counts: Array = []
	for o in objectives:
		counts.append(0)
	progress[id] = counts
	state[id] = "active"
	quest_started.emit(id)
	_check_done(id)
	return true


## Tell the log something happened. kind: "kill", "collect", "talk", "reach" or anything you invent.
func report(kind: String, target: String, amount: int = 1) -> void:
	for id in state.keys():
		if String(state[id]) != "active":
			continue
		var objectives: Array = (quests[id] as Dictionary).get("objectives", [])
		var counts: Array = progress[id]
		var changed := false
		for i in objectives.size():
			var o: Dictionary = objectives[i]
			if String(o.get("kind", "")) == kind and (String(o.get("target", "")) == target or String(o.get("target", "")) == "*"):
				var need := int(o.get("amount", 1))
				if int(counts[i]) < need:
					counts[i] = mini(need, int(counts[i]) + amount)
					changed = true
		if changed:
			quest_updated.emit(id)
			_check_done(id)


func is_objective_done(id: String, index: int) -> bool:
	var o: Dictionary = (quests[id] as Dictionary)["objectives"][index]
	return int((progress.get(id, [0]) as Array)[index]) >= int(o.get("amount", 1))


func objective_text(id: String, index: int) -> String:
	var o: Dictionary = (quests[id] as Dictionary)["objectives"][index]
	var label := String(o.get("text", ""))
	if label == "":
		label = "%s %s" % [String(o.get("kind", "")).capitalize(), String(o.get("target", ""))]
	var need := int(o.get("amount", 1))
	if need > 1:
		label += " (%d/%d)" % [int((progress.get(id, [0]) as Array)[index]), need]
	elif is_objective_done(id, index):
		label += " (done)"
	return label


func _check_done(id: String) -> void:
	var objectives: Array = (quests[id] as Dictionary).get("objectives", [])
	for i in objectives.size():
		if not is_objective_done(id, i):
			return
	state[id] = "ready"
	quest_ready.emit(id)
	if bool((quests[id] as Dictionary).get("auto_complete", true)):
		complete(id)


func complete(id: String) -> bool:
	if String(state.get(id, "")) != "ready":
		return false
	state[id] = "completed"
	var rewards: Dictionary = (quests[id] as Dictionary).get("rewards", {})
	quest_completed.emit(id, rewards)
	return true


func fail(id: String) -> void:
	state.erase(id)
	progress.erase(id)
	quest_updated.emit(id)


## Ids of quests in progress (active or waiting to be handed in).
func active() -> Array:
	var out: Array = []
	for id in state:
		if String(state[id]) == "active" or String(state[id]) == "ready":
			out.append(id)
	return out


func available() -> Array:
	var out: Array = []
	for id in quests:
		if status(id) == "available" and not bool((quests[id] as Dictionary).get("hidden", false)):
			out.append(id)
	return out


func save_data() -> Dictionary:
	return {"state": state, "progress": progress}


func load_data(d: Dictionary) -> void:
	state = d.get("state", {})
	progress = d.get("progress", {})
	for id in state:
		quest_updated.emit(id)
