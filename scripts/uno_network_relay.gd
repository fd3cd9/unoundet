class_name UnoNetworkRelay
extends Node

signal connected_to_server()
signal disconnected_from_server()
signal room_created(room_code: String)
signal room_joined(room_code: String)
signal room_rejoined(room_code: String, started: bool)
signal peers_updated(peers: Array, host_id: int)
signal peer_joined(player_id: int)
signal peer_left(player_id: int)
signal peer_disconnected(player_id: int, player_name: String)
signal peer_reconnected(player_id: int, player_name: String)
signal host_promoted(migrated_state: Dictionary)
signal message_received(data: Dictionary)
signal error_received(err_msg: String)
signal error_code_received(err_code: String, err_msg: String)
signal chat_message_received(sender_id: int, sender_name: String, text: String, is_system: bool)

const DEFAULT_SERVER_URL := "wss://unoundet.onrender.com"
const MAX_CHAT_HISTORY := RelayChatState.MAX_CHAT_HISTORY
const CHAT_COOLDOWN_MSEC := RelayChatState.CHAT_COOLDOWN_MSEC
const HEARTBEAT_INTERVAL_SEC := 15.0
const HEARTBEAT_TIMEOUT_SEC := 45.0

var socket: WebSocketPeer = WebSocketPeer.new()
var connected: bool = false
var is_connecting: bool = false
var connected_url: String = ""
var pending_url: String = ""
var room_code: String = ""
var player_id: int = 0
var host_id: int = 0

var my_nickname: String = "Player"
var assigned_room_name: String = ""
var peers: Array = [] # Array of { id: int, name: String, is_host: bool, disconnected: bool }
var server_url: String = DEFAULT_SERVER_URL

# Reconnect / session state
var session_token: String = ""
var browser_token: String = ""
var active_room_code: String = ""
var active_match_started: bool = false

# Shared session state across scenes (offline & online)
var room_settings: RoomSettings = RoomSettings.new()
var offline_bot_count: int = 1
var last_game_results: Array = []
var last_game_was_online: bool = false
var pending_game_state: Dictionary = {}
var initial_room_code_from_url: String = ""
var last_disconnect_reason: String = ""

# Persistent online stats: player_id -> { "wins": int, "losses": int }
var player_stats: Dictionary = {}
var _server_stats_received_for_match: bool = false

var _chat: RelayChatState = RelayChatState.new()
var local_is_spectator_chat: bool = false
var local_is_team_2v2: bool = false
var local_chat_channel: String = "team"
var last_peer_leave_reason: String = ""
var chat_history: Array:
	get:
		return _chat.history
var chat_unread_count: int:
	get:
		return _chat.unread_count
	set(v):
		_chat.unread_count = v
var chat_has_unread_player_msg: bool:
	get:
		return _chat.has_unread_player_msg
	set(v):
		_chat.has_unread_player_msg = v
var chat_is_open: bool:
	get:
		return _chat.is_open
	set(v):
		_chat.is_open = v

var _ping_timer: float = 0.0
var _silence_timer: float = 0.0

func _ready() -> void:
	set_process(true)
	randomize()
	SessionPrefsStore.load_saved_config(self)
	SessionPrefsStore.load_active_session(self)
	SessionPrefsStore.detect_web_params(self)

func get_chat_cooldown_remaining_msec() -> int:
	return _chat.get_cooldown_remaining_msec()

func send_chat_message(raw_text: String, channel_override: String = "") -> bool:
	if not connected or room_code == "":
		return false
	var cleaned: String = _chat.prepare_outgoing(raw_text)
	if cleaned == "":
		return false
	var chan: String = channel_override if channel_override != "" else (local_chat_channel if (local_is_team_2v2 and not local_is_spectator_chat) else "all")
	send_packet({
		"type": "chat",
		"text": cleaned,
		"channel": chan
	})
	return true

func _push_chat_entry(sender_id: int, sender_name: String, text: String, is_system: bool, is_spectator: bool = false, is_team: bool = false) -> void:
	var entry := _chat.push_entry(sender_id, sender_name, text, is_system, player_id, is_spectator, is_team)
	if not entry.is_empty():
		chat_message_received.emit(sender_id, sender_name, str(entry["text"]), is_system)

func append_system_chat(text: String) -> void:
	_push_chat_entry(0, "", text, true)

func mark_chat_read() -> void:
	_chat.mark_read()

func clear_chat_history() -> void:
	_chat.clear()

