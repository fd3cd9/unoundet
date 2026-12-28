class_name RelayChatState
extends RefCounted

const MAX_CHAT_HISTORY := 15
const CHAT_COOLDOWN_MSEC := 1000

var history: Array = []
var unread_count: int = 0
var has_unread_player_msg: bool = false
var is_open: bool = false
var last_sent_msec: int = 0

func get_cooldown_remaining_msec() -> int:
	if last_sent_msec <= 0:
		return 0
	var elapsed: int = Time.get_ticks_msec() - last_sent_msec
	return maxi(0, CHAT_COOLDOWN_MSEC - elapsed)

func prepare_outgoing(raw_text: String) -> String:
	var cleaned: String = raw_text.strip_edges()
	if cleaned == "" or get_cooldown_remaining_msec() > 0:
		return ""
	if cleaned.length() > 100:
		cleaned = cleaned.left(100)
	last_sent_msec = Time.get_ticks_msec()
	return cleaned

func push_entry(sender_id: int, sender_name: String, text: String, is_system: bool, local_player_id: int, is_spectator: bool = false, is_team: bool = false) -> Dictionary:
	var clean_txt: String = text.strip_edges()
	if clean_txt == "":
		return {}
	if not is_system and clean_txt.length() > 100:
		clean_txt = clean_txt.left(100)
	var entry := {
		"sender_id": sender_id,
		"sender_name": sender_name,
		"text": clean_txt,
		"is_system": is_system,
		"is_spectator": is_spectator,
		"is_team": is_team
	}
	history.append(entry)
	while history.size() > MAX_CHAT_HISTORY:
		history.pop_front()
	if not is_open:
		unread_count += 1
		if not is_system and sender_id != local_player_id:
			has_unread_player_msg = true
	return entry

func mark_read() -> void:
	unread_count = 0
	has_unread_player_msg = false

func clear() -> void:
	history.clear()
	unread_count = 0
	has_unread_player_msg = false
	last_sent_msec = 0
