class_name CardCatalog
extends RefCounted

const CLR_WILD := 0
const CLR_RED := 1
const CLR_BLUE := 2
const CLR_GREEN := 3
const CLR_YELLOW := 4
const CLR_PURPLE := 5

const STANDARD_COLORS: Array[int] = [CLR_RED, CLR_BLUE, CLR_GREEN, CLR_YELLOW]
const ALL_PLAYABLE_COLORS: Array[int] = [CLR_RED, CLR_BLUE, CLR_GREEN, CLR_YELLOW, CLR_PURPLE]

const W_REVERSE := 10
const W_BLOCK := 11
const W_WILD := 12
const W_PLUS2 := 13
const W_PLUS4 := 14
const W_CHANGE_HANDS := 15
const W_COLOR_STACK := 16
const W_PLUS8 := 17
const W_CARD_DROP := 18

const COLOR_VALUES := {
	CLR_WILD: Color(0.20, 0.22, 0.26),
	CLR_RED: Color(0.82, 0.15, 0.15),
	CLR_BLUE: Color(0.15, 0.38, 0.85),
	CLR_GREEN: Color(0.12, 0.62, 0.25),
	CLR_YELLOW: Color(0.85, 0.70, 0.08),
	CLR_PURPLE: Color(0.34, 0.12, 0.56)
}

const COLOR_NAMES := {
	CLR_WILD: "Wild",
	CLR_RED: "Red",
	CLR_BLUE: "Blue",
	CLR_GREEN: "Green",
	CLR_YELLOW: "Yellow",
	CLR_PURPLE: "Purple"
}

const CARD_DEFS := {
	W_REVERSE: { "name": "Reverse", "short": "Rev", "visual": "Reverse" },
	W_BLOCK: { "name": "Block", "short": "Block", "visual": "Block" },
	W_WILD: { "name": "Wild", "short": "Wild", "visual": "Wild" },
	W_PLUS2: { "name": "+2", "short": "+2", "visual": "+2" },
	W_PLUS4: { "name": "+4", "short": "+4", "visual": "+4" },
	W_CHANGE_HANDS: { "name": "Change Hands", "short": "Change Hands", "visual": "CHANGE\nHANDS" },
	W_COLOR_STACK: { "name": "Color Stack", "short": "Color Stack", "visual": "COLOR\nSTACK" },
	W_CARD_DROP: { "name": "Card Drop", "short": "Card Drop", "visual": "CARD\nDROP" },
	W_PLUS8: { "name": "+8", "short": "+8", "visual": "+8" }
}

const CRAFT_TIERS := [
	{
		"weight": W_CHANGE_HANDS,
		"min_sum": 0,
		"name": "Change Hands",
		"req": "Any Sum (<12+)",
		"desc": "Swap hands with\nan opponent"
	},
	{
		"weight": W_COLOR_STACK,
		"min_sum": 12,
		"name": "Color Stack",
		"req": "Requires Sum >= 12",
		"desc": "Dump all cards of\nchosen color"
	},
	{
		"weight": W_CARD_DROP,
		"min_sum": 12,
		"name": "Card Drop",
		"req": "Requires Sum >= 12",
		"desc": "Discard up to 3 cards\n(min 1 left, same color)"
	},
	{
		"weight": W_PLUS8,
		"min_sum": 21,
		"name": "+8 Wild",
		"req": "Requires Sum >= 21",
		"desc": "Pick color, +8 &\nchoose target player"
	}
]

const TRADE_COLOR_CYCLE := [CLR_RED, CLR_BLUE, CLR_GREEN, CLR_YELLOW]
const TRADE_NUMBER_POOL := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
const TRADE_SPECIAL_POOL := [W_REVERSE, W_BLOCK, W_WILD, W_PLUS2, W_PLUS4]

static func get_color(clr: int) -> Color:
	return COLOR_VALUES.get(clr, COLOR_VALUES[CLR_WILD])

static func get_color_name(clr: int) -> String:
	return str(COLOR_NAMES.get(clr, "Wild"))

static func is_standard_color(clr: int) -> bool:
	return clr in STANDARD_COLORS

