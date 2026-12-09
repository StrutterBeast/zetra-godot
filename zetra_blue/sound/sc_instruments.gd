@tool
extends RefCounted
## SoundCraft's built-in instruments (the "Plugin database" of keys, strings and synths).
## Each one is made from scratch by sound synthesis; nothing is sampled and nothing comes from another program.
## voice(type, pitch, hold) returns one note as mono floats at 44100 Hz: `hold` frames while the key is down,
## then the instrument's own release. Instruments that ring (piano, bells, plucks) go on after `hold`.

const RATE := 44100
const TYPES: Array[String] = ["piano", "epiano", "organ", "bass", "strings", "pluck", "bell", "lead", "pad"]
const LABELS := {
	"piano": "Grand piano", "epiano": "Electric piano", "organ": "Drawbar organ", "bass": "Synth bass",
	"strings": "String ensemble", "pluck": "Plucked string (guitar)", "bell": "Glass bell", "lead": "Synth lead", "pad": "Warm pad",
}
## Instruments that keep sounding while the key is held (the others fade by themselves).
const SUSTAINED: Array[String] = ["organ", "bass", "strings", "lead", "pad"]


static func is_instrument(type: String) -> bool:
	return TYPES.has(type)


static func freq(pitch: int) -> float:
	return 440.0 * pow(2.0, (float(pitch) - 69.0) / 12.0)


static func voice(type: String, pitch: int, hold: int) -> PackedFloat32Array:
	match type:
		"piano":
			return _piano(pitch, hold)
		"epiano":
			return _epiano(pitch, hold)
		"organ":
			return _organ(pitch, hold)
		"bass":
			return _bass(pitch, hold)
		"strings":
			return _strings(pitch, hold)
		"pluck":
			return _pluck(pitch, hold)
		"bell":
			return _bell(pitch, hold)
		"lead":
			return _lead(pitch, hold)
		"pad":
			return _pad(pitch, hold)
	return PackedFloat32Array()


## Fade after the key is released: 1 while held, then dropping off over `rel_s` seconds.
static func _release(i: int, hold: int, rel_s: float) -> float:
	if i <= hold:
		return 1.0
	return exp(-float(i - hold) / (float(RATE) * rel_s))


