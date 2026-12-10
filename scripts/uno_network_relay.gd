class_name UnoNetworkRelay
extends Node

signal connected_to_server()
signal disconnected_from_server()
signal room_created(room_code: String)
signal room_joined(room_code: String)
signal peers_updated(peers: Array, host_id: int)
signal peer_joined(player_id: int)
signal peer_left(player_id: int)
signal message_received(data: Dictionary)
signal error_received(err_msg: String)

var socket: WebSocketPeer = WebSocketPeer.new()
var connected: bool = false
var is_connecting: bool = false
var connected_url: String = ""
var pending_url: String = ""
var room_code: String = ""
var player_id: int = 0
var host_id: int = 0
var my_nickname: String = "Player"
var peers: Array = [] # Array of { id: int, name: String, is_host: bool }
var server_url: String = "ws://localhost:3000"

# Shared session state across scenes (offline & online)
var room_settings: RoomSettings = RoomSettings.new()
var offline_bot_count: int = 1
var last_game_results: Array = []
var last_game_was_online: bool = false
var pending_game_state: Dictionary = {}
var initial_room_code_from_url: String = ""

const CONFIG_PATH := "user://uno_relay.cfg"

func _ready() -> void:
	set_process(true)
	_load_saved_config()
	_detect_web_params()

func _load_saved_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_url := str(cfg.get_value("network", "server_url", "")).strip_edges()
		if saved_url != "":
			server_url = saved_url
		var saved_nick := str(cfg.get_value("player", "nickname", "")).strip_edges()
		if saved_nick != "":
			my_nickname = saved_nick
		offline_bot_count = clampi(int(cfg.get_value("offline", "bot_count", 1)), 1, 3)
		var saved_rs = cfg.get_value("offline", "room_settings", {})
		if typeof(saved_rs) == TYPE_DICTIONARY and not saved_rs.is_empty():
			room_settings = RoomSettings.from_dict(saved_rs)

func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("network", "server_url", server_url.strip_edges())
	cfg.set_value("player", "nickname", my_nickname)
	cfg.set_value("offline", "bot_count", offline_bot_count)
	cfg.set_value("offline", "room_settings", room_settings.to_dict())
	cfg.save(CONFIG_PATH)

static func normalize_server_url(raw_url: String) -> String:
	var u := raw_url.strip_edges().replace(" ", "").replace("\r", "").replace("\n", "").replace("\t", "")
	if u == "":
		return ""
	if u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif not u.begins_with("ws://") and not u.begins_with("wss://"):
		var has_non_tls_port := u.contains(":") and not u.ends_with(":443") and not u.contains(":443/")
		if u.begins_with("localhost") or u.begins_with("127.") or u.begins_with("0.0.0.0") or u.begins_with("192.168.") or u.begins_with("10.") or u.begins_with("172.") or has_non_tls_port:
			u = "ws://" + u
		else:
			u = "wss://" + u
	if u.begins_with("ws://0.0.0.0"):
		u = u.replace("ws://0.0.0.0", "ws://localhost")
	elif u.begins_with("wss://0.0.0.0"):
		u = u.replace("wss://0.0.0.0", "wss://localhost")
	return u

func _detect_web_params() -> void:
	if not OS.has_feature("web"):
		return
	var search = JavaScriptBridge.eval("window.location.search", true)
	if typeof(search) == TYPE_STRING and search != "":
		var query: String = search.trim_prefix("?")
		for pair in query.split("&"):
			var kv = pair.split("=", true, 1)
			if kv.size() == 2:
				var k = kv[0].uri_decode()
				var v = kv[1].uri_decode()
				if k == "room":
					initial_room_code_from_url = v.strip_edges().to_upper()
				elif k == "ws" and v.strip_edges() != "":
					server_url = normalize_server_url(v)
	# If still default localhost while running on HTTPS, switch protocol to wss:// matching host if not itch.io
	var proto = str(JavaScriptBridge.eval("window.location.protocol", true))
	var host = str(JavaScriptBridge.eval("window.location.host", true))
	if server_url == "ws://localhost:3000" and host != "" and not host.begins_with("localhost") and not host.begins_with("127.0.0.1"):
		if not host.contains("itch") and not host.contains("hwcdn"):
			var ws_proto := "wss://" if proto == "https:" else "ws://"
			server_url = ws_proto + host

func is_host() -> bool:
	return player_id != 0 and player_id == host_id

