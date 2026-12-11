@tool
extends RefCounted
## Zetra's compatibility rule: it is built on Godot 4.7.2 and runs on that version and anything newer
## (4.8 and up) with no warning. There are no code paths for older engines: only a version older than
## 4.7.2 gets a one-time warning in the Output panel and a Self-Check line.

const TARGET_MAJOR := 4
const TARGET_MINOR := 7
const TARGET_PATCH := 2
const TARGET_TEXT := "4.7.2"


static func current_text() -> String:
	var v: Dictionary = Engine.get_version_info()
	return "%d.%d.%d %s" % [int(v.get("major", 0)), int(v.get("minor", 0)), int(v.get("patch", 0)), String(v.get("status", ""))]


## True on Godot 4.7.2 or any newer version.
static func is_target() -> bool:
	var v: Dictionary = Engine.get_version_info()
	var have: int = int(v.get("major", 0)) * 1000000 + int(v.get("minor", 0)) * 1000 + int(v.get("patch", 0))
	return have >= TARGET_MAJOR * 1000000 + TARGET_MINOR * 1000 + TARGET_PATCH


static func message() -> String:
	if is_target():
		return "Godot %s: supported (Zetra is built on %s and works on newer versions)." % [current_text(), TARGET_TEXT]
	return "Zetra needs Godot %s or newer. You are running %s, so things may not work." % [TARGET_TEXT, current_text()]


## Prints the warning once per editor session (older engines only).
static func warn_once() -> void:
	if is_target() or Engine.has_meta("zetra_compat_warned"):
		return
	Engine.set_meta("zetra_compat_warned", true)
	push_warning("Zetra: " + message())
