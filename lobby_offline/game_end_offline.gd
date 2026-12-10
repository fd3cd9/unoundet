extends Node2D

@onready var results_label: Label = $ResultsLabel
@onready var play_again_btn: Button = $PlayAgainButton

func _ready() -> void:
	Network.pending_game_state.clear()
	if Network.last_game_was_online:
		Network.clear_active_match()

	if Network.last_game_results.is_empty():
		results_label.text = "Match finished!"
	else:
		var lines: Array = []
		for r in Network.last_game_results:
			var tag: String = " (Bot)" if bool(r.get("is_bot", false)) else ""
			lines.append("#%d — %s%s" % [int(r.get("rank", 0)), str(r.get("name", "Player")), tag])
		results_label.text = "\n".join(lines)

	play_again_btn.text = "Back to Room" if Network.last_game_was_online else "Play Again"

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
