class_name MatchBoardController
extends Node2D

@onready var opponents_box: HBoxContainer = $OpponentsBox
@onready var hand_scroll: ScrollContainer = $Containers/ScrollContainer
@onready var hand_container: HBoxContainer = $Containers/ScrollContainer/HandPad/HandContainer
@onready var table_container: VBoxContainer = $Containers/TableContainer
@onready var scroll_history: ScrollContainer = $Containers/ScrollHistory
@onready var history_container: HBoxContainer = $Containers/ScrollHistory/HistoryContainer
@onready var current_card_panel: Panel = $CurrentCard
@onready var turn_panel: Panel = $Turn
@onready var turn_label: Label = $Turn/Turn_is
@onready var status_label: Label = $StatusLabel

@onready var pass_button: Button = $Buttons/PassButton
@onready var uno_button: Button = $Buttons/UnoButton
@onready var trade_button: Button = $Buttons/TradeButton
@onready var back_button: Button = $BackButton

@onready var color_picker: GridContainer = $ColorPicker
@onready var trade_offer_panel: PanelContainer = $TradeOfferPanel
@onready var trade_offer_targets: HBoxContainer = $TradeOfferPanel/Margin/VBox/TargetsBox
@onready var trade_offer_cards: HBoxContainer = $TradeOfferPanel/Margin/VBox/CardsScroll/CardsBox

@onready var incoming_trade_panel: PanelContainer = $IncomingTradePanel
@onready var incoming_trade_title: Label = $IncomingTradePanel/Margin/VBox/TitleLabel
@onready var incoming_trade_cards: HBoxContainer = $IncomingTradePanel/Margin/VBox/CardsScroll/CardsBox

var engine: GameEngine
var _pending_wild_card_id: String = ""
var _selected_trade_target_id: int = 0
var _selected_trade_card_id: String = ""
var _selected_incoming_card_id: String = ""
var _direction_indicator: DirectionIndicator = null
var _last_played_card_id: String = ""
var _last_sound_turn_pid: int = -1
var _has_received_first_turn_state: bool = false
var _mode_badge: Label = null
var _super_craft_ui: SuperCraftUi = null
var _purple_color_btn: Button = null
var _trade_preview: TradeMysteryPreview = null
var _hand_animator: HandAnimator = null
var _market_animator: MarketAnimator = null
var _empty_btn_sb: StyleBoxEmpty = StyleBoxEmpty.new()
var _system_log_panel: SystemLogPanel = null
var _purple_counter_refs: Dictionary = {}
var _local_token_refs: Dictionary = {}
var _local_score_refs: Dictionary = {}
var _score_leaderboard_refs: Dictionary = {}
var _turn_pulse_tween: Tween = null
var _turn_pulse_active: bool = false
var _turn_focus_fx: TurnFocusFx = null
var _color_picker_ui: ColorPickerStyler = null
var _trade_result_panel: TradeResultPanel = null
var _last_score_event_seq: int = 0
var _score_fx_initialized: bool = false
var _card_drop_modal: CardDropModal = null
var _opening_swap_banner: OpeningSwapBanner = null
var _draft_selected_hand_card_id: String = ""
var _draft_selected_market_idx: int = -1
var _spectator_bar: SpectatorBar = null
var _is_spectating: bool = false
var _spectate_target_id: int = 0
var _history_drawer: HistoryDrawer = null
var _team_2v2_ui: Team2v2BoardUi = null
var _team_swap_mode: bool = false
var _swap_selected_my_cid: String = ""
var _swap_selected_mate_cid: String = ""
var _center_penalty_refs: Dictionary = {}
var _penalty_pulse_tween: Tween = null
var _penalty_pulse_active: bool = false

