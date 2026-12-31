class_name Parts
extends RefCounted
## Every part the player can win, which ones they own, and which ones are fitted.
## Also keeps the rest of the player's progress. This is the only save file to use.
##
## To add a part: put one line in CATALOG, then call `parts.win("its_id")` when the
## player earns it. It is saved, shows up in Cube Works, and is fitted straight away.
##   slot:   where it goes. Only one part per slot is fitted.
##   how:    shown in the shop until it is won.
##   price:  optional. Bought at Cube Works with bits, see game/bits.gd.
##   places: optional. Won by itself once this many places are found.
##   color / rim / light / push: what it changes. See `dress()` in vehicle.gd.
## A part with its own model shows that model itself: check `parts.fitted("wing") == "dock_wing"`.

signal changed

const SLOTS := {"runner": "Character", "paint": "Paint", "wheels": "Wheels", "wing": "Wing", "glow": "Glow", "engine": "Engine",
	"jets": "Jets", "lights": "Lights", "robot": "Robot", "glider": "Glider"}
const CATALOG := {
	"runner_relay": {"slot": "runner", "name": "Relay", "start": true}, # the first one is what a new player gets
	"runner_comet": {"slot": "runner", "name": "Comet", "start": true},
	"runner_suit": {"slot": "runner", "name": "Cube suit", "start": true},
	"paint_coral": {"slot": "paint", "name": "Coral", "start": true, "color": Color(0.60, 0.05, 0.03)},
	"paint_night": {"slot": "paint", "name": "Night", "places": 1, "color": Color(0.030, 0.034, 0.055)},
	"paint_aqua": {"slot": "paint", "name": "Docks aqua", "places": 3, "color": Color(0.0, 0.30, 0.36)},
	"paint_gold": {"slot": "paint", "name": "Kiln gold", "places": 5, "color": Color(0.72, 0.30, 0.02)},
	"paint_pink": {"slot": "paint", "name": "Terrace pink", "places": 7, "color": Color(0.70, 0.04, 0.26)},
	"paint_lime": {"slot": "paint", "name": "Core lime", "places": 10, "color": Color(0.32, 0.62, 0.02)},
	"paint_ice": {"slot": "paint", "name": "Ice", "price": 60, "color": Color(0.42, 0.62, 0.80)},
	"paint_sun": {"slot": "paint", "name": "Sun", "price": 60, "color": Color(0.95, 0.50, 0.02)},
	"paint_violet": {"slot": "paint", "name": "Deep violet", "price": 90, "color": Color(0.16, 0.03, 0.42)},
	"bloom": {"slot": "paint", "name": "Bloom", "how": "Cross at Terraces", "color": Color(1.0, 0.051, 0.262)},
	"wheels_steel": {"slot": "wheels", "name": "Steel", "start": true},
	"wheels_gold": {"slot": "wheels", "name": "Gold rims", "places": 2, "rim": Color(0.62, 0.36, 0.06), "light": Color(1.0, 0.45, 0.06)},
	"wheels_light": {"slot": "wheels", "name": "Light rims", "places": 6, "rim": Color(0.05, 0.06, 0.08), "light": Color(0.05, 0.85, 1.0)},
	"wheels_ember": {"slot": "wheels", "name": "Ember rims", "price": 120, "rim": Color(0.10, 0.03, 0.02), "light": Color(1.0, 0.18, 0.04)},
	"wheels_pearl": {"slot": "wheels", "name": "Pearl rims", "price": 150, "rim": Color(0.75, 0.72, 0.68), "light": Color(0.85, 0.92, 1.0)},
	"tide": {"slot": "wheels", "name": "Tide wheels", "how": "Cross at the port"},
	"sky_rims": {"slot": "wheels", "name": "Sky rims", "how": "Jump together on Robot at Spire", "rim": Color(0.26, 0.06, 0.47), "light": Color(1.0, 0.18, 0.63)},
	"wing_stock": {"slot": "wing", "name": "Street wing", "start": true},
	"dock_wing": {"slot": "wing", "name": "Dock Wing", "how": "Cross the Docks gap"},
	"glow_none": {"slot": "glow", "name": "No glow", "start": true},
	"glow_violet": {"slot": "glow", "name": "Violet glow", "places": 4, "light": Color(0.45, 0.25, 1.0)},
	"glow_lime": {"slot": "glow", "name": "Lime glow", "places": 9, "light": Color(0.55, 1.0, 0.08)},
	"glow_ember": {"slot": "glow", "name": "Ember glow", "price": 90, "light": Color(1.0, 0.22, 0.05)},
	"glow_ice": {"slot": "glow", "name": "Ice glow", "price": 90, "light": Color(0.15, 0.65, 1.0)},
	"link_glow": {"slot": "glow", "name": "Link glow", "how": "Drive over a friend's bridge at Docks", "light": Color(0.04, 0.95, 0.68)},
	"engine_stock": {"slot": "engine", "name": "Street engine", "start": true, "push": 1.0},
	"engine_turbo": {"slot": "engine", "name": "Turbo", "places": 8, "push": 1.3},
	"jets_none": {"slot": "jets", "name": "No jets", "start": true},
	"jet": {"slot": "jets", "name": "Jet boosters", "how": "Land the long jump"},
	"lights_stock": {"slot": "lights", "name": "Street lights", "start": true},
	"pulse": {"slot": "lights", "name": "Pulse tail lights", "how": "Dive off the Core"},
	"robot_stock": {"slot": "robot", "name": "Plain arms", "start": true},
	"forge": {"slot": "robot", "name": "Forge arms", "how": "Cross at Kilns"},
	"glider_stock": {"slot": "glider", "name": "Plain wing", "start": true},
	"swift": {"slot": "glider", "name": "Swift wing tips", "how": "Cross at Spire"},
}

