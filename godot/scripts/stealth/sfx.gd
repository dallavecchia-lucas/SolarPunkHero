class_name Sfx
extends Node
## Placeholder audio, synthesised at startup — no files to ship or license.
##
## Enough to carry the feel the spec asks for: the heavy low-end thud on every
## successful CQC swipe, a clank for the lure, the radio squelch, the klaxon,
## footfalls whose loudness IS the noise ring. Everything is mono 16-bit at
## 22 kHz, built sample by sample from sines and noise.

const RATE := 22050

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _loops := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 99
	_streams["thud"] = _make(0.42, func(t: float) -> float:
		var env := exp(-t * 9.0)
		var f := 46.0 + 70.0 * exp(-t * 28.0)
		return (sin(TAU * f * t) * 0.95 + _noise() * 0.25 * exp(-t * 60.0)) * env)
	_streams["whoosh"] = _make(0.28, func(t: float) -> float:
		var env := sin(PI * t / 0.28)
		return _noise() * env * 0.35)
	_streams["clank"] = _make(0.5, func(t: float) -> float:
		var env := exp(-t * 7.0)
		return (sin(TAU * 523.0 * t) * 0.5 + sin(TAU * 1311.0 * t) * 0.35
			+ sin(TAU * 2177.0 * t) * 0.2 + _noise() * 0.3 * exp(-t * 80.0)) * env * 0.6)
	_streams["radio"] = _make(0.35, func(t: float) -> float:
		var beep := sin(TAU * 1240.0 * t) * (1.0 if t < 0.12 else 0.0)
		return (beep * 0.3 + _noise() * 0.25 * (1.0 if t > 0.1 else 0.3)) * (1.0 - t / 0.35))
	_streams["alarm"] = _make(1.0, func(t: float) -> float:
		var f := 620.0 if fmod(t, 0.5) < 0.25 else 470.0
		return signf(sin(TAU * f * t)) * 0.16)
	_streams["zap"] = _make(0.4, func(t: float) -> float:
		var f := 900.0 * exp(-t * 6.0) + 120.0
		return (signf(sin(TAU * f * t)) * 0.2 + _noise() * 0.2) * exp(-t * 6.0))
	_streams["chime"] = _make(0.5, func(t: float) -> float:
		return (sin(TAU * 784.0 * t) + sin(TAU * 1175.0 * t) * 0.6) * exp(-t * 6.0) * 0.25)
	_streams["fail"] = _make(0.5, func(t: float) -> float:
		return signf(sin(TAU * 98.0 * t)) * 0.22 * exp(-t * 3.0))
	_streams["door"] = _make(0.9, func(t: float) -> float:
		var env := exp(-t * 3.5)
		return (sin(TAU * 38.0 * t) * 0.8 + _noise() * 0.3) * env)
	_streams["step"] = _make(0.09, func(t: float) -> float:
		return _noise() * exp(-t * 70.0) * 0.6)
	_streams["step_metal"] = _make(0.18, func(t: float) -> float:
		return (sin(TAU * 1650.0 * t) * 0.4 + _noise() * 0.4) * exp(-t * 35.0))
	_streams["step_water"] = _make(0.2, func(t: float) -> float:
		return _noise() * sin(PI * t / 0.2) * 0.45)
	_streams["hum"] = _make(2.0, func(t: float) -> float:
		return (sin(TAU * 55.0 * t) * 0.5 + sin(TAU * 110.0 * t) * 0.2 + _noise() * 0.06) * 0.25)
	for key in ["alarm", "hum"]:
		var s: AudioStreamWAV = _streams[key]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = s.data.size() / 2

	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _make(seconds: float, f: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := clampf(f.call(float(i) / RATE), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func play(key: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(key):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _streams[key]
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


func loop(key: String, on: bool, db: float = 0.0) -> void:
	if on and not _loops.has(key):
		var p := AudioStreamPlayer.new()
		p.stream = _streams[key]
		p.volume_db = db
		add_child(p)
		p.play()
		_loops[key] = p
	elif not on and _loops.has(key):
		(_loops[key] as AudioStreamPlayer).queue_free()
		_loops.erase(key)
