extends MatchBoardController

const MY_PLAYER_ID := 1

var _bot_busy: bool = false

func _ready() -> void:
	_init_match_board()

	engine = GameEngine.new(Network.room_settings)
	engine.state_changed.connect(_on_state_changed)
	engine.game_over.connect(_on_game_over)
	engine.trade_requested.connect(_on_trade_requested)

	var player_list: Array = []
	var bot_count := clampi(Network.offline_bot_count, 1, 3)
	var is_2v2: bool = (Network.room_settings != null and Network.room_settings.is_team_2v2())
	if is_2v2:
		player_list.append({"id": MY_PLAYER_ID, "name": Network.my_nickname if Network.my_nickname != "" else "You", "is_bot": false, "team": 1})
		if bot_count == 3:
			player_list.append({"id": 101, "name": "Bot 1", "is_bot": true, "team": 1})
			player_list.append({"id": 102, "name": "Bot 2", "is_bot": true, "team": 2})
			player_list.append({"id": 103, "name": "Bot 3", "is_bot": true, "team": 2})
		elif bot_count == 2:
			player_list.append({"id": 101, "name": "Bot 1", "is_bot": true, "team": 2})
			player_list.append({"id": 102, "name": "Bot 2", "is_bot": true, "team": 2})
		else:
			player_list.append({"id": 101, "name": "Bot 1", "is_bot": true, "team": 2})
	else:
		player_list.append({"id": MY_PLAYER_ID, "name": Network.my_nickname if Network.my_nickname != "" else "You", "is_bot": false})
		for i in range(1, bot_count + 1):
			player_list.append({"id": 100 + i, "name": "Bot %d" % i, "is_bot": true})

	engine.setup_game(player_list)

func _get_local_player_id() -> int:
	return MY_PLAYER_ID

func _on_state_changed() -> void:
	_refresh_ui()
	_trigger_bot_if_needed()

func _trigger_bot_if_needed() -> void:
	if _bot_busy or engine == null or engine.is_game_over:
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
		var target := engine.find_player(target_id)
		if not target.is_empty() and target["is_bot"]:
			_bot_busy = true
			await UnoBotAI.handle_pending_trade(engine, target_id)
			_bot_busy = false
			if is_inside_tree():
				_trigger_bot_if_needed()
		return

	var cur := engine.get_current_player()
	if not cur.is_empty() and cur["is_bot"]:
		_bot_busy = true
		await UnoBotAI.make_bot_move(engine, cur["id"])
		_bot_busy = false
		if is_inside_tree():
			_trigger_bot_if_needed()

func _on_trade_requested(_from_id: int, _to_id: int) -> void:
	_refresh_ui()

func _on_game_over(results: Array) -> void:
	Network.last_game_results = results
	Network.last_game_was_online = false
	await get_tree().create_timer(0.8).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_offline/game_end_offline.tscn")

func _submit_play_card(card_id: String, chosen_color: int, target_id: int, discard_ids: Array = []) -> void:
	_show_action_result(engine.play_card(MY_PLAYER_ID, card_id, chosen_color, target_id, discard_ids))

func _submit_opening_swap(hand_card_id: String, table_index: int) -> void:
	_show_action_result(engine.perform_opening_swap(MY_PLAYER_ID, hand_card_id, table_index))

func _submit_opening_pass() -> void:
	_show_action_result(engine.pass_opening_draft(MY_PLAYER_ID))

func _submit_choose_craft(super_weight: int) -> void:
	_show_action_result(engine.choose_crafted_card(MY_PLAYER_ID, super_weight))

func _submit_draw_market(idx: int) -> void:
	var res := engine.draw_market_card(MY_PLAYER_ID, idx)
	if res.get("success", false):
		AppOverlay.play_take_deck_sound()
	else:
		_show_action_result(res)

func _submit_pass_turn() -> void:
	_show_action_result(engine.pass_turn(MY_PLAYER_ID))

func _submit_call_uno() -> void:
	engine.call_uno(MY_PLAYER_ID)

func _submit_request_trade(to_id: int, card_id: String) -> void:
	_show_action_result(engine.request_trade(MY_PLAYER_ID, to_id, card_id))

func _submit_respond_trade(accept: bool, card_id: String = "") -> void:
	engine.respond_trade(MY_PLAYER_ID, accept, card_id)

func _submit_return_trade() -> void:
	_show_action_result(engine.return_trade(MY_PLAYER_ID))

func _submit_select_pile(pile_idx: int) -> void:
	_show_action_result(engine.select_pile(MY_PLAYER_ID, pile_idx))

func _submit_skip_blocked_pile() -> void:
	_show_action_result(engine.skip_blocked_pile(MY_PLAYER_ID))

func _submit_swap_teammate(my_card_id: String, mate_card_id: String) -> void:
	_show_action_result(engine.swap_with_teammate(MY_PLAYER_ID, my_card_id, mate_card_id))

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
