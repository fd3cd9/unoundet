extends Node2D

@onready var title_label: Label = $Text
@onready var results_label: Label = $ResultsLabel
@onready var play_again_btn: Button = $PlayAgainButton

var _mode_subtitle: Label = null

func _ready() -> void:
	var match_already_started: bool = (
		Network.last_game_was_online
		and Network.connected
		and Network.room_code != ""
		and Network.active_room_code == Network.room_code
		and Network.active_match_started
	)
	if not match_already_started:
		Network.pending_game_state.clear()
		if Network.last_game_was_online:
			Network.clear_active_match()

	if Network.last_game_was_online:
		Network.peers_updated.connect(_on_peers_updated)
		Network.message_received.connect(_on_message_received)

	_ensure_mode_subtitle()
	_refresh_results_ui()
	_refresh_primary_button()

func _exit_tree() -> void:
	if Network.peers_updated.is_connected(_on_peers_updated):
		Network.peers_updated.disconnect(_on_peers_updated)
	if Network.message_received.is_connected(_on_message_received):
		Network.message_received.disconnect(_on_message_received)

func _is_live_online_match_ready() -> bool:
	return (
		Network.last_game_was_online
		and Network.connected
		and Network.room_code != ""
		and Network.active_room_code == Network.room_code
		and Network.active_match_started
	)

func _refresh_primary_button() -> void:
	if not Network.last_game_was_online:
		play_again_btn.text = tr("Play Again")
	elif _is_live_online_match_ready():
		play_again_btn.text = tr("Join Match!")
	else:
		play_again_btn.text = tr("Back to Room")

func _on_message_received(data: Dictionary) -> void:
	if not Network.last_game_was_online:
		return
	var action: String = str(data.get("action", ""))
	var sender_id: int = int(data.get("sender_id", 0))
	if Network.host_id != 0 and sender_id != Network.host_id:
		return
	if action == "start_game":
		var payload: Variant = data.get("payload", {})
		if typeof(payload) == TYPE_DICTIONARY:
			var p_dict: Dictionary = payload
			if p_dict.has("settings"):
				Network.room_settings = RoomSettings.from_dict(p_dict["settings"])
			if p_dict.has("initial_state") and typeof(p_dict["initial_state"]) == TYPE_DICTIONARY:
				var init_state: Dictionary = p_dict["initial_state"]
				if not bool(init_state.get("is_game_over", false)):
					Network.pending_game_state = init_state
		Network.set_active_match(Network.room_code, true)
		_refresh_primary_button()
		if _mode_subtitle != null:
			_mode_subtitle.text = tr("New match started! Click Join Match!")
	elif action == "return_to_lobby":
		Network.clear_active_match()
		_refresh_primary_button()
		if _mode_subtitle != null and Network.room_settings != null:
			_mode_subtitle.text = Network.room_settings.get_full_mode_badge()

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	_refresh_results_ui()
	_refresh_primary_button()

func _ensure_mode_subtitle() -> void:
	if _mode_subtitle != null:
		return
	_mode_subtitle = Label.new()
	_mode_subtitle.offset_left = 480.0
	_mode_subtitle.offset_top = 206.0
	_mode_subtitle.offset_right = 1440.0
	_mode_subtitle.offset_bottom = 246.0
	_mode_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_subtitle.add_theme_font_size_override("font_size", 24)
	_mode_subtitle.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 0.92))
	add_child(_mode_subtitle)

func _refresh_results_ui() -> void:
	if _mode_subtitle != null and Network.room_settings != null:
		_mode_subtitle.text = Network.room_settings.get_full_mode_badge()

	UiUtils.clear_children(results_label)

	if Network.last_game_results.is_empty():
		results_label.text = tr("Match finished!")
		return

	var is_score_rush: bool = (Network.room_settings != null and Network.room_settings.is_score_rush())
	var is_first_out: bool = (Network.room_settings != null and Network.room_settings.is_first_out())
	var is_team_2v2: bool = (Network.room_settings != null and Network.room_settings.is_team_2v2())
	var is_team_draw: bool = is_team_2v2 and Network.last_game_results.size() >= 2
	if is_team_draw:
		for r_chk in Network.last_game_results:
			if int(r_chk.get("rank", 0)) != 1:
				is_team_draw = false
				break

	results_label.text = ""
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	results_label.add_child(vbox)

	for r in Network.last_game_results:
		var rank: int = int(r.get("rank", 0))
		var pid: int = int(r.get("id", 0))
		var pname: String = str(r.get("name", "Player"))
		var tag: String = " (Bot)" if bool(r.get("is_bot", false)) else ""
		var score_val: int = int(r.get("score", 0))
		var team_num: int = int(r.get("team", 0))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var name_lbl := Label.new()
		if is_team_2v2:
			var t_tag: String = ("[%s] " % (tr("Team 1") if team_num == 1 else tr("Team 2"))) if (team_num == 1 or team_num == 2) else ""
			var w_tag: String = tr("DRAW") if is_team_draw else (tr("WIN") if rank == 1 else tr("LOST"))
			name_lbl.text = "%s   %s%s%s" % [w_tag, t_tag, pname, tag]
		elif is_first_out and not is_score_rush:
			var fo_tag: String = tr("WIN") if rank == 1 else tr("LOST")
			name_lbl.text = "%s   %s%s" % [fo_tag, pname, tag]
		else:
			name_lbl.text = "#%d  %s%s" % [rank, pname, tag]
		name_lbl.add_theme_font_size_override("font_size", 36 if is_score_rush else 40)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if is_team_draw:
			name_lbl.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0))
		elif rank == 1:
			name_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
		elif is_team_2v2 or (is_first_out and not is_score_rush):
			name_lbl.add_theme_color_override("font_color", Color(0.92, 0.72, 0.72))
		else:
			name_lbl.add_theme_color_override("font_color", Color.WHITE)
		row.add_child(name_lbl)

		if is_score_rush:
			var pts_lbl := Label.new()
			pts_lbl.text = tr("%d pts") % score_val
			pts_lbl.add_theme_font_size_override("font_size", 34)
			pts_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35) if rank == 1 else Color(0.58, 0.90, 1.0))
			row.add_child(pts_lbl)

		if Network.last_game_was_online and not bool(r.get("is_bot", false)):
			var stat_fs: int = 34 if is_score_rush else 36
			UiUtils.append_wl_badges(row, Network.get_player_wins(pid), Network.get_player_losses(pid), Vector2(34, 34), Vector2(30, 30), stat_fs)

		vbox.add_child(row)

func _on_play_again_pressed() -> void:
	if _is_live_online_match_ready():
		Network.last_game_results.clear()
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
		return
	Network.pending_game_state.clear()
	Network.last_game_results.clear()
	if Network.last_game_was_online:
		get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")
	else:
		get_tree().change_scene_to_file("res://lobby_offline/game_offline.tscn")

func _on_menu_button_pressed() -> void:
	Network.pending_game_state.clear()
	Network.last_game_results.clear()
	if Network.last_game_was_online:
		Network.leave_room()
	get_tree().change_scene_to_file("res://menu.tscn")
