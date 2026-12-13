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

var socket: WebSocketPeer = WebSocketPeer.new()
var connected: bool = false
var is_connecting: bool = false
var connected_url: String = ""
var pending_url: String = ""
var room_code: String = ""
var player_id: int = 0
var host_id: int = 0
const DEFAULT_SERVER_URL := "wss://unoundet.onrender.com"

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

# Room chat state (capped at 15 messages)
const MAX_CHAT_HISTORY := 15
const CHAT_COOLDOWN_MSEC := 1000
var chat_history: Array = []
var chat_unread_count: int = 0
var chat_has_unread_player_msg: bool = false
var chat_is_open: bool = false
var _last_chat_sent_msec: int = 0

func get_chat_cooldown_remaining_msec() -> int:
	if _last_chat_sent_msec <= 0:
		return 0
	var elapsed: int = Time.get_ticks_msec() - _last_chat_sent_msec
	return maxi(0, CHAT_COOLDOWN_MSEC - elapsed)

func send_chat_message(raw_text: String) -> bool:
	if not connected or room_code == "":
		return false
	var cleaned: String = raw_text.strip_edges()
	if cleaned == "":
		return false
	if get_chat_cooldown_remaining_msec() > 0:
		return false
	if cleaned.length() > 100:
		cleaned = cleaned.left(100)
	_last_chat_sent_msec = Time.get_ticks_msec()
	send_packet({
		"type": "chat",
		"text": cleaned
	})
	return true

func _push_chat_entry(sender_id: int, sender_name: String, text: String, is_system: bool) -> void:
	var clean_txt: String = text.strip_edges()
	if clean_txt == "":
		return
	if not is_system and clean_txt.length() > 100:
		clean_txt = clean_txt.left(100)
	chat_history.append({
		"sender_id": sender_id,
		"sender_name": sender_name,
		"text": clean_txt,
		"is_system": is_system
	})
	while chat_history.size() > MAX_CHAT_HISTORY:
		chat_history.pop_front()
	if not chat_is_open:
		chat_unread_count += 1
		if not is_system and sender_id != player_id:
			chat_has_unread_player_msg = true
	chat_message_received.emit(sender_id, sender_name, clean_txt, is_system)

func append_system_chat(text: String) -> void:
	_push_chat_entry(0, "", text, true)

func mark_chat_read() -> void:
	chat_unread_count = 0
	chat_has_unread_player_msg = false

func clear_chat_history() -> void:
	chat_history.clear()
	chat_unread_count = 0
	chat_has_unread_player_msg = false
	_last_chat_sent_msec = 0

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

var _ping_timer: float = 0.0
var _silence_timer: float = 0.0

const HEARTBEAT_INTERVAL_SEC := 15.0
const HEARTBEAT_TIMEOUT_SEC := 45.0
const CONFIG_PATH := "user://uno_relay.cfg"

func _ready() -> void:
	set_process(true)
	randomize()
	_load_saved_config()
	_load_active_session()
	_detect_web_params()

func _generate_session_token() -> String:
	return "%08x%08x%08x" % [randi(), randi(), Time.get_ticks_usec() & 0xFFFFFFFF]

func _load_saved_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_url: String = str(cfg.get_value("network", "server_url", "")).strip_edges()
		if saved_url != "":
			server_url = saved_url
		var saved_nick: String = str(cfg.get_value("player", "nickname", "")).strip_edges()
		if saved_nick != "":
			my_nickname = saved_nick
		offline_bot_count = clampi(int(cfg.get_value("offline", "bot_count", 1)), 1, 3)
		var saved_rs: Variant = cfg.get_value("offline", "room_settings", {})
		if typeof(saved_rs) == TYPE_DICTIONARY:
			var rs_dict: Dictionary = saved_rs
			if not rs_dict.is_empty():
				room_settings = RoomSettings.from_dict(rs_dict)
		session_token = str(cfg.get_value("session", "token", "")).strip_edges()
		active_room_code = str(cfg.get_value("session", "active_room", "")).strip_edges().to_upper()
		active_match_started = bool(cfg.get_value("session", "active_started", false))

