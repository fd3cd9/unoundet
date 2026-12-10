extends Node2D

var is_server := false
var my_id := 0
var players = {} # id -> hand

var turn_id : int
var deck = []
var current_card : Card = null


@onready var hand_container = $Containers/ScrollContainer/HandContainer
@onready var table_container = $Containers/TableContainer
@onready var history_container = $Containers/ScrollHistory/HistoryContainer

var hand_buttons : Array = []
var table_buttons : Array = []

# кнопка Pass (Control Node) — скрыта по умолчанию
@onready var pass_button = $Buttons/PassButton
@onready var current_card_node = $CurrentCard
@onready var color_picker = $ColorPicker
@onready var bot_cards = $Bot_cards/Bot_cardsL
@onready var turn_label = $Turn/Turn_is
@onready var uno_button = $Buttons/UnoButton

const START_HAND = 7
var player_hand = []
var bot_hand = []
var table_cards = [] # 3 открытые карты
var played_cards = []
var has_taken_from_table: bool = false
var temp_taken_card: Card = null  # карта, которую взяли с открытых

var plus_two_active : bool = false
var plus_four_active : bool = false
var plus_two_taken : int = 0
var pending_wild : bool = false
var uno_pressed : bool = false

var rng = RandomNumberGenerator.new()


func wait(seconds: int) -> void:
	await get_tree().create_timer(seconds).timeout


func create_deck(): #cоздание колоды
	for clr in range(1,5): # 4 цвета
		deck.append(Card.new(clr, 0)) #по одному нулю на цвет
		for c in range(2): # по два раза на цвет
			for num in range(1,10): # 0-9
				deck.append(Card.new(clr, num))
			deck.append(Card.new(clr, 10)) # reverse
			deck.append(Card.new(clr, 11)) # block
			deck.append(Card.new(clr, 13)) # +2
	# wild карты
	for i in range(4):
		deck.append(Card.new(0, 12)) # wild
		deck.append(Card.new(0, 14)) # +4


func draw_card(): #Взять карту из колоды
	if deck.is_empty():
		print("Deck empty! Reshuffling")
		for i in range(played_cards.size()):
			deck.append(played_cards[i])
			deck.shuffle()
		return deck.pop_back()
	return deck.pop_back()


func deal_cards(): #Раздать карты
	for i in range(START_HAND):
		player_hand.append(draw_card())
		bot_hand.append(draw_card())


func spawn_table_cards(): #Три открытые карты
	for i in range(3):
		table_cards.append(draw_card())


@rpc("call_local")
func start_game():
	create_deck()
	deck.shuffle()
	
	# создаём игроков
	for id in multiplayer.get_peers():
		players[id] = []
	
	players[1] = [] # сервер
	
	# раздача
	for i in range(START_HAND):
		for id in players.keys():
			players[id].append(draw_card())
	
	current_card = draw_card()
	
	# первый ход
	turn_id = players.keys()[0]
	
	sync_state.rpc(players, current_card, turn_id)


@rpc("call_local")
func sync_state(p, card, turn):
	players = p
	current_card = card
	turn_id = turn
	update_screen()


@rpc("any_peer")
func play_card(card):
	if not is_server:
		return
	
	var sender = multiplayer.get_remote_sender_id()
	if sender != turn_id:
		return
	
	if not can_play(card):
		return
	
	players[sender].erase(card)
	current_card = card
	
	next_turn()
	sync_state.rpc(players, current_card, turn_id)




func can_play(card : Card) -> bool:
	if card.weight == 12:
		if plus_two_active or plus_four_active: return false
		return true 
	if card.weight == 14:
		if plus_two_active: return false
		return true	
	if card.clr == current_card.clr:
		return true
	if card.weight == current_card.weight:
		return true
	if (card.weight == 12 or card.weight == 14) and (card.clr == current_card.clr):
		return true
	return false


func update_screen():
	bot_cards.text = str(bot_hand.size())
	update_hand_buttons()
	update_table_buttons()
	update_history()
	update_current_card()


func end_player_turn():
	has_taken_from_table = false
	temp_taken_card = null
	show_pass_button(false)
	update_screen()
	next_turn()


func show_color_picker():
	color_picker.visible = true


func choose_color(clr):
	current_card.clr = clr
	color_picker.visible = false
	pending_wild = false
	print("Color chosen:", clr)
	played_cards.append(current_card)
	end_player_turn()


func printer(who,what,card):
	var col : String = ""
	var wei : String = ""
	match card.clr:
		1: col = "Red"
		2: col = "Blue"
		3: col = "Green"
		4: col = "Yellow"
		0: col = "Wild"
	# добавляем текст
	match card.weight:
		0,1,2,3,4,5,6,7,8,9:
			wei = str(card.weight)
		10:
			wei = "Reverse"
		11:
			wei = "Block"
		12:
			wei = "Wild"
		13:
			wei = "+2"
		14:
			wei = "+4"
	print(who," ",what,": ", col," ", wei)


