class_name LoopbackLink
extends Node
## In-process stand-in for NetSession, for tests: two linked ends pass messages in order.
## Messages are serialized like the real connection and reach the other end's inbox
## `delay_frames` physics frames later, so the receiving side genuinely runs behind.

var other: LoopbackLink
var delay_frames: int = 2
var sent: int = 0

var _in_flight: Array = []
var _inbox: Array[Dictionary] = []


## Two connected ends.
static func make_pair() -> Array[LoopbackLink]:
	var a := LoopbackLink.new()
	var b := LoopbackLink.new()
	a.other = b
	b.other = a
	return [a, b]


func has_message() -> bool:
	return not _inbox.is_empty()


func peek_message() -> Dictionary:
	return _inbox[0]


func take_message() -> Dictionary:
	return _inbox.pop_front()


func send(msg: Dictionary) -> void:
	sent += 1
	_in_flight.append([delay_frames, var_to_bytes(msg)])


func _physics_process(_delta: float) -> void:
	while not _in_flight.is_empty():
		var item: Array = _in_flight[0]
		if item[0] > 0:
			break
		_in_flight.pop_front()
		other._inbox.append(bytes_to_var(item[1]))
	for item: Array in _in_flight:
		item[0] -= 1
