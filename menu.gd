extends Node2D

@onready var settings_panel: PanelContainer = $SettingsPanel
@onready var bot_count_spin: SpinBox = $SettingsPanel/Margin/VBox/BotRow/BotCountSpin
@onready var open_market_cb: CheckBox = $SettingsPanel/Margin/VBox/OpenMarketCheck
@onready var instant_refill_cb: CheckBox = $SettingsPanel/Margin/VBox/InstantRefillCheck
@onready var blind_trade_cb: CheckBox = $SettingsPanel/Margin/VBox/BlindTradeCheck
@onready var stacking_cb: CheckBox = $SettingsPanel/Margin/VBox/StackingCheck

func _ready() -> void:
	settings_panel.visible = false
	_sync_ui_from_settings()

	# If opened with ?room=ABCD or reloading during an active match, jump straight to Online Menu
	if Network.initial_room_code_from_url != "" or (Network.active_room_code != "" and Network.active_match_started):
		call_deferred("_go_online_from_invite")

func _go_online_from_invite() -> void:
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _sync_ui_from_settings() -> void:
	var rs: RoomSettings = Network.room_settings
	bot_count_spin.value = Network.offline_bot_count
	open_market_cb.button_pressed = rs.enable_open_market
	instant_refill_cb.button_pressed = rs.instant_market_refill
	blind_trade_cb.button_pressed = rs.enable_blind_trade
	stacking_cb.button_pressed = rs.enable_stacking

func _save_ui_to_settings() -> void:
	var rs: RoomSettings = Network.room_settings
	Network.offline_bot_count = clampi(int(bot_count_spin.value), 1, 3)
	rs.enable_open_market = open_market_cb.button_pressed
	rs.instant_market_refill = instant_refill_cb.button_pressed
	rs.enable_blind_trade = blind_trade_cb.button_pressed
	rs.enable_stacking = stacking_cb.button_pressed
	Network.save_config()

func _on_play_online_pressed() -> void:
	_save_ui_to_settings()
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _on_play_offline_pressed() -> void:
	_save_ui_to_settings()
	Network.last_game_was_online = false
	get_tree().change_scene_to_file("res://lobby_offline/game_offline.tscn")

func _on_settings_pressed() -> void:
	_sync_ui_from_settings()
	settings_panel.visible = not settings_panel.visible

func _on_close_settings_pressed() -> void:
	_save_ui_to_settings()
	settings_panel.visible = false
