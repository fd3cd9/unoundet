extends MatchBoardController

var _game_over_triggered: bool = false
var _is_reconnecting: bool = false
var _reconnect_loop_active: bool = false
var _reconnect_attempts: int = 0
var _my_player_id: int = 0
var _bot_busy: bool = false
var _bot_broadcast_queued: bool = false
var _spectating_players: Dictionary = {}

func _ready() -> void:
	_init_match_board()

	var chat_widget := OnlineChatWidget.new()
	add_child(chat_widget)

	Network.connected_to_server.connect(_on_connected_to_server)
	Network.room_rejoined.connect(_on_room_rejoined)
	Network.host_promoted.connect(_on_host_promoted)
	Network.message_received.connect(_on_network_message)
	Network.peer_left.connect(_on_peer_left)
	Network.peer_disconnected.connect(_on_peer_disconnected)
	Network.peer_reconnected.connect(_on_peer_reconnected)
	Network.disconnected_from_server.connect(_on_disconnected)
	Network.error_received.connect(_on_network_error)
	Network.error_code_received.connect(_on_network_error_code)

	_my_player_id = Network.player_id

	engine = GameEngine.new(Network.room_settings)
	engine.state_changed.connect(_on_state_changed)
	engine.game_over.connect(_on_game_over)

	if not Network.connected:
		if Network.active_room_code != "":
			_start_auto_reconnect()
		else:
			status_label.text = "Not connected to relay server. Returning..."
			call_deferred("_return_to_online_menu")
		return

	if not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
		engine.apply_state_dict(Network.pending_game_state)
		Network.pending_game_state.clear()
		if Network.is_host():
			_broadcast_full_state()
			_trigger_bot_if_needed()
	elif Network.is_host():
		_setup_host_match()
	else:
		status_label.text = "Syncing match state from host..."
		Network.broadcast_action("request_sync", {})

func _setup_host_match() -> void:
	_spectating_players.clear()
	var is_2v2: bool = (Network.room_settings != null and Network.room_settings.is_team_2v2())
	Network.local_is_team_2v2 = is_2v2
	var player_list: Array = []
	var used_ids: Dictionary = {}
	var used_names: Dictionary = {}
	if is_2v2:
		var t1_list: Array = []
		var t2_list: Array = []
		for p in Network.peers:
			var pid: int = int(p["id"])
			var pname: String = str(p["name"])
			used_ids[pid] = true
			used_names[pname.strip_edges().to_lower()] = true
			var t_val: int = int(Network.room_settings.online_team_assignments.get(str(pid), 0))
			if t_val != 1 and t_val != 2:
				t_val = 1 if t1_list.size() <= t2_list.size() else 2
			var entry: Dictionary = { "id": pid, "name": pname, "is_bot": false, "team": t_val }
			if t_val == 1 and t1_list.size() < 2:
				t1_list.append(entry)
			elif t2_list.size() < 2:
				entry["team"] = 2
				t2_list.append(entry)
			else:
				entry["team"] = 1
				t1_list.append(entry)
		var bot_num: int = 1
		var t1_bots: int = clampi(Network.room_settings.online_bots_team1, 0, maxi(0, 2 - t1_list.size()))
		for _i in range(t1_bots):
			var bot_id: int = 100 + bot_num
			while used_ids.has(bot_id):
				bot_id += 1
			var bot_name: String = "Bot %d" % bot_num
			while used_names.has(bot_name.to_lower()):
				bot_num += 1
				bot_name = "Bot %d" % bot_num
			used_ids[bot_id] = true
			used_names[bot_name.to_lower()] = true
			t1_list.append({ "id": bot_id, "name": bot_name, "is_bot": true, "team": 1 })
			bot_num += 1
		var t2_bots: int = clampi(Network.room_settings.online_bots_team2, 0, maxi(0, 2 - t2_list.size()))
		for _i in range(t2_bots):
			var bot_id2: int = 100 + bot_num
			while used_ids.has(bot_id2):
				bot_id2 += 1
			var bot_name2: String = "Bot %d" % bot_num
			while used_names.has(bot_name2.to_lower()):
				bot_num += 1
				bot_name2 = "Bot %d" % bot_num
			used_ids[bot_id2] = true
			used_names[bot_name2.to_lower()] = true
			t2_list.append({ "id": bot_id2, "name": bot_name2, "is_bot": true, "team": 2 })
			bot_num += 1
		player_list.append_array(t1_list)
		player_list.append_array(t2_list)
	else:
		for p in Network.peers:
			var pid: int = int(p["id"])
			var pname: String = str(p["name"])
			used_ids[pid] = true
			used_names[pname.strip_edges().to_lower()] = true
			player_list.append({
				"id": pid,
				"name": pname,
				"is_bot": false
			})
		var max_bots: int = maxi(0, 4 - player_list.size())
		var bot_count: int = clampi(Network.room_settings.online_bot_count, 0, max_bots)
		var bot_num: int = 1
		for _i in range(bot_count):
			var bot_id: int = 100 + bot_num
			while used_ids.has(bot_id):
				bot_id += 1
			var bot_name: String = "Bot %d" % bot_num
			while used_names.has(bot_name.to_lower()):
				bot_num += 1
				bot_name = "Bot %d" % bot_num
			used_ids[bot_id] = true
			used_names[bot_name.to_lower()] = true
			player_list.append({
				"id": bot_id,
				"name": bot_name,
				"is_bot": true
			})
			bot_num += 1
	engine.setup_game(player_list)
	_broadcast_full_state()
	_trigger_bot_if_needed()