func _init_match_board() -> void:
	$ColorPicker/RedButton.pressed.connect(func(): _on_color_chosen(CardCatalog.CLR_RED))
	$ColorPicker/BlueButton.pressed.connect(func(): _on_color_chosen(CardCatalog.CLR_BLUE))
	$ColorPicker/GreenButton.pressed.connect(func(): _on_color_chosen(CardCatalog.CLR_GREEN))
	$ColorPicker/YellowButton.pressed.connect(func(): _on_color_chosen(CardCatalog.CLR_YELLOW))

	_purple_color_btn = Button.new()
	_purple_color_btn.name = "PurpleButton"
	_purple_color_btn.text = tr("Purple")
	_purple_color_btn.custom_minimum_size = Vector2(166, 110)
	_purple_color_btn.focus_mode = Control.FOCUS_NONE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.36, 0.14, 0.62, 1.0)
	var psb_hover := StyleBoxFlat.new()
	psb_hover.bg_color = Color(0.45, 0.20, 0.74, 1.0)
	_purple_color_btn.add_theme_stylebox_override("normal", psb)
	_purple_color_btn.add_theme_stylebox_override("hover", psb_hover)
	_purple_color_btn.add_theme_stylebox_override("pressed", psb_hover)
	_purple_color_btn.visible = false
	_purple_color_btn.pressed.connect(func(): _on_color_chosen(CardCatalog.CLR_PURPLE))
	color_picker.add_child(_purple_color_btn)

	pass_button.pressed.connect(_on_pass_pressed)
	uno_button.pressed.connect(_on_uno_pressed)
	trade_button.pressed.connect(_on_trade_pressed)
	back_button.pressed.connect(_on_back_pressed)

	_color_picker_ui = ColorPickerStyler.wrap_color_picker(self, color_picker, _purple_color_btn)
	trade_offer_panel.visible = false
	incoming_trade_panel.visible = false
	_trade_preview = TradeMysteryPreview.attach_to_incoming_panel(incoming_trade_panel)
	current_card_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	# Rotating Direction Flow Indicator around central card
	_direction_indicator = DirectionIndicator.new()
	_direction_indicator.name = "DirectionIndicator"
	_direction_indicator.custom_minimum_size = Vector2(484, 484)
	_direction_indicator.size = Vector2(484, 484)
	_direction_indicator.position = Vector2(800.0 + (314.0 - 484.0) * 0.5, 250.0 + (434.0 - 484.0) * 0.5)
	_direction_indicator.z_index = 0
	add_child(_direction_indicator)
	move_child(_direction_indicator, current_card_panel.get_index())

	_turn_focus_fx = TurnFocusFx.new(self, _direction_indicator)

	_mode_badge = Label.new()
	_mode_badge.position = Vector2(30.0, 90.0)
	_mode_badge.size = Vector2(200.0, 48.0)
	_mode_badge.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mode_badge.add_theme_font_size_override("font_size", 16)
	_mode_badge.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96, 0.9))
	_mode_badge.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_mode_badge.add_theme_constant_override("shadow_offset_x", 1)
	_mode_badge.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_mode_badge)

	_super_craft_ui = SuperCraftUi.new()
	_super_craft_ui.craft_chosen.connect(_on_craft_chosen)
	_super_craft_ui.change_hands_confirmed.connect(_on_change_hands_confirmed)
	_super_craft_ui.plus8_target_confirmed.connect(_on_plus8_target_confirmed)
	add_child(_super_craft_ui)

	_card_drop_modal = CardDropModal.new()
	_card_drop_modal.confirmed.connect(_on_card_drop_confirmed)
	add_child(_card_drop_modal)

	_opening_swap_banner = OpeningSwapBanner.new()
	_opening_swap_banner.pass_draft_pressed.connect(_on_opening_pass_pressed)
	add_child(_opening_swap_banner)

	_spectator_bar = SpectatorBar.new()
	_spectator_bar.enter_spectate_pressed.connect(_on_enter_spectate_pressed)
	_spectator_bar.exit_spectate_pressed.connect(_on_exit_spectate_pressed)
	_spectator_bar.prev_target_pressed.connect(func() -> void: _cycle_spectate_target(-1))
	_spectator_bar.next_target_pressed.connect(func() -> void: _cycle_spectate_target(1))
	add_child(_spectator_bar)

	_system_log_panel = SystemLogPanel.new()
	_history_drawer = HistoryDrawer.wrap_scroll_history(self, scroll_history, _system_log_panel)

	_purple_counter_refs = TableHudBadges.create_purple_counter_panel()
	add_child(_purple_counter_refs["panel"])

	_local_token_refs = TableHudBadges.create_local_token_pill()
	add_child(_local_token_refs["panel"])

	_local_score_refs = TableHudBadges.create_local_score_panel()
	add_child(_local_score_refs["panel"])

	_score_leaderboard_refs = TableHudBadges.create_score_leaderboard_panel()
	add_child(_score_leaderboard_refs["panel"])

	_center_penalty_refs = TableHudBadges.create_center_penalty_badge(Rect2(Vector2(807.0, 257.0), Vector2(300.0, 420.0)))
	add_child(_center_penalty_refs["panel"])

	_trade_result_panel = TradeResultPanel.new(hand_scroll)
	_trade_result_panel.return_trade_pressed.connect(_on_return_trade_pressed)
	add_child(_trade_result_panel)

	_hand_animator = HandAnimator.new(self, hand_scroll, 12)
	_market_animator = MarketAnimator.new(self, $Containers, table_container, 11)

	_team_2v2_ui = Team2v2BoardUi.new()
	_team_2v2_ui.pile_clicked.connect(_on_team_pile_clicked)
	_team_2v2_ui.skip_blocked_pressed.connect(_on_team_skip_blocked_pressed)
	_team_2v2_ui.swap_toggle_pressed.connect(_on_team_swap_toggle_pressed)
	_team_2v2_ui.teammate_card_clicked.connect(_on_teammate_swap_card_clicked)
	add_child(_team_2v2_ui)

func _get_local_player_id() -> int:
	return 1

func _can_local_interact() -> bool:
	return true

func _should_play_first_turn_sound() -> bool:
	return true

func _should_show_status_from_engine() -> bool:
	return true

func _is_peer_offline(_pid: int) -> bool:
	return false

func _get_ordered_opponents(my_id: int) -> Array:
	var res: Array = []
	if engine == null:
		return res
	for p in engine.players:
		if int(p.get("id", 0)) != my_id:
			res.append(p)
	return res

func _submit_play_card(_card_id: String, _chosen_color: int, _target_id: int, _discard_ids: Array = []) -> void:
	pass

func _submit_opening_swap(_hand_card_id: String, _table_index: int) -> void:
	pass

func _submit_opening_pass() -> void:
	pass

func _submit_set_spectating(_enabled: bool) -> void:
	pass

func _sync_spectator_chat_flag(_is_spec_chat: bool) -> void:
	pass

func _submit_choose_craft(_super_weight: int) -> void:
	pass

func _submit_draw_market(_idx: int) -> void:
	pass

func _submit_pass_turn() -> void:
	pass

func _submit_call_uno() -> void:
	pass

func _submit_request_trade(_to_id: int, _card_id: String) -> void:
	pass

func _submit_respond_trade(_accept: bool, _card_id: String = "") -> void:
	pass

func _submit_return_trade() -> void:
	pass

func _submit_select_pile(_pile_idx: int) -> void:
	pass

func _submit_skip_blocked_pile() -> void:
	pass

func _submit_swap_teammate(_my_card_id: String, _mate_card_id: String) -> void:
	pass

func _on_back_pressed() -> void:
	pass

func _show_action_result(res: Dictionary) -> void:
	if not res.get("success", false):
		status_label.text = str(res.get("reason", ""))