static func is_supercard_weight(weight: int) -> bool:
	return weight >= W_CHANGE_HANDS and weight <= W_CARD_DROP

static func is_glossy(weight: int) -> bool:
	return weight == W_WILD or weight == W_PLUS4 or is_supercard_weight(weight)

static func requires_color_picker(weight: int) -> bool:
	return weight in [W_WILD, W_PLUS4, W_COLOR_STACK, W_PLUS8]

static func is_wild_color_choice(weight: int) -> bool:
	return weight in [W_WILD, W_PLUS4, W_PLUS8]

static func is_wild_free_play(weight: int) -> bool:
	return weight == W_WILD or weight == W_PLUS4 or is_supercard_weight(weight)

static func is_penalty_weight(weight: int) -> bool:
	return weight == W_PLUS2 or weight == W_PLUS4 or weight == W_PLUS8

static func can_counter_penalty(pending_penalty: int, card_weight: int, allow_escalation: bool = true) -> bool:
	if not is_penalty_weight(pending_penalty):
		return false
	if not allow_escalation:
		return card_weight == pending_penalty
	match pending_penalty:
		W_PLUS2:
			return card_weight == W_PLUS2 or card_weight == W_PLUS4 or card_weight == W_PLUS8
		W_PLUS4:
			return card_weight == W_PLUS4 or card_weight == W_PLUS8
		W_PLUS8:
			return card_weight == W_PLUS8
		_:
			return false

static func get_unlocked_craft_weights(craft_sum: int) -> Array:
	var opts: Array = []
	for tier in CRAFT_TIERS:
		if craft_sum >= int(tier.get("min_sum", 0)):
			opts.append(int(tier["weight"]))
	if opts.is_empty():
		opts.append(W_CHANGE_HANDS)
	return opts

static func get_weight_name(weight: int) -> String:
	if weight >= 0 and weight <= 9:
		return str(weight)
	if CARD_DEFS.has(weight):
		return str(CARD_DEFS[weight].get("name", ""))
	return ""

static func get_weight_short(weight: int) -> String:
	if weight >= 0 and weight <= 9:
		return str(weight)
	if CARD_DEFS.has(weight):
		return str(CARD_DEFS[weight].get("short", ""))
	return ""

static func get_card_visual_text(weight: int, card_id: String = "") -> String:
	if weight >= 0 and weight <= 9:
		return str(weight)
	if CARD_DEFS.has(weight):
		return str(CARD_DEFS[weight].get("visual", ""))
	return "?" if card_id == "hidden" else ""

static func get_card_label(card: Card) -> String:
	if card == null:
		return ""
	var col: String = get_color_name(card.clr)
	var wei: String = get_weight_name(card.weight)
	if card.clr == CLR_WILD:
		return wei
	return "%s %s" % [col, wei]

static func get_colored_weights() -> Array[int]:
	var out: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	var extras: Array[int] = []
	for raw_w in CARD_DEFS.keys():
		var w: int = int(raw_w)
		if not is_wild_free_play(w):
			extras.append(w)
	extras.sort()
	for w in extras:
		out.append(w)
	return out

static func get_wild_and_super_weights() -> Array[int]:
	var out: Array[int] = []
	var wilds: Array[int] = []
	var craft_weights: Array[int] = []
	for tier in CRAFT_TIERS:
		var tw: int = int(tier.get("weight", -1))
		if tw >= 0 and not (tw in craft_weights):
			craft_weights.append(tw)
	for raw_w in CARD_DEFS.keys():
		var w: int = int(raw_w)
		if is_wild_free_play(w) and not is_supercard_weight(w) and not (w in craft_weights):
			wilds.append(w)
	wilds.sort()
	for w in wilds:
		out.append(w)
	for tw in craft_weights:
		out.append(tw)
	var extra_supers: Array[int] = []
	for raw_w in CARD_DEFS.keys():
		var w: int = int(raw_w)
		if is_supercard_weight(w) and not (w in out):
			extra_supers.append(w)
	extra_supers.sort()
	for w in extra_supers:
		out.append(w)
	return out
