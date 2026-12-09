class_name Net
extends Node
## Autoload "NetSession" (reach it with Net.session()): the connection to the other
## device for online play.
##
## Hosting registers "arcclash-<4-digit code>" with the free PeerJS signalling service
## (0.peerjs.com); joining looks the code up there. The service only relays the WebRTC
## handshake (offer, answer, network candidates). Once the data channel opens, the two
## browsers talk directly over the local network and the signalling socket is closed.
## Messages are Dictionaries sent with var_to_bytes over one reliable, ordered channel,
## so floats arrive exactly and the two simulations stay identical. Received messages wait
## in an inbox; each screen takes the ones it understands, in order, so nothing is lost
## while the two devices change scenes at slightly different times.

signal status_changed(status: int, detail: String)
signal peer_disconnected
## The link went shaky (no word from the other device for a moment, or the browser says
## the connection dropped) or recovered. A banner shows while it is shaky.
signal link_shaky_changed(shaky: bool)

enum Role { NONE, HOST, GUEST }
enum Status { IDLE, REGISTERING, WAITING, CONNECTING, CONNECTED, FAILED }

## Handshake messages use the official PeerJS client's shape, which the public server
## checks before relaying (it drops the sender otherwise):
##   OFFER/ANSWER  {sdp: {type, sdp}, type: "data", connectionId, ...}
##   CANDIDATE     {candidate: {candidate, sdpMid, sdpMLineIndex}, type: "data", connectionId}
## The public PeerJS signalling server. A page URL like `?signal=ws://localhost:9000`
## points the game at another PeerJS server instead (used to test with a local copy).
const DEFAULT_SIGNAL_SERVER := "wss://0.peerjs.com:443"
const SIGNAL_PATH := "/peerjs?key=peerjs&id=%s&token=%s&version=1.5.4"
const ID_PREFIX := "arcclash-"
const ICE_SERVERS := [{"urls": ["stun:stun.l.google.com:19302"]}]
const HEARTBEAT_SECONDS := 5.0
## Waiting this long for the direct connection means the devices cannot reach each other.
const CONNECT_TIMEOUT := 25.0
const CHANNEL_ID := 1
## Staying connected. Phones and Wi-Fi drop a few packets now and then: the browser then
## reports the link as "disconnected" for a moment and usually recovers by itself. So
## the other player has only left when they said goodbye, when the connection is closed
## or failed for good, or when nothing at all has come from them for SILENT_LIMIT
## seconds. Each side sends a small ping every PING_SECONDS so silence means something;
## after SHAKY_AFTER seconds of it (or while "disconnected") a banner says we are waiting.
const PING_SECONDS := 1.0
const SHAKY_AFTER := 3.0
const SILENT_LIMIT := 30.0
enum Link { OK, SHAKY, LOST }
const MAX_CODE_TRIES := 5

var signal_server: String = DEFAULT_SIGNAL_SERVER
var role: Role = Role.NONE
var status: Status = Status.IDLE
## The 4-digit game code (the host's, or the one being joined).
var code: String = ""
var detail: String = ""

var _socket: WebSocketPeer
var _socket_open := false
var _peer_id := ""
var _code_tries := 0
var _rtc: WebRTCPeerConnection
var _channel: WebRTCDataChannel
var _remote_described := false
var _pending_candidates: Array[Dictionary] = []
## PeerJS connection id for this handshake: made by the guest, echoed by the host.
var _connection_id := ""
var _heartbeat := 0.0
var _connect_time := 0.0
var _inbox: Array[Dictionary] = []
var _ping_in := 0.0
## Seconds since anything arrived from the other device.
var _silent := 0.0
var _shaky := false
var _banner: CanvasLayer



