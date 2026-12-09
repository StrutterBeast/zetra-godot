@tool
class_name GogoInput
extends RefCounted
## Default key bindings. The editor plugin writes these into Project Settings
## (so you can rebind them there); at runtime any missing action is added too,
## so the addon also works when dropped in without enabling the plugin.

const DEFAULT_KEYS := {
	&"gogo_forward": KEY_W,
	&"gogo_back": KEY_S,
	&"gogo_left": KEY_A,
	&"gogo_right": KEY_D,
	&"gogo_jump": KEY_SPACE,
	&"gogo_run": KEY_SHIFT,
	&"gogo_crouch": KEY_C,
	&"gogo_prone": KEY_Z,
	&"gogo_sit": KEY_X,
	&"gogo_fly": KEY_F,
	&"gogo_lock": KEY_L,
	&"gogo_menu": KEY_M,
}


static func make_key_event(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode as Key
	return event


static func ensure_runtime_actions() -> void:
	for action in DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		InputMap.action_add_event(action, make_key_event(DEFAULT_KEYS[action]))