func play_card_from_hand(index: int):
	if my_id != turn_id:
		print("Not your turn!")
		return
	if has_taken_from_table:
		# игрок может сыграть только взятую карту
		if player_hand[index] != temp_taken_card:
			print("Cannot play other cards after taking from table!")
			return
	if index < 0 or index >= player_hand.size():
		print("Invalid index")
		return
	var card = player_hand[index]
	if plus_two_active == true and player_hand[index].weight != 13:
		print("Must play +2 or take 2 cards")
		return
	if plus_four_active == true and player_hand[index].weight != 14:
		print("Must play +4 or take 4 cards")
		return
	if can_play(card):
		current_card = card
		player_hand.remove_at(index)
		if card.weight == 13:
			plus_two_active = true
			plus_two_taken = 0
		if card.weight == 14:
			plus_four_active = true
		if current_card.weight == 12 or current_card.weight == 14:
			pending_wild = true
			show_color_picker()
			show_pass_button(false)
			play_card.rpc_id(1, current_card)
			update_screen()
			printer("Player", "played",current_card)
			if player_hand.size() == 0:
				print("Player won!")
				get_tree().change_scene_to_file("res://game_end_offline.tscn")
				return
			return
		played_cards.append(card)
		if card == temp_taken_card:
			temp_taken_card = null
			has_taken_from_table = false
		play_card.rpc_id(1, current_card)
		printer("Player", "played",current_card)
		if card.weight == 11: 
			turn = "bot"
			next_turn()
			show_pass_button(false)
			return
		if player_hand.size() == 0:
			print("Player won!")
			get_tree().change_scene_to_file("res://game_end_offline.tscn")
			return
		end_player_turn()
	else:
		print("Cannot play this card!")


func click_table_card(index: int):
	if turn != "player" or has_taken_from_table:
		return
	# игрок берёт карту
	if plus_two_active:
		var card = table_cards[index]
		player_hand.append(card)
		table_cards.pop_at(index)
		plus_two_taken += 1
		if plus_two_taken >= 2:
			print("Player took two cards")
			plus_two_taken = 0
			plus_two_active = false
			table_cards.append(draw_card()) 
			table_cards.append(draw_card()) 
			update_screen()
			end_player_turn()
			return
		update_screen()
		return
	if plus_four_active:
		print("Player took four cards")
		player_hand.append(table_cards[0])
		player_hand.append(table_cards[1])
		player_hand.append(table_cards[2])
		player_hand.append(draw_card())
		table_cards[0] = draw_card()
		table_cards[1] = draw_card()
		table_cards[2] = draw_card()
		plus_four_active = false
		update_screen()
		end_player_turn()
		return
	temp_taken_card = table_cards[index]
	has_taken_from_table = true
	player_hand.append(temp_taken_card)
	if player_hand.size() == 2: 
		uno_button_visible()
	if player_hand.size() == 3: 
		uno_button_invisible()
	# заменяем карту на столе
	table_cards[index] = draw_card()
	printer("Player", "took", temp_taken_card)
	show_pass_button(true)
	update_screen()


func pass_turn():
	uno_button_invisible()
	has_taken_from_table = false
	temp_taken_card = null
	print("Player passed turn")
	update_screen()
	end_player_turn()


func create_card_rect(card: Card) -> Control:
	var card_node = ColorRect.new()
	card_node.custom_minimum_size = Vector2(80, 120)  # размер карты
	# задаём цвет
	match card.clr:
		1: card_node.color = Color.DARK_RED
		2: card_node.color = Color.DARK_BLUE
		3: card_node.color = Color.DARK_GREEN
		4: card_node.color = Color.DARK_KHAKI
		0: card_node.color = Color.DARK_GRAY  # Wild / +4
	# добавляем текст
	var label = Label.new()
	match card.weight:
		0,1,2,3,4,5,6,7,8,9:
			label.text = str(card.weight)
		10:
			label.text = "Reverse"
		11:
			label.text = "Block"
		12:
			label.text = "Wild"
		13:
			label.text = "+2"
		14:
			label.text = "+4"
	label.horizontal_alignment = 1
	label.vertical_alignment = 1
	label.autowrap_mode = 2 
	label.anchor_left = 0
	label.anchor_top = 0
	label.anchor_right = 1
	label.anchor_bottom = 1
	label.add_theme_font_size_override("font_size", 25)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_node.add_child(label)
	return card_node