func _refresh_ui() -> void:
	if engine == null or engine.players.is_empty():
		return

	if _mode_badge != null and engine.settings != null:
		_mode_badge.text = engine.settings.get_full_mode_badge().replace(" | ", "\n")

	var my_id: int = _get_local_player_id()
	var can_network_act: bool = _can_local_interact()
	var cur: Dictionary = engine.get_current_player()
	var draft_active: bool = engine.opening_draft_active and not engine.is_game_over
	var active_draft_pid: int = engine.get_active_opening_draft_player_id() if draft_active else 0
	var active_draft_player: Dictionary = engine.find_player(active_draft_pid) if active_draft_pid > 0 else {}
	var is_my_draft_turn: bool = draft_active and can_network_act and active_draft_pid == my_id
	var my_turn: bool = (not draft_active and not cur.is_empty() and int(cur["id"]) == my_id and not engine.is_game_over and can_network_act)
	var me: Dictionary = engine.find_player(my_id)
	var is_2v2: bool = engine.team_2v2_active
	var is_team_match: bool = engine.team_2v2_active or engine.team_2v2_collapsed_to_1v1
	var is_local_ghost: bool = is_2v2 and engine.is_ghost_player(my_id)
	var is_blocked_active_pile: bool = is_2v2 and my_turn and (not is_local_ghost) and engine.is_active_pile_blocked_for_player(my_id) and engine.taken_from_table_this_turn == null and engine.pending_trade.is_empty() and engine.pending_craft_choice.is_empty()
	if Network != null:
		Network.local_is_team_2v2 = is_team_match
	if not (is_2v2 and my_turn and engine.can_swap_with_teammate(my_id)):
		_team_swap_mode = false
		_swap_selected_my_cid = ""
		_swap_selected_mate_cid = ""

	if not is_my_draft_turn:
		_draft_selected_hand_card_id = ""
		_draft_selected_market_idx = -1
	else:
		if _draft_selected_hand_card_id != "" and engine.get_card_by_id(my_id, _draft_selected_hand_card_id) == null:
			_draft_selected_hand_card_id = ""
		if _draft_selected_market_idx >= engine.table_cards.size():
			_draft_selected_market_idx = -1

	var cur_pid: int = int(cur.get("id", 0)) if not cur.is_empty() else 0
	var effective_turn_pid: int = active_draft_pid if draft_active else cur_pid
	var effective_my_turn: bool = is_my_draft_turn if draft_active else my_turn
	if not engine.is_game_over and effective_turn_pid > 0:
		if not _has_received_first_turn_state:
			_has_received_first_turn_state = true
			_last_sound_turn_pid = effective_turn_pid
			if effective_turn_pid == my_id and _should_play_first_turn_sound():
				AppOverlay.play_turn_sound(true)
		elif effective_turn_pid != _last_sound_turn_pid:
			_last_sound_turn_pid = effective_turn_pid
			AppOverlay.play_turn_sound(effective_turn_pid == my_id)

	if _direction_indicator != null:
		_direction_indicator.visible = not is_2v2
		_direction_indicator.set_direction(engine.direction)
	if current_card_panel != null:
		current_card_panel.visible = not is_2v2

	var pen_txt: String = ""
	if engine.pending_penalty_type == CardCatalog.W_PLUS2:
		pen_txt = "\nPenalty: +%d (%d/%d)" % [engine.stacked_penalty_count, engine.plus_two_taken_this_penalty, engine.stacked_penalty_count]
	elif engine.pending_penalty_type == CardCatalog.W_PLUS4 or engine.pending_penalty_type == CardCatalog.W_PLUS8:
		pen_txt = "\nPenalty: +%d" % engine.stacked_penalty_count

	var turn_sb := StyleBoxFlat.new()
	if draft_active:
		var draft_name: String = str(active_draft_player.get("name", "-"))
		if is_my_draft_turn:
			turn_sb.bg_color = Color(0.08, 0.20, 0.28, 0.95)
			turn_sb.border_color = Color(0.38, 0.86, 1.0, 1.0)
			turn_sb.set_border_width_all(5)
			turn_sb.set_corner_radius_all(12)
			turn_label.text = tr(">> YOUR SWAP! <<")
			turn_label.add_theme_color_override("font_color", Color(0.56, 0.92, 1.0))
		else:
			turn_sb.bg_color = Color(0.10, 0.15, 0.22, 0.88)
			turn_sb.border_color = Color(0.28, 0.55, 0.72, 0.75)
			turn_sb.set_border_width_all(2)
			turn_sb.set_corner_radius_all(12)
			turn_label.text = tr("Swap: %s") % draft_name
			turn_label.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))
	elif my_turn:
		turn_sb.bg_color = Color(0.24, 0.21, 0.08, 0.95)
		turn_sb.border_color = Color(1.0, 0.85, 0.18, 1.0)
		turn_sb.set_border_width_all(5)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = tr(">> YOUR TURN! <<%s") % pen_txt
		turn_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2))
	else:
		turn_sb.bg_color = Color(0.12, 0.14, 0.18, 0.85)
		turn_sb.border_color = Color(0.25, 0.28, 0.35, 0.7)
		turn_sb.set_border_width_all(2)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = "%s%s" % [cur.get("name", "-"), pen_txt]
		turn_label.add_theme_color_override("font_color", Color.WHITE)
	turn_panel.add_theme_stylebox_override("panel", turn_sb)
	_update_turn_pulse(effective_my_turn)
	if _opening_swap_banner != null:
		_opening_swap_banner.sync_state(
			draft_active,
			is_my_draft_turn,
			str(active_draft_player.get("name", "-")),
			_draft_selected_hand_card_id != "",
			_draft_selected_market_idx >= 0,
			engine.opening_draft_queue.size()
		)
	if _should_show_status_from_engine():
		status_label.text = engine.last_event_text
	if _system_log_panel != null:
		_system_log_panel.update_events(engine.event_log)

	var watching_collapsed_mate: bool = engine.team_2v2_collapsed_to_1v1 and (not me.is_empty() and int(me.get("finished_rank", 0)) > 0 and not engine.is_game_over)
	var collapsed_mate_id: int = engine.get_teammate_id(my_id) if watching_collapsed_mate else 0
	var collapsed_mate: Dictionary = engine.find_player(collapsed_mate_id) if collapsed_mate_id > 0 else {}
	if watching_collapsed_mate and not collapsed_mate.is_empty() and _should_show_status_from_engine():
		status_label.text = tr("Watching teammate: %s") % str(collapsed_mate.get("name", ""))

	var can_spectate: bool = (not is_team_match) and (not me.is_empty() and int(me.get("finished_rank", 0)) > 0 and not engine.is_game_over)
	_sync_spectator_chat_flag(can_spectate or watching_collapsed_mate)
	if not can_spectate:
		_is_spectating = false
		_spectate_target_id = 0

	var ordered_opps: Array = _get_ordered_opponents(my_id)
	var active_spectate_opps: Array = []
	for op in ordered_opps:
		if int(op.get("finished_rank", 0)) == 0:
			active_spectate_opps.append(op)
	if _is_spectating:
		var has_valid_target: bool = false
		for ao in active_spectate_opps:
			if int(ao.get("id", 0)) == _spectate_target_id:
				has_valid_target = true
				break
		if not has_valid_target:
			_spectate_target_id = 0
			if not cur.is_empty() and int(cur.get("id", 0)) != my_id and int(cur.get("finished_rank", 0)) == 0:
				_spectate_target_id = int(cur.get("id", 0))
			elif not active_spectate_opps.is_empty():
				_spectate_target_id = int(active_spectate_opps[0].get("id", 0))

	UiUtils.clear_children(opponents_box)
	var show_craft_info: bool = (engine.settings != null and engine.settings.enable_super_craft)
	var show_tokens: bool = (engine.settings != null and engine.settings.enable_blind_trade)
	var is_sr: bool = engine.is_score_rush()
	var sr_target: int = engine.settings.score_rush_target if engine.settings != null else 500
	var my_team_id: int = engine.get_player_team(my_id) if is_team_match else 0
	for p in ordered_opps:
		var pid: int = int(p["id"])
		var p_is_mate: bool = is_team_match and my_team_id != 0 and engine.get_player_team(pid) == my_team_id
		# Hide teammate from top bar when their hand/status is already shown directly above our hand (or we are watching them in collapsed 1v1)
		if p_is_mate and (is_2v2 or watching_collapsed_mate or engine.team_2v2_collapsed_to_1v1):
			continue
		var is_turn: bool = (active_draft_pid == pid) if draft_active else (not cur.is_empty() and int(cur["id"]) == pid)
		var is_off: bool = _is_peer_offline(pid)
		var cs: Array = engine.player_craft_stacks.get(pid, []) if show_craft_info else []
		var has_tok: bool = int(engine.trade_tokens.get(pid, 0)) >= 1
		var tok_cd: int = int(engine.trade_token_cooldowns.get(pid, 0))
		var score_info: Dictionary = {}
		if is_sr:
			score_info = {
				"enabled": true,
				"score": engine.get_player_score(pid),
				"target": sr_target,
				"mult": engine.get_player_combo_multiplier(pid),
				"dom_streak": engine.get_player_domination_streak(pid) if engine.players.size() == 2 else 0
			}
		var is_watched: bool = (_is_spectating and pid == _spectate_target_id)
		var p_is_ghost: bool = is_2v2 and engine.is_ghost_player(pid)
		var team_badge_str: String = ""
		if is_team_match:
			if p_is_ghost:
				team_badge_str = tr("[GHOST]")
			elif p_is_mate:
				team_badge_str = tr("[TEAM]")
			else:
				var pt: int = engine.get_player_team(pid)
				if pt == 1 or pt == 2:
					team_badge_str = "[T%d]" % pt
		var panel := OpponentPanelFactory.create_opponent_panel(p, is_turn, is_off, show_craft_info, cs, show_tokens, has_tok, tok_cd, score_info, is_watched, team_badge_str, p_is_mate, p_is_ghost)
		if _is_spectating and int(p.get("finished_rank", 0)) == 0:
			panel.mouse_filter = Control.MOUSE_FILTER_STOP
			panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			panel.gui_input.connect(_on_opponent_panel_gui_input.bind(pid))
		opponents_box.add_child(panel)

	var show_purple_counter: bool = (engine.settings != null and engine.settings.enable_super_craft and engine.settings.enable_open_market)
	TableHudBadges.update_purple_counter(_purple_counter_refs, show_purple_counter, engine.get_turns_until_next_purple())
	TableHudBadges.update_local_token_pill(
		_local_token_refs,
		show_tokens,
		int(engine.trade_tokens.get(my_id, 0)) >= 1,
		int(engine.trade_token_cooldowns.get(my_id, 0))
	)
	TableHudBadges.update_local_score_panel(
		_local_score_refs,
		is_sr,
		engine.get_player_score(my_id),
		sr_target,
		engine.get_player_combo_multiplier(my_id),
		engine.get_player_domination_streak(my_id) if engine.players.size() == 2 else 0
	)
	TableHudBadges.update_score_leaderboard(_score_leaderboard_refs, is_sr, engine, my_id)
	var score_anchors: Dictionary = _compute_score_anchors(my_id)
	var fx_res: Dictionary = ScorePopupFx.spawn_popups_from_engine(
		self,
		engine,
		_last_score_event_seq,
		_score_fx_initialized,
		Vector2(957.0, 240.0),
		my_id,
		score_anchors
	)
	_last_score_event_seq = int(fx_res.get("seq", _last_score_event_seq))
	_score_fx_initialized = bool(fx_res.get("initialized", _score_fx_initialized))

	# Current card with physical slam/bounce animation when changed (300x420 = 5:7)
	UiUtils.clear_children(current_card_panel)
	if not is_2v2 and engine.current_card != null:
		var is_new: bool = (engine.current_card.id != _last_played_card_id)
		_last_played_card_id = engine.current_card.id
		var cc := CardVisualFactory.create_card_visual(engine.current_card, Vector2(300, 420), 52)
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		current_card_panel.add_child(cc)
		if is_new:
			cc.pivot_offset = Vector2(150, 210)
			cc.scale = Vector2(1.28, 1.28)
			cc.rotation = randf_range(-0.1, 0.1)
			cc.modulate = Color(1.3, 1.3, 1.3, 0.75)
			var tw := create_tween()
			tw.tween_property(cc, "scale", Vector2(1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cc, "rotation", randf_range(-0.03, 0.03), 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cc, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.2)

	var show_center_pen: bool = (not is_2v2) and (not draft_active) and (not engine.is_game_over) and engine.pending_penalty_type != 0 and engine.stacked_penalty_count > 0
	var center_pen_for_me: bool = show_center_pen and (cur_pid == my_id)
	TableHudBadges.update_center_penalty_badge(_center_penalty_refs, show_center_pen, engine.stacked_penalty_count, center_pen_for_me)
	_update_penalty_badge_pulse(center_pen_for_me)

	if _team_2v2_ui != null:
		var mate_id_ui: int = engine.get_teammate_id(my_id) if is_2v2 else 0
		var mate_off: bool = _is_peer_offline(mate_id_ui) if mate_id_ui > 0 else false
		_team_2v2_ui.sync_state(engine, my_id, my_turn, _team_swap_mode, _swap_selected_my_cid, _swap_selected_mate_cid, mate_off)

	# Compact History (dual L/R lanes in 2v2 mode)
	if _history_drawer != null:
		_history_drawer.set_dual_mode(is_2v2)
	if is_2v2:
		if _history_drawer != null:
			_history_drawer.update_dual_history(engine.team_piles)
	else:
		UiUtils.clear_children(history_container)
		var hist_end: int = engine.card_history.size() - 2
		var hist_start: int = maxi(0, engine.card_history.size() - 11)
		for i in range(hist_end, hist_start - 1, -1):
			var hist_card: Card = engine.card_history[i]
			var hc := CardVisualFactory.create_card_visual(hist_card, Vector2(86, 120), 19)
			hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			CardVisualFactory.attach_played_by_badge(hc, hist_card.played_by)
			history_container.add_child(hc)
		scroll_history.scroll_horizontal = 0
		if _history_drawer != null:
			_history_drawer.set_has_cards(hist_end >= hist_start)

	# Open Market or Draw Deck
	var market_anim_ctx: Dictionary = {}
	if _market_animator != null:
		market_anim_ctx = _market_animator.capture_before_rebuild(engine.table_cards, engine.settings.enable_open_market)
	UiUtils.clear_children(table_container)
	var built_market_entries: Array = []
	var my_purple_count: int = GameEngine.count_purple_in_hand(me)
	var sel_hand_card: Card = engine.get_card_by_id(my_id, _draft_selected_hand_card_id) if (is_my_draft_turn and _draft_selected_hand_card_id != "") else null
	var sel_hand_is_purple: bool = (sel_hand_card != null and sel_hand_card.is_purple_craft())
	var sel_market_is_purple: bool = (is_my_draft_turn and _draft_selected_market_idx >= 0 and _draft_selected_market_idx < engine.table_cards.size() and engine.table_cards[_draft_selected_market_idx].is_purple_craft())
	if engine.settings.enable_open_market:
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(135, 189)
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			UiUtils.apply_empty_button_style(btn, _empty_btn_sb)
			var block_purple_take: bool = tc.is_purple_craft() and my_purple_count >= 3 and not (is_my_draft_turn and sel_hand_is_purple)
			var ghost_full: bool = is_local_ghost and (not me.is_empty()) and me.get("hand", []).size() >= Team2v2Rules.GHOST_MAX_HAND
			var can_take_slot: bool = false
			if is_my_draft_turn:
				can_take_slot = not block_purple_take
			elif is_local_ghost:
				can_take_slot = my_turn and (not ghost_full) and engine.pending_trade.is_empty()
			elif is_blocked_active_pile:
				can_take_slot = false
			else:
				can_take_slot = (not block_purple_take) and my_turn and engine.pending_trade.is_empty() and engine.pending_craft_choice.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0)
			var is_draft_market_sel: bool = is_my_draft_turn and i == _draft_selected_market_idx
			var card_vis := CardVisualFactory.create_interactive_card(tc, Vector2(135, 189), 30, btn, 1.08 if can_take_slot else 1.04, true)
			card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
			card_vis.size = Vector2(135, 189)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			if is_draft_market_sel:
				_attach_draft_selection_ring(btn, Vector2(135, 189))
			btn.disabled = not can_take_slot
			btn.modulate = Color(1.14, 1.14, 1.14, 1.0) if is_draft_market_sel else (Color(0.60, 0.60, 0.65, 0.80) if block_purple_take else Color(1, 1, 1, 1))
			btn.set_meta("skip_ui_click", true)
			btn.pressed.connect(_on_market_clicked.bind(i))
			table_container.add_child(btn)
			built_market_entries.append({ "id": tc.id, "card": tc, "btn": btn, "vis": card_vis })
		if _market_animator != null:
			_market_animator.apply_after_rebuild(built_market_entries, market_anim_ctx)
	else:
		var deck_btn := Button.new()
		deck_btn.custom_minimum_size = Vector2(150, 210)
		deck_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		deck_btn.add_theme_font_size_override("font_size", 26)
		deck_btn.text = tr("Draw\nDeck")
		var ghost_full_deck: bool = is_local_ghost and (not me.is_empty()) and me.get("hand", []).size() >= Team2v2Rules.GHOST_MAX_HAND
		deck_btn.disabled = not (my_turn and (not is_blocked_active_pile) and (not ghost_full_deck) and engine.pending_trade.is_empty() and engine.pending_craft_choice.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
		deck_btn.set_meta("skip_ui_click", true)
		deck_btn.pressed.connect(_on_market_clicked.bind(0))
		table_container.add_child(deck_btn)

	# Hand (or watched player's hand while spectating / teammate's hand in collapsed 1v1)
	var hand_is_readonly: bool = _is_spectating or watching_collapsed_mate
	var watched_player: Dictionary = collapsed_mate if (watching_collapsed_mate and not collapsed_mate.is_empty()) else (engine.find_player(_spectate_target_id) if (_is_spectating and _spectate_target_id > 0) else {})
	var display_hand: Array = watched_player.get("hand", []) if (hand_is_readonly and not watched_player.is_empty()) else (me["hand"] if not me.is_empty() else [])
	var hand_anim_ctx: Dictionary = {}
	if _hand_animator != null:
		hand_anim_ctx = _hand_animator.capture_before_rebuild(display_hand)
	UiUtils.clear_children(hand_container)
	var built_hand_entries: Array = []
	for c in display_hand:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 252)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UiUtils.apply_empty_button_style(btn, _empty_btn_sb)
		var can_play: bool = false
		if not hand_is_readonly:
			if is_my_draft_turn:
				var blocked_by_purple_cap: bool = sel_market_is_purple and my_purple_count >= 3 and not c.is_purple_craft()
				can_play = (not c.is_trade_locked) and (not blocked_by_purple_cap)
			elif _team_swap_mode and my_turn:
				can_play = (not c.is_trade_locked)
			else:
				can_play = (can_network_act and bool(engine.can_play_card(my_id, c).get("can", false)))
		var is_draft_hand_sel: bool = (not hand_is_readonly) and ((is_my_draft_turn and c.id == _draft_selected_hand_card_id) or (_team_swap_mode and c.id == _swap_selected_my_cid))
		var card_vis := CardVisualFactory.create_interactive_card(c, Vector2(180, 252), 38, btn, 1.08 if can_play else 1.04, true)
		card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
		card_vis.size = Vector2(180, 252)
		card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(card_vis)
		if is_draft_hand_sel:
			_attach_draft_selection_ring(btn, Vector2(180, 252))
		btn.disabled = not can_play
		if hand_is_readonly:
			btn.modulate = Color(1, 1, 1, 1)
		else:
			btn.modulate = Color(1.14, 1.14, 1.14, 1.0) if is_draft_hand_sel else (Color(1, 1, 1, 1) if can_play else Color(0.65, 0.65, 0.65, 0.9))
			btn.pressed.connect(_on_hand_card_clicked.bind(c.id))
		hand_container.add_child(btn)
		built_hand_entries.append({ "id": c.id, "card": c, "btn": btn, "vis": card_vis })
	if _hand_animator != null:
		_hand_animator.apply_after_rebuild(built_hand_entries, hand_anim_ctx)

	if _spectator_bar != null:
		var watch_name: String = str(watched_player.get("name", "")) if not watched_player.is_empty() else ""
		_spectator_bar.sync_state(can_spectate, _is_spectating, watch_name, display_hand.size(), active_spectate_opps.size())

	# Action buttons
	pass_button.visible = (not draft_active) and my_turn and (is_local_ghost or is_blocked_active_pile or (engine.taken_from_table_this_turn != null and engine.pending_penalty_type == 0 and engine.pending_craft_choice.is_empty()))
	pass_button.text = tr("Pass (Block)") if is_blocked_active_pile else tr("Pass")
	var show_uno: bool = (not draft_active) and (not is_local_ghost) and (not me.is_empty() and int(me["finished_rank"]) == 0 and me["hand"].size() == 2 and my_turn and engine.pending_craft_choice.is_empty() and not engine.uno_called.get(my_id, false))
	uno_button.visible = show_uno
	trade_button.visible = (not draft_active) and (not is_local_ghost) and (not is_blocked_active_pile) and my_turn and engine.taken_from_table_this_turn == null and engine.pending_penalty_type == 0 and engine.pending_trade.is_empty() and engine.can_offer_any_trade(my_id)

	if draft_active or not my_turn or not engine.pending_craft_choice.is_empty():
		if _color_picker_ui != null:
			_color_picker_ui.close_picker(false)
		_pending_wild_card_id = ""
		trade_offer_panel.visible = false
		if _super_craft_ui != null:
			_super_craft_ui.close_change_hands()
		if _card_drop_modal != null:
			_card_drop_modal.close_modal()

	if can_network_act and not engine.pending_trade.is_empty() and int(engine.pending_trade.get("to_id", 0)) == my_id:
		_show_incoming_trade_modal()
	else:
		incoming_trade_panel.visible = false

	var can_act: bool = (can_network_act and not engine.is_game_over)
	if _super_craft_ui != null:
		_super_craft_ui.sync_state(engine, my_id, can_act)
	if _trade_result_panel != null:
		_trade_result_panel.sync_state(engine, my_id, can_act)

