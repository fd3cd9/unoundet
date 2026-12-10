extends Node2D


var players = {}  # id : nickname
@onready var serverIp = $ServerIp
@onready var startGame = $StartGame
@onready var nickname_input = $NicknameLine
@onready var players_label = $ConnectedPlayers




func ip_to_base64(ip: String) -> String:
	var parts = ip.split(".")
	if parts.size() != 4:
		return ""
	var bytes = PackedByteArray()
	for part in parts:
		bytes.append(int(part))
	return Marshalls.raw_to_base64(bytes)


func base64_to_ip(code: String) -> String:
	var bytes = Marshalls.base64_to_raw(code)
	print(bytes)
	if bytes.size() != 4:
		return ""
	var parts = []
	for b in bytes:
		parts.append(str(b))
	return ".".join(parts)




func _on_ip_received(result, response_code, headers, body):
	if response_code != 200:
		print("Ошибка получения IP")
		return
	var ip = body.get_string_from_utf8()
	print("Публичный IP:", ip)
	var code = ip_to_base64(ip)
	serverIp.set_text(code)
	print("Код:", code)


func request_public_ip():
	var http = HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_ip_received)
	http.request("https://api.ipify.org")




func check_start_available():
	startGame.disabled = players.size() < 2


func update_players_label():
	var text = ""
	for id in players:
		text += players[id] + "\n"
	players_label.text = text



func _on_connected_to_server():
	var nick = nickname_input.text.strip_edges()
	rpc_id(1, "register_player", nick)  # 1 = сервер


func _on_peer_connected(id):
	if multiplayer.is_server():
		print("Player connected: ", id)


func _on_peer_disconnected(id):
	players.erase(id)
	update_players_label()
	check_start_available()


@rpc("any_peer")
func register_player(nick):
	var id = multiplayer.get_remote_sender_id()
	players[id] = nick
	update_players_label()
	check_start_available()
	# обновляем всех
	rpc("sync_players", players)


@rpc("authority")
func sync_players(p):
	players = p
	update_players_label()
	check_start_available()




# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	
	startGame.disabled = true
	
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass




func _on_host_game_pressed() -> void:
	Network.host_game()
	request_public_ip()
	
	var id = multiplayer.get_unique_id()
	var nick = nickname_input.text.strip_edges()
	players[id] = nick
	update_players_label()
	
	startGame.visible = true
	check_start_available()
	pass # Replace with function body.


func _on_join_game_pressed() -> void:
	var ip = base64_to_ip($CodeLine.text)
	Network.join_game(ip)




func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
	pass # Replace with function body.


@rpc("authority")
func _on_start_game_pressed() -> void:
	if players.size() < 2:
		print("Not enough players!")
		return
	rpc("start_game")
	pass # Replace with function body.
