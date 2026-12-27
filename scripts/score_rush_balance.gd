class_name ScoreRushBalance
extends RefCounted

const BALANCE_PATH := "res://score_rush_balance.json"

static var _cached: Dictionary = {}
static var _loaded: bool = false

static func _defaults() -> Dictionary:
	return {
		"target_score_options": [300, 500, 750, 1000],
		"default_target_score": 500,
		"number_base_points": 10,
		"basic_action_points": 20,
		"basic_action_weights": [10, 11, 13],
		"wild_tempo_points": 30,
		"wild_tempo_weights": [12, 14],
		"purple_craft_slot_points": 25,
		"supercard_play_points": 50,
		"supercard_weights": [15, 16, 17, 18],
		"color_stack_bonus_per_discarded_card": 0,
		"combo_multipliers": [1.0, 1.1, 1.2, 1.3, 1.4, 1.5],
		"empty_hand_bonus": 70,
		"domination_control_weights": [10, 11, 13, 14, 17],
		"domination_bonuses": [15, 30, 50]
	}

static func get_config(force_reload: bool = false) -> Dictionary:
	if _loaded and not force_reload:
		return _cached
	var cfg: Dictionary = _defaults()
	var parsed: Variant = null
	if FileAccess.file_exists(BALANCE_PATH):
		var f: FileAccess = FileAccess.open(BALANCE_PATH, FileAccess.READ)
		if f != null:
			parsed = JSON.parse_string(f.get_as_text())
			f.close()
	if typeof(parsed) != TYPE_DICTIONARY and ResourceLoader.exists(BALANCE_PATH):
		var res: Resource = ResourceLoader.load(BALANCE_PATH)
		if res is JSON:
			parsed = (res as JSON).data
	if typeof(parsed) == TYPE_DICTIONARY:
		var raw: Dictionary = parsed
		for k in raw.keys():
			cfg[k] = raw[k]
	_cached = cfg
	_loaded = true
	return _cached

static func get_target_options() -> Array[int]:
	var cfg: Dictionary = get_config()
	var out: Array[int] = []
	for v in cfg.get("target_score_options", [300, 500, 750, 1000]):
		var iv: int = int(v)
		if iv > 0 and not (iv in out):
			out.append(iv)
	if out.is_empty():
		out = [300, 500, 750, 1000]
	out.sort()
	return out

static func get_default_target_score() -> int:
	var cfg: Dictionary = get_config()
	var def_val: int = int(cfg.get("default_target_score", 500))
	var opts: Array[int] = get_target_options()
	if def_val in opts:
		return def_val
	return opts[0]

static func _int_array_contains(raw_arr: Array, target: int) -> bool:
	for v in raw_arr:
		if int(v) == target:
			return true
	return false

static func get_card_base_points(card: Card) -> int:
	if card == null:
		return 0
	var cfg: Dictionary = get_config()
	if card.is_purple_craft():
		return int(cfg.get("purple_craft_slot_points", 25))
	var super_weights: Array = cfg.get("supercard_weights", [15, 16, 17, 18])
	if _int_array_contains(super_weights, card.weight):
		return int(cfg.get("supercard_play_points", 50))
	var wild_weights: Array = cfg.get("wild_tempo_weights", [12, 14])
	if _int_array_contains(wild_weights, card.weight):
		return int(cfg.get("wild_tempo_points", 30))
	var basic_weights: Array = cfg.get("basic_action_weights", [10, 11, 13])
	if _int_array_contains(basic_weights, card.weight):
		return int(cfg.get("basic_action_points", 20))
	if card.weight >= 0 and card.weight <= 9:
		return int(cfg.get("number_base_points", 10)) + card.weight
	return int(cfg.get("basic_action_points", 20))

static func get_color_stack_extra_per_card() -> int:
	return int(get_config().get("color_stack_bonus_per_discarded_card", 0))

static func get_combo_multipliers() -> Array[float]:
	var cfg: Dictionary = get_config()
	var out: Array[float] = []
	for v in cfg.get("combo_multipliers", [1.0, 1.1, 1.2, 1.3, 1.4, 1.5]):
		out.append(maxf(1.0, float(v)))
	if out.is_empty():
		out = [1.0, 1.1, 1.2, 1.3, 1.4, 1.5]
	return out

static func get_combo_multiplier_for_step(step_idx: int) -> float:
	var tiers: Array[float] = get_combo_multipliers()
	var clamped: int = clampi(step_idx, 0, tiers.size() - 1)
	return tiers[clamped]

static func get_max_combo_step() -> int:
	return maxi(0, get_combo_multipliers().size() - 1)

static func get_empty_hand_bonus() -> int:
	return int(get_config().get("empty_hand_bonus", 70))

static func is_domination_control_card(card: Card) -> bool:
	if card == null or card.is_purple_craft():
		return false
	var cfg: Dictionary = get_config()
	var weights: Array = cfg.get("domination_control_weights", [10, 11, 13, 14, 17])
	return _int_array_contains(weights, card.weight)

static func get_domination_bonus_for_streak(streak: int) -> int:
	if streak < 2:
		return 0
	var cfg: Dictionary = get_config()
	var bonuses: Array = cfg.get("domination_bonuses", [15, 30, 50])
	if bonuses.is_empty():
		return 0
	var idx: int = clampi(streak - 2, 0, bonuses.size() - 1)
	return int(bonuses[idx])