func _exit_tree() -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	var sigs := [
		[Network.connected_to_server, _on_connected_to_server],
		[Network.room_rejoined, _on_room_rejoined],
		[Network.host_promoted, _on_host_promoted],
		[Network.message_received, _on_network_message],
		[Network.peer_left, _on_peer_left],
		[Network.peer_disconnected, _on_peer_disconnected],
		[Network.peer_reconnected, _on_peer_reconnected],
		[Network.disconnected_from_server, _on_disconnected],
		[Network.error_received, _on_network_error],
		[Network.error_code_received, _on_network_error_code]
	]
	for pair in sigs:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if sig.is_connected(cb):
			sig.disconnect(cb)

func _get_local_player_id() -> int:
	if Network.player_id != 0:
		_my_player_id = Network.player_id
	return _my_player_id

func _can_local_interact() -> bool:
	return not _is_reconnecting and Network.connected

func _should_play_first_turn_sound() -> bool:
	return not _is_reconnecting

func _should_show_status_from_engine() -> bool:
	return not _is_reconnecting

func _is_peer_offline(pid: int) -> bool:
	return Network.is_peer_disconnected(pid)

func _get_ordered_opponents(my_id: int) -> Array:
	var res: Array = []
	if engine == null:
		return res
	var player_count: int = engine.players.size()
	var my_seat_idx: int = -1
	for idx in range(player_count):
		if int(engine.players[idx]["id"]) == my_id:
			my_seat_idx = idx
			break
	var start_offset: int = 1 if my_seat_idx >= 0 else 0
	for offset in range(start_offset, player_count):
		var seat_idx: int = (my_seat_idx + offset) % player_count if my_seat_idx >= 0 else offset
		var p: Dictionary = engine.players[seat_idx]
		if int(p["id"]) != my_id:
			res.append(p)
	return res

func _return_to_online_menu() -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _is_player_allowed_spectate(pid: int) -> bool:
	if engine == null or not bool(_spectating_players.get(pid, false)):
		return false
	if engine.team_2v2_active or engine.team_2v2_collapsed_to_1v1:
		return false
	var p: Dictionary = engine.find_player(pid)
	return (not p.is_empty() and int(p.get("finished_rank", 0)) > 0)

func _send_state_to_peer(target_pid: int) -> void:
	if not Network.is_host() or engine == null:
		return
	if target_pid == Network.player_id or target_pid <= 0:
		return
	var reveal_all: bool = _is_player_allowed_spectate(target_pid)
	var masked: Dictionary = engine.get_masked_state_for_player(target_pid, reveal_all)
	Network.broadcast_action_to(target_pid, "sync_state", masked)

func _broadcast_full_state() -> void:
	if not Network.is_host() or engine == null:
		return
	Network.send_host_snapshot(engine.get_state_dict())
	for p in Network.peers:
		var pid: int = int(p.get("id", 0))
		if pid != 0 and pid != Network.player_id and not bool(p.get("disconnected", false)):
			_send_state_to_peer(pid)

func _on_host_promoted(migrated_state: Dictionary) -> void:
	if engine != null and not migrated_state.is_empty():
		engine.apply_state_dict(migrated_state)
		status_label.text = "You are now the room host!"
		_broadcast_full_state()
		_refresh_ui()
		_trigger_bot_if_needed()

