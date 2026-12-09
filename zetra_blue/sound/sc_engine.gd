@tool
extends RefCounted
## SoundCraft engine: a small synth, a pattern / song renderer, WAV reading and writing, and clip effects.
## Written from scratch for Zetra Blue (clean-room: no code or assets from FL Studio or Audacity).
## Audio is plain float arrays at 44100 Hz. Songs render to interleaved stereo; the wave editor works on mono clips.

const RATE := 44100
const PATTERN_STEPS := 16
const Inst := preload("res://addons/zetra_blue/sound/sc_instruments.gd")
const Plug := preload("res://addons/zetra_blue/sound/sc_plugins.gd")
const TYPES: Array[String] = ["kick", "snare", "hat", "clap", "sine", "square", "saw", "triangle", "sample",
	"piano", "epiano", "organ", "bass", "strings", "pluck", "bell", "lead", "pad"]
const TYPE_LABELS := {"kick": "Kick", "snare": "Snare", "hat": "Hi-hat", "clap": "Clap", "sine": "Sine synth", "square": "Square synth", "saw": "Saw synth", "triangle": "Triangle synth", "sample": "Sample",
	"piano": "Grand piano", "epiano": "Electric piano", "organ": "Drawbar organ", "bass": "Synth bass", "strings": "String ensemble",
	"pluck": "Plucked string (guitar)", "bell": "Glass bell", "lead": "Synth lead", "pad": "Warm pad"}
## How the Browser's Plugin database groups them.
const GROUPS := {
	"Keys and strings": ["piano", "epiano", "organ", "strings", "pluck", "bell"],
	"Synths": ["sine", "square", "saw", "triangle", "bass", "lead", "pad"],
	"Drums": ["kick", "snare", "hat", "clap"],
	"Samples": ["sample"],
}
## Types whose notes follow the key: they keep sounding while it is held, then fade.
const NOTE_TYPES: Array[String] = ["sine", "square", "saw", "triangle", "piano", "epiano", "organ", "bass", "strings", "pluck", "bell", "lead", "pad"]


## True for instruments whose notes follow the key (built in or from a plugin); false for drums and one-shot samples.
static func is_note_type(type: String) -> bool:
	return NOTE_TYPES.has(type) or (Plug.is_plugin(type) and Plug.is_note(type))


## The name shown for an instrument type, including plugins.
static func type_label(type: String) -> String:
	if Plug.is_plugin(type):
		return Plug.label(type)
	return String(TYPE_LABELS.get(type, type))


static func note_freq(pitch: float) -> float:
	return 440.0 * pow(2.0, (pitch - 69.0) / 12.0)


static func step_frames(bpm: float) -> int:
	return int(round(RATE * 60.0 / maxf(20.0, bpm) / 4.0))


## Makes every pattern have one steps row and one notes list per channel, and converts old "song" bars to playlist clips.
static func ensure_shape(project: Dictionary) -> void:
	var count: int = (project["channels"] as Array).size()
	for pat in project["patterns"]:
		var steps: Array = pat["steps"]
		var notes: Array = pat["notes"]
		while steps.size() < count:
			var row: Array = []
			for i in PATTERN_STEPS:
				row.append(false)
			steps.append(row)
		while notes.size() < count:
			notes.append([])
	if not (project.get("clips") is Array):
		var clips: Array = []
		if project.get("song") is Array:
			var song: Array = project["song"]
			for b in song.size():
				if int(song[b]) >= 0:
					clips.append([0, b, int(song[b])])
		project["clips"] = clips
		project.erase("song")


