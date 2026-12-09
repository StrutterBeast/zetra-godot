@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## VTuberCraft (Zetra Red > vrTuber): face tracking for VTuber avatars.
##
## Receives the tracking data of OpenSeeFace, an open-source webcam face tracker (the same data VPuppr and
## OpenVT read). Run OpenSeeFace's tracker on its own; it sends UDP to 127.0.0.1, port 11573 by default.
## VTuberCraft shows the live values (head turn, blinks, mouth), lets you tune them, and its one Build button
## writes res://vtubercraft/vtuber_tracker.gd (autoload "VTuberTracker") and settings.json. Nothing from
## OpenSeeFace, VPuppr or OpenVT is bundled: this is original code that reads the same UDP packets.

const Packet := preload("res://addons/zetra_blue/vtubercraft/vtuber_packet.gd")
const OUT := "res://vtubercraft"
const SETTINGS_PATH := "res://vtubercraft/settings.json"
const SRC := "res://addons/zetra_blue/vtubercraft/runtime/vtuber_tracker.gd.tpl"

const DEFAULTS := {
	"port": 11573, "smoothing": 0.5, "head_gain": 1.0, "mouth_gain": 1.0, "invert_yaw": false, "invert_pitch": false,
	"invert_roll": false, "swap_eyes": false, "auto_listen": true,
	"blink_left": "eyeBlinkLeft", "blink_right": "eyeBlinkRight", "mouth_open_shape": "jawOpen", "mouth_wide_shape": "mouthSmile",
}

var _s: Dictionary = {}
var _udp: PacketPeerUDP
var _dirty := false
var _status: Label
var _listen_b: Button
var _info: Label
var _head_label: Label
var _bars: Dictionary = {}
var _fields: Dictionary = {}
var _packets := 0
var _window_start := 0
var _rate := 0
var _last_msec := 0
var _smooth := {"eye_left": 1.0, "eye_right": 1.0, "mouth_open": 0.0, "mouth_wide": 0.0}
var _euler := Vector3.ZERO


func _get_id() -> String:
	return "vtubercraft"


func _get_title() -> String:
	return "VTuberCraft"


func _get_icon_name() -> String:
	return "Skeleton3D"


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _save_changes() -> void:
	if _dirty and not _fields.is_empty():
		_write_settings()


func _exit_tree() -> void:
	_stop()


# --- settings ---------------------------------------------------------------------------------------

func _load_settings() -> void:
	_s = DEFAULTS.duplicate()
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if parsed is Dictionary:
			for k in (parsed as Dictionary):
				_s[k] = parsed[k]


func _read_fields() -> void:
	for k in _fields:
		var c = _fields[k]
		if c is SpinBox:
			_s[k] = int((c as SpinBox).value) if k == "port" else float((c as SpinBox).value)
		elif c is HSlider:
			_s[k] = float((c as HSlider).value)
		elif c is CheckBox:
			_s[k] = (c as CheckBox).button_pressed
		elif c is LineEdit:
			_s[k] = (c as LineEdit).text.strip_edges()


func _write_settings() -> bool:
	_read_fields()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % SETTINGS_PATH)
		return false
	f.store_string(JSON.stringify(_s, "\t"))
	f.close()
	_dirty = false
	return true


# --- UI ---------------------------------------------------------------------------------------------

func _row(parent: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 150
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)


