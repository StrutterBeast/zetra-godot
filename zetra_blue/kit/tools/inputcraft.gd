@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## InputCraft (Zetra Green > Bolt): a visual editor for the Input Map with presets and "press a key" capture.
## One event per line: key W, key Space, mouse 1, pad_button 0, pad_axis 0 -1 (axis number, direction).
## Build writes the actions into Project Settings (Input Map).

var _capturing := false


func _spec() -> Dictionary:
	return {
		"id": "inputcraft", "title": "InputCraft", "icon": "InputEventKey",
		"dir": "res://inputcraft", "file": "inputs.json", "noun": "action", "label_key": "",
		"fields": [
			["events", "Inputs", "text", "", "One per line: key W, mouse 1, pad_button 0, pad_axis 0 -1. Use 'Capture next input' to fill it by pressing keys."],
			["deadzone", "Deadzone", "float", 0.5],
		],
		"buttons": [["Capture next input", "_capture"], ["Preset: WASD", "_preset_wasd"], ["Preset: Arrow keys", "_preset_arrows"], ["Preset: Gamepad", "_preset_pad"]],
		"usage": "The actions are now in Project Settings > Input Map. In code: Input.is_action_pressed(\"move_left\"). Reload the project if the Input Map tab does not show them yet.",
	}


func _capture() -> void:
	if not _records.has(_cur):
		_say("Select or create an action first.")
		return
	_capturing = true
	_say("Press a key, mouse button or gamepad input now. Escape cancels.")


func _input(event: InputEvent) -> void:
	if not _capturing or not is_visible_in_tree():
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_capturing = false
		_say("Capture cancelled.")
		get_viewport().set_input_as_handled()
		return
	var line := _event_line(event)
	if line == "":
		return
	_capturing = false
	get_viewport().set_input_as_handled()
	var te := _inputs["events"] as TextEdit
	te.text = (te.text.strip_edges() + "\n" + line).strip_edges()
	_write_back()
	_say("Added '%s'." % line)


func _event_line(event: InputEvent) -> String:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return ""
		var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return "key " + OS.get_keycode_string(code)
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		return "mouse %d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		return "pad_button %d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		var m := event as InputEventJoypadMotion
		return "pad_axis %d %d" % [m.axis, 1 if m.axis_value > 0.0 else -1]
	return ""


func _make_event(line: String) -> InputEvent:
	var p := line.strip_edges().split(" ", false)
	if p.size() < 2:
		return null
	if p[0] == "key":
		var kc := OS.find_keycode_from_string(p[1])
		if kc == KEY_NONE:
			return null
		var e := InputEventKey.new()
		e.physical_keycode = kc
		return e
	if p[0] == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = int(p[1]) as MouseButton
		return m
	if p[0] == "pad_button":
		var b := InputEventJoypadButton.new()
		b.button_index = int(p[1]) as JoyButton
		return b
	if p[0] == "pad_axis" and p.size() >= 3:
		var a := InputEventJoypadMotion.new()
		a.axis = int(p[1]) as JoyAxis
		a.axis_value = 1.0 if int(p[2]) > 0 else -1.0
		return a
	return null


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		for line in String((_records[id] as Dictionary).get("events", "")).split("\n"):
			if line.strip_edges() != "" and _make_event(line) == null:
				out.append("%s: cannot read '%s'." % [id, line.strip_edges()])
	return out


func _after_build() -> void:
	for id in _order:
		var evs: Array = []
		for line in String((_records[id] as Dictionary).get("events", "")).split("\n"):
			var e := _make_event(line)
			if e != null:
				evs.append(e)
		ProjectSettings.set_setting("input/" + String(id), {"deadzone": float((_records[id] as Dictionary).get("deadzone", 0.5)), "events": evs})
	ProjectSettings.save()


func _preset(map: Dictionary) -> void:
	for id in map:
		if not _records.has(id):
			var r := _new_record()
			r["events"] = ""
			_records[id] = r
			_order.append(id)
		var rec: Dictionary = _records[id]
		var have := String(rec.get("events", ""))
		if not have.split("\n").has(String(map[id])):
			rec["events"] = (have.strip_edges() + "\n" + String(map[id])).strip_edges()
	_dirty = true
	_refresh_list()
	if _records.has(_cur):
		_fill()
	_say("Preset added. Press Build to write it into the Input Map.")


func _preset_wasd() -> void:
	_preset({"move_left": "key A", "move_right": "key D", "move_up": "key W", "move_down": "key S", "jump": "key Space", "interact": "key E"})


func _preset_arrows() -> void:
	_preset({"move_left": "key Left", "move_right": "key Right", "move_up": "key Up", "move_down": "key Down", "jump": "key Space", "interact": "key Enter"})


func _preset_pad() -> void:
	_preset({"move_left": "pad_axis 0 -1", "move_right": "pad_axis 0 1", "move_up": "pad_axis 1 -1", "move_down": "pad_axis 1 1", "jump": "pad_button 0", "interact": "pad_button 2"})