var save_path := "" # empty: nothing is written, which is how the tests run
var owned := {}
var found := {} # names of the places found
var best := {} # quickest catch for each vehicle
var fresh := {} # won but not looked at in the shop yet
var settings := {"volume": 1.0, "look": 1.0, "chat": 1.0, "calm": 0.0}
var player := "" # the name friends see. Empty: they see the room colour, like "Coral"
var carried := 0 # bits in the pocket: half of them spill in a crash
var bank := 0 # bits kept safe at Cube Works
var _fitted := {}


func _init() -> void:
	for id: String in CATALOG:
		if CATALOG[id].get("start", false):
			owned[id] = true
			if not _fitted.has(CATALOG[id].slot):
				_fitted[CATALOG[id].slot] = id


func has(id: String) -> bool:
	return owned.has(id)


## How many parts have been won, and how many there are to win.
func score() -> Vector2i:
	var all := CATALOG.keys().filter(func(id: String) -> bool: return not CATALOG[id].get("start", false) and not CATALOG[id].has("price"))
	return Vector2i(all.filter(has).size(), all.size())


## Which part is in this slot now.
func fitted(slot: String) -> String:
	return _fitted.get(slot, "")


## The catalogue line of the part in this slot.
func info(slot: String) -> Dictionary:
	return CATALOG.get(fitted(slot), {})


## Give the player a part. Returns true if it is new to them.
func win(id: String, fit_it := true) -> bool:
	if owned.has(id) or not CATALOG.has(id):
		return false
	owned[id] = true
	fresh[id] = true
	if fit_it:
		_fitted[CATALOG[id].slot] = id
	save()
	changed.emit()
	return true


## Wear what a friend wears. For drawing them only, nothing is saved.
func copy_fit(other: Dictionary) -> void:
	for slot: Variant in other:
		var id: Variant = other[slot]
		if id is String and CATALOG.has(id) and CATALOG[id].slot == slot:
			owned[id] = true
			_fitted[slot] = id


