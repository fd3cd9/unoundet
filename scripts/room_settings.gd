class_name RoomSettings
extends RefCounted

const MODE_UNDETE := "uno_undete"
const MODE_CLASSIC := "uno_classic"
const MODE_SUPER_CRAFT := "super_craft_undete"

const MODE_ORDER := [MODE_UNDETE, MODE_CLASSIC, MODE_SUPER_CRAFT]

const WIN_ELIMINATION := "elimination"
const WIN_FIRST_OUT := "first_out"
const WIN_SCORE_RUSH := "score_rush"

const GOAL_EMPTY_HAND := "empty_hand"
const GOAL_SCORE := "score_rush"

const TEAM_FFA := "ffa"
const TEAM_2V2 := "team_2v2"

const GOAL_ORDER := [GOAL_EMPTY_HAND, GOAL_SCORE]
const END_STYLE_ORDER := [WIN_ELIMINATION, WIN_FIRST_OUT]
const TEAM_MODE_ORDER := [TEAM_FFA, TEAM_2V2]
const WIN_CONDITION_ORDER := [WIN_ELIMINATION, WIN_FIRST_OUT, WIN_SCORE_RUSH]

const TEAM_MODE_DEFS := {
	TEAM_FFA: {
		"name": "Free-for-All",
		"short": "FFA"
	},
	TEAM_2V2: {
		"name": "2v2 Teams",
		"short": "2v2"
	}
}

const GOAL_DEFS := {
	GOAL_EMPTY_HAND: {
		"name": "Empty Hand",
		"short": "Empty Hand",
		"desc": "Win by emptying all cards from your hand."
	},
	GOAL_SCORE: {
		"name": "Score Rush",
		"short": "Score Rush",
		"desc": "Race to target points via card plays, no-market combos & empty-hand redeals."
	}
}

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

const RULE_CATEGORY_GLOBAL := "global"
const RULE_CATEGORY_CARD := "card"

const RULE_CATEGORY_ORDER := [RULE_CATEGORY_GLOBAL, RULE_CATEGORY_CARD]

const RULE_CATEGORY_DEFS := {
	RULE_CATEGORY_GLOBAL: {
		"title": "Global Match Rules",
		"accent": Color(0.45, 0.80, 1.0)
	},
	RULE_CATEGORY_CARD: {
		"title": "Card Rules",
		"accent": Color(1.0, 0.78, 0.36)
	}
}

const RULE_DEFS := {
	"enable_open_market": {
		"title": "Open Market",
		"desc": "3 face-up market cards instead of blind deck",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_opening_swap": {
		"title": "Opening Market Swap",
		"desc": "Pre-match reverse-order 1-card swap with market (starter last, no refill)",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_blind_trade": {
		"title": "Blind Trade",
		"desc": "Swap unlocked cards + 1 Return token (5 of your turns or accept trade to recharge)",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_stacking": {
		"title": "Sum +2 / +4 / +8",
		"desc": "Stack +2 / +4 / +8 penalties onto the next player",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_penalty_escalation": {
		"title": "Penalty Escalation",
		"desc": "Allow higher penalties to counter lower ones (+4 on +2, +8 on +4/+2)",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_super_craft": {
		"title": "Purple Craft & Supercards",
		"desc": "7th purple card (3-6), every 8th market card, craft 3 into Supercards",
		"category": RULE_CATEGORY_GLOBAL
	},
	"enable_reverse_as_block_1v1": {
		"title": "Reverse = Block (1v1)",
		"desc": "In 1v1, Reverse skips opponent and counts for Domination",
		"category": RULE_CATEGORY_CARD
	},
	"enable_plus4_balance": {
		"title": "+4 Balance",
		"desc": "No +4 in start hand, +4 draw penalty, or immediate +4 refill",
		"category": RULE_CATEGORY_CARD
	},
	"instant_market_refill": {
		"title": "Instant Refill (+2)",
		"desc": "Refill each market slot immediately during +2 penalty",
		"category": RULE_CATEGORY_CARD
	}
}

const MODE_DEFS := {
	MODE_UNDETE: {
		"name": "UNO Undete",
		"summary": "Fast tactical mode with open market, trades & +4 balance.",
		"locked_on": ["enable_open_market", "enable_blind_trade", "enable_plus4_balance"],
		"default_on": ["enable_opening_swap", "enable_penalty_escalation", "enable_reverse_as_block_1v1"],
		"optional": ["enable_opening_swap", "enable_stacking", "enable_penalty_escalation", "enable_reverse_as_block_1v1", "instant_market_refill"]
	},
	MODE_CLASSIC: {
		"name": "UNO Classic",
		"summary": "Classic UNO deck rules. Enable extra rules if desired.",
		"locked_on": [],
		"default_on": ["enable_penalty_escalation", "enable_reverse_as_block_1v1"],
		"optional": ["enable_open_market", "enable_opening_swap", "enable_blind_trade", "enable_stacking", "enable_penalty_escalation", "enable_reverse_as_block_1v1", "enable_plus4_balance"]
	},
	MODE_SUPER_CRAFT: {
		"name": "Super Craft Undete",
		"summary": "UNO Undete + purple craft forged into Change Hands, Color Stack, Card Drop & +8.",
		"locked_on": ["enable_open_market", "enable_blind_trade", "enable_plus4_balance", "enable_super_craft"],
		"default_on": ["enable_opening_swap", "enable_penalty_escalation", "enable_reverse_as_block_1v1"],
		"optional": ["enable_opening_swap", "enable_stacking", "enable_penalty_escalation", "enable_reverse_as_block_1v1", "instant_market_refill"]
	}
}