func _compute_score_anchors(my_id: int) -> Dictionary:
	var anchors: Dictionary = { my_id: Vector2(957.0, 680.0) }
	var opps: Array = _get_ordered_opponents(my_id)
	var cnt: int = opps.size()
	if cnt == 1:
		anchors[int(opps[0].get("id", 0))] = Vector2(957.0, 210.0)
	elif cnt > 1:
		var left_x: float = 460.0
		var right_x: float = 1454.0
		for i in range(cnt):
			var t: float = float(i) / float(cnt - 1)
			anchors[int(opps[i].get("id", 0))] = Vector2(lerpf(left_x, right_x, t), 210.0)
	return anchors

func _attach_draft_selection_ring(btn: Button, card_size: Vector2) -> void:
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.position = Vector2(-4.0, -4.0)
	ring.size = card_size + Vector2(8.0, 8.0)
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.20, 0.85, 1.0, 0.14)
	rsb.border_color = Color(0.42, 0.90, 1.0, 1.0)
	rsb.set_border_width_all(5)
	rsb.set_corner_radius_all(14)
	ring.add_theme_stylebox_override("panel", rsb)
	btn.add_child(ring)

func _on_hand_card_clicked(card_id: String) -> void:
	if not _can_local_interact():
		return
	var my_id: int = _get_local_player_id()
	if engine != null and engine.opening_draft_active:
		if not engine.is_opening_draft_turn(my_id):
			return
		_draft_selected_hand_card_id = "" if _draft_selected_hand_card_id == card_id else card_id
		if _try_auto_opening_swap(my_id):
			return
		_refresh_ui()
		return
	if _team_swap_mode and engine != null and engine.team_2v2_active:
		var swap_card := engine.get_card_by_id(my_id, card_id)
		if swap_card == null or swap_card.is_trade_locked:
			return
		_swap_selected_my_cid = "" if _swap_selected_my_cid == card_id else card_id
		if _swap_selected_my_cid != "" and _swap_selected_mate_cid != "":
			var mc_id: String = _swap_selected_mate_cid
			var hc_id: String = _swap_selected_my_cid
			_team_swap_mode = false
			_swap_selected_my_cid = ""
			_swap_selected_mate_cid = ""
			_submit_swap_teammate(hc_id, mc_id)
			return
		_refresh_ui()
		return
	var card := engine.get_card_by_id(my_id, card_id)
	if card == null:
		return
	if CardCatalog.requires_color_picker(card.weight):
		if _super_craft_ui != null:
			_super_craft_ui.close_change_hands()
		if _card_drop_modal != null:
			_card_drop_modal.close_modal()
		_pending_wild_card_id = card_id
		if _color_picker_ui != null:
			_color_picker_ui.open_for_card(card)
		return
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
	if card.weight == CardCatalog.W_CHANGE_HANDS:
		if _card_drop_modal != null:
			_card_drop_modal.close_modal()
		var me: Dictionary = engine.find_player(my_id)
		if me.is_empty() or me["hand"].size() <= 1:
			_submit_play_card(card_id, CardCatalog.CLR_RED, 0, [])
		elif _super_craft_ui != null:
			_super_craft_ui.open_change_hands(engine, my_id, card_id)
		return
	if card.weight == CardCatalog.W_CARD_DROP:
		if _super_craft_ui != null:
			_super_craft_ui.close_change_hands()
		var me_drop: Dictionary = engine.find_player(my_id)
		if me_drop.is_empty() or me_drop["hand"].size() <= 2:
			_submit_play_card(card_id, CardCatalog.CLR_RED, 0, [])
		elif _card_drop_modal != null:
			_card_drop_modal.open_for_card(engine, my_id, card_id)
		return
	_submit_play_card(card_id, CardCatalog.CLR_RED, 0, [])

