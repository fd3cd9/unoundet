extends Node2D

@onready var title_label: Label = $Text
@onready var results_label: Label = $ResultsLabel
@onready var play_again_btn: Button = $PlayAgainButton

var _mode_subtitle: Label = null

func _ready() -> void:
	Network.pending_game_state.clear()
	if Network.last_game_was_online:
		Network.clear_active_match()
		Network.peers_updated.connect(_on_peers_updated)

	_ensure_mode_subtitle()
	_refresh_results_ui()
	play_again_btn.text = "Back to Room" if Network.last_game_was_online else "Play Again"

func _exit_tree() -> void:
	if Network.peers_updated.is_connected(_on_peers_updated):
		Network.peers_updated.disconnect(_on_peers_updated)

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	_refresh_results_ui()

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

	for child in results_label.get_children():
		results_label.remove_child(child)
		child.queue_free()

	if Network.last_game_results.is_empty():
		results_label.text = "Match finished!"
		return

	var is_score_rush: bool = (Network.room_settings != null and Network.room_settings.win_condition == RoomSettings.WIN_SCORE_RUSH)
	var is_first_out: bool = (Network.room_settings != null and Network.room_settings.win_condition == RoomSettings.WIN_FIRST_OUT)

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

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var name_lbl := Label.new()
		if is_first_out:
			var fo_tag: String = "WIN" if rank == 1 else "LOST"
			name_lbl.text = "%s   %s%s" % [fo_tag, pname, tag]
		else:
			name_lbl.text = "#%d  %s%s" % [rank, pname, tag]
		name_lbl.add_theme_font_size_override("font_size", 36 if is_score_rush else 40)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if rank == 1:
			name_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
		elif is_first_out:
			name_lbl.add_theme_color_override("font_color", Color(0.92, 0.72, 0.72))
		else:
			name_lbl.add_theme_color_override("font_color", Color.WHITE)
		row.add_child(name_lbl)

		if is_score_rush:
			var pts_lbl := Label.new()
			pts_lbl.text = "%d pts" % score_val
			pts_lbl.add_theme_font_size_override("font_size", 34)
			pts_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35) if rank == 1 else Color(0.58, 0.90, 1.0))
			row.add_child(pts_lbl)

		if Network.last_game_was_online and not bool(r.get("is_bot", false)):
			var trophy_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.TROPHY, Vector2(34, 34))
			trophy_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(trophy_icon)

			var wins_lbl := Label.new()
			wins_lbl.text = str(Network.get_player_wins(pid))
			wins_lbl.add_theme_font_size_override("font_size", 34 if is_score_rush else 36)
			wins_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
			row.add_child(wins_lbl)

			var cross_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.LOSS_CROSS, Vector2(30, 30))
			cross_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(cross_icon)

			var losses_lbl := Label.new()
			losses_lbl.text = str(Network.get_player_losses(pid))
			losses_lbl.add_theme_font_size_override("font_size", 34 if is_score_rush else 36)
			losses_lbl.add_theme_color_override("font_color", Color(0.98, 0.35, 0.35))
			row.add_child(losses_lbl)

		vbox.add_child(row)

func _on_play_again_pressed() -> void:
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