var game_mode: String = MODE_UNDETE
var team_mode: String = TEAM_FFA
var win_goal: String = GOAL_EMPTY_HAND
var match_format: String = WIN_ELIMINATION
var win_condition: String = WIN_ELIMINATION
var last_hand_win_condition: String = WIN_ELIMINATION
var score_rush_target: int = 500
var enable_open_market: bool = true
var enable_opening_swap: bool = true
var instant_market_refill: bool = false
var enable_blind_trade: bool = true
var enable_stacking: bool = false
var enable_penalty_escalation: bool = true
var enable_reverse_as_block_1v1: bool = true
var enable_plus4_balance: bool = true
var enable_super_craft: bool = false
var online_bot_count: int = 0
var online_team_assignments: Dictionary = {} # str(peer_id) -> 0|1|2
var online_bots_team1: int = 0
var online_bots_team2: int = 0
var extra_rules: Dictionary = {}

func _init() -> void:
	score_rush_target = ScoreRushBalance.get_default_target_score()
	set_mode(MODE_UNDETE)

func set_mode(new_mode: String) -> void:
	game_mode = new_mode if MODE_DEFS.has(new_mode) else MODE_UNDETE
	if game_mode == MODE_SUPER_CRAFT and team_mode == TEAM_2V2:
		team_mode = TEAM_FFA
	# Reset all rules to OFF, then activate locked base rules and mode defaults.
	for rule_key in RULE_DEFS.keys():
		set_rule_value(str(rule_key), false)
	var mode_def: Dictionary = MODE_DEFS[game_mode]
	for locked_key in mode_def.get("locked_on", []):
		set_rule_value(str(locked_key), true)
	for def_key in mode_def.get("default_on", []):
		set_rule_value(str(def_key), true)

func is_team_2v2() -> bool:
	return team_mode == TEAM_2V2

func set_team_mode(new_team_mode: String) -> void:
	team_mode = TEAM_2V2 if new_team_mode == TEAM_2V2 else TEAM_FFA
	if team_mode == TEAM_2V2:
		win_goal = GOAL_EMPTY_HAND
		if game_mode == MODE_SUPER_CRAFT:
			set_mode(MODE_UNDETE)
		_sync_legacy_win_condition()

func is_score_rush() -> bool:
	return (not is_team_2v2()) and win_goal == GOAL_SCORE

func is_first_out() -> bool:
	return match_format == WIN_FIRST_OUT

func is_elimination() -> bool:
	return match_format == WIN_ELIMINATION

func get_win_goal() -> String:
	return win_goal

func get_match_format() -> String:
	return match_format

func _sync_legacy_win_condition() -> void:
	win_condition = WIN_SCORE_RUSH if win_goal == GOAL_SCORE else match_format
	last_hand_win_condition = match_format

func set_win_goal(goal: String) -> void:
	win_goal = GOAL_SCORE if goal == GOAL_SCORE else GOAL_EMPTY_HAND
	_sync_legacy_win_condition()

func set_match_format(fmt: String) -> void:
	match_format = WIN_FIRST_OUT if fmt == WIN_FIRST_OUT else WIN_ELIMINATION
	_sync_legacy_win_condition()

func set_win_condition(new_win: String) -> void:
	if new_win == WIN_SCORE_RUSH:
		win_goal = GOAL_SCORE
	elif new_win in END_STYLE_ORDER:
		win_goal = GOAL_EMPTY_HAND
		match_format = new_win
	else:
		win_goal = GOAL_EMPTY_HAND
		match_format = WIN_ELIMINATION
	_sync_legacy_win_condition()

func set_score_rush_target(new_target: int) -> void:
	var opts: Array[int] = ScoreRushBalance.get_target_options()
	if new_target in opts:
		score_rush_target = new_target
	else:
		score_rush_target = ScoreRushBalance.get_default_target_score()

