extends Node


var peer

const PORT = 12345
const MAX_PLAYERS = 4

func host_game():
	peer = ENetMultiplayerPeer.new()
	var result = peer.create_server(PORT, MAX_PLAYERS)
	multiplayer.multiplayer_peer = peer
	if result != OK:
		print("Ошибка создания сервера")
		return
	multiplayer.multiplayer_peer = peer
	print("Сервер запущен")

func join_game(ip):
	peer = ENetMultiplayerPeer.new()
	var result = peer.create_client(ip, PORT)
	
	if result != OK:
		print("Ошибка подключения")
		return
	
	multiplayer.multiplayer_peer = peer
	print("Подключаемся к серверу...")



# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