func _on_network_message(data: Dictionary) -> void:
	var action: String = str(data.get("action", ""))
	var sender_id: int = int(data.get("sender_id", 0))
	var payload: Variant = data.get("payload", {})

	if Network.is_host():
		if action == "request_sync":
			_send_state_to_peer(sender_id)
			return
		if action == "player_action" and typeof(payload) == TYPE_DICTIONARY:
			_execute_action_on_host(sender_id, payload)
			return
	else:
		if action == "sync_state" and sender_id == Network.host_id and typeof(payload) == TYPE_DICTIONARY:
			if engine != null:
				var is_over: bool = bool(payload.get("is_game_over", false))
				if is_over:
					var has_finished_player: bool = false
					var p_list: Array = payload.get("players", [])
					for p_data in p_list:
						if int(p_data.get("finished_rank", 0)) > 0 or p_data.get("hand", []).is_empty():
							has_finished_player = true
							break
					if not has_finished_player:
						return
				engine.apply_state_dict(payload)
			return

func _execute_action_on_host(pid: int, payload: Dictionary) -> void:
	if engine == null:
		return
	var cmd: String = str(payload.get("cmd", ""))
	var res: Dictionary = {}
	match cmd:
		"play_card":
			var raw_drops: Variant = payload.get("discard_ids", [])
			var drop_ids: Array = raw_drops if typeof(raw_drops) == TYPE_ARRAY else []
			res = engine.play_card(pid, str(payload.get("card_id", "")), int(payload.get("chosen_color", CardCatalog.CLR_RED)), int(payload.get("target_id", 0)), drop_ids)
		"opening_swap":
			res = engine.perform_opening_swap(pid, str(payload.get("hand_card_id", "")), int(payload.get("table_index", 0)))
		"opening_pass":
			res = engine.pass_opening_draft(pid)
		"set_spectating":
			var sp_player: Dictionary = engine.find_player(pid)
			if not sp_player.is_empty() and int(sp_player.get("finished_rank", 0)) > 0:
				if bool(payload.get("enabled", false)):
					_spectating_players[pid] = true
				else:
					_spectating_players.erase(pid)
				if pid != Network.player_id:
					_send_state_to_peer(pid)
			return
		"choose_craft":
			res = engine.choose_crafted_card(pid, int(payload.get("super_weight", 0)))
		"draw_market":
			res = engine.draw_market_card(pid, int(payload.get("table_index", 0)))
		"pass_turn":
			res = engine.pass_turn(pid)
		"call_uno":
			res = engine.call_uno(pid)
		"request_trade":
			res = engine.request_trade(pid, int(payload.get("to_id", 0)), str(payload.get("card_id", "")))
		"respond_trade":
			res = engine.respond_trade(pid, bool(payload.get("accept", false)), str(payload.get("card_id", "")))
		"return_trade":
			res = engine.return_trade(pid)
		"select_pile":
			res = engine.select_pile(pid, int(payload.get("pile_idx", 0)))
		"skip_blocked_pile":
			res = engine.skip_blocked_pile(pid)
		"swap_teammate":
			res = engine.swap_with_teammate(pid, str(payload.get("my_card_id", "")), str(payload.get("mate_card_id", "")))
	if res.get("success", false):
		_broadcast_full_state()
		_trigger_bot_if_needed()

func _send_my_action(payload: Dictionary) -> void:
	if _is_reconnecting or not Network.connected:
		status_label.text = "Reconnecting... please wait."
		return
	if Network.is_host():
		_execute_action_on_host(Network.player_id, payload)
	else:
		Network.broadcast_action("player_action", payload)

func _on_peer_disconnected(pid: int, pname: String) -> void:
	if Network.is_host() and engine != null and not engine.is_game_over:
		if engine.cancel_pending_trade_for_player(pid):
			_broadcast_full_state()
			_trigger_bot_if_needed()
	status_label.text = "%s lost connection (waiting up to 3m to reconnect)..." % pname
	_refresh_ui()

func _on_peer_reconnected(_pid: int, pname: String) -> void:
	status_label.text = "%s reconnected!" % pname
	if Network.is_host() and engine != null and not engine.is_game_over:
		_broadcast_full_state()
	_refresh_ui()

