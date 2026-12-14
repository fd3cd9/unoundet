class_name RoomSettings
extends RefCounted

const MODE_UNDETE := "uno_undete"
const MODE_CLASSIC := "uno_classic"
const MODE_SUPER_CRAFT := "super_craft_undete"

const MODE_ORDER := [MODE_UNDETE, MODE_CLASSIC, MODE_SUPER_CRAFT]

const WIN_ELIMINATION := "elimination"
const WIN_FIRST_OUT := "first_out"
const WIN_SCORE_RUSH := "score_rush"

const WIN_CONDITION_ORDER := [WIN_ELIMINATION, WIN_FIRST_OUT, WIN_SCORE_RUSH]

const WIN_CONDITION_DEFS := {
	WIN_ELIMINATION: {
		"name": "Elimination",
		"short": "Elimination",
		"desc": "Standard: players finish as they empty their hand until 1 remains."
	},
	WIN_FIRST_OUT: {
		"name": "First Out",
		"short": "First Out",
		"desc": "Traditional UNO: match ends when the first player empties their hand."
	},
	WIN_SCORE_RUSH: {
		"name": "Score Rush",
		"short": "Score Rush",
		"desc": "Race to target points via card plays, no-market combos & empty-hand redeals."
	}
}

const RULE_DEFS := {
	"enable_open_market": {
		"title": "Open Market",
		"desc": "3 face-up market cards instead of blind deck"
	},
	"enable_blind_trade": {
		"title": "Blind Trade",
		"desc": "Swap unlocked cards + 1 Return token (5 of your turns or accept trade to recharge)"
	},
	"enable_plus4_balance": {
		"title": "+4 Balance",
		"desc": "No +4 in start hand, +4 draw penalty, or immediate +4 refill"
	},
	"enable_stacking": {
		"title": "Sum +2 / +4 / +8",
		"desc": "Stack +2 / +4 / +8 penalties onto the next player"
	},
	"instant_market_refill": {
		"title": "Instant Refill (+2)",
		"desc": "Refill each market slot immediately during +2 penalty"
	},
	"enable_super_craft": {
		"title": "Purple Craft & Supercards",
		"desc": "7th purple card (3-6), every 8th market card, craft 3 into Supercards"
	}
}

const MODE_DEFS := {
	MODE_UNDETE: {
		"name": "UNO Undete",
		"summary": "Fast tactical mode with open market, trades & +4 balance.",
		"locked_on": ["enable_open_market", "enable_blind_trade", "enable_plus4_balance"],
		"optional": ["enable_stacking", "instant_market_refill"]
	},
	MODE_CLASSIC: {
		"name": "UNO Classic",
		"summary": "Classic UNO deck rules. Enable extra rules if desired.",
		"locked_on": [],
		"optional": ["enable_open_market", "enable_blind_trade", "enable_plus4_balance", "enable_stacking"]
	},
	MODE_SUPER_CRAFT: {
		"name": "Super Craft Undete",
		"summary": "UNO Undete + purple craft cards forged into Change Hands, Color Stack & +8.",
		"locked_on": ["enable_open_market", "enable_blind_trade", "enable_plus4_balance", "enable_super_craft"],
		"optional": ["enable_stacking", "instant_market_refill"]
	}
}

var game_mode: String = MODE_UNDETE
var win_condition: String = WIN_ELIMINATION
var score_rush_target: int = 500
var enable_open_market: bool = true
var instant_market_refill: bool = false
var enable_blind_trade: bool = true
var enable_stacking: bool = false
var enable_plus4_balance: bool = true
var enable_super_craft: bool = false
var online_bot_count: int = 0
var extra_rules: Dictionary = {}
var active_modifiers: Array = []

func _init() -> void:
	score_rush_target = ScoreRushBalance.get_default_target_score()
	set_mode(MODE_UNDETE)

func set_mode(new_mode: String) -> void:
	game_mode = new_mode if MODE_DEFS.has(new_mode) else MODE_UNDETE
	# Reset all rules to OFF, then activate locked base rules for the mode.
	for rule_key in RULE_DEFS.keys():
		set_rule_value(str(rule_key), false)
	var mode_def: Dictionary = MODE_DEFS[game_mode]
	for locked_key in mode_def.get("locked_on", []):
		set_rule_value(str(locked_key), true)

func set_win_condition(new_win: String) -> void:
	win_condition = new_win if WIN_CONDITION_DEFS.has(new_win) else WIN_ELIMINATION

func set_score_rush_target(new_target: int) -> void:
	var opts: Array[int] = ScoreRushBalance.get_target_options()
	if new_target in opts:
		score_rush_target = new_target
	else:
		score_rush_target = ScoreRushBalance.get_default_target_score()