## How the link is doing: LOST only for a real goodbye, a closed or failed connection,
## or SILENT_LIMIT seconds of silence; SHAKY while the browser reports a drop or after
## SHAKY_AFTER seconds of silence; OK otherwise.
static func judge_link(link: int, channel: int, silent: float) -> Link:
	if link == WebRTCPeerConnection.STATE_FAILED or link == WebRTCPeerConnection.STATE_CLOSED or channel == WebRTCDataChannel.STATE_CLOSED:
		return Link.LOST
	if silent >= SILENT_LIMIT:
		return Link.LOST
	if link == WebRTCPeerConnection.STATE_DISCONNECTED or silent >= SHAKY_AFTER:
		return Link.SHAKY
	return Link.OK


## The NetSession autoload. Scripts use this rather than the bare autoload name, which
## is not yet registered when headless tests compile their dependencies.
static func session() -> Net:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("NetSession") as Net


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		var override: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('signal') || ''", true)
		if override is String and not (override as String).is_empty():
			signal_server = override


## Online play needs the browser's WebRTC (the web build).
static func is_supported() -> bool:
	return OS.has_feature("web")


func is_connected_to_peer() -> bool:
	return status == Status.CONNECTED


## 0 = this device plays PlayerOne (host), 1 = PlayerTwo (guest), -1 = offline.
func local_slot() -> int:
	match role:
		Role.HOST:
			return 0
		Role.GUEST:
			return 1
	return -1


## Starts hosting: gets a code and waits for the other device to join.
func host() -> void:
	leave()
	role = Role.HOST
	_code_tries = 0
	_register_host_code()


## Joins the game with this 4-digit code.
func join(game_code: String) -> void:
	leave()
	role = Role.GUEST
	code = game_code
	_peer_id = ID_PREFIX + game_code
	_set_status(Status.REGISTERING, "Looking for game %s..." % game_code)
	_open_signaling(ID_PREFIX + "g" + _random_token(10))


func has_message() -> bool:
	return not _inbox.is_empty()


func peek_message() -> Dictionary:
	return _inbox[0]


func take_message() -> Dictionary:
	return _inbox.pop_front()


## Sends a message to the other device (dropped if not connected).
func send(msg: Dictionary) -> void:
	if _channel != null and _channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		_channel.put_packet(var_to_bytes(msg))


## Ends hosting, joining or the connection.
func leave() -> void:
	if status == Status.CONNECTED:
		send({"t": "bye"})
	_teardown()
	if status != Status.IDLE:
		_set_status(Status.IDLE, "")


func _teardown() -> void:
	_set_shaky(false)
	_close_socket()
	if _channel != null:
		_channel.close()
	if _rtc != null:
		_rtc.close()
	_channel = null
	_rtc = null
	_peer_id = ""
	_connection_id = ""
	_remote_described = false
	_pending_candidates.clear()
	_inbox.clear()
	role = Role.NONE
	code = ""


func _set_status(next: Status, text: String) -> void:
	status = next
	detail = text
	match next:
		Status.WAITING:
			print("Beanie Masters online: hosting game ", code)
		Status.CONNECTED:
			print("Beanie Masters online: connected as ", "host" if role == Role.HOST else "guest")
		Status.FAILED:
			print("Beanie Masters online: failed - ", text)
	status_changed.emit(status, detail)


func _fail(text: String) -> void:
	_teardown()
	_set_status(Status.FAILED, text)


# --- Signalling (PeerJS server protocol) -------------------------------------------

func _register_host_code() -> void:
	_code_tries += 1
	code = "%04d" % randi_range(1000, 9999)
	_set_status(Status.REGISTERING, "Getting a game code...")
	_open_signaling(ID_PREFIX + code)


func _open_signaling(my_id: String) -> void:
	_close_socket()
	_socket = WebSocketPeer.new()
	var err := _socket.connect_to_url(signal_server + SIGNAL_PATH % [my_id, _random_token(16)])
	if err != OK:
		_fail("Couldn't reach the connection service. Check the internet connection.")
		return
	_socket_open = false
	_heartbeat = HEARTBEAT_SECONDS


func _close_socket() -> void:
	if _socket != null:
		_socket.close()
	_socket = null
	_socket_open = false


