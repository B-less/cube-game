class_name Forming
extends RefCounted
## GPT's trial entry. The last part of the move now speeds up into place, so panels lock hard.
## Two wings peel off the cube, zip onto a growing chassis, then the lights
## click home. Everything is a function of time, so folding is the same shot
## played backwards. Only setup needs to inspect the parts or allocate tracks.

const CORE := Vector3(0, 0.55, 0)


class Track:
	var rest: Transform3D
	var start: Transform3D
	var shoulder: Vector3
	var hinge: Quaternion
	var start_scale: Vector3
	var first: float
	var rate: float


var _tracks: Array[Track] = []


## `rise` 1 builds from the ground up instead of front to back, for tall things.
func setup(parts: Array[Dictionary], rise := 0.0) -> void:
	_tracks.clear()
	for i in parts.size():
		var part := parts[i]
		var track := Track.new()
		track.rest = part.rest
		var p := track.rest.origin
		var side := signf(p.x)
		# Four columns and four rows, with as many layers as the kit needs.
		var layers := ceilf(parts.size() / 16.0)
		var cell := Vector3(0.06, 0.24 / layers, 0.06)
		var slot := Vector3(i % 4 - 1.5, floorf(i / 16.0) - (layers - 1.0) / 2.0,
				floori(i / 4.0) % 4 - 1.5)
		var scale: Vector3 = (cell * 0.94 / part.size).min(Vector3.ONE * 0.11)
		track.start_scale = scale
		track.start = Transform3D(Basis.from_scale(scale), CORE + cell * slot)

		# The frame spreads fore and aft. Matching left and right parts open
		# together, starting at the nose and racing back towards the camera.
		var wave := lerpf(clampf(0.5 - p.z / 4.7, 0.0, 1.0), clampf(p.y / 3.2, 0.0, 1.0), rise)
		var open := Vector3(side * 0.95, 0.65, signf(p.z) * 0.26)
		var turn := Quaternion(Vector3.BACK, -side * 1.12)
		var finish := 0.58 + 0.20 * wave
		var duration := 0.45
		match part.group:
			"frame":
				open = Vector3(side * 0.26, 0.20, p.z * 0.14)
				turn = Quaternion(Vector3.UP, side * 0.22)
				finish = 0.31 + 0.11 * wave
				duration = 0.31
			"wheel":
				open = Vector3(side * 1.25, 0.44, p.z * 0.25)
				turn = Quaternion(Vector3.RIGHT, 2.65)
				finish = 0.45 + 0.06 * wave
				duration = 0.39
			"glass":
				open = Vector3(side * 0.5, 1.05, p.z * 0.2)
				turn = Quaternion(Vector3.RIGHT, -0.72)
				finish = 0.79 + 0.09 * wave
			"light":
				open = Vector3(side * 0.40, 0.43, signf(p.z) * 0.92)
				turn = Quaternion(Vector3.UP, side * 0.6)
				finish = 0.91 + 0.09 * wave
				duration = 0.36
		if rise > 0.0: # legs first, head last, whatever the group
			finish = lerpf(finish, 0.30 + 0.60 * wave + finish * 0.10, rise)
			duration = minf(duration, finish)
		track.first = finish - duration
		track.rate = 1.0 / duration
		track.shoulder = p + open
		track.hinge = turn
		_tracks.append(track)


func pose(i: int, t: float) -> Transform3D:
	var k := _tracks[i]
	var q := (t - k.first) * k.rate
	if q <= 0.0:
		return k.start
	if q >= 1.0 or t >= 1.0:
		return k.rest
	# Slow briefly at full extension so the next pair can be seen behind it.
	var peel := smoothstep(0.0, 0.62, q)
	var seat := clampf((q - 0.62) / 0.38, 0.0, 1.0)
	seat = seat * seat * (1.6 - 0.6 * seat)
	var pos := k.start.origin.lerp(k.shoulder, peel).lerp(k.rest.origin, seat)
	var scale := k.start_scale.lerp(Vector3.ONE, smoothstep(0.0, 0.72, q))
	var rot := Quaternion.IDENTITY.slerp(k.hinge, peel)
	rot = rot.slerp(k.rest.basis.get_rotation_quaternion(), seat)
	return Transform3D(Basis(rot).scaled_local(scale), pos)