func get_invite_link() -> String:
	if room_code == "":
		return ""
	if OS.has_feature("web"):
		var base = str(JavaScriptBridge.eval("window.location.origin + window.location.pathname", true))
		if base != "" and base != "null":
			return "%s?room=%s" % [base, room_code]
	return "?room=%s" % room_code

func connect_to_relay(url: String = "") -> void:
	if url.strip_edges() != "":
		server_url = url.strip_edges()
	save_config()
	var target_url := normalize_server_url(server_url)
	if target_url == "":
		error_received.emit("Relay server URL is empty.")
		return
	socket.close()
	socket = WebSocketPeer.new()
	connected = false
	is_connecting = true
	connected_url = ""
	pending_url = target_url
	room_code = ""
	player_id = 0
	host_id = 0
	peers.clear()
	pending_game_state.clear()
	var err := socket.connect_to_url(target_url)
	if err != OK:
		is_connecting = false
		pending_url = ""
		error_received.emit("Failed to connect to '%s' (code %d)" % [target_url, err])
	else:
		print("Connecting to relay server at %s..." % target_url)

func disconnect_from_relay() -> void:
	if connected:
		send_packet({ "type": "leave_room" })
	socket.close()
	connected = false
	is_connecting = false
	connected_url = ""
	pending_url = ""
	room_code = ""
	player_id = 0
	host_id = 0
	peers.clear()
	pending_game_state.clear()

func create_room(nickname: String = "") -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()
	send_packet({ "type": "create_room", "name": my_nickname })

func join_room(code: String, nickname: String = "") -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()
	var clean_code := code.strip_edges().to_upper()
	send_packet({ "type": "join_room", "roomCode": clean_code, "name": my_nickname })

func leave_room() -> void:
	send_packet({ "type": "leave_room" })
	room_code = ""
	host_id = 0
	peers.clear()
	pending_game_state.clear()

func send_packet(dict: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(dict))
	else:
		print("Socket not open. Ready state: ", socket.get_ready_state())

func broadcast_action(action_type: String, data: Dictionary = {}) -> void:
	send_packet({
		"type": "relay",
		"action": action_type,
		"sender_id": player_id,
		"payload": data
	})

func _process(_delta: float) -> void:
	if not connected and not is_connecting:
		return

	socket.poll()
	var state := socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not connected:
			connected = true
			is_connecting = false
			connected_url = pending_url
			connected_to_server.emit()
			print("Connected to WebSocket relay at %s" % connected_url)

		while socket.get_available_packet_count() > 0:
			var pkt = socket.get_packet()
			var txt = pkt.get_string_from_utf8()
			var json = JSON.parse_string(txt)
			if typeof(json) == TYPE_DICTIONARY:
				handle_incoming_packet(json)

	elif state == WebSocketPeer.STATE_CLOSED:
		if connected or is_connecting:
			var was_connected := connected
			var failed_url := pending_url if pending_url != "" else connected_url
			connected = false
			is_connecting = false
			connected_url = ""
			pending_url = ""
			print("Disconnected from relay server. Code: %d, Reason: %s" % [socket.get_close_code(), socket.get_close_reason()])
			if was_connected:
				disconnected_from_server.emit()
			else:
				error_received.emit("Unable to reach relay server at %s" % failed_url)

func _parse_peers(raw_peers: Array) -> Array:
	var parsed: Array = []
	for p in raw_peers:
		if typeof(p) == TYPE_DICTIONARY:
			parsed.append({
				"id": int(p.get("id", 0)),
				"name": str(p.get("name", "Player")),
				"is_host": bool(p.get("is_host", false))
			})
	return parsed

func handle_incoming_packet(data: Dictionary) -> void:
	var type = str(data.get("type", ""))
	match type:
		"room_created":
			room_code = str(data.get("roomCode", ""))
			player_id = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", player_id))
			peers = _parse_peers(data.get("peers", []))
			room_created.emit(room_code)
			peers_updated.emit(peers, host_id)
		"room_joined":
			room_code = str(data.get("roomCode", ""))
			player_id = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", 0))
			peers = _parse_peers(data.get("peers", []))
			room_joined.emit(room_code)
			peers_updated.emit(peers, host_id)
		"player_joined":
			var pid = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			peer_joined.emit(pid)
			peers_updated.emit(peers, host_id)
		"player_left":
			var pid = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			peer_left.emit(pid)
			peers_updated.emit(peers, host_id)
		"error":
			var msg = str(data.get("message", "Unknown error"))
			error_received.emit(msg)
		_:
			if str(data.get("action", "")) == "sync_state":
				pending_game_state = data.get("payload", {})
			message_received.emit(data)
