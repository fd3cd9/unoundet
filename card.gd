class_name Card
extends RefCounted

static var _next_uid: int = 0

var id: String
var clr: int # 0: Wild, 1: Red, 2: Blue, 3: Green, 4: Yellow, 5: Purple (Craft)
var weight: int # 0-9: numbers, 10: Reverse, 11: Block, 12: Wild, 13: +2, 14: +4, 15: Change Hands, 16: Color Stack, 17: +8
var is_trade_locked: bool = false
var played_by: String = ""

func _init(c: int = 0, w: int = 0, card_id: String = "", locked: bool = false, p_by: String = ""):
	clr = c
	weight = w
	is_trade_locked = locked
	played_by = p_by
	if card_id != "":
		id = card_id
	else:
		_next_uid += 1
		id = "card_%d_%d_%d_%d" % [clr, weight, _next_uid, randi() % 100000]

func is_purple_craft() -> bool:
	return clr == CardCatalog.CLR_PURPLE

func is_supercard() -> bool:
	return CardCatalog.is_supercard_weight(weight)

func to_dict() -> Dictionary:
	return {
		"id": id,
		"clr": clr,
		"weight": weight,
		"is_trade_locked": is_trade_locked,
		"played_by": played_by
	}

static func from_dict(dict: Dictionary) -> Card:
	var c = Card.new(
		int(dict.get("clr", 0)),
		int(dict.get("weight", 0)),
		str(dict.get("id", "")),
		bool(dict.get("is_trade_locked", false)),
		str(dict.get("played_by", ""))
	)
	return c
