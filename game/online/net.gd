class_name Net
extends Node
## The line to the room server (server/src/worker.js). Knows about rooms and players,
## nothing about the game. Works while the game is paused, so nobody drops out.

signal joined # we have a seat: `id` and `here` are set
signal refused(why: String) # room, full, old, net
signal ended # the line is lost for good
signal came(id: int)
signal left(id: int)
signal moved(id: int, bytes: PackedByteArray)
signal told(id: int, message: Dictionary)

enum State { OFF, CALLING, IN, AGAIN }

const ADDRESS := "wss://cube-game.b-less.workers.dev"
const VERSION := 1 # raise it when phones with different versions cannot play together
const SEATS := 4 # in one room. On a shared map 0 to 3 are the first room, 4 to 7 the second, ...
const LETTERS := "BCDFGHJKLMNPQRSTVWXZ"
const PING := 3.0
const DEAF := 9.0 # hearing nothing for this long means the signal is gone
const PATIENCE := 25.0 # how long to keep trying after the line drops

var address := ADDRESS
var state := State.OFF
var code := ""
var id := -1
var here: Array[int] = []
var open := false # an open room shares its map with up to three other rooms, see worker.js
var lag := 0.0 # tests only: seconds added to everything that comes in
var jitter := 0.0

var _line: WebSocketPeer
var _how := ""
var _key := ""
var _t := 0.0
var _lost_t := 0.0
var _tries := 0
var _ping_t := 0.0
var _quiet := 0.0
var _why := ""
var _late: Array = [] # [when, message], for the tests


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func make(p_open := false) -> void:
	_tries = 0
	open = p_open
	_make()


func _make() -> void:
	code = ""
	for i in 4:
		code += LETTERS[randi() % LETTERS.length()]
	_call_up("make")


func join(p_code: String) -> void:
	code = p_code
	open = false # the server says so if it is
	_call_up("join")


func leave() -> void:
	if state == State.IN: # the server frees the seat at once; a closed line alone can take a while to be noticed
		tell({"t": "bye"})
	state = State.OFF
	if _line != null:
		_line.close(1000, "bye")
		_line = null
	here.clear()
	id = -1
	code = ""
	open = false


func is_in() -> bool:
	return state == State.IN


const BUNDLE := 0.15 # seconds
const CALM := 30 # messages in one second, then positions wait. The server closes the line at 40.

var sent := 0 # in this second
var _second := 0.0
var _parcels := {} # player, -1 for all -> messages waiting
var _parcel_t := 0.0


## For things that happen many times a second, such as shots. They travel together, a few
## times a second, and arrive as if each had been sent with tell().
func post(message: Dictionary, to := -1) -> void:
	if state != State.IN:
		return
	if not _parcels.has(to):
		_parcels[to] = []
	_parcels[to].append(message)


func _deliver(dt: float) -> void:
	_second += dt
	if _second >= 1.0:
		_second = 0.0
		sent = 0
	_parcel_t += dt
	if _parcel_t < BUNDLE:
		return
	_parcel_t = 0.0
	for to: int in _parcels:
		var lot := []
		var size := 0
		for m: Dictionary in _parcels[to]:
			var more := JSON.stringify(m).length() + 1
			if size + more > 1000: # the server takes 1200 letters at a time
				tell({"t": "lot", "m": lot}, to)
				lot = []
				size = 0
			lot.append(m)
			size += more
		if not lot.is_empty():
			tell({"t": "lot", "m": lot}, to)
	_parcels.clear()


func send(bytes: PackedByteArray) -> void:
	# when the line is slow, skip positions instead of queueing old ones
	if state == State.IN and _line.get_ready_state() == WebSocketPeer.STATE_OPEN and _line.get_current_outbound_buffered_amount() < 2000 and sent < CALM:
		sent += 1
		_line.send(bytes, WebSocketPeer.WRITE_MODE_BINARY)


## Only to the player's own room, also on a shared map. For anything people typed.
func tell_team(message: Dictionary) -> void:
	message.team = true
	tell(message)


