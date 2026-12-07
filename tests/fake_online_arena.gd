extends Node
## A stand-in arena for PauseMenu tests: online, records what it sends and whether it left.

var online := true
var left := 0
var restarted := 0
var sent: Array = []
var net_match: Node = self


func is_online() -> bool:
	return online


func leave_to_select() -> void:
	left += 1


func rematch() -> void:
	restarted += 1


func send_control(msg: Dictionary) -> void:
	sent.append(msg)
