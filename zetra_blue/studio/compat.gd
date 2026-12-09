@tool
extends RefCounted
## Zetra's one compatibility rule: it targets Godot 4.7.2 and nothing else.
## There are no code paths for older engines. On any other version the plugin still tries to load
## (so it never locks you out), but it warns once in the Output panel and Self-Check reports it.

const TARGET_MAJOR := 4
const TARGET_MINOR := 7
const TARGET_PATCH := 2
const TARGET_TEXT := "4.7.2"


static func current_text() -> String:
	var v: Dictionary = Engine.get_version_info()
	return "%d.%d.%d %s" % [int(v.get("major", 0)), int(v.get("minor", 0)), int(v.get("patch", 0)), String(v.get("status", ""))]


static func is_target() -> bool:
	var v: Dictionary = Engine.get_version_info()
	return int(v.get("major", 0)) == TARGET_MAJOR and int(v.get("minor", 0)) == TARGET_MINOR and int(v.get("patch", 0)) == TARGET_PATCH


static func message() -> String:
	if is_target():
		return "Godot %s: matches the version Zetra targets (%s)." % [current_text(), TARGET_TEXT]
	return "Zetra targets Godot %s only. You are running %s, so things may not work. Install Godot %s." % [TARGET_TEXT, current_text(), TARGET_TEXT]


## Prints the warning once per editor session.
static func warn_once() -> void:
	if is_target() or Engine.has_meta("zetra_compat_warned"):
		return
	Engine.set_meta("zetra_compat_warned", true)
	push_warning("Zetra: " + message())
