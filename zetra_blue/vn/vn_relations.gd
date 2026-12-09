@tool
class_name VNRelations
extends RefCounted
## Relationships for the Zetra Blue visual novel system (v2.13.0).
##
## Every tracked character has five stats (0 to 100) and one status. They are stored in the story's
## ordinary variables, so conditions, {name} text, Set Variable events and save games all just work:
##
##   rel.<id>.love  rel.<id>.trust  rel.<id>.friendship  rel.<id>.rivalry  rel.<id>.jealousy   (numbers)
##   rel.<id>.status                                                                            (text)
##   rel.<id>.dating  rel.<id>.engaged  rel.<id>.married                                         (true / false)
##   player.partner                                                                              (id of the spouse, or "")
##
## Examples:  `rel.aoi.love >= 30`    `rel.aoi.status == 'dating'`    `rel.aoi.married`    `{rel.aoi.love}`
##
## The "relationship" event changes one stat or the status. Setting the status to "married" also sets
## player.partner; "divorced" or "separated" clears it when that character was the partner.

const KINDS: Array[String] = ["love", "trust", "friendship", "rivalry", "jealousy"]
const KIND_LABELS := {
	"love": "Love", "trust": "Trust", "friendship": "Friendship", "rivalry": "Rivalry", "jealousy": "Jealousy",
}
const KIND_COLORS := {
	"love": "#ff6b9a", "trust": "#6bc7ff", "friendship": "#ffd36b", "rivalry": "#ff8a5c", "jealousy": "#a6e06b",
}
const STATUSES: Array[String] = [
	"stranger", "acquaintance", "friend", "close_friend", "crush", "dating", "engaged", "married",
	"separated", "divorced", "rival", "enemy",
]
const STATUS_LABELS := {
	"stranger": "Stranger", "acquaintance": "Acquaintance", "friend": "Friend", "close_friend": "Close friend",
	"crush": "Crush", "dating": "Dating", "engaged": "Engaged", "married": "Married",
	"separated": "Separated", "divorced": "Divorced", "rival": "Rival", "enemy": "Enemy",
}
const OPS: Array[String] = ["+=", "-=", "="]
const MIN_VALUE := 0.0
const MAX_VALUE := 100.0
const PARTNER_VAR := "player.partner"


## 5.0 -> 5 so that {rel.aoi.love} reads "5", not "5.0".
static func tidy(v: float) -> Variant:
	return int(v) if is_equal_approx(v, round(v)) else v


static func var_name(who: String, kind: String) -> String:
	return "rel.%s.%s" % [who, kind]


static func kind_label(kind: String) -> String:
	return String(KIND_LABELS.get(kind, kind.capitalize()))


static func status_label(status: String) -> String:
	return String(STATUS_LABELS.get(status, status.capitalize()))


## True when this character takes part in the relationship system.
static func is_tracked(ch: Dictionary) -> bool:
	var r = ch.get("relationship")
	return r is Dictionary and bool((r as Dictionary).get("enabled", true))


static func default_block() -> Dictionary:
	return {"enabled": true, "love": 0, "trust": 0, "friendship": 0, "rivalry": 0, "jealousy": 0, "status": "stranger"}


## Puts every tracked character's starting values into `vars` (called when a story starts).
static func init_vars(vars: Dictionary, characters: Dictionary) -> void:
	vars[PARTNER_VAR] = ""
	for id in characters.keys():
		var ch: Dictionary = characters[id]
		if not is_tracked(ch):
			continue
		var block: Dictionary = ch["relationship"]
		for kind in KINDS:
			vars[var_name(String(id), kind)] = tidy(clampf(float(block.get(kind, 0)), MIN_VALUE, MAX_VALUE))
		set_status(vars, String(id), String(block.get("status", "stranger")))


static func get_stat(vars: Dictionary, who: String, kind: String) -> float:
	return float(vars.get(var_name(who, kind), 0.0))


static func get_status(vars: Dictionary, who: String) -> String:
	return String(vars.get(var_name(who, "status"), "stranger"))


## Sets the status and keeps the dating / engaged / married flags and player.partner in step.
static func set_status(vars: Dictionary, who: String, status: String) -> void:
	vars[var_name(who, "status")] = status
	vars[var_name(who, "dating")] = status == "dating"
	vars[var_name(who, "engaged")] = status == "engaged"
	vars[var_name(who, "married")] = status == "married"
	if status == "married" or status == "engaged":
		vars[PARTNER_VAR] = who
	elif String(vars.get(PARTNER_VAR, "")) == who:
		vars[PARTNER_VAR] = ""


## Applies a "relationship" event to `vars`. Returns the names of the variables that changed.
static func apply_event(vars: Dictionary, e: Dictionary) -> PackedStringArray:
	var changed := PackedStringArray()
	var who := String(e.get("who", ""))
	var kind := String(e.get("kind", "love"))
	if who == "":
		return changed
	if kind == "status":
		var status := String(e.get("value", "stranger")).strip_edges()
		set_status(vars, who, status)
		for k in ["status", "dating", "engaged", "married"]:
			changed.append(var_name(who, k))
		changed.append(PARTNER_VAR)
		return changed
	if not KINDS.has(kind):
		return changed
	var name := var_name(who, kind)
	var amount := float(String(e.get("value", "0")).to_float()) if typeof(e.get("value", 0)) == TYPE_STRING else float(e.get("value", 0))
	var current := float(vars.get(name, 0.0))
	match String(e.get("op", "+=")):
		"-=":
			current -= amount
		"=":
			current = amount
		_:
			current += amount
	vars[name] = tidy(clampf(current, MIN_VALUE, MAX_VALUE))
	changed.append(name)
	return changed


## A short text for the builder's event list.
static func summarize(e: Dictionary, display_name: String) -> String:
	var kind := String(e.get("kind", "love"))
	if kind == "status":
		return "%s becomes %s" % [display_name, status_label(String(e.get("value", "")))]
	return "%s %s %s %s" % [display_name, kind_label(kind), String(e.get("op", "+=")), str(e.get("value", 0))]


## One-line summary of a character's standing, for menus: "Dating, Love 42".
static func describe(vars: Dictionary, who: String) -> String:
	return "%s, Love %d" % [status_label(get_status(vars, who)), int(get_stat(vars, who, "love"))]