func _on_card_drop_confirmed(card_id: String, discard_ids: Array) -> void:
	_submit_play_card(card_id, CardCatalog.CLR_RED, 0, discard_ids)

func _try_auto_opening_swap(my_id: int) -> bool:
	if _draft_selected_hand_card_id == "" or _draft_selected_market_idx < 0:
		return false
	if _draft_selected_market_idx >= engine.table_cards.size():
		return false
	var me: Dictionary = engine.find_player(my_id)
	var hc: Card = engine.get_card_by_id(my_id, _draft_selected_hand_card_id)
	var mc: Card = engine.table_cards[_draft_selected_market_idx]
	if hc == null or hc.is_trade_locked:
		return false
	if mc.is_purple_craft() and GameEngine.count_purple_in_hand(me) >= 3 and not hc.is_purple_craft():
		return false
	_on_opening_swap_confirmed()
	return true

func _on_opening_swap_confirmed() -> void:
	if _draft_selected_hand_card_id == "" or _draft_selected_market_idx < 0:
		return
	var hand_cid: String = _draft_selected_hand_card_id
	var market_idx: int = _draft_selected_market_idx
	_draft_selected_hand_card_id = ""
	_draft_selected_market_idx = -1
	_submit_opening_swap(hand_cid, market_idx)

