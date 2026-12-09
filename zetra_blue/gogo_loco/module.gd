@tool
extends RefCounted
## Writes Gogo Loco's default key bindings into Project Settings (Input Map).
## Called once when Zetra Blue is enabled. Existing bindings are never overwritten.

static func install_default_inputs() -> void:
	var added := false
	for action in GogoInput.DEFAULT_KEYS:
		var setting := "input/%s" % action
		if ProjectSettings.has_setting(setting):
			continue
		ProjectSettings.set_setting(setting, {
			"deadzone": 0.5,
			"events": [GogoInput.make_key_event(GogoInput.DEFAULT_KEYS[action])],
		})
		added = true
	if added:
		ProjectSettings.save()
