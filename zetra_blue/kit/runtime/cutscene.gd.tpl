extends Node
## Cutscenes (written by CutsceneCraft, autoload "Cutscene"). Timelines are edited in CutsceneCraft.
##     Cutscene.play("intro")            # runs the events one after another
##     await Cutscene.finished
##     Cutscene.skip()                   # jump to the end
## Node paths in events are relative to the current scene (like Camera2D or Player/Sprite2D).
## Events: wait, dialog (needs DialogCraft), camera, move, anim, sound, fade, signal, call, end.

signal started(id: String)
signal finished(id: String)
signal signal_emitted(signal_name: String)

const DATA_PATH := "res://cutscenecraft/cutscenes.json"

var timelines: Dictionary = {}
var running := false

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _skip := false


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			timelines = (parsed as Dictionary).get("timelines", {})
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 90
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_layer.add_child(_fade_rect)


func skip() -> void:
	_skip = true


func play(id: String) -> void:
	if running or not timelines.has(id):
		return
	running = true
	_skip = false
	started.emit(id)
	for e in ((timelines[id] as Dictionary).get("events", []) as Array):
		if String((e as Dictionary).get("type", "")) == "end":
			break
		await _run(e)
	running = false
	finished.emit(id)


func _node(path: String) -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(path) if scene != null else null


func _secs(e: Dictionary) -> float:
	return 0.0 if _skip else maxf(0.0, float(String(e.get("seconds", "0"))))


func _run(e: Dictionary) -> void:
	var t := String(e.get("type", ""))
	if t == "wait":
		if not _skip:
			await get_tree().create_timer(_secs(e)).timeout
	elif t == "dialog":
		var dc := get_node_or_null("/root/DialogCraft")
		if dc == null:
			push_warning("Cutscene: dialog event but the DialogCraft autoload is missing.")
		else:
			dc.call("start", String(e.get("timeline", "")))
			await dc.finished
	elif t == "camera" or t == "move":
		var n := _node(String(e.get("node", "")))
		if n == null:
			return
		var secs := _secs(e)
		var tw := create_tween().set_parallel(true)
		var target := Vector2(float(String(e.get("x", "0"))), float(String(e.get("y", "0"))))
		if n is Node2D:
			if secs <= 0.0:
				(n as Node2D).position = target
			else:
				tw.tween_property(n, "position", target, secs)
		if n is Camera2D and String(e.get("zoom", "")) != "":
			var z := float(String(e.get("zoom", "1")))
			tw.tween_property(n, "zoom", Vector2(z, z), maxf(0.001, secs))
		if secs > 0.0:
			await tw.finished
	elif t == "anim":
		var ap := _node(String(e.get("node", ""))) as AnimationPlayer
		if ap != null:
			ap.play(String(e.get("animation", "")))
			if String(e.get("wait", "yes")) == "yes" and not _skip:
				await ap.animation_finished
	elif t == "sound":
		var path := String(e.get("path", ""))
		if path != "" and ResourceLoader.exists(path):
			var p := AudioStreamPlayer.new()
			p.stream = load(path) as AudioStream
			add_child(p)
			p.play()
			p.finished.connect(p.queue_free)
	elif t == "fade":
		var col := Color.from_string(String(e.get("color", "#000000")), Color.BLACK)
		var target_alpha := 1.0 if String(e.get("to", "black")) == "black" else 0.0
		col.a = _fade_rect.color.a
		_fade_rect.color = col
		var secs2 := _secs(e)
		if secs2 <= 0.0:
			_fade_rect.color.a = target_alpha
		else:
			var tw2 := create_tween()
			tw2.tween_property(_fade_rect, "color:a", target_alpha, secs2)
			await tw2.finished
	elif t == "signal":
		signal_emitted.emit(String(e.get("name", "")))
	elif t == "call":
		var n2 := _node(String(e.get("node", "")))
		if n2 != null and n2.has_method(String(e.get("method", ""))):
			n2.call(String(e.get("method", "")))