func _on_opening_pass_pressed() -> void:
	_draft_selected_hand_card_id = ""
	_draft_selected_market_idx = -1
	_submit_opening_pass()

func _on_enter_spectate_pressed() -> void:
	_is_spectating = true
	_submit_set_spectating(true)
	_refresh_ui()

func _on_exit_spectate_pressed() -> void:
	_is_spectating = false
	_spectate_target_id = 0
	_submit_set_spectating(false)
	_refresh_ui()

func _on_opponent_panel_gui_input(event: InputEvent, pid: int) -> void:
	if not _is_spectating:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_spectate_target_id = pid
		_refresh_ui()

func _cycle_spectate_target(delta: int) -> void:
	if not _is_spectating or engine == null:
		return
	var my_id: int = _get_local_player_id()
	var active_ids: Array[int] = []
	for op in _get_ordered_opponents(my_id):
		if int(op.get("finished_rank", 0)) == 0:
			active_ids.append(int(op.get("id", 0)))
	if active_ids.is_empty():
		return
	var cur_idx: int = active_ids.find(_spectate_target_id)
	if cur_idx < 0:
		_spectate_target_id = active_ids[0]
	else:
		var next_idx: int = (cur_idx + delta) % active_ids.size()
		if next_idx < 0:
			next_idx += active_ids.size()
		_spectate_target_id = active_ids[next_idx]
	_refresh_ui()