func enforce_mode_constraints() -> void:
	if not MODE_DEFS.has(game_mode):
		game_mode = MODE_UNDETE
	if not WIN_CONDITION_DEFS.has(win_condition):
		win_condition = WIN_ELIMINATION
	var opts: Array[int] = ScoreRushBalance.get_target_options()
	if not (score_rush_target in opts):
		score_rush_target = ScoreRushBalance.get_default_target_score()
	var mode_def: Dictionary = MODE_DEFS[game_mode]
	var locked_on: Array = mode_def.get("locked_on", [])
	var optional: Array = mode_def.get("optional", [])
	for rule_key in RULE_DEFS.keys():
		var rk := str(rule_key)
		if rk in locked_on:
			set_rule_value(rk, true)
		elif not (rk in optional):
			set_rule_value(rk, false)

func get_mode_def() -> Dictionary:
	return MODE_DEFS.get(game_mode, MODE_DEFS[MODE_UNDETE])

func get_mode_name() -> String:
	return str(get_mode_def().get("name", "UNO Undete"))

func get_win_condition_name() -> String:
	var wdef: Dictionary = WIN_CONDITION_DEFS.get(win_condition, WIN_CONDITION_DEFS[WIN_ELIMINATION])
	return str(wdef.get("name", "Elimination"))

func get_full_mode_badge() -> String:
	var m_name: String = get_mode_name()
	if win_condition == WIN_SCORE_RUSH:
		return "%s | Score Rush (%d)" % [m_name, score_rush_target]
	if win_condition == WIN_FIRST_OUT:
		return "%s | First Out" % m_name
	return m_name

func get_locked_rules() -> Array:
	return get_mode_def().get("locked_on", [])

func get_optional_rules() -> Array:
	return get_mode_def().get("optional", [])

func get_rule_value(rule_key: String) -> bool:
	match rule_key:
		"enable_open_market": return enable_open_market
		"instant_market_refill": return instant_market_refill
		"enable_blind_trade": return enable_blind_trade
		"enable_stacking": return enable_stacking
		"enable_plus4_balance": return enable_plus4_balance
		"enable_super_craft": return enable_super_craft
		_: return bool(extra_rules.get(rule_key, false))

func set_rule_value(rule_key: String, val: bool) -> void:
	match rule_key:
		"enable_open_market": enable_open_market = val
		"instant_market_refill": instant_market_refill = val
		"enable_blind_trade": enable_blind_trade = val
		"enable_stacking": enable_stacking = val
		"enable_plus4_balance": enable_plus4_balance = val
		"enable_super_craft": enable_super_craft = val
		_: extra_rules[rule_key] = val

func to_dict() -> Dictionary:
	enforce_mode_constraints()
	return {
		"game_mode": game_mode,
		"win_condition": win_condition,
		"score_rush_target": score_rush_target,
		"enable_open_market": enable_open_market,
		"instant_market_refill": instant_market_refill,
		"enable_blind_trade": enable_blind_trade,
		"enable_stacking": enable_stacking,
		"enable_plus4_balance": enable_plus4_balance,
		"enable_super_craft": enable_super_craft,
		"online_bot_count": clampi(online_bot_count, 0, 3),
		"extra_rules": extra_rules.duplicate(),
		"active_modifiers": active_modifiers.duplicate()
	}

static func from_dict(dict: Dictionary) -> RoomSettings:
	var rs := RoomSettings.new()
	var mode_id: String = str(dict.get("game_mode", MODE_UNDETE))
	rs.set_mode(mode_id)
	rs.set_win_condition(str(dict.get("win_condition", WIN_ELIMINATION)))
	if dict.has("score_rush_target"):
		rs.set_score_rush_target(int(dict.get("score_rush_target", ScoreRushBalance.get_default_target_score())))
	var mode_def: Dictionary = rs.get_mode_def()
	for opt_key in mode_def.get("optional", []):
		var ok := str(opt_key)
		if dict.has(ok):
			rs.set_rule_value(ok, bool(dict.get(ok, false)))
	var raw_extra: Variant = dict.get("extra_rules", {})
	if typeof(raw_extra) == TYPE_DICTIONARY:
		for k in raw_extra:
			if str(k) in mode_def.get("optional", []):
				rs.extra_rules[str(k)] = bool(raw_extra[k])
	rs.online_bot_count = clampi(int(dict.get("online_bot_count", 0)), 0, 3)
	rs.active_modifiers = dict.get("active_modifiers", []).duplicate()
	rs.enforce_mode_constraints()
	return rs
