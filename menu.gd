extends Node2D

@onready var settings_panel: PanelContainer = $SettingsPanel
@onready var bot_count_spin: SpinBox = $SettingsPanel/Margin/VBox/BotRow/BotCountSpin
@onready var mode_rules_mount: VBoxContainer = $SettingsPanel/Margin/VBox/RulesScroll/ModeRulesMount

var _mode_rules_panel: ModeRulesPanel

func _ready() -> void:
	settings_panel.visible = false
	_mode_rules_panel = ModeRulesPanel.new()
	_mode_rules_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_rules_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mode_rules_panel.rules_changed.connect(_save_ui_to_settings)
	mode_rules_mount.add_child(_mode_rules_panel)
	_sync_ui_from_settings()

	# If opened with ?room=ABCD or reloading during an active match, jump straight to Online Menu
	if Network.initial_room_code_from_url != "" or (Network.active_room_code != "" and Network.active_match_started):
		call_deferred("_go_online_from_invite")

func _go_online_from_invite() -> void:
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _sync_ui_from_settings() -> void:
	bot_count_spin.value = Network.offline_bot_count
	if _mode_rules_panel != null:
		_mode_rules_panel.sync_from_settings(Network.room_settings, true)

func _save_ui_to_settings() -> void:
	Network.offline_bot_count = clampi(int(bot_count_spin.value), 1, 3)
	Network.room_settings.enforce_mode_constraints()
	Network.save_config()

func _on_play_online_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	_save_ui_to_settings()
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _on_play_offline_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	_save_ui_to_settings()
	Network.last_game_was_online = false
	get_tree().change_scene_to_file("res://lobby_offline/game_offline.tscn")

func _on_settings_pressed() -> void:
	_sync_ui_from_settings()
	settings_panel.position = Vector2(480.0, 56.0)
	settings_panel.size = Vector2(960.0, 968.0)
	settings_panel.visible = not settings_panel.visible

func _on_close_settings_pressed() -> void:
	_save_ui_to_settings()
	settings_panel.visible = false