func _on_craft_chosen(super_weight: int) -> void:
	_submit_choose_craft(super_weight)

func _get_active_opponents(my_id: int) -> Array:
	var res: Array = []
	if engine == null:
		return res
	var my_team: int = engine.get_player_team(my_id) if engine.team_2v2_active else 0
	for p in engine.players:
		var pid: int = int(p.get("id", 0))
		if pid == my_id or int(p.get("finished_rank", 0)) > 0:
			continue
		if engine.team_2v2_active:
			if engine.is_ghost_player(pid):
				continue
			if my_team != 0 and int(p.get("team", 0)) == my_team:
				continue
		res.append(p)
	return res

func _on_change_hands_confirmed(card_id: String, target_id: int) -> void:
	_submit_play_card(card_id, CardCatalog.CLR_RED, target_id)

func _on_plus8_target_confirmed(card_id: String, chosen_color: int, target_id: int) -> void:
	_submit_play_card(card_id, chosen_color, target_id)

func _on_color_chosen(clr: int) -> void:
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(true)
	if _pending_wild_card_id != "":
		var cid := _pending_wild_card_id
		_pending_wild_card_id = ""
		var my_id: int = _get_local_player_id()
		var card := engine.get_card_by_id(my_id, cid)
		if card != null and card.weight == CardCatalog.W_PLUS8:
			var active_opps: Array = _get_active_opponents(my_id)
			if active_opps.size() > 1 and _super_craft_ui != null:
				_super_craft_ui.open_plus8_target(engine, my_id, cid, clr)
				return
			var auto_tid: int = int(active_opps[0].get("id", 0)) if active_opps.size() == 1 else 0
			_submit_play_card(cid, clr, auto_tid)
			return
		_submit_play_card(cid, clr, 0)

func _on_market_clicked(idx: int) -> void:
	if not _can_local_interact():
		status_label.text = tr("Reconnecting... please wait.")
		return
	var my_id: int = _get_local_player_id()
	if engine != null and engine.opening_draft_active:
		if not engine.is_opening_draft_turn(my_id):
			return
		_draft_selected_market_idx = -1 if _draft_selected_market_idx == idx else idx
		if _try_auto_opening_swap(my_id):
			return
		_refresh_ui()
		return
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
	_submit_draw_market(idx)

func _on_pass_pressed() -> void:
	_submit_pass_turn()

func _on_uno_pressed() -> void:
	_submit_call_uno()

func _on_return_trade_pressed() -> void:
	_submit_return_trade()

func _on_team_pile_clicked(pile_idx: int) -> void:
	if not _can_local_interact():
		return
	_submit_select_pile(pile_idx)

func _on_team_skip_blocked_pressed() -> void:
	if not _can_local_interact():
		return
	_submit_skip_blocked_pile()

func _on_team_swap_toggle_pressed() -> void:
	if not _can_local_interact() or engine == null:
		return
	var my_id: int = _get_local_player_id()
	if not engine.can_swap_with_teammate(my_id):
		return
	_team_swap_mode = not _team_swap_mode
	_swap_selected_my_cid = ""
	_swap_selected_mate_cid = ""
	_refresh_ui()

func _on_teammate_swap_card_clicked(mate_card_id: String) -> void:
	if not _can_local_interact() or not _team_swap_mode or engine == null:
		return
	_swap_selected_mate_cid = "" if _swap_selected_mate_cid == mate_card_id else mate_card_id
	if _swap_selected_my_cid != "" and _swap_selected_mate_cid != "":
		var mc_id: String = _swap_selected_mate_cid
		var hc_id: String = _swap_selected_my_cid
		_team_swap_mode = false
		_swap_selected_my_cid = ""
		_swap_selected_mate_cid = ""
		_submit_swap_teammate(hc_id, mc_id)
		return
	_refresh_ui()

