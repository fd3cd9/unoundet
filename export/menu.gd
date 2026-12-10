extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_play_online_pressed() -> void:
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")
	pass # Replace with function body.


func _on_play_offline_pressed() -> void:
	get_tree().change_scene_to_file("res://lobby_offline/game_offline.tscn")

func _on_settings_pressed() -> void:
	get_tree().quit()
	pass # Replace with function body.
