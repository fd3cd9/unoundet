class_name UnoNetworkRelay
extends Node

signal connected_to_server()
signal room_created(room_code: String)
signal room_joined(room_code: String)
signal peer_joined(player_id: int)
signal peer_left(player_id: int)
signal message_received(data: Dictionary)
signal error_received(err_msg: String)

var socket: WebSocketPeer = WebSocketPeer.new()
var connected: bool = false
var room_code: String = ""
var player_id: int = 0
var server_url: String = "wss://your-render-app-url.onrender.com" # Replace with deployed WebSocket server URL or ws://localhost:3000 for local test

func connect_to_relay(url: String = "") -> void:
	if url != "":
		server_url = url
	socket.close()
	var err = socket.connect_to_url(server_url)
	if err != OK:
		error_received.emit("Failed to connect to relay server: %d" % err)
	else:
		print("Connecting to relay server at %s..." % server_url)

func create_room() -> void:
	send_packet({ "type": "create_room" })

func join_room(code: String) -> void:
	room_code = code.strip_edges().to_upper()
	send_packet({ "type": "join_room", "roomCode": room_code })

func send_packet(dict: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(dict))
	else:
		print("Socket not open. Ready state: ", socket.get_ready_state())

func broadcast_action(action_type: String, data: Dictionary) -> void:
	send_packet({
		"type": "relay",
		"action": action_type,
		"sender_id": player_id,
		"payload": data
	})

func _ready() -> void:
	set_process(true)

func _process(_delta: float) -> void:
	socket.poll()
	var state = socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_OPEN:
		if not connected:
			connected = true
			connected_to_server.emit()
			print("Connected to WebSocket relay!")
			
		while socket.get_available_packet_count() > 0:
			var pkt = socket.get_packet()
			var txt = pkt.get_string_from_utf8()
			var json = JSON.parse_string(txt)
			if typeof(json) == TYPE_DICTIONARY:
				handle_incoming_packet(json)
				
	elif state == WebSocketPeer.STATE_CLOSING:
		pass
	elif state == WebSocketPeer.STATE_CLOSED:
		if connected:
			connected = false
			print("Disconnected from relay server. Code: %d, Reason: %s" % [socket.get_close_code(), socket.get_close_reason()])

func handle_incoming_packet(data: Dictionary) -> void:
	var type = data.get("type", "")
	match type:
		"room_created":
			room_code = data.get("roomCode", "")
			player_id = int(data.get("playerId", 0))
			room_created.emit(room_code)
			print("Room successfully created: %s, My ID: %d" % [room_code, player_id])
		"room_joined":
			room_code = data.get("roomCode", "")
			player_id = int(data.get("playerId", 0))
			room_joined.emit(room_code)
			print("Joined room: %s, My ID: %d" % [room_code, player_id])
		"player_joined":
			var pid = int(data.get("playerId", 0))
			peer_joined.emit(pid)
			print("Peer joined: %d" % pid)
		"player_left":
			var pid = int(data.get("playerId", 0))
			peer_left.emit(pid)
			print("Peer left: %d" % pid)
		"error":
			var msg = str(data.get("message", "Unknown error"))
			error_received.emit(msg)
			print("Relay Error: ", msg)
		_:
			message_received.emit(data)
