class_name Card
extends RefCounted

var id: String
var clr: int # 0: Wild, 1: Red, 2: Blue, 3: Green, 4: Yellow
var weight: int # 0-9: numbers, 10: Reverse, 11: Block, 12: Wild, 13: +2, 14: +4
var is_trade_locked: bool = false

func _init(c: int = 0, w: int = 0, card_id: String = "", locked: bool = false):
	clr = c
	weight = w
	is_trade_locked = locked
	if card_id != "":
		id = card_id
	else:
		id = "card_%d_%d_%d" % [clr, weight, randi() % 1000000]

func to_dict() -> Dictionary:
	return {
		"id": id,
		"clr": clr,
		"weight": weight,
		"is_trade_locked": is_trade_locked
	}

static func from_dict(dict: Dictionary) -> Card:
	var c = Card.new(
		int(dict.get("clr", 0)),
		int(dict.get("weight", 0)),
		str(dict.get("id", "")),
		bool(dict.get("is_trade_locked", false))
	)
	return c

