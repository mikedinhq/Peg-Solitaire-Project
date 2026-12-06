extends Control

@onready var game_over_panel: Control = $"../GameOverPanel"
@onready var autoplay_button: Button = $"../Autoplay"
@onready var play_again_button = $"../GameOverPanel/Play_again"
@onready var peg_label = $"../GameOverPanel/Pegs"
@onready var playback_button = $"../Playback"
@onready var save_dialog = $"../SaveDialog"
@onready var load_dialog = $"../LoadDialog"
@onready var base_control = $".."
@onready var delay = $"../Replay_Manager/Delay"
@onready var rand_spor_button = $"../Rand_Spor"
@onready var replay_manager: ReplayManager = $"../Replay_Manager"
@export var button_size := Vector2(32, 32)
@export var spacing := Vector2(8, 8)

var buttons: Dictionary = {}
var default_size = 5
var model := BoardModel.new()
var valid_targets: Array[Vector2i] = []
var highlighted: Array[Vector2i] = []
# (-100,-100) = nothing on the board selected will need to be bigger if board size has it
var selected := Vector2i(-100, -100)   
var _sporadic_active := false
var _sporadic_timer: Timer
var autoplay_timer: Timer

func _ready() -> void:
	autoplay_timer = Timer.new()
	autoplay_timer.wait_time = 0.5
	autoplay_timer.timeout.connect(_on_autoplay_tick)
	add_child(autoplay_timer)

	replay_manager.replay_requested.connect(_on_replay_requested)

func _on_replay_requested(delay: float, type: String, size: int, events: Array) -> void:
	replay_events(delay, type, size, events)

# configure setup
func make_board(cells: Array[Vector2i], size: int, layout: String = 'rect') -> void:
	delete_board()
	model.setup(cells, layout == "hex")
	
	for cell in cells:
		# 0. Initialize new button
		var btn = Button.new()
		
		# 1. Calculate Position
		var pos = BoardShapes.hex_to_pixel(cell.x, cell.y, button_size) if layout == "hex" else BoardShapes.rect_to_pixel(cell.x, cell.y, button_size, spacing)
		btn.position = pos - button_size / 2.0
		
		# 2. Setup Visuals
		btn.name = "Cell_%d_%d" % [cell.x + 100, cell.y + 100] # +100 offset for negative hex coords
		btn.toggle_mode = true
		btn.custom_minimum_size = button_size
		add_child(btn)
		buttons[cell] = btn
		btn.toggled.connect(_on_cell_clicked.bind(cell.x, cell.y))
		
		# 3. Apply Initial Color
		update_cell_visual(cell)
		
	# sets the center cell/button as empty
	# hexagonal positioning 
	if model.is_hex:
		model.set_empty(Vector2i(0,0))
		set_cell_color(Vector2i(0,0), Color.WHITE)
		print_cell(Vector2i(0,0))
	else:
	# rectangular positioning
		set_cell_color(Vector2i(size/2, size/2), Color.WHITE)
		model.set_empty(Vector2i(size/2, size/2))
		print_cell(Vector2i(size/2, size/2))

# interfaces with the drop down menu on control.gd/the GUI script
func _choose_board(type, size) -> void:
	if type == null or size == null:
		make_board(BoardShapes.english_board(default_size), default_size)
	else:
		match type:
			'English': make_board(BoardShapes.english_board(size), size)
			'Hexagon': make_board(BoardShapes.hexagon_board(size), size, 'hex')
			'Diamond': make_board(BoardShapes.diamond_board(size), size)
			_: print("Unknown board type or WIP board type")

# erase board
func delete_board() -> void:
	for btn in buttons.values():
		btn.free()
	buttons.clear()

# updates color of board whenever called mostly on executing moves
func update_cell_visual(cell: Vector2i) -> void:
	if not model.is_valid(cell): return
	var color = Color.BLACK if model.is_filled(cell) else Color.WHITE
	set_cell_color(cell, color)

# cell color setter
func set_cell_color(cell: Vector2i, color: Color) -> void:
	var btn = get_button(cell)
	if btn == null:
		return   # invalid cell or missing button
		
	var style = btn.get_theme_stylebox("normal") as StyleBoxFlat
	if style:
		var new_style = style.duplicate()
		new_style.bg_color = color
		btn.add_theme_stylebox_override("normal", new_style)
		
	var pressed_style = btn.get_theme_stylebox("pressed") as StyleBoxFlat
	if pressed_style:
		var new_pressed = pressed_style.duplicate()
		new_pressed.bg_color = color
		btn.add_theme_stylebox_override("pressed", new_pressed)

# cell color getter
func get_cell_color(cell: Vector2i) -> Color:
	var btn = get_button(cell)
	if btn == null:
		return Color.TRANSPARENT
	var style = btn.get_theme_stylebox("normal") as StyleBoxFlat
	return style.bg_color if style else Color.TRANSPARENT

func print_cell(cell: Vector2i) -> void:
	if not model.is_valid(cell):
		print("Cell ", cell, " : INVALID (not on board)")
		return
	if model.is_empty(cell):
		print("Cell ", cell, " : EMPTY")
	else:
		print("Cell ", cell, " : FILLED")