static func _piano(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := clampi(hold + int(RATE * 0.3), int(RATE * 0.7), int(RATE * 4.0))
	var out := PackedFloat32Array()
	out.resize(n)
	var parts := 7
	var b := 0.00015 + float(pitch) / 127.0 * 0.0006           # strings are slightly stiff: overtones run a little sharp
	var cs := PackedFloat64Array()
	var sn := PackedFloat64Array()
	var xs := PackedFloat64Array()
	var ys := PackedFloat64Array()
	var am := PackedFloat64Array()
	var dc := PackedFloat64Array()
	for k in range(parts):
		var h := float(k + 1)
		var fk := f0 * h * sqrt(1.0 + b * h * h)
		var d := TAU * fk / RATE
		cs.append(cos(d))
		sn.append(sin(d))
		xs.append(1.0)
		ys.append(0.0)
		var a := (1.0 / pow(h, 1.1)) * (1.0 - 0.06 * float(k))
		am.append(0.0 if fk > RATE * 0.45 else a)
		var rate_s := maxf(0.6, 1.1 + float(pitch - 48) * 0.018 + float(k) * 0.9)   # higher partials and notes die faster
		dc.append(exp(-rate_s / RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + pitch
	for i in range(n):
		var s := 0.0
		for k in range(parts):
			var x := xs[k]
			var y := ys[k]
			s += y * am[k]
			xs[k] = x * cs[k] - y * sn[k]
			ys[k] = y * cs[k] + x * sn[k]
			am[k] *= dc[k]
		var env := minf(1.0, float(i) / (RATE * 0.002)) * _release(i, hold, 0.08)
		var hammer := 0.0
		if i < 300:
			hammer = rng.randf_range(-1.0, 1.0) * exp(-float(i) / 60.0) * 0.12
		out[i] = (s * 0.55 + hammer) * env * 0.5
	return out


static func _epiano(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := clampi(hold + int(RATE * 0.3), int(RATE * 0.6), int(RATE * 3.0))
	var out := PackedFloat32Array()
	out.resize(n)
	var d := TAU * f0 / RATE
	var cp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		cp += d
		var idx := 1.4 * exp(-t * 4.0) + 0.18
		var s := sin(cp + idx * sin(cp)) * exp(-t * 1.5)
		var tine := sin(cp * 7.0) * exp(-t * 10.0) * 0.12
		var env := minf(1.0, float(i) / (RATE * 0.002)) * _release(i, hold, 0.12)
		out[i] = (s * 0.55 + tine) * env * 0.5
	return out


static func _organ(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := hold + int(RATE * 0.06)
	var out := PackedFloat32Array()
	out.resize(n)
	var mult := [0.5, 1.0, 2.0, 3.0, 4.0, 6.0, 8.0]
	var amp := [0.5, 1.0, 0.7, 0.45, 0.35, 0.22, 0.15]
	for i in range(n):
		var t := float(i) / RATE
		var cp := TAU * f0 * t
		var s := 0.0
		for k in range(mult.size()):
			if f0 * float(mult[k]) < RATE * 0.45:
				s += sin(cp * float(mult[k])) * float(amp[k])
		var trem := 1.0 + 0.05 * sin(TAU * 6.2 * t)
		var env := minf(1.0, float(i) / (RATE * 0.004)) * _release(i, hold, 0.03)
		out[i] = s / 3.4 * trem * env * 0.45
	return out


static func _bass(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := hold + int(RATE * 0.1)
	var out := PackedFloat32Array()
	out.resize(n)
	var p := 0.0
	var y := 0.0
	for i in range(n):
		var t := float(i) / RATE
		p += f0 / RATE
		var saw := 2.0 * (p - floorf(p)) - 1.0
		var sub := sin(TAU * p * 0.5)
		var fc := 180.0 + 2400.0 * exp(-t * 8.0)
		var a := 1.0 - exp(-TAU * fc / RATE)
		y += a * (saw * 0.6 + sub * 0.8 - y)
		var env := minf(1.0, float(i) / (RATE * 0.003)) * (0.75 + 0.25 * exp(-t * 6.0)) * _release(i, hold, 0.05)
		out[i] = y * env * 0.5
	return out


static func _strings(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := hold + int(RATE * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	var det := [0.9925, 0.997, 1.003, 1.0075]
	var ph := [0.0, 0.25, 0.5, 0.75]
	var y := 0.0
	var a := 1.0 - exp(-TAU * 2800.0 / RATE)
	for i in range(n):
		var t := float(i) / RATE
		var vib := 1.0 + 0.003 * sin(TAU * 5.2 * t) * minf(1.0, t / 0.4)
		var s := 0.0
		for k in range(4):
			ph[k] = float(ph[k]) + f0 * float(det[k]) * vib / RATE
			s += 2.0 * (float(ph[k]) - floorf(float(ph[k]))) - 1.0
		y += a * (s * 0.25 - y)
		var env := minf(1.0, t / 0.12) * _release(i, hold, 0.28)
		out[i] = y * env * 0.5
	return out


static func _pad(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := hold + int(RATE * 0.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var det := [0.996, 1.0, 1.004]
	var ph := [0.0, 0.33, 0.66]
	var y := 0.0
	var a := 1.0 - exp(-TAU * 1600.0 / RATE)
	for i in range(n):
		var t := float(i) / RATE
		var s := 0.0
		for k in range(3):
			ph[k] = float(ph[k]) + f0 * float(det[k]) / RATE
			var fr := float(ph[k]) - floorf(float(ph[k]))
			s += (4.0 * absf(fr - 0.5) - 1.0) * 0.7 + sin(TAU * float(ph[k])) * 0.3
		s += sin(TAU * float(ph[1]) * 0.5) * 0.5
		y += a * (s / 3.0 - y)
		var env := minf(1.0, t / 0.35) * _release(i, hold, 0.5)
		out[i] = y * env * 0.5
	return out


## Plucked string: a burst of noise circulating through a short delay that loses a little each pass.
static func _pluck(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := clampi(hold + int(RATE * 0.15), int(RATE * 0.8), int(RATE * 3.0))
	var out := PackedFloat32Array()
	out.resize(n)
	var period := maxi(2, int(float(RATE) / f0))
	var buf := PackedFloat32Array()
	buf.resize(period)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337 + pitch
	for i in range(period):
		buf[i] = rng.randf_range(-1.0, 1.0)
	for i in range(1, period):
		buf[i] = 0.5 * buf[i] + 0.5 * buf[i - 1]
	var damp := 0.996 + 0.0035 * (1.0 - clampf(f0 / 2000.0, 0.0, 1.0))
	var idx := 0
	for i in range(n):
		var y := buf[idx]
		var nxt := buf[(idx + 1) % period]
		buf[idx] = 0.5 * (y + nxt) * damp
		idx = (idx + 1) % period
		out[i] = y * _release(i, hold, 0.12) * 0.55
	return out


static func _bell(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := clampi(hold + int(RATE * 0.3), int(RATE * 1.2), int(RATE * 3.5))
	var out := PackedFloat32Array()
	out.resize(n)
	var d := TAU * f0 / RATE
	var cp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		cp += d
		var idx := 2.6 * exp(-t * 3.0)
		var s := sin(cp + idx * sin(cp * 3.5)) * exp(-t * 1.7)
		s += 0.35 * sin(cp * 2.0) * exp(-t * 3.2) + 0.2 * sin(cp * 5.4) * exp(-t * 5.0)
		var env := minf(1.0, float(i) / (RATE * 0.001)) * _release(i, hold, 0.4)
		out[i] = s * env * 0.4
	return out


static func _lead(pitch: int, hold: int) -> PackedFloat32Array:
	var f0 := freq(pitch)
	var n := hold + int(RATE * 0.15)
	var out := PackedFloat32Array()
	out.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	var y := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var vib := 1.0 + 0.004 * sin(TAU * 5.6 * t) * clampf((t - 0.15) / 0.3, 0.0, 1.0)
		p1 += f0 * 0.996 * vib / RATE
		p2 += f0 * 1.004 * vib / RATE
		var s := (2.0 * (p1 - floorf(p1)) - 1.0) + (2.0 * (p2 - floorf(p2)) - 1.0) + (0.5 if (p1 - floorf(p1)) < 0.5 else -0.5)
		var fc := 1200.0 + 4200.0 * exp(-t * 5.0)
		var a := 1.0 - exp(-TAU * fc / RATE)
		y += a * (s * 0.33 - y)
		var env := minf(1.0, float(i) / (RATE * 0.006)) * _release(i, hold, 0.12)
		out[i] = y * env * 0.45
	return out