func record_match_results(results: Array) -> void:
	if results.is_empty() or _server_stats_received_for_match:
		return
	var entries: Array = []
	var seen: Dictionary = {}
	var max_rank: int = 0
	for r in results:
		var pid: int = int(r.get("id", 0))
		if pid <= 0 or seen.has(pid):
			continue
		seen[pid] = true
		var rank_val: int = int(r.get("rank", 0))
		if rank_val > max_rank:
			max_rank = rank_val
		entries.append({ "id": pid, "rank": rank_val })
	if entries.is_empty():
		return

	var first_id: int = int(entries[0]["id"])
	var last_id: int = int(entries[entries.size() - 1]["id"])
	var all_same_rank: bool = (entries.size() >= 2)
	var first_rank: int = int(entries[0]["rank"])
	for e_chk in entries:
		if int(e_chk["rank"]) != first_rank:
			all_same_rank = false
			break
	if all_same_rank:
		return

	for e in entries:
		var pid: int = int(e["id"])
		var rank_val: int = int(e["rank"])
		if not player_stats.has(pid):
			player_stats[pid] = { "wins": 0, "losses": 0 }
		var is_win: bool = (rank_val == 1) or (max_rank == 0 and pid == first_id)
		var is_loss: bool = (entries.size() >= 2) and (
			(max_rank > 1 and rank_val == max_rank) or
			(max_rank == 0 and pid == last_id and pid != first_id)
		)
		if is_win:
			player_stats[pid]["wins"] += 1
		elif is_loss:
			player_stats[pid]["losses"] += 1

func send_match_results(results: Array) -> void:
	if not connected or not is_host() or results.is_empty():
		return
	send_packet({
		"type": "record_match_result",
		"results": results
	})

func get_player_wins(pid: int) -> int:
	if not player_stats.has(pid):
		return 0
	return int(player_stats[pid].get("wins", 0))

func get_player_losses(pid: int) -> int:
	if not player_stats.has(pid):
		return 0
	return int(player_stats[pid].get("losses", 0))

func get_player_stats_str(pid: int) -> String:
	return " (W:%d / L:%d)" % [get_player_wins(pid), get_player_losses(pid)]

func set_active_match(code: String, started: bool) -> void:
	active_room_code = code.strip_edges().to_upper()
	active_match_started = started and (active_room_code != "")
	SessionPrefsStore.save_active_session_to_storage(self)

func clear_active_match() -> void:
	active_room_code = ""
	active_match_started = false
	pending_game_state.clear()
	SessionPrefsStore.save_active_session_to_storage(self)

func save_config() -> void:
	SessionPrefsStore.save_config(self)

static func normalize_server_url(raw_url: String) -> String:
	return SessionPrefsStore.normalize_server_url(raw_url)

func is_host() -> bool:
	return player_id != 0 and player_id == host_id

func is_peer_disconnected(pid: int) -> bool:
	for p in peers:
		if typeof(p) == TYPE_DICTIONARY and int(p.get("id", 0)) == pid:
			return bool(p.get("disconnected", false))
	return false

func get_invite_link() -> String:
	return SessionPrefsStore.get_invite_link(room_code)

func copy_text_to_clipboard(text: String) -> bool:
	return SessionPrefsStore.copy_text_to_clipboard(text)

func _reset_room_fields() -> void:
	room_code = ""
	host_id = 0
	peers.clear()
	player_stats.clear()
	_server_stats_received_for_match = false
	local_is_spectator_chat = false
	local_is_team_2v2 = false
	local_chat_channel = "team"
	last_peer_leave_reason = ""
	clear_chat_history()

func connect_to_relay(url: String = "") -> void:
	if url.strip_edges() != "":
		server_url = url.strip_edges()
	save_config()
	var target_url: String = normalize_server_url(server_url)
	if target_url == "":
		error_received.emit("Relay server URL is empty.")
		return
	socket.close()
	socket = WebSocketPeer.new()
	connected = false
	is_connecting = true
	connected_url = ""
	pending_url = target_url
	last_disconnect_reason = ""
	_ping_timer = 0.0
	_silence_timer = 0.0
	player_id = 0
	_reset_room_fields()
	pending_game_state.clear()
	var err: Error = socket.connect_to_url(target_url)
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
	player_id = 0
	_reset_room_fields()
	clear_active_match()

func _prepare_room_action(nickname: String) -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()