func update_hand_buttons():
	# удаляем старые
	for btn in hand_buttons:
		btn.queue_free()
	hand_buttons.clear()
	for i in range(player_hand.size()):
		var card_node = create_card_rect(player_hand[i])
		card_node.anchor_left = 0
		card_node.anchor_top = 0
		card_node.anchor_right = 1
		card_node.anchor_bottom = 1
		card_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# делаем кнопку кликабельной
		var button = Button.new()
		button.custom_minimum_size = Vector2(100,160)
		button.add_child(card_node)
		button.connect("pressed", Callable(self, "play_card_from_hand").bind(i))
		# блокируем карты, если взяли карту с открытых
		if has_taken_from_table and temp_taken_card != null and player_hand[i] != temp_taken_card:
			button.disabled = true
		hand_container.add_child(button)
		hand_buttons.append(button)


func update_table_buttons():
	for btn in table_buttons:
		btn.queue_free()
	table_buttons.clear()
	for i in range(table_cards.size()):
		var card_node = create_card_rect(table_cards[i])
		card_node.anchor_left = 0
		card_node.anchor_top = 0
		card_node.anchor_right = 1
		card_node.anchor_bottom = 1
		var button = Button.new()
		button.custom_minimum_size = Vector2(80,120)
		card_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.add_child(card_node)
		button.connect("pressed", Callable(self, "click_table_card").bind(i))
		if has_taken_from_table:
			button.disabled = true
		table_container.add_child(button)
		table_buttons.append(button)

var size : int = 0
var node_store : Array = []
func update_history():
	if size != played_cards.size():
		size = played_cards.size()
		if size >= 2:
			if size >= 10:
				node_store[0].queue_free()
				history_container.remove_child(node_store[0])
				node_store.pop_at(0)
			var card_node = create_card_rect(played_cards[-2])
			card_node.anchor_left = 0
			card_node.anchor_top = 0
			card_node.anchor_right = 1
			card_node.anchor_bottom = 1
			card_node.custom_minimum_size = Vector2(60,100)
			node_store.append(card_node)
			history_container.add_child(card_node)
			


func uno_button_visible():
	uno_button.visible = true

func uno_button_invisible():
	uno_button.visible = false

func _on_uno_button_pressed() -> void:
	uno_pressed = true
	uno_button.visible = false
	pass # Replace with function body.


func show_pass_button(show: bool):
	pass_button.visible = show


func next_turn():
	if uno_button.visible == true and uno_pressed == false:
		player_hand.append(table_cards[0])
		player_hand.append(table_cards[1])
		player_hand.append(table_cards[2])
		table_cards[0] = draw_card()
		table_cards[1] = draw_card()
		table_cards[2] = draw_card()
		update_screen()
		uno_button_invisible()
		print("Player have not said UNO! Plus 3 cards")
	if uno_button.visible == false and uno_pressed == true:
		uno_pressed = false
	if turn == "player":
		turn = "bot"
		turn_label.text = turn
		bot_move()
	else:
		update_screen()
		if player_hand.size() == 2:
			uno_button_visible()
		turn = "player"
		turn_label.text = turn
		print("Player's turn!")
		# игрок ждёт клика на кнопку/карты


func update_current_card():
	var card_rect = create_card_rect(current_card)
	card_rect.anchor_left = 0
	card_rect.anchor_top = 0
	card_rect.anchor_right = 1
	card_rect.anchor_bottom = 1
	card_rect.offset_left = 0
	card_rect.offset_top = 0
	card_rect.offset_right = 0
	card_rect.offset_bottom = 0
	current_card_node.add_child(card_rect)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$ColorPicker/RedButton.pressed.connect(func(): choose_color(1))
	$ColorPicker/BlueButton.pressed.connect(func(): choose_color(2))
	$ColorPicker/GreenButton.pressed.connect(func(): choose_color(3))
	$ColorPicker/YellowButton.pressed.connect(func(): choose_color(4))
	
	my_id = multiplayer.get_unique_id()
	is_server = multiplayer.is_server()
	if is_server:
		start_game()
	
	pass_button.pressed.connect(pass_turn)
	pass_button.visible = false
	# 1Создаём колоду и тасуем
	create_deck()
	deck.shuffle()
	# Раздаём карты
	deal_cards()
	# Создаём три открытые карты на столе
	spawn_table_cards()
	
	# Берём стартовую карту на стол
	
	for i in range(deck.size()-1,0,-1):
		if deck[i].weight <= 9:
			current_card = deck[i]
			deck.pop_at(i)
			break
	update_current_card()
	played_cards.append(current_card)
	print("Current card:", current_card.clr, current_card.weight)
	
	# Инициализация UI
	update_screen()
	show_pass_button(false)

	# Начинаем игру с хода игрока
	turn = "player"
	print("Player's turn!")
	
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