## One voice (a drum hit, a synth note or a sample) as mono floats.
static func voice_samples(type: String, pitch: int, len_frames: int, sample: PackedFloat32Array, params: Dictionary = {}) -> PackedFloat32Array:
	if Plug.is_plugin(type):
		return Plug.voice(type, pitch, len_frames, params, parse_wav)
	var out := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	match type:
		"kick":
			out.resize(int(RATE * 0.45))
			var phase := 0.0
			for i in out.size():
				var t := float(i) / RATE
				phase += TAU * (45.0 + 105.0 * exp(-t * 18.0)) / RATE
				out[i] = sin(phase) * exp(-t * 7.0) * 0.95
		"snare":
			out.resize(int(RATE * 0.25))
			for i in out.size():
				var t := float(i) / RATE
				out[i] = (rng.randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.6 + sin(TAU * 190.0 * t) * exp(-t * 28.0) * 0.5)
		"hat":
			out.resize(int(RATE * 0.08))
			var prev := 0.0
			for i in out.size():
				var r := rng.randf_range(-1.0, 1.0)
				out[i] = (r - prev) * 0.45 * exp(-float(i) / RATE * 55.0)
				prev = r
		"clap":
			out.resize(int(RATE * 0.22))
			for i in out.size():
				var t := float(i) / RATE
				var env := exp(-t * 14.0) * 0.5
				for burst in [0.0, 0.012, 0.024]:
					if t >= burst and t < burst + 0.01:
						env = 0.9 * (1.0 - (t - burst) / 0.01)
				out[i] = rng.randf_range(-1.0, 1.0) * env * 0.6
		"sample":
			if sample.is_empty():
				return out
			var ratio := pow(2.0, (pitch - 60) / 12.0)
			var n := int(sample.size() / ratio)
			out.resize(n)
			for i in n:
				var pos := float(i) * ratio
				var i0 := int(pos)
				var i1 := mini(i0 + 1, sample.size() - 1)
				var fr := pos - i0
				out[i] = sample[i0] * (1.0 - fr) + sample[i1] * fr
		_:
			if Inst.is_instrument(type):
				return Inst.voice(type, pitch, maxi(64, len_frames))
			var release := int(RATE * 0.12)
			var n2 := maxi(64, len_frames) + release
			out.resize(n2)
			var freq := note_freq(pitch)
			var ph := 0.0
			var hold := maxi(64, len_frames)
			for i in n2:
				ph += freq / RATE
				var fr2: float = ph - floor(ph)
				var w := 0.0
				match type:
					"sine": w = sin(TAU * ph)
					"square": w = 0.6 if fr2 < 0.5 else -0.6
					"saw": w = 2.0 * fr2 - 1.0
					"triangle": w = 4.0 * absf(fr2 - 0.5) - 1.0
				var env := minf(1.0, float(i) / (RATE * 0.004))
				if i > hold:
					env *= maxf(0.0, 1.0 - float(i - hold) / release)
				out[i] = w * env * 0.35
	return out


## Renders the playlist (pattern_index < 0) or one pattern as interleaved stereo floats.
## Clips are [track, bar, pattern]. Each channel is rendered to its own mono buffer, run through its
## insert effects (ch["fx"]: lp / hp in Hz, echo in ms with echo_mix), then panned into the mix.
static func render(project: Dictionary, samples: Dictionary, pattern_index: int = -1) -> PackedFloat32Array:
	ensure_shape(project)
	var sf := step_frames(float(project["bpm"]))
	var chans: Array = project["channels"]
	var pats: Array = project["patterns"]
	var clips: Array = []   # [bar, pattern]
	if pattern_index >= 0:
		clips = [[0, pattern_index]]
	else:
		for c in project["clips"]:
			clips.append([int(c[1]), int(c[2])])
	var mix := PackedFloat32Array()
	if clips.is_empty():
		return mix
	var bars := 0
	for c in clips:
		bars = maxi(bars, int(c[0]) + 1)
	var total := bars * PATTERN_STEPS * sf + RATE
	mix.resize(total * 2)
	var any_solo := false
	for c in chans:
		if bool(c.get("solo", false)):
			any_solo = true
	var cache := {}      # the same note is only made once per render
	for ci in chans.size():
		var ch: Dictionary = chans[ci]
		if bool(ch.get("mute", false)):
			continue
		if any_solo and not bool(ch.get("solo", false)):
			continue
		var smp: PackedFloat32Array = samples.get(ci, PackedFloat32Array())
		var mono := PackedFloat32Array()
		mono.resize(total)
		var used := false
		for clip in clips:
			var pi := int(clip[1])
			if pi < 0 or pi >= pats.size():
				continue
			var pat: Dictionary = pats[pi]
			var base := int(clip[0]) * PATTERN_STEPS * sf
			var events: Array = []   # [step, pitch, length in steps, velocity 0..1]
			var row: Array = pat["steps"][ci]
			for s in PATTERN_STEPS:
				if s < row.size() and bool(row[s]):
					events.append([s, 60, 1, 1.0])
			for n in pat["notes"][ci]:
				var vel := float(n[3]) / 127.0 if (n as Array).size() > 3 else 0.8
				events.append([clampi(int(n[1]), 0, PATTERN_STEPS - 1), int(n[0]), maxi(1, int(n[2])), vel])
			for e in events:
				var start: int = base + int(e[0]) * sf
				var vkey := "%s:%d:%d:%d" % [String(ch["type"]), int(e[1]), int(e[2]), ci]
				if not cache.has(vkey):
					cache[vkey] = voice_samples(String(ch["type"]), int(e[1]), int(e[2]) * sf, smp, ch.get("plug", {}))
				var voice: PackedFloat32Array = cache[vkey]
				var m := mini(voice.size(), total - start)
				var vv := float(e[3])
				for i in m:
					mono[start + i] += voice[i] * vv
				used = true
		if not used:
			continue
		var fx: Dictionary = ch.get("fx", {})
		if float(fx.get("hp", 0.0)) > 0.0:
			mono = highpass(mono, 0, total, float(fx["hp"]))
		if float(fx.get("lp", 0.0)) > 0.0:
			mono = lowpass(mono, 0, total, float(fx["lp"]))
		if float(fx.get("echo", 0.0)) > 0.0:
			mono = echo(mono, 0, total - 1, float(fx["echo"]) / 1000.0, float(fx.get("echo_mix", 0.45)))
		var vol := float(ch.get("vol", 0.8))
		var ang := (float(ch.get("pan", 0.0)) + 1.0) * PI * 0.25
		var gl := cos(ang) * vol
		var gr := sin(ang) * vol
		for i in total:
			var v := mono[i]
			mix[i * 2] += v * gl
			mix[i * 2 + 1] += v * gr
	var master := float(project.get("master", 0.8))
	var peak := 0.0
	for i in mix.size():
		mix[i] *= master
		peak = maxf(peak, absf(mix[i]))
	if peak > 1.0:
		var k := 1.0 / peak
		for i in mix.size():
			mix[i] *= k
	return mix