func _load_active_session() -> void:
	if OS.has_feature("web"):
		var web_tok_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_session_token') || ''", true)
		var web_tok: String = str(web_tok_var).strip_edges() if typeof(web_tok_var) == TYPE_STRING else ""
		if web_tok == "":
			web_tok = _generate_session_token()
			JavaScriptBridge.eval("window.sessionStorage.setItem('uno_session_token', %s)" % JSON.stringify(web_tok), true)
		session_token = web_tok

		var web_btok_var: Variant = JavaScriptBridge.eval("window.localStorage.getItem('uno_browser_token') || ''", true)
		var web_btok: String = str(web_btok_var).strip_edges() if typeof(web_btok_var) == TYPE_STRING else ""
		if web_btok == "":
			web_btok = _generate_session_token()
			JavaScriptBridge.eval("window.localStorage.setItem('uno_browser_token', %s)" % JSON.stringify(web_btok), true)
		browser_token = web_btok

		var web_room_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_active_room') || ''", true)
		var web_room: String = str(web_room_var).strip_edges().to_upper() if typeof(web_room_var) == TYPE_STRING else ""
		var web_started_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_active_started') || ''", true)
		var web_started: String = str(web_started_var).strip_edges() if typeof(web_started_var) == TYPE_STRING else ""
		active_room_code = web_room
		active_match_started = (web_started == "1")
	else:
		if session_token == "":
			session_token = _generate_session_token()
			save_config()
		browser_token = session_token

func _save_active_session_to_storage() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"window.sessionStorage.setItem('uno_active_room', %s); window.sessionStorage.setItem('uno_active_started', %s);" % [
				JSON.stringify(active_room_code),
				JSON.stringify("1" if active_match_started else "0")
			],
			true
		)
	else:
		save_config()

func set_active_match(code: String, started: bool) -> void:
	active_room_code = code.strip_edges().to_upper()
	active_match_started = started and (active_room_code != "")
	_save_active_session_to_storage()

func clear_active_match() -> void:
	active_room_code = ""
	active_match_started = false
	pending_game_state.clear()
	_save_active_session_to_storage()

func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("network", "server_url", server_url.strip_edges())
	cfg.set_value("player", "nickname", my_nickname)
	cfg.set_value("offline", "bot_count", offline_bot_count)
	cfg.set_value("offline", "room_settings", room_settings.to_dict())
	cfg.set_value("session", "token", session_token)
	cfg.set_value("session", "active_room", active_room_code)
	cfg.set_value("session", "active_started", active_match_started)
	cfg.save(CONFIG_PATH)

static func normalize_server_url(raw_url: String) -> String:
	var u: String = raw_url.strip_edges().replace(" ", "").replace("\r", "").replace("\n", "").replace("\t", "")
	if u == "":
		return ""
	if u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif not u.begins_with("ws://") and not u.begins_with("wss://"):
		var has_non_tls_port: bool = u.contains(":") and not u.ends_with(":443") and not u.contains(":443/")
		if u.begins_with("localhost") or u.begins_with("127.") or u.begins_with("0.0.0.0") or u.begins_with("192.168.") or u.begins_with("10.") or u.begins_with("172.") or has_non_tls_port:
			u = "ws://" + u
		else:
			u = "wss://" + u
	if u.begins_with("ws://0.0.0.0"):
		u = u.replace("ws://0.0.0.0", "ws://localhost")
	elif u.begins_with("wss://0.0.0.0"):
		u = u.replace("wss://0.0.0.0", "wss://localhost")
	while u.ends_with("/"):
		u = u.left(u.length() - 1)
	return u

func _detect_web_params() -> void:
	if not OS.has_feature("web"):
		return
	var search_var: Variant = JavaScriptBridge.eval("window.location.search", true)
	if typeof(search_var) == TYPE_STRING:
		var search: String = str(search_var)
		if search != "":
			var query: String = search.trim_prefix("?")
			for pair in query.split("&"):
				var kv: PackedStringArray = pair.split("=", true, 1)
				if kv.size() == 2:
					var k: String = kv[0].uri_decode()
					var v: String = kv[1].uri_decode()
					if k == "room":
						initial_room_code_from_url = v.strip_edges().to_upper()
					elif k == "ws" and v.strip_edges() != "":
						server_url = normalize_server_url(v)
	var proto: String = str(JavaScriptBridge.eval("window.location.protocol", true))
	var host: String = str(JavaScriptBridge.eval("window.location.host", true))
	if server_url == "ws://localhost:3000" and host != "" and not host.begins_with("localhost") and not host.begins_with("127.0.0.1"):
		if not host.contains("itch") and not host.contains("hwcdn"):
			var ws_proto: String = "wss://" if proto == "https:" else "ws://"
			server_url = ws_proto + host

func is_host() -> bool:
	return player_id != 0 and player_id == host_id

func is_peer_disconnected(pid: int) -> bool:
	for p in peers:
		if typeof(p) == TYPE_DICTIONARY and int(p.get("id", 0)) == pid:
			return bool(p.get("disconnected", false))
	return false