func _spin(key: String, min_v: float, max_v: float, step: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = float(_s[key])
	s.value_changed.connect(func(_v): _dirty = true)
	_fields[key] = s
	return s


func _checkbox(key: String, text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = bool(_s[key])
	c.toggled.connect(func(_b): _dirty = true)
	_fields[key] = c
	return c


func _line(key: String) -> LineEdit:
	var l := LineEdit.new()
	l.text = String(_s[key])
	l.text_changed.connect(func(_t): _dirty = true)
	_fields[key] = l
	return l


func _save_pressed() -> void:
	if _write_settings():
		_say("Saved %s" % SETTINGS_PATH)


func _register() -> void:
	_load_settings()
	var bar := HBoxContainer.new()
	add_child(bar)
	var save_b := Button.new()
	save_b.text = "Save"
	save_b.pressed.connect(_save_pressed)
	bar.add_child(save_b)
	_listen_b = Button.new()
	_listen_b.text = "Listen"
	_listen_b.tooltip_text = "Start or stop listening for OpenSeeFace here, to see live values"
	_listen_b.pressed.connect(_toggle_listen)
	bar.add_child(_listen_b)
	var build_b := Button.new()
	build_b.text = "Build"
	build_b.tooltip_text = "Save, then write the VTuberTracker runtime and install its autoload"
	build_b.pressed.connect(_make_all)
	bar.add_child(build_b)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Start OpenSeeFace's tracker, then press Listen."
	bar.add_child(_status)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var live := VBoxContainer.new()
	live.custom_minimum_size.x = 320
	split.add_child(live)
	var t1 := Label.new()
	t1.text = "Live tracking"
	t1.add_theme_font_size_override("font_size", 16)
	live.add_child(t1)
	_info = Label.new()
	_info.text = "Not listening."
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live.add_child(_info)
	_head_label = Label.new()
	_head_label.text = "Head: -"
	live.add_child(_head_label)
	for spec in [["eye_left", "Left eye open"], ["eye_right", "Right eye open"], ["mouth_open", "Mouth open"], ["mouth_wide", "Mouth wide"]]:
		var pb := ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 1.0
		pb.step = 0.01
		pb.custom_minimum_size.y = 22
		_bars[spec[0]] = pb
		_row(live, spec[1], pb)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	var t2 := Label.new()
	t2.text = "Tuning (used by the game and by the meters here)"
	t2.add_theme_font_size_override("font_size", 16)
	box.add_child(t2)
	_row(box, "Port", _spin("port", 1024, 65535, 1))
	var sm := HSlider.new()
	sm.min_value = 0.0
	sm.max_value = 0.95
	sm.step = 0.01
	sm.value = float(_s["smoothing"])
	sm.value_changed.connect(func(_v): _dirty = true)
	_fields["smoothing"] = sm
	_row(box, "Smoothing", sm)
	_row(box, "Head gain", _spin("head_gain", 0.0, 4.0, 0.05))
	_row(box, "Mouth gain", _spin("mouth_gain", 0.0, 4.0, 0.05))
	box.add_child(_checkbox("invert_yaw", "Invert head turn (yaw)"))
	box.add_child(_checkbox("invert_pitch", "Invert head nod (pitch)"))
	box.add_child(_checkbox("invert_roll", "Invert head tilt (roll)"))
	box.add_child(_checkbox("swap_eyes", "Swap left and right eye"))
	box.add_child(_checkbox("auto_listen", "Start listening when the game starts"))
	var t3 := Label.new()
	t3.text = "Blend shape names on your model's face mesh"
	t3.add_theme_font_size_override("font_size", 16)
	box.add_child(t3)
	_row(box, "Left blink", _line("blink_left"))
	_row(box, "Right blink", _line("blink_right"))
	_row(box, "Mouth open", _line("mouth_open_shape"))
	_row(box, "Mouth wide", _line("mouth_wide_shape"))
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "In your game: VTuberTracker.bind_head(head_node) and VTuberTracker.bind_mesh(face_mesh). The raw values are VTuberTracker.head_euler, eye_open_left, eye_open_right, mouth_open and mouth_wide."
	box.add_child(help)
	set_process(true)


# --- listening --------------------------------------------------------------------------------------

func _toggle_listen() -> void:
	if _udp != null:
		_stop()
		_say("Stopped.")
		return
	_read_fields()
	_udp = PacketPeerUDP.new()
	var port := int(_s["port"])
	if _udp.bind(port, "127.0.0.1") != OK:
		_udp = null
		_say("Could not listen on port %d. Another program (or a running game) may be using it." % port)
		return
	_listen_b.text = "Stop"
	_packets = 0
	_window_start = Time.get_ticks_msec()
	_say("Listening on 127.0.0.1:%d ..." % port)


func _stop() -> void:
	if _udp != null:
		_udp.close()
		_udp = null
	if _listen_b != null:
		_listen_b.text = "Listen"
	if _info != null:
		_info.text = "Not listening."


func _process(_delta: float) -> void:
	if _udp == null:
		return
	var seen := false
	while _udp.get_available_packet_count() > 0:
		var buf := _udp.get_packet()
		var d := Packet.parse(buf)
		if d.is_empty():
			_info.text = "Got a packet of %d bytes. VTuberCraft expects %d bytes per face, so this packet is not understood. Is the sender OpenSeeFace?" % [buf.size(), Packet.FRAME_SIZE]
			continue
		_show(d)
		seen = true
	var now := Time.get_ticks_msec()
	if now - _window_start >= 1000:
		_rate = _packets
		_packets = 0
		_window_start = now
	if seen:
		_last_msec = now
	elif _last_msec > 0 and now - _last_msec > 1000:
		_info.text = "Listening, but no tracking data for a second. Is the tracker running and can it see a face?"
		_last_msec = 0


func _show(d: Dictionary) -> void:
	_packets += 1
	var s := clampf(float(_s["smoothing"]), 0.0, 0.95)
	var f: Dictionary = d["features"]
	var l := float(d["eye_left"])
	var r := float(d["eye_right"])
	if (_fields["swap_eyes"] as CheckBox).button_pressed:
		var t := l
		l = r
		r = t
	_smooth["eye_left"] = lerpf(float(_smooth["eye_left"]), clampf(l, 0.0, 1.0), 1.0 - s)
	_smooth["eye_right"] = lerpf(float(_smooth["eye_right"]), clampf(r, 0.0, 1.0), 1.0 - s)
	_smooth["mouth_open"] = lerpf(float(_smooth["mouth_open"]), clampf(float(f["mouth_open"]) * (_fields["mouth_gain"] as SpinBox).value, 0.0, 1.0), 1.0 - s)
	_smooth["mouth_wide"] = lerpf(float(_smooth["mouth_wide"]), clampf(float(f["mouth_wide"]), 0.0, 1.0), 1.0 - s)
	for k in _bars:
		(_bars[k] as ProgressBar).value = float(_smooth[k])
	var g := (_fields["head_gain"] as SpinBox).value
	var e: Vector3 = d["euler"]
	var sx := -1.0 if (_fields["invert_pitch"] as CheckBox).button_pressed else 1.0
	var sy := -1.0 if (_fields["invert_yaw"] as CheckBox).button_pressed else 1.0
	var sz := -1.0 if (_fields["invert_roll"] as CheckBox).button_pressed else 1.0
	_euler = _euler.lerp(Vector3(e.x * g * sx, e.y * g * sy, e.z * g * sz), 1.0 - s)
	_head_label.text = "Head: pitch %.1f  yaw %.1f  roll %.1f" % [_euler.x, _euler.y, _euler.z]
	_info.text = "Tracking: %d face(s), about %d packets per second." % [int(d["faces"]), _rate]


# --- build ------------------------------------------------------------------------------------------

func _make_all() -> void:
	if not _write_settings():
		return
	var src := FileAccess.get_file_as_string(SRC)
	if src == "":
		_say("Missing template %s" % SRC)
		return
	var f := FileAccess.open("%s/vtuber_tracker.gd" % OUT, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s/vtuber_tracker.gd" % OUT)
		return
	f.store_string(src)
	f.close()
	ProjectSettings.set_setting("autoload/VTuberTracker", "*%s/vtuber_tracker.gd" % OUT)
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Done: VTuberTracker is installed (%s). If it is not listed in Project Settings > Globals, restart Godot once. Stop Listen here before you run a game, so the port is free." % OUT)
