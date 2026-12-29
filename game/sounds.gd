class_name Sounds
extends Node
## Every sound is worked out in code when the game starts. No sound files.

const RATE := 22050

var _clips := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _engine := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()


func _ready() -> void:
	_clips["flyby"] = _make(0.22, func(t: float, n: float) -> float: return (n * 0.68 + 0.13 * sin(TAU * (1400.0 - 2300.0*t)*t)) * sin(PI*t/0.22))
	_clips["throw"] = _make(0.34, func(t: float, n: float) -> float: return n * 0.5 * sin(PI * t / 0.34) + sin(TAU * (260.0 + 900.0 * t) * t) * 0.18 * exp(-t * 6.0))
	_clips["burst"] = _make(0.7, func(t: float, n: float) -> float: return sin(TAU * (92.0 - 40.0 * t) * t) * 0.8 * exp(-t * 5.0) + n * 0.4 * exp(-t * 11.0))
	_clips["click"] = _make(0.09, func(t: float, n: float) -> float: return (sin(TAU * 1250.0 * t) * 0.35 + sin(TAU * 2890.0 * t) * 0.25 + n * 0.5) * exp(-t * 62.0))
	_clips["lock"] = _make(0.5, func(t: float, n: float) -> float: return (sin(TAU * 74.0 * t) * 0.9 + sin(TAU * 410.0 * t) * 0.25) * exp(-t * 9.0) + n * 0.5 * exp(-t * 45.0))
	_clips["land"] = _make(0.4, func(t: float, n: float) -> float: return sin(TAU * (70.0 - 50.0 * t) * t) * 0.9 * exp(-t * 9.0) + n * 0.25 * exp(-t * 20.0))
	_clips["door"] = _make(0.22, func(t: float, n: float) -> float: return sin(TAU * 118.0 * t) * 0.7 * exp(-t * 22.0) + n * 0.4 * exp(-t * 60.0))
	_clips["fold"] = _make(0.8, func(t: float, n: float) -> float: return n * 0.35 * sin(PI * t / 0.8) + sin(TAU * (620.0 - 520.0 * t) * t) * 0.16)
	_clips["catch"] = _make(0.2, func(t: float, n: float) -> float: return sin(TAU * 880.0 * t) * 0.35 * exp(-t * 18.0) + n * 0.3 * exp(-t * 50.0))
	_clips["step"] = _make(0.07, func(t: float, n: float) -> float: return n * 0.28 * exp(-t * 55.0))
	_clips["found"] = _make(0.9, func(t: float, _n: float) -> float: return (sin(TAU * 523.0 * t) + sin(TAU * 659.0 * maxf(0.0, t - 0.1)) + sin(TAU * 784.0 * maxf(0.0, t - 0.2))) * 0.16 * exp(-t * 3.5))
	_clips["bit"] = _make(0.32, func(t: float, _n: float) -> float: return (sin(TAU * 1046.0 * t) * 0.34 + sin(TAU * 2093.0 * t) * 0.16 + sin(TAU * 3150.0 * t) * 0.06) * exp(-t * 13.0))
	_clips["crash"] = _make(1.0, func(t: float, n: float) -> float: return n * 0.9 * exp(-t * 6.0) + sin(TAU * (60.0 - 25.0 * t) * t) * 0.8 * exp(-t * 6.0) + sin(TAU * 1730.0 * t) * sin(TAU * 11.0 * t) * 0.12 * exp(-t * 4.0))
	_clips["shot_snap"] = _make(0.16, func(t: float, n: float) -> float: return sin(TAU * (900.0 - 3600.0 * t) * t) * 0.5 * exp(-t * 24.0) + n * 0.55 * exp(-t * 48.0))
	_clips["shot_scatter"] = _make(0.5, func(t: float, n: float) -> float: return n * 1.0 * exp(-t * 13.0) + sin(TAU * (120.0 - 90.0 * t) * t) * 0.8 * exp(-t * 12.0))
	_clips["shot_needle"] = _make(0.9, func(t: float, n: float) -> float: return sin(TAU * (1500.0 * exp(-t * 7.0) + 70.0) * t) * 0.55 * exp(-t * 5.5) + n * 0.6 * exp(-t * 20.0))
	_clips["shot_shard"] = _make(0.2, func(t: float, n: float) -> float: return signf(sin(TAU * (520.0 - 1300.0 * t) * t)) * 0.22 * exp(-t * 17.0) + n * 0.25 * exp(-t * 40.0))
	_clips["swing"] = _make(0.35, func(t: float, n: float) -> float: return n * 0.6 * sin(PI * t / 0.35) * sin(PI * t / 0.35))
	_clips["slam"] = _make(0.6, func(t: float, n: float) -> float: return sin(TAU * (88.0 - 60.0 * t) * t) * 1.0 * exp(-t * 8.0) + n * 0.55 * exp(-t * 22.0))
	_clips["shard"] = _make(0.6, func(t: float, n: float) -> float: return (sin(TAU * 1870.0 * t) * 0.22 + sin(TAU * 2630.0 * t) * 0.16 + sin(TAU * 3410.0 * t) * 0.1) * exp(-t * 9.0) + n * 0.6 * exp(-t * 11.0))
	_clips["hurt"] = _make(0.18, func(t: float, n: float) -> float: return sin(TAU * (210.0 - 500.0 * t) * t) * 0.7 * exp(-t * 18.0) + n * 0.3 * exp(-t * 35.0))
	_clips["portal"] = _make(1.1, func(t: float, n: float) -> float: return (sin(TAU * (180.0 + 520.0 * t) * t) * 0.3 + sin(TAU * (270.0 + 780.0 * t) * t) * 0.2 + n * 0.25) * sin(PI * t / 1.1))
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	var hum := _make(0.5, func(t: float, n: float) -> float:
		var v := 0.0
		for h: Array in [[1, 0.5], [2, 0.34], [3, 0.22], [4, 0.2], [6, 0.12], [8, 0.07]]:
			v += sin(TAU * 44.0 * h[0] * t + h[0]) * h[1]
		return v * 0.55 + n * 0.02)
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = hum.data.size() / 2
	_engine.stream = hum
	_engine.volume_db = -60.0
	add_child(_engine)
	var air := _make(1.5, func(_t: float, n: float) -> float: return n * 0.4)
	air.loop_mode = AudioStreamWAV.LOOP_FORWARD
	air.loop_end = air.data.size() / 2
	_wind.stream = air
	_wind.volume_db = -60.0
	_wind.pitch_scale = 0.35
	add_child(_wind)


func _make(seconds: float, wave: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var smooth := 0.0
	for i in n:
		smooth = lerpf(smooth, randf_range(-1.0, 1.0), 0.45)
		data.encode_s16(i * 2, int(clampf(wave.call(float(i) / RATE, smooth * 1.6), -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s


func play(id: String, db := 0.0, pitch := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _clips[id]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func motor(on: bool, speed: float, gas: float, dt: float, note := 1.0) -> void:
	if on and not _engine.playing:
		_engine.play()
		_wind.play()
	var gear := fmod(speed / 46.0 * 4.0, 1.0)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, (0.8 + gear * 0.9 + speed * 0.014) * note, 1.0 - exp(-12.0 * dt))
	_engine.volume_db = lerpf(_engine.volume_db, (-15.0 + gas * 6.0) if on else -60.0, 1.0 - exp(-8.0 * dt))
	_wind.volume_db = lerpf(_wind.volume_db, (-40.0 + minf(speed, 46.0) * 0.5) if on else -60.0, 1.0 - exp(-4.0 * dt))
