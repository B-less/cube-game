class_name Seats
extends RefCounted
## Where a body sits or lies in each vehicle. Used for the player and for friends.

const SHOULDER := Vector3(-1.45, 6.75, -0.1) # where a friend stands on the robot


static func drive(runner: Runner, car: Vehicle, kind: String, since: float, dt: float) -> void:
	if kind != "bike":
		runner.grip(false, dt)
	match kind:
		"car":
			runner.transform = car.transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.86), Vector3(0.40, -0.10, -0.34))
			runner.visible = car.door.x > 0.0 or car.door.y > 0.0 # nobody can see in once the door is shut
		"bike":
			runner.visible = true
			runner.transform = car.transform * Transform3D(Basis.IDENTITY, car.info.seat)
			var grips: Array[Vector3] = []
			var pegs: Array[Vector3] = []
			for hand: float in [1.0, -1.0]:
				grips.append(car.bars * Vector3(hand * 0.33, 0.937, 0.36) - car.info.seat)
				pegs.append(Vector3(hand * 0.21, 0.51, -0.31) - car.info.seat)
			runner.grip(true, dt, grips, pegs)
		"glider": # lying in the cradle, head first
			runner.visible = true
			runner.transform = car.transform * Transform3D(Basis(Vector3.RIGHT, 1.45), Vector3(0, 0.78, -0.92))
		"robot":
			runner.visible = since < 0.1
			runner.transform = car.transform * Transform3D(Basis.IDENTITY, car.info.seat)
	runner.move(0.0, false, kind != "glider", dt)


## Beside the driver in the car, or on the robot's shoulder.
static func ride(runner: Runner, car: Vehicle, kind: String, dt: float) -> void:
	runner.grip(false, dt)
	runner.visible = kind == "robot"
	runner.transform = car.transform * Transform3D(Basis.IDENTITY, SHOULDER if kind == "robot" else Vector3(-0.40, 0.15, -0.36))
	runner.move(0.0, false, false, dt)