func get_invite_link() -> String:
	if room_code == "":
		return ""
	if OS.has_feature("web"):
		var base: String = str(JavaScriptBridge.eval("window.location.origin + window.location.pathname", true))
		if base != "" and base != "null":
			return "%s?room=%s" % [base, room_code]
	return room_code

func copy_text_to_clipboard(text: String) -> bool:
	if text == "":
		return false
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		var escaped: String = JSON.stringify(text)
		var js: String = """
		(function(val) {
			var copied = false;
			try {
				var ta = document.createElement('textarea');
				ta.value = val;
				ta.setAttribute('readonly', '');
				ta.style.position = 'fixed';
				ta.style.left = '-9999px';
				ta.style.top = '0';
				document.body.appendChild(ta);
				ta.focus();
				ta.select();
				copied = document.execCommand('copy');
				document.body.removeChild(ta);
			} catch (e) {}
			try {
				if (navigator.clipboard && navigator.clipboard.writeText) {
					navigator.clipboard.writeText(val).catch(function(){});
				}
			} catch (e) {}
			if (!copied) {
				window.prompt('Copy invite (Ctrl+C):', val);
			}
			return copied;
		})(%s)
		""" % escaped
		var res: Variant = JavaScriptBridge.eval(js, true)
		return bool(res)
	return true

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
	room_code = ""
	player_id = 0
	host_id = 0
	peers.clear()
	player_stats.clear()
	_server_stats_received_for_match = false
	clear_chat_history()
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
	room_code = ""
	player_id = 0
	host_id = 0
	peers.clear()
	player_stats.clear()
	_server_stats_received_for_match = false
	clear_chat_history()
	clear_active_match()

func create_room(nickname: String = "") -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()
	send_packet({ "type": "create_room", "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func join_room(code: String, nickname: String = "") -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()
	var clean_code: String = code.strip_edges().to_upper()
	send_packet({ "type": "join_room", "roomCode": clean_code, "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func rejoin_room(code: String, nickname: String = "") -> void:
	if nickname.strip_edges() != "":
		my_nickname = nickname.strip_edges()
	save_config()
	var clean_code: String = code.strip_edges().to_upper()
	send_packet({ "type": "rejoin_room", "roomCode": clean_code, "name": my_nickname, "sessionToken": session_token, "browserToken": browser_token })

func leave_room() -> void:
	if connected:
		send_packet({ "type": "leave_room" })
	room_code = ""
	host_id = 0
	peers.clear()
	player_stats.clear()
	_server_stats_received_for_match = false
	clear_chat_history()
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
		set_active_match(room_code, true)
	elif action_type == "return_to_lobby":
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

func handle_incoming_packet(data: Dictionary) -> void:
	var type: String = str(data.get("type", ""))
	match type:
		"pong":
			return
		"room_created":
			room_code = str(data.get("roomCode", ""))
			player_id = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", player_id))
			assigned_room_name = str(data.get("assignedName", my_nickname))
			player_stats.clear()
			_server_stats_received_for_match = false
			clear_chat_history()
			peers = _parse_peers(data.get("peers", []))
			set_active_match(room_code, false)
			room_created.emit(room_code)
			peers_updated.emit(peers, host_id)
		"room_joined":
			room_code = str(data.get("roomCode", ""))
			player_id = int(data.get("playerId", 0))
			host_id = int(data.get("hostId", 0))
			assigned_room_name = str(data.get("assignedName", my_nickname))
			player_stats.clear()
			_server_stats_received_for_match = false
			clear_chat_history()
			peers = _parse_peers(data.get("peers", []))
			set_active_match(room_code, false)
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
			if ctext != "":
				_push_chat_entry(sid, sname, ctext, false)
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
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			var raw_mig: Variant = data.get("migratedState", null)
			if is_host() and typeof(raw_mig) == TYPE_DICTIONARY:
				var mig_dict: Dictionary = raw_mig
				if not mig_dict.is_empty():
					host_promoted.emit(mig_dict)
			peer_left.emit(pid)
			peers_updated.emit(peers, host_id)
		"peer_disconnected":
			var pid: int = int(data.get("playerId", 0))
			var pname: String = str(data.get("name", "Player"))
			host_id = int(data.get("hostId", host_id))
			peers = _parse_peers(data.get("peers", []))
			var raw_mig: Variant = data.get("migratedState", null)
			if is_host() and typeof(raw_mig) == TYPE_DICTIONARY:
				var mig_dict: Dictionary = raw_mig
				if not mig_dict.is_empty():
					host_promoted.emit(mig_dict)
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
				set_active_match(room_code, true)
			elif action == "return_to_lobby":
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
