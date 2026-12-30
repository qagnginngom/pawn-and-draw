class_name WSRelayClient
extends Node

## Lightweight WebSocketPeer Room-Code Relay Client for Pawn & Draw.
## Works on Desktop (.exe), Mobile, AND Web (HTML5) exports!
## Strictly typed GDScript (zero := operator).

# Địa chỉ WebSocket Relay Server đã deploy trên Render
const RELAY_URL: String = "wss://pawn-and-draw-relay.onrender.com"
const RELAY_ROOMS_HTTP_URL: String = "https://pawn-and-draw-relay.onrender.com/rooms"
const CONNECT_TIMEOUT_SEC: float = 55.0 # Allows Render Free tier cold start (30-50s)
const KEEPALIVE_INTERVAL_SEC: float = 20.0

signal room_created(code: String)
signal room_joined(code: String)
signal peer_joined(code: String)
signal peer_left()
signal room_expired(message: String)
signal relay_message(payload: Dictionary)
signal relay_error(message: String)
signal connection_failed(message: String)
signal disconnected()

var room_code: String = ""
var role: String = "" # "host" or "guest"
var is_connected_to_relay: bool = false
var last_room_ttl_sec: int = 30

var _ws: WebSocketPeer = null
var _pending_action: String = "" # "create" or "join"
var _pending_code: String = ""
var _connect_timer: float = 0.0
var _keepalive_timer: float = 0.0
var _was_open: bool = false


func _process(delta: float) -> void:
	if _ws == null:
		return

	_ws.poll()
	var state: WebSocketPeer.State = _ws.get_ready_state()

	if state == WebSocketPeer.STATE_CONNECTING:
		_connect_timer += delta
		if _connect_timer >= CONNECT_TIMEOUT_SEC:
			var timeout_i: int = int(CONNECT_TIMEOUT_SEC)
			leave_and_close()
			connection_failed.emit(GameSettings.text("wake_timeout") % timeout_i)
		return

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_keepalive_timer = 0.0
			is_connected_to_relay = true
			if _pending_action == "create":
				_send_raw({"type": "create_room"})
			elif _pending_action == "join":
				_send_raw({"type": "join_room", "code": _pending_code})
			_pending_action = ""
			_pending_code = ""

		_keepalive_timer += delta
		if _keepalive_timer >= KEEPALIVE_INTERVAL_SEC:
			_keepalive_timer = 0.0
			_send_raw({"type": "ping"})

		while _ws != null and _ws.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _ws.get_packet()
			var txt: String = pkt.get_string_from_utf8()
			_handle_text_packet(txt)
		return

	if state == WebSocketPeer.STATE_CLOSING:
		return

	if state == WebSocketPeer.STATE_CLOSED:
		var had_open: bool = _was_open
		_ws = null
		_was_open = false
		is_connected_to_relay = false
		room_code = ""
		role = ""
		_pending_action = ""
		_pending_code = ""
		if had_open:
			disconnected.emit()
		else:
			var fail_msg: String = "Unable to connect to relay server (%s)!" % RELAY_URL if GameSettings.is_en() else "Không thể kết nối tới máy chủ relay (%s)!" % RELAY_URL
			connection_failed.emit(fail_msg)


func create_room() -> void:
	leave_and_close()
	_pending_action = "create"
	_pending_code = ""
	role = "host"
	_connect_ws()


func join_room(code: String) -> void:
	var clean: String = code.strip_edges().to_upper()
	if clean.length() < 4 or clean.length() > 6:
		relay_error.emit("Mã phòng phải gồm 4–6 ký tự!")
		return
	leave_and_close()
	_pending_action = "join"
	_pending_code = clean
	role = "guest"
	_connect_ws()


func send_relay(payload: Dictionary) -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_send_raw({"type": "relay", "payload": payload})


func leave_and_close() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_send_raw({"type": "leave_room"})
		_ws.close()
		_ws = null
	_was_open = false
	is_connected_to_relay = false
	room_code = ""
	role = ""
	_pending_action = ""
	_pending_code = ""
	_connect_timer = 0.0


func _connect_ws() -> void:
	_ws = WebSocketPeer.new()
	_ws.outbound_buffer_size = 64 * 1024
	_ws.inbound_buffer_size = 64 * 1024
	_connect_timer = 0.0
	_was_open = false
	var err: Error = _ws.connect_to_url(RELAY_URL)
	if err != OK:
		_ws = null
		_pending_action = ""
		_pending_code = ""
		role = ""
		connection_failed.emit("Lỗi mở WebSocket tới %s (mã %d)!" % [RELAY_URL, int(err)])


func _send_raw(obj: Dictionary) -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var json_str: String = JSON.stringify(obj)
	_ws.send_text(json_str)


func _handle_text_packet(txt: String) -> void:
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed as Dictionary
	var mtype: String = str(msg.get("type", ""))

	match mtype:
		"room_created":
			room_code = str(msg.get("code", "")).to_upper()
			last_room_ttl_sec = int(msg.get("ttlSec", 30))
			role = "host"
			room_created.emit(room_code)
		"room_expired":
			var exp_msg: String = str(msg.get("message", "Phòng đã hết 30 giây chờ đối thủ."))
			leave_and_close()
			room_expired.emit(exp_msg)
		"room_joined":
			room_code = str(msg.get("code", "")).to_upper()
			role = "guest"
			room_joined.emit(room_code)
		"peer_joined":
			var pc: String = str(msg.get("code", room_code)).to_upper()
			peer_joined.emit(pc)
		"peer_left":
			peer_left.emit()
		"relay":
			var p: Variant = msg.get("payload", null)
			if p is Dictionary:
				relay_message.emit(p as Dictionary)
		"error":
			var err_msg: String = str(msg.get("message", "Lỗi kết nối server!"))
			relay_error.emit(err_msg)
		"pong":
			pass