func _signal_send(type: String, payload: Dictionary) -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify({"type": type, "dst": _peer_id, "payload": payload}))


func _poll_socket(delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		_socket = null
		if status == Status.REGISTERING or status == Status.WAITING:
			_fail("Couldn't reach the connection service. Check the internet connection.")
		return
	if state != WebSocketPeer.STATE_OPEN:
		return
	_heartbeat -= delta
	if _heartbeat <= 0.0:
		_heartbeat = HEARTBEAT_SECONDS
		_socket.send_text(JSON.stringify({"type": "HEARTBEAT"}))
	while _socket != null and _socket.get_available_packet_count() > 0:
		var parsed: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if parsed is Dictionary:
			_on_signal(parsed)


func _on_signal(msg: Dictionary) -> void:
	var type := str(msg.get("type", ""))
	var src := str(msg.get("src", ""))
	var payload: Dictionary = msg.get("payload", {}) if msg.get("payload") is Dictionary else {}
	match type:
		"OPEN":
			_socket_open = true
			if role == Role.HOST:
				_set_status(Status.WAITING, "Waiting for the other player...")
			else:
				_start_guest_connection()
		"ID-TAKEN":
			if role == Role.HOST and _code_tries < MAX_CODE_TRIES:
				_register_host_code()
			else:
				_fail("Couldn't get a game code. Try again.")
		"ERROR":
			_fail("The connection service had a problem. Try again.")
		"EXPIRE":
			if role == Role.GUEST and src == _peer_id and status != Status.CONNECTED:
				_fail("No game found with code %s. Check the code, and that the other device is still waiting." % code)
		"OFFER":
			if role == Role.HOST and _rtc == null:
				_peer_id = src
				_connection_id = str(payload.get("connectionId", "dc_" + _random_token(10)))
				_set_status(Status.CONNECTING, "Connecting...")
				_connect_time = 0.0
				if _make_rtc():
					_rtc.set_remote_description("offer", _sdp_of(payload))
					_remote_described = true
					_flush_candidates()
		"ANSWER":
			if role == Role.GUEST and _rtc != null and src == _peer_id:
				_rtc.set_remote_description("answer", _sdp_of(payload))
				_remote_described = true
				_flush_candidates()
		"CANDIDATE":
			if src == _peer_id:
				_pending_candidates.append(payload)
				_flush_candidates()


func _start_guest_connection() -> void:
	_set_status(Status.CONNECTING, "Connecting to game %s..." % code)
	_connect_time = 0.0
	_connection_id = "dc_" + _random_token(10)
	if _make_rtc():
		_rtc.create_offer()


# --- WebRTC -----------------------------------------------------------------------

func _make_rtc() -> bool:
	_rtc = WebRTCPeerConnection.new()
	if _rtc.initialize({"iceServers": ICE_SERVERS}) != OK:
		_rtc = null
		_fail("Playing on two devices needs the web version of the game.")
		return false
	_rtc.session_description_created.connect(_on_session_description)
	_rtc.ice_candidate_created.connect(_on_ice_candidate)
	# Negotiated on both sides with the same id, so neither has to announce it.
	_channel = _rtc.create_data_channel("arcclash", {"negotiated": true, "id": CHANNEL_ID})
	return true


func _on_session_description(type: String, sdp: String) -> void:
	_rtc.set_local_description(type, sdp)
	var payload := {"sdp": {"type": type, "sdp": sdp}, "type": "data", "connectionId": _connection_id}
	if type == "offer":
		payload.merge({"label": _connection_id, "reliable": true, "serialization": "binary", "browser": "godot"})
	_signal_send(type.to_upper(), payload)


func _on_ice_candidate(media: String, index: int, candidate: String) -> void:
	_signal_send("CANDIDATE", {
		"candidate": {"candidate": candidate, "sdpMid": media, "sdpMLineIndex": index},
		"type": "data",
		"connectionId": _connection_id,
	})


## The SDP text of an OFFER/ANSWER payload (official nested shape, or a plain string).
static func _sdp_of(payload: Dictionary) -> String:
	var sdp: Variant = payload.get("sdp", "")
	if sdp is Dictionary:
		return str((sdp as Dictionary).get("sdp", ""))
	return str(sdp)


func _flush_candidates() -> void:
	if _rtc == null or not _remote_described:
		return
	for payload: Dictionary in _pending_candidates:
		var candidate: Variant = payload.get("candidate", {})
		if candidate is Dictionary:
			var c := candidate as Dictionary
			_rtc.add_ice_candidate(str(c.get("sdpMid", "")), int(c.get("sdpMLineIndex", 0)), str(c.get("candidate", "")))
	_pending_candidates.clear()


func _poll_rtc(delta: float) -> void:
	if _rtc == null:
		return
	_rtc.poll()
	if status == Status.CONNECTING:
		_connect_time += delta
		if _channel != null and _channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
			# Direct link is up: the signalling service is no longer needed.
			_close_socket()
			_silent = 0.0
			_ping_in = 0.0
			_set_shaky(false)
			_set_status(Status.CONNECTED, "Connected!")
		elif _connect_time > CONNECT_TIMEOUT or _rtc.get_connection_state() == WebRTCPeerConnection.STATE_FAILED:
			_fail("Couldn't connect the two devices. Make sure both are on the same Wi-Fi, then try again.")
		return
	if status != Status.CONNECTED or _channel == null:
		return
	_silent += delta
	while _channel != null and _channel.get_available_packet_count() > 0:
		var msg: Variant = bytes_to_var(_channel.get_packet())
		_silent = 0.0
		if msg is Dictionary:
			if msg.get("t") == "bye":
				_lost()
				return
			if msg.get("t") == "ping":
				continue
			_inbox.append(msg)
	if _rtc == null or _channel == null:
		return
	_ping_in -= delta
	if _ping_in <= 0.0:
		_ping_in = PING_SECONDS
		send({"t": "ping"})
	match judge_link(_rtc.get_connection_state(), _channel.get_ready_state(), _silent):
		Link.LOST:
			_lost()
		Link.SHAKY:
			_set_shaky(true)
		Link.OK:
			_set_shaky(false)


func _lost() -> void:
	print("Beanie Masters online: the other player left")
	_set_shaky(false)
	_teardown()
	_set_status(Status.IDLE, "The other player left.")
	peer_disconnected.emit()


## Shows or hides the "Connection hiccup" banner.
func _set_shaky(shaky: bool) -> void:
	if shaky == _shaky:
		return
	_shaky = shaky
	if shaky:
		print("Beanie Masters online: connection hiccup, waiting for the other device")
	link_shaky_changed.emit(shaky)
	if DisplayServer.get_name() == "headless":
		return
	if _banner == null:
		_banner = CanvasLayer.new()
		_banner.layer = 240
		var holder := CenterContainer.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		holder.offset_top = 10
		holder.offset_bottom = 60
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_banner.add_child(holder)
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.08, 0.1, 0.16, 0.92)
		box.border_color = Color(1.0, 0.82, 0.2)
		box.set_border_width_all(3)
		box.set_corner_radius_all(14)
		box.content_margin_left = 16
		box.content_margin_right = 16
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		panel.add_theme_stylebox_override("panel", box)
		holder.add_child(panel)
		var label := Label.new()
		label.text = "Connection hiccup - reconnecting..."
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", Color.WHITE)
		panel.add_child(label)
		add_child(_banner)
	_banner.visible = shaky


# Physics rate: moves reach NetMatch on the same fixed ticks the duel runs on.
func _physics_process(delta: float) -> void:
	_poll_socket(delta)
	_poll_rtc(delta)


static func _random_token(length: int) -> String:
	const CHARS := "abcdefghijklmnopqrstuvwxyz0123456789"
	var token := ""
	for i in length:
		token += CHARS[randi() % CHARS.length()]
	return token