func create_room(nickname: String = "") -> void:
	_prepare_room_action(nickname)
	send_packet({ "type": "create_room", "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func join_room(code: String, nickname: String = "") -> void:
	_prepare_room_action(nickname)
	var clean_code: String = code.strip_edges().to_upper()
	send_packet({ "type": "join_room", "roomCode": clean_code, "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func rejoin_room(code: String, nickname: String = "") -> void:
	_prepare_room_action(nickname)
	var clean_code: String = code.strip_edges().to_upper()
	send_packet({ "type": "rejoin_room", "roomCode": clean_code, "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func leave_room() -> void:
	if connected:
		send_packet({ "type": "leave_room" })
	_reset_room_fields()
	clear_active_match()

func send_packet(dict: Dictionary) -> void:
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(dict))
	else:
		print("Socket not open. Ready state: ", socket.get_ready_state())
		if connected:
			_handle_unexpected_disconnect("Connection lost while sending data.")

func _handle_unexpected_disconnect(reason: String) -> void:
	var was_connected: bool = connected
	var failed_url: String = pending_url if pending_url != "" else connected_url
	socket.close()
	connected = false
	is_connecting = false
	connected_url = ""
	pending_url = ""
	_ping_timer = 0.0
	_silence_timer = 0.0
	room_code = ""
	player_id = 0
	host_id = 0
	assigned_room_name = ""
	peers.clear()
	pending_game_state.clear()
	if was_connected:
		last_disconnect_reason = reason
		disconnected_from_server.emit()
	else:
		last_disconnect_reason = reason
		error_received.emit("Unable to reach relay server at %s" % failed_url)
		if active_room_code != "" and active_match_started:
			disconnected_from_server.emit()

func broadcast_action(action_type: String, data: Dictionary = {}) -> void:
	if action_type == "start_game":
		pending_game_state.clear()
		last_game_results.clear()
		_server_stats_received_for_match = false
		local_is_spectator_chat = false
		local_chat_channel = "team"
		set_active_match(room_code, true)
	elif action_type == "return_to_lobby":
		local_is_spectator_chat = false
		local_is_team_2v2 = false
		local_chat_channel = "team"
		clear_active_match()
	send_packet({
		"type": "relay",
		"action": action_type,
		"payload": data
	})

func broadcast_action_to(target_id: int, action_type: String, data: Dictionary = {}) -> void:
	send_packet({
		"type": "relay",
		"action": action_type,
		"target_id": target_id,
		"payload": data
	})

func send_host_snapshot(state_dict: Dictionary) -> void:
	send_packet({
		"type": "host_snapshot",
		"payload": state_dict
	})

func _process(delta: float) -> void:
	if not connected and not is_connecting:
		return

	socket.poll()
	var state: WebSocketPeer.State = socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not connected:
			connected = true
			is_connecting = false
			connected_url = pending_url
			_ping_timer = 0.0
			_silence_timer = 0.0
			connected_to_server.emit()
			print("Connected to WebSocket relay at %s" % connected_url)

		_ping_timer += delta
		_silence_timer += delta

		while socket.get_available_packet_count() > 0:
			_silence_timer = 0.0
			var pkt: PackedByteArray = socket.get_packet()
			var txt: String = pkt.get_string_from_utf8()
			var json: Variant = JSON.parse_string(txt)
			if typeof(json) == TYPE_DICTIONARY:
				handle_incoming_packet(json)

		if _ping_timer >= HEARTBEAT_INTERVAL_SEC:
			_ping_timer = 0.0
			send_packet({ "type": "ping" })

		if connected and _silence_timer >= HEARTBEAT_TIMEOUT_SEC:
			print("Relay connection timed out after %.1fs of silence." % _silence_timer)
			_handle_unexpected_disconnect("Connection timed out (no response from server).")

	elif state == WebSocketPeer.STATE_CLOSED:
		if connected or is_connecting:
			var close_code: int = socket.get_close_code()
			print("Disconnected from relay server. Code: %d, Reason: %s" % [close_code, socket.get_close_reason()])
			_handle_unexpected_disconnect("Disconnected from relay server (code %d)." % close_code)

func _parse_peers(raw_peers: Array) -> Array:
	var parsed: Array = []
	for p in raw_peers:
		if typeof(p) == TYPE_DICTIONARY:
			var pid: int = int(p.get("id", 0))
			var wins_val: int = int(p.get("wins", get_player_wins(pid)))
			var losses_val: int = int(p.get("losses", get_player_losses(pid)))
			if p.has("wins") or p.has("losses"):
				player_stats[pid] = { "wins": wins_val, "losses": losses_val }
			parsed.append({
				"id": pid,
				"name": str(p.get("name", "Player")),
				"is_host": bool(p.get("is_host", false)),
				"disconnected": bool(p.get("disconnected", false)),
				"wins": wins_val,
				"losses": losses_val
			})
	return parsed

func _apply_room_entry(data: Dictionary, default_host_to_player: bool) -> void:
	room_code = str(data.get("roomCode", ""))
	player_id = int(data.get("playerId", 0))
	host_id = int(data.get("hostId", player_id if default_host_to_player else 0))
	assigned_room_name = str(data.get("assignedName", my_nickname))
	player_stats.clear()
	_server_stats_received_for_match = false
	local_is_spectator_chat = false
	clear_chat_history()
	peers = _parse_peers(data.get("peers", []))
	set_active_match(room_code, false)

func _check_host_promotion(data: Dictionary) -> void:
	var raw_mig: Variant = data.get("migratedState", null)
	if is_host() and typeof(raw_mig) == TYPE_DICTIONARY:
		var mig_dict: Dictionary = raw_mig
		if not mig_dict.is_empty():
			host_promoted.emit(mig_dict)

func handle_incoming_packet(data: Dictionary) -> void:
	var type: String = str(data.get("type", ""))
	match type:
		"pong":
			return
		"room_created":
			_apply_room_entry(data, true)
			room_created.emit(room_code)
			peers_updated.emit(peers, host_id)
		"room_joined":
			_apply_room_entry(data, false)
			room_joined.emit(room_code)
			peers_updated.emit(peers, host_id)
		"room_rejoined":
			room_code = str(data.get("roomCode", ""))
			player_id = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", 0))
			assigned_room_name = str(data.get("assignedName", my_nickname))
			var started: bool = bool(data.get("started", false))
			player_stats.clear()
			_server_stats_received_for_match = false
			peers = _parse_peers(data.get("peers", []))
			set_active_match(room_code, started)
			pending_game_state.clear()
			var raw_last: Variant = data.get("lastState", null)
			if typeof(raw_last) == TYPE_DICTIONARY:
				var last_dict: Dictionary = raw_last
				if not last_dict.is_empty() and not bool(last_dict.get("is_game_over", false)):
					pending_game_state = last_dict
			room_rejoined.emit(room_code, started)
			peers_updated.emit(peers, host_id)
		"chat":
			var sid: int = int(data.get("sender_id", 0))
			var sname: String = str(data.get("sender_name", "Player")).strip_edges()
			if sname == "":
				sname = "Player"
			var ctext: String = str(data.get("text", "")).strip_edges()
			var is_spec: bool = bool(data.get("spectator", false))
			var is_team: bool = bool(data.get("team_msg", false))
			if ctext != "":
				_push_chat_entry(sid, sname, ctext, false, is_spec, is_team)
		"stats_updated":
			_server_stats_received_for_match = true
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			peers_updated.emit(peers, host_id)
		"peers_updated":
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			peers_updated.emit(peers, host_id)
		"player_joined":
			var pid: int = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			peer_joined.emit(pid)
			peers_updated.emit(peers, host_id)
		"player_left":
			var pid: int = int(data.get("playerId", 0))
			last_peer_leave_reason = str(data.get("reason", "left"))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			_check_host_promotion(data)
			peer_left.emit(pid)
			peers_updated.emit(peers, host_id)
		"peer_disconnected":
			var pid: int = int(data.get("playerId", 0))
			var pname: String = str(data.get("name", "Player"))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			_check_host_promotion(data)
			append_system_chat("%s lost connection" % pname)
			peer_disconnected.emit(pid, pname)
			peers_updated.emit(peers, host_id)
		"peer_reconnected":
			var pid: int = int(data.get("playerId", 0))
			var pname: String = str(data.get("name", "Player"))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			append_system_chat("%s reconnected" % pname)
			peer_reconnected.emit(pid, pname)
			peers_updated.emit(peers, host_id)
		"error":
			var err_code: String = str(data.get("code", ""))
			var msg: String = str(data.get("message", "Unknown error"))
			if err_code == "ROOM_NOT_FOUND" or err_code == "REJOIN_FAILED":
				clear_active_match()
			error_code_received.emit(err_code, msg)
			error_received.emit(msg)
		_:
			var action: String = str(data.get("action", ""))
			var sender_id: int = int(data.get("sender_id", 0))
			if action in ["start_game", "return_to_lobby", "sync_state", "room_settings"] and host_id != 0 and sender_id != host_id:
				return
			if action == "start_game":
				pending_game_state.clear()
				last_game_results.clear()
				_server_stats_received_for_match = false
				local_is_spectator_chat = false
				local_chat_channel = "team"
				set_active_match(room_code, true)
			elif action == "return_to_lobby":
				local_is_spectator_chat = false
				local_is_team_2v2 = false
				local_chat_channel = "team"
				clear_active_match()
			elif action == "sync_state":
				var raw_payload: Variant = data.get("payload", {})
				if typeof(raw_payload) == TYPE_DICTIONARY:
					var payload_dict: Dictionary = raw_payload
					if bool(payload_dict.get("is_game_over", false)):
						pending_game_state.clear()
					else:
						pending_game_state = payload_dict
			message_received.emit(data)
