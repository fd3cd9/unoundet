class_name RoomSettings
extends RefCounted

var enable_open_market: bool = true
var instant_market_refill: bool = false
var enable_blind_trade: bool = false
var enable_stacking: bool = false
var active_modifiers: Array = []

func to_dict() -> Dictionary:
	return {
		"enable_open_market": enable_open_market,
		"instant_market_refill": instant_market_refill,
		"enable_blind_trade": enable_blind_trade,
		"enable_stacking": enable_stacking,
		"active_modifiers": active_modifiers.duplicate()
	}

static func from_dict(dict: Dictionary) -> RoomSettings:
	var rs = RoomSettings.new()
	rs.enable_open_market = bool(dict.get("enable_open_market", true))
	rs.instant_market_refill = bool(dict.get("instant_market_refill", false))
	rs.enable_blind_trade = bool(dict.get("enable_blind_trade", false))
	rs.enable_stacking = bool(dict.get("enable_stacking", false))
	rs.active_modifiers = dict.get("active_modifiers", []).duplicate()
	return rs