static func to_mono(stereo: PackedFloat32Array) -> PackedFloat32Array:
	var n := int(stereo.size() / 2)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = (stereo[i * 2] + stereo[i * 2 + 1]) * 0.5
	return out


# --- WAV -------------------------------------------------------------------------------------------

static func pcm16(buf: PackedFloat32Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(buf.size() * 2)
	for i in buf.size():
		b.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	return b


static func to_stream(buf: PackedFloat32Array, stereo: bool) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = stereo
	s.data = pcm16(buf)
	return s


static func wav_file(buf: PackedFloat32Array, channels: int) -> PackedByteArray:
	var data := pcm16(buf)
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)    # "RIFF"
	h.encode_u32(4, 36 + data.size())
	h.encode_u32(8, 0x45564157)    # "WAVE"
	h.encode_u32(12, 0x20746D66)   # "fmt "
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)
	h.encode_u16(22, channels)
	h.encode_u32(24, RATE)
	h.encode_u32(28, RATE * channels * 2)
	h.encode_u16(32, channels * 2)
	h.encode_u16(34, 16)
	h.encode_u32(36, 0x61746164)   # "data"
	h.encode_u32(40, data.size())
	h.append_array(data)
	return h


## Reads PCM (8 / 16 / 24 / 32 bit) or float WAV bytes and returns {"samples": mono floats at 44100 Hz, "orig_rate": int}, or {}.
static func parse_wav(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {}
	var pos := 12
	var tag := 0
	var chans := 0
	var rate := 0
	var bits := 0
	var data_start := -1
	var data_len := 0
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := bytes.decode_u32(pos + 4)
		if id == "fmt ":
			tag = bytes.decode_u16(pos + 8)
			chans = bytes.decode_u16(pos + 10)
			rate = bytes.decode_u32(pos + 12)
			bits = bytes.decode_u16(pos + 22)
		elif id == "data":
			data_start = pos + 8
			data_len = mini(size, bytes.size() - data_start)
			break
		pos += 8 + size + (size & 1)
	if data_start < 0 or chans < 1 or bits < 8 or rate < 1000:
		return {}
	var width := int(bits / 8)
	var frames := int(data_len / (width * chans))
	var mono := PackedFloat32Array()
	mono.resize(frames)
	for f in frames:
		var acc := 0.0
		for c in chans:
			var o := data_start + (f * chans + c) * width
			var v := 0.0
			match bits:
				8:
					v = (float(bytes[o]) - 128.0) / 128.0
				16:
					v = bytes.decode_s16(o) / 32768.0
				24:
					var iv: int = bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16)
					if iv >= 0x800000:
						iv -= 0x1000000
					v = iv / 8388608.0
				32:
					v = bytes.decode_float(o) if tag == 3 else bytes.decode_s32(o) / 2147483648.0
			acc += v
		mono[f] = acc / chans
	if rate != RATE:
		mono = resample(mono, float(rate) / RATE)
	return {"samples": mono, "orig_rate": rate}