## Pay with saved bits. Returns false if there are not enough.
func buy(id: String) -> bool:
	var price: int = CATALOG.get(id, {}).get("price", -1)
	if price < 0 or owned.has(id) or bank < price:
		return false
	bank -= price
	win(id)
	fresh.erase(id) # they are looking at it right now
	return true


## At Cube Works: everything carried is safe from now on. Returns how much that was.
func put_away() -> int:
	var n := carried
	if n > 0:
		bank += n
		carried = 0
		save()
	return n


func fit(id: String) -> void:
	if owned.has(id) and fitted(CATALOG[id].slot) != id:
		_fitted[CATALOG[id].slot] = id
		save()
		changed.emit()


## Remember a place. Returns the names of the parts won by finding it.
func find_place(place: String) -> PackedStringArray:
	var won := PackedStringArray()
	if found.has(place):
		return won
	found[place] = true
	for id: String in CATALOG:
		if CATALOG[id].has("places") and found.size() >= CATALOG[id].places and win(id, false):
			won.append(CATALOG[id].name)
	save()
	return won


## What to do to get a part, in a few words.
func how(id: String) -> String:
	var part: Dictionary = CATALOG[id]
	if part.has("places"):
		var left: int = part.places - found.size()
		return "Find %d more place%s" % [left, "" if left == 1 else "s"]
	if part.has("price"):
		return "%d bits" % part.price
	return part.get("how", "")


## Returns false if the phone could not write the file.
func save() -> bool:
	if save_path == "":
		return true
	var c := ConfigFile.new()
	c.load(save_path) # keep lines written by a newer version of the game
	c.set_value("progress", "owned", owned.keys())
	c.set_value("progress", "fitted", _fitted)
	c.set_value("progress", "found", found.keys())
	c.set_value("progress", "best", best)
	c.set_value("progress", "fresh", fresh.keys())
	c.set_value("progress", "settings", settings)
	c.set_value("progress", "player", player)
	c.set_value("progress", "bits", [carried, bank])
	# write next to it first, so a flat battery cannot destroy the old file
	if c.save(save_path + ".new") == OK and DirAccess.rename_absolute(save_path + ".new", save_path) == OK:
		return true
	push_warning("Could not save progress")
	return false


func load_file() -> void:
	var c := ConfigFile.new()
	if save_path == "" or c.load(save_path) != OK:
		return
	for id: Variant in _list(c, "owned"):
		if CATALOG.has(id):
			owned[id] = true
	for id: Variant in _list(c, "fresh"):
		if owned.has(id):
			fresh[id] = true
	for place: Variant in _list(c, "found"):
		found[str(place)] = true
	var on: Variant = c.get_value("progress", "fitted", {})
	if on is Dictionary:
		for slot: Variant in on:
			if owned.has(on[slot]) and CATALOG[on[slot]].slot == slot:
				_fitted[slot] = on[slot]
	var times: Variant = c.get_value("progress", "best", {})
	if times is Dictionary:
		best = times
	var bits: Variant = c.get_value("progress", "bits", [])
	if bits is Array and bits.size() == 2 and bits[0] is int and bits[1] is int:
		carried = clampi(bits[0], 0, 9999999)
		bank = clampi(bits[1], 0, 9999999)
	player = Friend.clean_name(c.get_value("progress", "player", ""))
	var chosen: Variant = c.get_value("progress", "settings", {})
	if chosen is Dictionary:
		for key: String in settings:
			if chosen.get(key) is float:
				settings[key] = clampf(chosen[key], 0.0, 2.0)
	changed.emit()


## Parts won before there was one save file for everything.
func import_old(path: String) -> void:
	var c := ConfigFile.new()
	if c.load(path) == OK and c.has_section("parts"):
		for id: String in c.get_section_keys("parts"):
			if c.get_value("parts", id) is bool and c.get_value("parts", id):
				win(id)


func _list(c: ConfigFile, key: String) -> Array:
	var v: Variant = c.get_value("progress", key, [])
	return v if v is Array else []
