class_name Sounds
extends Node
## Real recordings from assets/sounds (tools/make_sounds.py), several takes of most.
## The engines and the wind while driving are worked out in code: the owner likes them as they are.

const RATE := 22050
const FOLDER := "res://assets/sounds/"

var dirt := false # steps crunch: set on the Breakfield
var _clips := {} # name -> its takes
var _last := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _engine := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _field := AudioStreamPlayer.new() # the wind over the Breakfield
var _flames := AudioStreamPlayer.new()
var _far := 6.0


func _ready() -> void:
	for file in ResourceLoader.list_directory(FOLDER):
		var name_ := file.get_basename()
		var cut := name_.rfind("_")
		if cut > 0:
			var id := name_.substr(0, cut)
			if not _clips.has(id):
				_clips[id] = []
			_clips[id].append(load(FOLDER + file))
	for pair: Array in [[_field, "wind"], [_flames, "fire"]]:
		var stream: AudioStreamWAV = load(FOLDER + pair[1] + ".wav")
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate) - 1
		pair[0].stream = stream
		pair[0].volume_db = -60.0
		add_child(pair[0])
	for i in 24:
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
	if id == "step" and dirt:
		id = "dirt"
	var takes: Array = _clips[id]
	var k := randi() % takes.size()
	if takes.size() > 1 and k == _last.get(id, -1): # never the same one twice
		k = (k + 1) % takes.size()
	_last[id] = k
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = takes[k]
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


## The Breakfield round the player: wind, a fire when one is near, and a war somewhere else.
func field(on: bool, fire: float, dt: float) -> void:
	dirt = on
	if on and not _field.playing:
		_field.play()
		_flames.play()
	elif not on and _field.playing and _field.volume_db < -58.0:
		_field.stop()
		_flames.stop()
	if not _field.playing:
		return
	_field.volume_db = lerpf(_field.volume_db, -19.0 if on else -60.0, 1.0 - exp(-2.0 * dt))
	_flames.volume_db = lerpf(_flames.volume_db, clampf(-9.0 - fire * 1.1, -60.0, -9.0) if on else -60.0, 1.0 - exp(-4.0 * dt))
	_far -= dt
	if on and _far <= 0.0:
		_far = randf_range(3.5, 11.0)
		play("far", randf_range(-17.0, -8.0), randf_range(0.85, 1.1))