# --- Clip effects (each returns a new array; a..b is the frame range, b exclusive) --------------------

static func resample(arr: PackedFloat32Array, ratio: float) -> PackedFloat32Array:
	var n := int(arr.size() / maxf(0.01, ratio))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var pos := float(i) * ratio
		var i0 := mini(int(pos), arr.size() - 1)
		var i1 := mini(i0 + 1, arr.size() - 1)
		var fr := pos - int(pos)
		out[i] = arr[i0] * (1.0 - fr) + arr[i1] * fr
	return out


static func amplify(arr: PackedFloat32Array, a: int, b: int, gain: float) -> PackedFloat32Array:
	var out := arr.duplicate()
	for i in range(a, b):
		out[i] = clampf(out[i] * gain, -1.0, 1.0)
	return out


static func normalize(arr: PackedFloat32Array, a: int, b: int) -> PackedFloat32Array:
	var peak := 0.0
	for i in range(a, b):
		peak = maxf(peak, absf(arr[i]))
	if peak < 0.0001:
		return arr.duplicate()
	return amplify(arr, a, b, 0.98 / peak)


static func fade(arr: PackedFloat32Array, a: int, b: int, fade_in: bool) -> PackedFloat32Array:
	var out := arr.duplicate()
	var n := maxi(1, b - a)
	for i in range(a, b):
		var t := float(i - a) / n
		out[i] *= t if fade_in else 1.0 - t
	return out


static func reverse(arr: PackedFloat32Array, a: int, b: int) -> PackedFloat32Array:
	var out := arr.duplicate()
	for i in range(a, b):
		out[i] = arr[b - 1 - (i - a)]
	return out


static func invert(arr: PackedFloat32Array, a: int, b: int) -> PackedFloat32Array:
	var out := arr.duplicate()
	for i in range(a, b):
		out[i] = -out[i]
	return out


static func silence(arr: PackedFloat32Array, a: int, b: int) -> PackedFloat32Array:
	var out := arr.duplicate()
	for i in range(a, b):
		out[i] = 0.0
	return out


static func echo(arr: PackedFloat32Array, a: int, b: int, delay_s: float, decay: float) -> PackedFloat32Array:
	var d := maxi(1, int(delay_s * RATE))
	var out := arr.duplicate()
	if b >= arr.size():
		out.resize(arr.size() + d * 4)
	for i in range(a, b):
		for r in range(1, 5):
			var j := i + d * r
			if j < out.size():
				out[j] += arr[i] * pow(decay, r)
	for i in out.size():
		out[i] = clampf(out[i], -1.0, 1.0)
	return out


static func lowpass(arr: PackedFloat32Array, a: int, b: int, hz: float) -> PackedFloat32Array:
	var out := arr.duplicate()
	var rc := 1.0 / (TAU * maxf(20.0, hz))
	var dt := 1.0 / RATE
	var alpha := dt / (rc + dt)
	var y := arr[a] if a < arr.size() else 0.0
	for i in range(a, b):
		y += alpha * (arr[i] - y)
		out[i] = y
	return out


static func highpass(arr: PackedFloat32Array, a: int, b: int, hz: float) -> PackedFloat32Array:
	var low := lowpass(arr, a, b, hz)
	var out := arr.duplicate()
	for i in range(a, b):
		out[i] = arr[i] - low[i]
	return out


## Replaces a..b with a version played `factor` times faster (2.0 = twice as fast and shorter).
static func change_speed(arr: PackedFloat32Array, a: int, b: int, factor: float) -> PackedFloat32Array:
	var out := arr.slice(0, a)
	out.append_array(resample(arr.slice(a, b), factor))
	out.append_array(arr.slice(b))
	return out
