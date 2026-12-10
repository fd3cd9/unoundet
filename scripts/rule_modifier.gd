class_name RuleModifier
extends RefCounted

var id: String = "base_modifier"
var name: String = "Base Rule Modifier"

static func create_by_id(mod_id: String) -> RuleModifier:
	# Placeholder factory for future 3 lobby modifiers
	match mod_id:
		"base_modifier":
			return RuleModifier.new()
		_:
			return null

func on_game_start(_engine) -> void:
	pass

func on_turn_start(_engine, _active_player_id: int) -> void:
	pass

func on_before_action(_engine, _player_id: int, _action_type: String, _params: Dictionary) -> bool:
	return true # Return false to block the action

func on_card_played(_engine, _player_id: int, _card: Card) -> void:
	pass

func on_card_drawn(_engine, _player_id: int, _cards: Array) -> void:
	pass

func on_trade_requested(_engine, _from_id: int, _to_id: int, _card: Card) -> void:
	pass

func on_trade_completed(_engine, _from_id: int, _to_id: int, _card_from: Card, _card_to: Card) -> void:
	pass

func on_turn_end(_engine, _player_id: int) -> void:
	pass

func on_player_finish(_engine, _player_id: int, _rank: int) -> void:
	pass