func _on_peer_left(pid: int) -> void:
	var left_name: String = "Player %d" % pid
	if engine != null:
		var lp: Dictionary = engine.find_player(pid)
		if not lp.is_empty():
			left_name = str(lp.get("name", left_name))
	_spectating_players.erase(pid)
	if engine != null and engine.team_2v2_active:
		if Network.last_peer_leave_reason == "left":
			status_label.text = "%s left the match (replaced by Bot)." % left_name
			if Network.is_host() and not engine.is_game_over:
				engine.convert_player_to_bot(pid)
				_broadcast_full_state()
				_trigger_bot_if_needed()
		else:
			status_label.text = "%s disconnected (waiting for reconnect)..." % left_name
		_refresh_ui()
		return
	status_label.text = "%s left the match." % left_name
	if Network.is_host() and engine != null and not engine.is_game_over:
		engine.handle_player_abandon(pid)
		_broadcast_full_state()
		_trigger_bot_if_needed()
	_refresh_ui()

func _on_network_error(err_msg: String) -> void:
	if _is_reconnecting:
		status_label.text = "Reconnecting (%s)..." % err_msg
	else:
		status_label.text = "Network error: %s" % err_msg

func _on_network_error_code(err_code: String, err_msg: String) -> void:
	if err_code == "ROOM_NOT_FOUND" or err_code == "REJOIN_FAILED":
		_is_reconnecting = false
		_reconnect_loop_active = false
		Network.clear_active_match()
		status_label.text = "%s. Returning to menu..." % err_msg
		_return_to_online_menu()

func _on_disconnected() -> void:
	if _game_over_triggered or (engine != null and engine.is_game_over):
		return
	if Network.active_room_code == "":
		if Network.last_disconnect_reason == "":
			Network.last_disconnect_reason = "Connection lost during match."
		status_label.text = "%s Returning to menu..." % Network.last_disconnect_reason
		pass_button.disabled = true
		uno_button.disabled = true
		trade_button.disabled = true
		_return_to_online_menu()
		return
	_start_auto_reconnect()

func _start_auto_reconnect() -> void:
	_is_reconnecting = true
	_refresh_ui()
	if _reconnect_loop_active:
		return
	_reconnect_loop_active = true
	_reconnect_attempts = 0
	_run_reconnect_loop()

func _run_reconnect_loop() -> void:
	while is_inside_tree() and _is_reconnecting and not _game_over_triggered and Network.active_room_code != "":
		_reconnect_attempts += 1
		status_label.text = "Connection lost. Reconnecting to %s (attempt %d)..." % [Network.active_room_code, _reconnect_attempts]
		if not Network.connected and not Network.is_connecting:
			Network.connect_to_relay(Network.server_url)
		await get_tree().create_timer(3.0).timeout
	_reconnect_loop_active = false

func _on_connected_to_server() -> void:
	if _is_reconnecting and Network.active_room_code != "":
		status_label.text = "Connected. Rejoining room %s..." % Network.active_room_code
		Network.rejoin_room(Network.active_room_code, Network.my_nickname)

func _on_room_rejoined(code: String, started: bool) -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	_reconnect_attempts = 0
	if Network.player_id != 0:
		_my_player_id = Network.player_id
	if not started:
		Network.clear_active_match()
		status_label.text = "Match in room %s already ended. Returning to room..." % code
		_return_to_online_menu()
		return
	if Network.is_host():
		if engine != null and not engine.players.is_empty():
			_broadcast_full_state()
			_trigger_bot_if_needed()
		elif not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
			_broadcast_full_state()
			_trigger_bot_if_needed()
	else:
		if not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
		Network.broadcast_action("request_sync", {})
	status_label.text = "Reconnected to room %s!" % code
	_refresh_ui()

func _flush_bot_broadcast() -> void:
	_bot_broadcast_queued = false
	if Network.is_host() and Network.connected and not _is_reconnecting:
		_broadcast_full_state()