func enforce_mode_constraints() -> void:
	if not MODE_DEFS.has(game_mode):
		game_mode = MODE_UNDETE
	if team_mode != TEAM_FFA and team_mode != TEAM_2V2:
		team_mode = TEAM_FFA
	if team_mode == TEAM_2V2:
		win_goal = GOAL_EMPTY_HAND
		if game_mode == MODE_SUPER_CRAFT:
			game_mode = MODE_UNDETE
		enable_super_craft = false
	if win_goal != GOAL_SCORE and win_goal != GOAL_EMPTY_HAND:
		win_goal = GOAL_EMPTY_HAND
	if not (match_format in END_STYLE_ORDER):
		match_format = last_hand_win_condition if (last_hand_win_condition in END_STYLE_ORDER) else WIN_ELIMINATION
	_sync_legacy_win_condition()
	var opts: Array[int] = ScoreRushBalance.get_target_options()
	if not (score_rush_target in opts):
		score_rush_target = ScoreRushBalance.get_default_target_score()
	online_bots_team1 = clampi(online_bots_team1, 0, 2)
	online_bots_team2 = clampi(online_bots_team2, 0, 2)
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
	if is_team_2v2():
		if is_first_out():
			return "%s | 2v2 | First Out" % m_name
		return "%s | 2v2" % m_name
	if is_score_rush():
		if is_first_out():
			return "%s | Score Rush (%d, First Out)" % [m_name, score_rush_target]
		return "%s | Score Rush (%d)" % [m_name, score_rush_target]
	if is_first_out():
		return "%s | First Out" % m_name
	return m_name

func get_locked_rules() -> Array:
	return get_mode_def().get("locked_on", [])

func get_optional_rules() -> Array:
	return get_mode_def().get("optional", [])

func get_rule_value(rule_key: String) -> bool:
	match rule_key:
		"enable_open_market": return enable_open_market
		"enable_opening_swap": return enable_opening_swap
		"instant_market_refill": return instant_market_refill
		"enable_blind_trade": return enable_blind_trade
		"enable_stacking": return enable_stacking
		"enable_penalty_escalation": return enable_penalty_escalation
		"enable_reverse_as_block_1v1": return enable_reverse_as_block_1v1
		"enable_plus4_balance": return enable_plus4_balance
		"enable_super_craft": return enable_super_craft
		_: return bool(extra_rules.get(rule_key, false))

func set_rule_value(rule_key: String, val: bool) -> void:
	match rule_key:
		"enable_open_market": enable_open_market = val
		"enable_opening_swap": enable_opening_swap = val
		"instant_market_refill": instant_market_refill = val
		"enable_blind_trade": enable_blind_trade = val
		"enable_stacking": enable_stacking = val
		"enable_penalty_escalation": enable_penalty_escalation = val
		"enable_reverse_as_block_1v1": enable_reverse_as_block_1v1 = val
		"enable_plus4_balance": enable_plus4_balance = val
		"enable_super_craft": enable_super_craft = val
		_: extra_rules[rule_key] = val

func to_dict() -> Dictionary:
	enforce_mode_constraints()
	return {
		"game_mode": game_mode,
		"team_mode": team_mode,
		"win_goal": win_goal,
		"match_format": match_format,
		"win_condition": win_condition,
		"last_hand_win_condition": last_hand_win_condition,
		"score_rush_target": score_rush_target,
		"enable_open_market": enable_open_market,
		"enable_opening_swap": enable_opening_swap,
		"instant_market_refill": instant_market_refill,
		"enable_blind_trade": enable_blind_trade,
		"enable_stacking": enable_stacking,
		"enable_penalty_escalation": enable_penalty_escalation,
		"enable_reverse_as_block_1v1": enable_reverse_as_block_1v1,
		"enable_plus4_balance": enable_plus4_balance,
		"enable_super_craft": enable_super_craft,
		"online_bot_count": clampi(online_bot_count, 0, 3),
		"online_team_assignments": online_team_assignments.duplicate(),
		"online_bots_team1": clampi(online_bots_team1, 0, 2),
		"online_bots_team2": clampi(online_bots_team2, 0, 2),
		"extra_rules": extra_rules.duplicate()
	}

static func from_dict(dict: Dictionary) -> RoomSettings:
	var rs := RoomSettings.new()
	var mode_id: String = str(dict.get("game_mode", MODE_UNDETE))
	rs.set_mode(mode_id)
	rs.team_mode = TEAM_2V2 if str(dict.get("team_mode", TEAM_FFA)) == TEAM_2V2 else TEAM_FFA
	if dict.has("win_goal") or dict.has("match_format"):
		rs.set_win_goal(str(dict.get("win_goal", GOAL_EMPTY_HAND)))
		rs.set_match_format(str(dict.get("match_format", WIN_ELIMINATION)))
	else:
		var legacy_fmt := str(dict.get("last_hand_win_condition", WIN_ELIMINATION))
		if legacy_fmt in END_STYLE_ORDER:
			rs.match_format = legacy_fmt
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
	rs.online_team_assignments.clear()
	var raw_teams: Variant = dict.get("online_team_assignments", {})
	if typeof(raw_teams) == TYPE_DICTIONARY:
		for k in raw_teams:
			var t_val: int = clampi(int(raw_teams[k]), 0, 2)
			if t_val == 1 or t_val == 2:
				rs.online_team_assignments[str(k)] = t_val
	rs.online_bots_team1 = clampi(int(dict.get("online_bots_team1", 0)), 0, 2)
	rs.online_bots_team2 = clampi(int(dict.get("online_bots_team2", 0)), 0, 2)
	rs.enforce_mode_constraints()
	return rs