func clear_highlights() -> void:
	for cell in highlighted:
		update_cell_visual(cell)
	highlighted.clear()

func refresh_highlights() -> void:
	for to in valid_targets:
		set_cell_color(to, Color.GREEN)
		highlighted.append(to)

func show_moves(from: Vector2i) -> void:
	clear_highlights()
	valid_targets.clear()
	for move in model.legal_moves():
		if move[0] == from:
			valid_targets.append(move[1])
	refresh_highlights()

func is_valid_target(cell: Vector2i) -> bool:
	return cell in valid_targets

func clear_selection() -> void:
	clear_highlights()
	valid_targets.clear()
	selected = Vector2i(-100, -100)

func _on_cell_clicked(toggled_on: bool, row: int, col: int) -> void:
	var cell := Vector2i(row, col)

	# 1. Execute the move if clicking a valid target
	if selected != Vector2i(-100, -100) and cell in valid_targets:
				
		_apply_move([selected, cell])
		clear_selection()
		_reset_toggle(cell)
		_handle_game_over()
		return

	# 2. Select a peg
	if model.is_filled(cell):
		selected = cell
		show_moves(cell)
	else:
		clear_selection()
		_reset_toggle(cell)

func _apply_move(move: Array) -> void:
	var from_cell: Vector2i = move[0]
	var to_cell: Vector2i = move[1]
	var mid_cell: Vector2i = model.mid_cell(from_cell, to_cell)
	model.execute_move(from_cell, to_cell)
	update_cell_visual(from_cell)
	update_cell_visual(mid_cell)
	update_cell_visual(to_cell)
	if not replay_manager._suppress_history:
		replay_manager.event_history.append({
			"type": "move",
			"from": [from_cell.x, from_cell.y],
			"to": [to_cell.x, to_cell.y],
		})

func new_game(type: String, size: int) -> void:
	replay_manager.event_history.clear()
	delete_board()
	_choose_board(type, size)

func play_again(type: String, size: int):
	play_again_button.set_pressed_no_signal(false)
	rand_spor_button.set_pressed_no_signal(false)
	game_over_panel.hide()
	new_game(type, size)

func start_autoplay() -> void:
	autoplay_timer.start()

func stop_autoplay() -> void:
	autoplay_timer.stop()

func _on_autoplay_tick() -> void:
	var moves := model.legal_moves()
	if moves.is_empty():
		_handle_game_over()
		return
	var move = moves.pick_random()
	_apply_move(move)
	
	# 3. Reset the toggles that _apply_move doesn't already reset.
	_reset_toggle(move[0])
	_reset_toggle(move[1])

func get_button(cell: Vector2i) -> Button:
	return buttons.get(cell)

func _handle_game_over() -> void:
	if model.is_game_over():
		autoplay_timer.stop()
		game_over_panel.show()
		autoplay_button.button_pressed = false
		rand_spor_button.button_pressed = false
		peg_label.text = "%d pegs left" % [model.count_pegs()]

func _reset_toggle(cell: Vector2i) -> void:
	var btn = get_button(cell)
	if btn: btn.set_pressed_no_signal(false)


# in randomize_board:
func randomize_board(probability: int) -> void:
	clear_selection()
	var rng_seed := randi()               # pick a seed now
	if not replay_manager._suppress_history:
		replay_manager.event_history.append({
			"type": "randomize",
			"probability": probability,
			"seed": rng_seed
		})
	model.randomize_cells(probability, rng_seed)
	for cell in model.get_board_cells():
		update_cell_visual(cell)

func randomize_sporadically(toggled: bool) -> void:
	randomize_board(30)
	_sporadic_active = toggled
	if toggled:
		if _sporadic_timer == null:
			_sporadic_timer = Timer.new()
			_sporadic_timer.wait_time = base_control.timer
			_sporadic_timer.timeout.connect(_on_sporadic_tick)
			add_child(_sporadic_timer)
		_sporadic_timer.start()
	else:
		if _sporadic_timer: _sporadic_timer.stop()

func _on_sporadic_tick() -> void:
	if not _sporadic_active: return
	if model.is_game_over():
		_sporadic_active = false
		rand_spor_button.set_pressed_no_signal(false)
		_handle_game_over()
		return
	randomize_board(30)
	
func replay_events(delay: float, type: String, size: int, events: Array) -> void:
	game_over_panel.hide()
	playback_button.text = "Playing back..."
	if events.is_empty():
		return
	replay_manager.begin_suppress()
	delete_board()
	_choose_board(type, size)
	for ev in events:
		match ev.get("type", ""):
			"move":
				var from := Vector2i(int(ev["from"][0]), int(ev["from"][1]))
				var to := Vector2i(int(ev["to"][0]), int(ev["to"][1]))
				_apply_move([from, to])
				_reset_toggle(from)
				_reset_toggle(to)
			"randomize":
				var prob := int(ev.get("probability", 30))
				var s := int(ev.get("seed", 0))
				model.randomize_cells(prob, s)
				for cell in model.get_board_cells():
					update_cell_visual(cell)
			_:
				push_warning("Unknown replay event: %s" % str(ev))
		_handle_game_over()
		playback_button.text = "Playback"
		await get_tree().create_timer(delay).timeout
	replay_manager.end_suppress()