func _trigger_bot_if_needed() -> void:
	if _bot_busy or not Network.is_host() or not Network.connected or _is_reconnecting or _game_over_triggered:
		return
	if engine == null or engine.is_game_over or engine.players.is_empty():
		return

	if engine.opening_draft_active:
		var active_draft_pid: int = engine.get_active_opening_draft_player_id()
		var draft_p: Dictionary = engine.find_player(active_draft_pid)
		if not draft_p.is_empty() and bool(draft_p.get("is_bot", false)):
			_bot_busy = true
			await UnoBotAI.handle_opening_draft_move(engine, active_draft_pid)
			_bot_busy = false
			if is_inside_tree():
				_trigger_bot_if_needed()
		return

	if not engine.pending_trade.is_empty():
		var target_id: int = int(engine.pending_trade.get("to_id", 0))
		var target: Dictionary = engine.find_player(target_id)
		if not target.is_empty() and bool(target.get("is_bot", false)):
			_bot_busy = true
			await UnoBotAI.handle_pending_trade(engine, target_id)
			_bot_busy = false
			if is_inside_tree():
				_trigger_bot_if_needed()
		return

	var cur: Dictionary = engine.get_current_player()
	if not cur.is_empty() and bool(cur.get("is_bot", false)):
		_bot_busy = true
		await UnoBotAI.make_bot_move(engine, int(cur["id"]))
		_bot_busy = false
		if is_inside_tree():
			_trigger_bot_if_needed()

func _on_state_changed() -> void:
	_refresh_ui()
	if Network.is_host() and _bot_busy and not _bot_broadcast_queued:
		_bot_broadcast_queued = true
		call_deferred("_flush_bot_broadcast")

func _on_game_over(results: Array) -> void:
	if _game_over_triggered:
		return
	_game_over_triggered = true
	_is_reconnecting = false
	_reconnect_loop_active = false
	_spectating_players.clear()
	Network.local_is_spectator_chat = false
	Network.local_is_team_2v2 = false
	Network.last_game_results = results
	Network.last_game_was_online = true
	if Network.is_host():
		Network.send_match_results(results)
	Network.record_match_results(results)
	Network.clear_active_match()
	if Network.is_host():
		Network.broadcast_action("return_to_lobby", {})
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_offline/game_end_offline.tscn")

func _submit_play_card(card_id: String, chosen_color: int, target_id: int, discard_ids: Array = []) -> void:
	var payload: Dictionary = { "cmd": "play_card", "card_id": card_id, "chosen_color": chosen_color }
	if target_id != 0:
		payload["target_id"] = target_id
	if not discard_ids.is_empty():
		payload["discard_ids"] = discard_ids
	_send_my_action(payload)

func _submit_opening_swap(hand_card_id: String, table_index: int) -> void:
	_send_my_action({ "cmd": "opening_swap", "hand_card_id": hand_card_id, "table_index": table_index })

func _submit_opening_pass() -> void:
	_send_my_action({ "cmd": "opening_pass" })

func _submit_set_spectating(enabled: bool) -> void:
	_send_my_action({ "cmd": "set_spectating", "enabled": enabled })

func _sync_spectator_chat_flag(is_spec_chat: bool) -> void:
	Network.local_is_spectator_chat = is_spec_chat

func _submit_choose_craft(super_weight: int) -> void:
	_send_my_action({ "cmd": "choose_craft", "super_weight": super_weight })

func _submit_draw_market(idx: int) -> void:
	AppOverlay.play_take_deck_sound()
	_send_my_action({ "cmd": "draw_market", "table_index": idx })

func _submit_pass_turn() -> void:
	_send_my_action({ "cmd": "pass_turn" })

func _submit_call_uno() -> void:
	_send_my_action({ "cmd": "call_uno" })

func _submit_request_trade(to_id: int, card_id: String) -> void:
	_send_my_action({
		"cmd": "request_trade",
		"to_id": to_id,
		"card_id": card_id
	})

func _submit_respond_trade(accept: bool, card_id: String = "") -> void:
	var payload: Dictionary = { "cmd": "respond_trade", "accept": accept }
	if accept:
		payload["card_id"] = card_id
	_send_my_action(payload)

func _submit_return_trade() -> void:
	_send_my_action({ "cmd": "return_trade" })

func _submit_select_pile(pile_idx: int) -> void:
	_send_my_action({ "cmd": "select_pile", "pile_idx": pile_idx })

func _submit_skip_blocked_pile() -> void:
	_send_my_action({ "cmd": "skip_blocked_pile" })

func _submit_swap_teammate(my_card_id: String, mate_card_id: String) -> void:
	_send_my_action({ "cmd": "swap_teammate", "my_card_id": my_card_id, "mate_card_id": mate_card_id })

func _on_back_pressed() -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	Network.local_is_spectator_chat = false
	Network.local_is_team_2v2 = false
	Network.leave_room()
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")
