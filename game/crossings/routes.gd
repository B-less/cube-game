extends RefCounted
## Routes use the exact edges the bridge and the vehicle simulation use.
## Each crossing can point along a road or across a roof.

const Downtown := preload("res://game/world/downtown.gd")

var title: String
var part: String
var prize: String
var colour: Color
var start: Vector3
var legs: Array[Dictionary]
var way: Vector3
var approach: Vector3
var radio: String
var reply: String


func _init(place: String, id: String, reward: String, tint: Color, gate: Vector3,
		spans: Array[Dictionary], line: String) -> void:
	title = place
	part = id
	prize = reward
	colour = tint
	start = gate
	legs = spans
	way = (legs[0].a - start).slide(Vector3.UP).normalized()
	approach = gate
	radio = line.get_slice("|", 0)
	reply = line.get_slice("|", 1)


static func build(map: WorldMap) -> Array:
	var spans := map.crossing_edges
	var deck := Downtown.DECK
	var terrace = new("Terraces", "bloom", "Bloom paint", Color("ff408c"),
		Vector3(69, 7.8, 57), [spans.terraces],
		"I marked the safe roofs in pink.|You found my shortcut.")
	terrace.approach = Vector3(69, 0, 92)
	var core = new("Core", "pulse", "Pulse tail lights", Color("caff36"),
		Vector3(-12, deck, 0), [{"a": Vector3(-18, deck, 0), "b": Vector3(-47, 25, 0)}],
		"My cube is trapped in the Core.|It splits the Core to send parts.")
	core.approach = Downtown.turn(0, Downtown.LIFT.x, Downtown.LIFT.y)
	return [
		new("Kilns", "forge", "Forge arms", Color("ff7216"),
			Vector3(-99, 0, 31), [spans.kilns],
			"I dropped my cube in a furnace.|It climbed out with these arms."),
		terrace,
		new("Spire", "swift", "Swift wing tips", Color("a47aff"),
			Vector3(116, 0, -69), [spans.spire],
			"I saw your cube from the tower.|It flashed back when I threw mine."),
		new("Port", "tide", "Tide wheels", Color("26e7ca"),
			Vector3(370.5, 0, 10), [spans.port_first, spans.port_last],
			"The tide took our only bridge.|My cube learned to build another."),
		new("Airfield", "jet", "Jet boosters", Color("ffcc31"),
			Vector3(-195, 0, -361), [spans.airfield],
			"I was flying parts to the Kilns.|My cube caught me when I fell."),
		core]