## Do these two sit in the same room?
static func together(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a / SEATS == b / SEATS


func tell(message: Dictionary, to := -1) -> void:
	if state == State.IN and _line.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if to >= 0:
			message.to = to
		sent += 1
		_line.send_text(JSON.stringify(message))


func _call_up(how: String) -> void:
	_how = how
	_why = ""
	_t = 0.0
	if how != "back":
		state = State.CALLING
	_line = WebSocketPeer.new()
	_line.handshake_headers = PackedStringArray(["User-Agent: cube-game"])
	var url := "%s/room/%s?how=%s&v=%d&w=1" % [address, code, how, VERSION]
	if open:
		url += "&open=1"
	if how == "back":
		url += "&id=%d&key=%s" % [id, _key]
	if _line.connect_to_url(url) != OK:
		_line = null


func _process(dt: float) -> void:
	_deliver(dt)
	if state == State.OFF:
		return
	_t += dt
	if state == State.AGAIN:
		_lost_t += dt
		if _lost_t > PATIENCE:
			leave()
			ended.emit()
			return
	if _line == null:
		if state == State.AGAIN and _t > 1.5:
			_call_up("back")
		elif state == State.CALLING:
			_fail("net")
		return
	_line.poll()
	while _line != null and _line.get_available_packet_count() > 0:
		var packet := _line.get_packet()
		_quiet = 0.0
		var message: Variant = packet.get_string_from_utf8() if _line.was_string_packet() else packet
		if lag > 0.0 and state == State.IN:
			var due: float = Time.get_ticks_msec() / 1000.0 + lag + randf() * jitter
			if not _late.is_empty():
				due = maxf(due, _late.back()[0]) # the line keeps its order
			_late.append([due, message])
		else:
			_hear(message)
	while not _late.is_empty() and _late[0][0] <= Time.get_ticks_msec() / 1000.0:
		_hear(_late.pop_front()[1])
	if _line == null:
		return
	if state == State.IN:
		_ping_t += dt
		_quiet += dt
		if _ping_t > PING and _line.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ping_t = 0.0
			_line.send_text("ping")
	var now := _line.get_ready_state()
	if now == WebSocketPeer.STATE_CLOSED:
		var number := _line.get_close_code()
		_line = null
		if _why == "":
			_why = {4004: "room", 4001: "full", 4002: "old", 4009: "taken"}.get(number, "net")
		_dropped()
	elif state == State.IN and (now == WebSocketPeer.STATE_CLOSING or _quiet > DEAF):
		_line = null
		_dropped()
	elif state != State.IN and _t > 9.0: # no answer
		_line.close()
		_line = null
		_why = "net"
		_dropped()


func _dropped() -> void:
	match state:
		State.CALLING:
			if _why == "taken" and _tries < 6:
				_tries += 1
				_make()
			else:
				_fail(_why)
		State.IN:
			state = State.AGAIN
			_lost_t = 0.0
			_t = 1.0
		State.AGAIN:
			_t = 0.0 # wait a little, then call again
			if _why in ["full", "old"]:
				leave()
				ended.emit()


func _fail(why: String) -> void:
	leave()
	refused.emit(why)


func _hear(message: Variant) -> void:
	if message is PackedByteArray:
		if message.size() > 1 and state == State.IN and message[0] in here:
			moved.emit(int(message[0]), message.slice(1))
		return
	if message == "pong":
		return
	var m: Variant = JSON.parse_string(message)
	if not m is Dictionary or not m.get("t") is String:
		return
	var from := int(m.from) if m.get("from") is float else -1
	match m.t:
		"no":
			_why = str(m.get("why", "net"))
		"hi":
			_welcome(m)
		"in":
			if from >= 0 and from < 16 and not from in here:
				here.append(from)
				came.emit(from)
		"out":
			if from in here:
				here.erase(from)
				left.emit(from)
		_:
			if from in here:
				told.emit(from, m)


func _welcome(m: Dictionary) -> void:
	var before := here.duplicate()
	var again := state == State.AGAIN and int(m.id) == id
	id = int(m.id)
	_key = str(m.key)
	open = m.get("code") is String
	if open:
		code = m.code
	here.clear()
	for other: Variant in m.here:
		here.append(int(other))
	state = State.IN
	_quiet = 0.0
	_ping_t = 0.0
	if not again:
		for other: int in before:
			left.emit(other)
		joined.emit()
		return
	for other: int in before:
		if not other in here:
			left.emit(other)
	for other in here:
		if not other in before:
			came.emit(other)
