extends Node2D
## {{TITLE}}: a four-lane rhythm game starter made with Zetra Templates.
## Press D F J K when a note reaches the line. Perfect = 300, Good = 100.
## Music: if the file at SONG_PATH exists (render a song in SoundCraft: FILE > Export, then keep the .wav in
## your project, e.g. res://soundcraft/rendered/song.wav) it plays and the notes are charted along its BPM.
## If there is no song file, a simple beat is generated so the game works out of the box.
## Change BPM to match your song. Enter restarts.

const BPM := {{BPM}}
const SONG_PATH := "{{SONG}}"
const GENERATED_SECONDS := {{SECONDS}}
const FALL_TIME := {{FALL}}          # seconds a note takes to fall to the line
const DENSITY := {{DENSITY}}         # 0.2 = sparse .. 0.9 = busy
const LEAD_IN := 2.0
const LANES := 4
const KEYS := [KEY_D, KEY_F, KEY_J, KEY_K]
const LANE_W := 90.0
const LANE_COLOURS := [Color("ff5a7a"), Color("ffd23c"), Color("4cd964"), Color("4da3ff")]
const MIX_RATE := 11025

var notes: Array = []       # {t, lane, state: 0 waiting, 1 hit, 2 missed}
var player: AudioStreamPlayer
var clock := 0.0
var song_len := 0.0
var score := 0
var combo := 0
var best_combo := 0
var perfects := 0
var goods := 0
var misses := 0
var feedback := ""
var feedback_t := 0.0
var flash := [0.0, 0.0, 0.0, 0.0]
var finished := false
var view := Vector2(1152, 648)


func _ready() -> void:
	view = get_viewport_rect().size
	var stream: AudioStream = null
	if SONG_PATH != "" and ResourceLoader.exists(SONG_PATH):
		stream = load(SONG_PATH) as AudioStream
	if stream != null:
		song_len = stream.get_length()
	else:
		song_len = float(GENERATED_SECONDS)
		stream = _make_song(song_len)
	_make_chart()
	player = AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.play()


func _beat() -> float:
	return 60.0 / float(BPM)


func _make_chart() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var last := -1
	var repeat := 0
	var step := _beat() / 2.0
	var t := LEAD_IN
	while t < song_len - 2.0:
		if rng.randf() < DENSITY:
			var lane := rng.randi() % LANES
			if lane == last:
				repeat += 1
				if repeat >= 2:
					lane = (lane + 1 + rng.randi() % 3) % LANES
					repeat = 0
			else:
				repeat = 0
			last = lane
			notes.append({"t": t, "lane": lane, "state": 0})
		t += step


## A tiny generated track: kick on every beat, hi-hat on the off-beats and a four-note arpeggio.
func _make_song(seconds: float) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var beat := _beat()
	var half := beat / 2.0
	var scale := [220.0, 261.63, 329.63, 392.0, 293.66, 349.23]
	for i in n:
		var t := float(i) / MIX_RATE
		var tb := fposmod(t, beat)
		var v := sin(TAU * (45.0 + 140.0 * exp(-tb * 28.0)) * tb) * exp(-tb * 7.0) * 0.8
		var th := fposmod(t + half, beat)
		if th < 0.05:
			v += (randf() * 2.0 - 1.0) * (1.0 - th / 0.05) * 0.18
		var tn := fposmod(t, half)
		var f: float = scale[int(t / half) % scale.size()]
		v += sin(TAU * f * tn) * exp(-tn * 6.0) * 0.22
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w


func _song_time() -> float:
	if player != null and player.playing:
		return player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return clock


func _process(delta: float) -> void:
	clock += delta
	feedback_t -= delta
	for i in LANES:
		flash[i] = maxf(0.0, float(flash[i]) - delta * 5.0)
	var now := _song_time()
	for n in notes:
		if n["state"] == 0 and now - float(n["t"]) > 0.15:
			n["state"] = 2
			misses += 1
			combo = 0
			_say("Miss")
	if not finished and now > song_len - 1.0:
		finished = true
	queue_redraw()


func _say(text: String) -> void:
	feedback = text
	feedback_t = 0.5


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if finished and event.keycode == KEY_ENTER:
		get_tree().reload_current_scene()
		return
	var lane := KEYS.find(event.keycode)
	if lane < 0:
		return
	flash[lane] = 1.0
	var now := _song_time()
	var best: Dictionary = {}
	var best_dt := 0.15
	for n in notes:
		if n["state"] == 0 and n["lane"] == lane and absf(float(n["t"]) - now) < best_dt:
			best = n
			best_dt = absf(float(n["t"]) - now)
	if best.is_empty():
		return
	best["state"] = 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	if best_dt < 0.06:
		perfects += 1
		score += 300 + combo * 2
		_say("Perfect!")
	else:
		goods += 1
		score += 100 + combo
		_say("Good")


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, view), Color("12141c"))
	var x0 := view.x / 2.0 - LANE_W * LANES / 2.0
	var line_y := view.y - 110.0
	var top := 30.0
	var speed := (line_y - top) / FALL_TIME
	var now := _song_time()
	for i in LANES:
		var lx := x0 + i * LANE_W
		draw_rect(Rect2(lx, 0, LANE_W - 2, view.y), Color(1, 1, 1, 0.04 + 0.12 * float(flash[i])))
		draw_rect(Rect2(lx + 4, line_y - 8, LANE_W - 10, 16), (LANE_COLOURS[i] as Color).darkened(0.4 - 0.4 * float(flash[i])))
		draw_string(font, Vector2(lx + LANE_W / 2.0 - 6, line_y + 40), "DFJK"[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	for n in notes:
		if n["state"] != 0:
			continue
		var y := line_y - (float(n["t"]) - now) * speed
		if y < -20.0 or y > view.y:
			continue
		draw_rect(Rect2(x0 + int(n["lane"]) * LANE_W + 4, y - 9, LANE_W - 10, 18), LANE_COLOURS[n["lane"]])
	draw_string(font, Vector2(20, 36), "Score %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	if combo > 1:
		draw_string(font, Vector2(view.x / 2.0 - 60, 90), "%d combo" % combo, HORIZONTAL_ALIGNMENT_CENTER, 120, 22, Color("ffd23c"))
	if feedback_t > 0.0:
		draw_string(font, Vector2(view.x / 2.0 - 60, view.y / 2.0), feedback, HORIZONTAL_ALIGNMENT_CENTER, 120, 28, Color(1, 1, 1, clampf(feedback_t * 3.0, 0.0, 1.0)))
	if finished:
		var total := maxi(1, perfects + goods + misses)
		draw_string(font, Vector2(view.x / 2.0 - 200, view.y / 2.0 - 60), "Done!  Score %d   Accuracy %d%%   Best combo %d\nPress Enter to play again" % [score, int(100.0 * (perfects + goods) / total), best_combo], HORIZONTAL_ALIGNMENT_CENTER, 400, 22)
