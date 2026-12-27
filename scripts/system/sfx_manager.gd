class_name SfxManager
extends Node

const SOUND_MOVE_PATH := "res://assets/sounds/move.ogg"
const SOUND_OUR_MOVE_PATH := "res://assets/sounds/our_move.ogg"
const SOUND_TAKE_DECK_PATH := "res://assets/sounds/takefromdeck.ogg"
const SOUND_UI_CLICK_PATH := "res://assets/sounds/uiclick.ogg"
const SFX_POOL_SIZE := 6

var volume: float = 0.8

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _stream_move: AudioStream = null
var _stream_our_move: AudioStream = null
var _stream_take_deck: AudioStream = null
var _stream_ui_click: AudioStream = null

func setup(initial_volume: float) -> void:
	volume = initial_volume
	if ResourceLoader.exists(SOUND_MOVE_PATH):
		_stream_move = load(SOUND_MOVE_PATH)
	if ResourceLoader.exists(SOUND_OUR_MOVE_PATH):
		_stream_our_move = load(SOUND_OUR_MOVE_PATH)
	if ResourceLoader.exists(SOUND_TAKE_DECK_PATH):
		_stream_take_deck = load(SOUND_TAKE_DECK_PATH)
	if ResourceLoader.exists(SOUND_UI_CLICK_PATH):
		_stream_ui_click = load(SOUND_UI_CLICK_PATH)
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		add_child(player)
		_sfx_pool.append(player)
	get_tree().node_added.connect(_on_tree_node_added)
	_wire_existing_buttons(get_tree().root)

func _play_sfx(stream: AudioStream, pitch_min: float = 0.94, pitch_max: float = 1.06) -> void:
	if volume <= 0.005 or stream == null or _sfx_pool.is_empty():
		return
	var chosen: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_pool_idx]
		_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_pool.size()
	chosen.stream = stream
	chosen.volume_db = linear_to_db(clampf(volume, 0.001, 1.0))
	chosen.pitch_scale = randf_range(pitch_min, pitch_max)
	chosen.play()

func play_turn_sound(is_our_turn: bool) -> void:
	_play_sfx(_stream_our_move if is_our_turn else _stream_move, 0.95, 1.05)

func play_take_deck_sound() -> void:
	_play_sfx(_stream_take_deck, 0.93, 1.07)

func play_ui_click_sound() -> void:
	_play_sfx(_stream_ui_click, 0.93, 1.07)

func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton:
		_wire_button_click(node)

func _wire_existing_buttons(root: Node) -> void:
	if root == null:
		return
	if root is BaseButton:
		_wire_button_click(root)
	for child in root.get_children():
		_wire_existing_buttons(child)

func _wire_button_click(btn: BaseButton) -> void:
	if btn == null or btn.has_meta("skip_ui_click") or btn.has_meta("_ui_click_wired"):
		return
	btn.set_meta("_ui_click_wired", true)
	btn.pressed.connect(play_ui_click_sound)