func _update_turn_pulse(is_my_turn: bool) -> void:
	if _turn_focus_fx != null:
		_turn_focus_fx.set_my_turn(is_my_turn)
	if turn_panel == null:
		return
	turn_panel.pivot_offset = turn_panel.size * 0.5
	if is_my_turn:
		if _turn_pulse_active:
			return
		_turn_pulse_active = true
		if _turn_pulse_tween != null:
			_turn_pulse_tween.kill()
		turn_panel.scale = Vector2.ONE
		turn_panel.modulate = Color.WHITE
		_turn_pulse_tween = create_tween().set_loops()
		_turn_pulse_tween.tween_property(turn_panel, "scale", Vector2(1.07, 1.07), 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.parallel().tween_property(turn_panel, "modulate", Color(1.24, 1.15, 0.85, 1.0), 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.tween_property(turn_panel, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.parallel().tween_property(turn_panel, "modulate", Color.WHITE, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		if _turn_pulse_active or _turn_pulse_tween != null:
			_turn_pulse_active = false
			if _turn_pulse_tween != null:
				_turn_pulse_tween.kill()
				_turn_pulse_tween = null
			turn_panel.scale = Vector2.ONE
			turn_panel.modulate = Color.WHITE

func _update_penalty_badge_pulse(active: bool) -> void:
	var badge: PanelContainer = _center_penalty_refs.get("panel")
	if badge == null:
		return
	badge.pivot_offset = badge.size * 0.5
	if active:
		if _penalty_pulse_active:
			return
		_penalty_pulse_active = true
		if _penalty_pulse_tween != null:
			_penalty_pulse_tween.kill()
		badge.scale = Vector2.ONE
		_penalty_pulse_tween = create_tween().set_loops()
		_penalty_pulse_tween.tween_property(badge, "scale", Vector2(1.12, 1.12), 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_penalty_pulse_tween.tween_property(badge, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		if _penalty_pulse_active or _penalty_pulse_tween != null:
			_penalty_pulse_active = false
			if _penalty_pulse_tween != null:
				_penalty_pulse_tween.kill()
				_penalty_pulse_tween = null
			badge.scale = Vector2.ONE

func _build_trade_card_button(c: Card, is_incoming: bool) -> Button:
	var cbtn := Button.new()
	cbtn.custom_minimum_size = Vector2(150, 202)
	cbtn.focus_mode = Control.FOCUS_NONE
	cbtn.mouse_filter = Control.MOUSE_FILTER_STOP
	cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cbtn.set_meta("card_id", c.id)

	var cv := CardVisualFactory.create_interactive_card(c, Vector2(130, 182), 26, cbtn, 1.05, true)
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.offset_left = 10
	cv.offset_top = 10
	cv.offset_right = -10
	cv.offset_bottom = -10
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cbtn.add_child(cv)

	if is_incoming:
		cbtn.pressed.connect(_on_incoming_trade_card_clicked.bind(c.id))
	else:
		cbtn.pressed.connect(_on_trade_offer_card_clicked.bind(c.id))
	return cbtn

func _apply_selection_style(btn: Button, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.78, 0.12, 1.0) if selected else Color(0.18, 0.2, 0.25, 1.0)
	sb.border_color = Color(1.0, 0.92, 0.35, 1.0) if selected else Color(0.35, 0.38, 0.45, 1.0)
	sb.set_border_width_all(5 if selected else 2)
	sb.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.modulate = Color(1.08, 1.08, 1.08, 1.0) if selected else Color(0.75, 0.75, 0.75, 0.92)

func _refresh_trade_offer_selection() -> void:
	for sibling in trade_offer_targets.get_children():
		if sibling is Button:
			var tid := int(sibling.get_meta("target_id", 0))
			_apply_selection_style(sibling, tid == _selected_trade_target_id)
	for sibling in trade_offer_cards.get_children():
		if sibling is Button:
			var cid := str(sibling.get_meta("card_id", ""))
			_apply_selection_style(sibling, cid == _selected_trade_card_id)

func _refresh_incoming_trade_selection() -> void:
	for sibling in incoming_trade_cards.get_children():
		if sibling is Button:
			var cid := str(sibling.get_meta("card_id", ""))
			_apply_selection_style(sibling, cid == _selected_incoming_card_id)

func _on_trade_target_clicked(target_id: int) -> void:
	_selected_trade_target_id = target_id
	_refresh_trade_offer_selection()

func _on_trade_offer_card_clicked(card_id: String) -> void:
	_selected_trade_card_id = card_id
	_refresh_trade_offer_selection()

func _on_incoming_trade_card_clicked(card_id: String) -> void:
	_selected_incoming_card_id = card_id
	_refresh_incoming_trade_selection()

func _on_trade_pressed() -> void:
	if not _can_local_interact():
		return
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
	var my_id: int = _get_local_player_id()
	var me := engine.find_player(my_id)
	if me.is_empty():
		return
	_selected_trade_target_id = 0
	_selected_trade_card_id = ""
	UiUtils.clear_children(trade_offer_targets)
	UiUtils.clear_children(trade_offer_cards)

	for p in engine.players:
		var pid: int = int(p["id"])
		if not engine.can_offer_trade_to(my_id, pid):
			continue
		var tbtn := Button.new()
		tbtn.text = "%s (%d)" % [p["name"], p["hand"].size()]
		tbtn.custom_minimum_size = Vector2(200, 64)
		tbtn.add_theme_font_size_override("font_size", 24)
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tbtn.set_meta("target_id", pid)
		if _selected_trade_target_id == 0:
			_selected_trade_target_id = pid
		tbtn.pressed.connect(_on_trade_target_clicked.bind(pid))
		trade_offer_targets.add_child(tbtn)

	for c in me["hand"]:
		if c.is_trade_locked:
			continue
		if _selected_trade_card_id == "":
			_selected_trade_card_id = c.id
		trade_offer_cards.add_child(_build_trade_card_button(c, false))

	if _selected_trade_card_id == "":
		var empty_lbl := Label.new()
		empty_lbl.text = tr("No unlocked cards available to trade.")
		trade_offer_cards.add_child(empty_lbl)

	_refresh_trade_offer_selection()
	trade_offer_panel.visible = true

func _on_send_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false
	if _selected_trade_target_id == 0 or _selected_trade_card_id == "":
		status_label.text = tr("Select both an opponent and an unlocked card.")
		return
	_submit_request_trade(_selected_trade_target_id, _selected_trade_card_id)

func _on_cancel_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false

func _show_incoming_trade_modal() -> void:
	var my_id: int = _get_local_player_id()
	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var sender := engine.find_player(from_id)
	var me := engine.find_player(my_id)
	if me.is_empty():
		incoming_trade_panel.visible = false
		return
	var card_kind: String = str(engine.pending_trade.get("card_from_kind", "number"))
	var is_purple: bool = bool(engine.pending_trade.get("card_from_is_purple", false))
	var kind_txt: String = tr("Purple card") if is_purple else (tr("Special card") if card_kind == "special" else tr("Number card"))
	incoming_trade_title.text = tr("%s offers you a %s! Pick a card to swap:") % [sender.get("name", tr("Player")), kind_txt]
	if _trade_preview != null:
		_trade_preview.set_incoming_title(str(sender.get("name", "Opponent")), card_kind, is_purple)
		_trade_preview.set_card_kind(card_kind, is_purple)
	var prev_selected: String = _selected_incoming_card_id if incoming_trade_panel.visible else ""
	UiUtils.clear_children(incoming_trade_cards)
	_selected_incoming_card_id = ""
	for c in me["hand"]:
		if c.is_trade_locked:
			continue
		if _selected_incoming_card_id == "" or c.id == prev_selected:
			_selected_incoming_card_id = c.id
		incoming_trade_cards.add_child(_build_trade_card_button(c, true))
	_refresh_incoming_trade_selection()
	incoming_trade_panel.visible = true

func _on_accept_trade_pressed() -> void:
	incoming_trade_panel.visible = false
	if _selected_incoming_card_id != "":
		_submit_respond_trade(true, _selected_incoming_card_id)

func _on_decline_trade_pressed() -> void:
	incoming_trade_panel.visible = false
	_submit_respond_trade(false)
