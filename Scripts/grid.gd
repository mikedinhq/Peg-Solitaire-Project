extends Control

@export var button_size := Vector2(32, 32)
@export var spacing := Vector2(8, 8)

@onready var game_over_panel: Control = $"../GameOverPanel"
@onready var autoplay_button: Button = $"../Autoplay"
@onready var play_again_button = $"../GameOverPanel/Play_again"
@onready var peg_label = $"../GameOverPanel/Pegs"
@onready var playback_button = $"../Playback"
@onready var base_control = $".."
@onready var delay = $"../Replay_Manager/Delay"
@onready var rand_spor_button = $"../Rand_Spor"
@onready var replay_manager: ReplayManager = $"../Replay_Manager"

var buttons: Dictionary = {}
var default_size = 5
var model := BoardModel.new()
var valid_targets: Array[Vector2i] = []
var highlighted: Array[Vector2i] = []
# (-100,-100) = nothing on the board selected will need to be bigger if board size has it
var selected := Vector2i(-100, -100)   
var _sporadic_active := false
var _random_interval := 1.0
var _autoplay_active := false
var _autoplay_interval : float = 1.0

func _ready() -> void:
	replay_manager.replay_requested.connect(_on_replay_requested)

func _on_replay_requested(delay: float, type: String, size: int, events: Array) -> void:
	replay_events(delay, type, size, events)

# configure setup
func make_board(cells: Array[Vector2i], size: int, layout: String = 'rect') -> void:
	delete_board()
	model.setup(cells, layout == "hex")
	
	# calculate button position
	var centers: Array[Vector2] = []
	for cell in cells:
		var pos = BoardShapes.hex_to_pixel(cell.x, cell.y, button_size) if layout == "hex" \
				  else BoardShapes.rect_to_pixel(cell.x, cell.y, button_size, spacing)
		centers.append(pos)
	
	# calculate position of the vectors
	var min_pos := Vector2(INF, INF)
	var max_pos := Vector2(-INF, -INF)
	for p in centers:
		min_pos.x = min(min_pos.x, p.x)
		min_pos.y = min(min_pos.y, p.y)
		max_pos.x = max(max_pos.x, p.x)
		max_pos.y = max(max_pos.y, p.y)
		
	# offsets buttons
	var board_px_size := (max_pos - min_pos) + button_size
	var offset := (self.size - board_px_size) / 2.0
		
	# sets up each button
	for i in cells.size():
		var cell := cells[i]
		var btn := Button.new()
		btn.position = (centers[i] - min_pos) + offset - button_size / 2.0
		btn.name = "Cell_%d_%d" % [cell.x + 100, cell.y + 100]
		btn.toggle_mode = true
		btn.custom_minimum_size = button_size
		add_child(btn)
		buttons[cell] = btn
		btn.toggled.connect(_on_cell_clicked.bind(cell.x, cell.y))
		update_cell_visual(cell)
		
	# finishing touch with empty center
	if model.is_hex:
		model.set_empty(Vector2i(0, 0))
		set_cell_color(Vector2i(0, 0), Color.WHITE)
		print_cell(Vector2i(0, 0))
	else:
		set_cell_color(Vector2i(size / 2, size / 2), Color.WHITE)
		model.set_empty(Vector2i(size / 2, size / 2))
		print_cell(Vector2i(size / 2, size / 2))

# find center position to set up board
func _board_center(cells: Array[Vector2i]) -> Vector2i:
	if cells.is_empty():
		return Vector2i.ZERO
	var min_x := cells[0].x
	var max_x := cells[0].x
	var min_y := cells[0].y
	var max_y := cells[0].y
	
	for c in cells:
		min_x = min(min_x, c.x)
		max_x = max(max_x, c.x)
		min_y = min(min_y, c.y)
		max_y = max(max_y, c.y)
	var mid := Vector2i((min_x + max_x) / 2, (min_y + max_y) / 2)
	if cells.has(mid):
		return mid
		
	var adjacent = [-1, 0, 1]
	for dx in adjacent:
		for dy in adjacent:
			var cand := mid + Vector2i(dx, dy)
			if cells.has(cand):
				return cand
				
	return cells[0]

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

# prints cell status in console
func print_cell(cell: Vector2i) -> void:
	if not model.is_valid(cell):
		print("Cell ", cell, " : INVALID (not on board)")
		return
	if model.is_empty(cell):
		print("Cell ", cell, " : EMPTY")
	else:
		print("Cell ", cell, " : FILLED")

# refreshes appropriate color to the cells 
func clear_highlights() -> void:
	for cell in highlighted:
		update_cell_visual(cell)
	highlighted.clear()

# refreshes highlights of valid targets whenever clicking on a different peg
func refresh_highlights() -> void:
	for to in valid_targets:
		set_cell_color(to, Color.GREEN)
		highlighted.append(to)

# shows highlights when clicking a valid peg
func show_moves(from: Vector2i) -> void:
	clear_highlights()
	valid_targets.clear()
	for move in model.legal_moves():
		if move[0] == from:
			valid_targets.append(move[1])
	refresh_highlights()

# checks for valid targets
func is_valid_target(cell: Vector2i) -> bool:
	return cell in valid_targets

# helper to clear previous valid targets
func clear_selection() -> void:
	clear_highlights()
	valid_targets.clear()
	selected = Vector2i(-100, -100)

# called when clicking on a cell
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

# executing a valid move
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

# called when the new game button is pressed
func new_game(type: String, size: int) -> void:
	replay_manager.event_history.clear()
	_choose_board(type, size)

# called when the play again button is pressed
func play_again(type: String, size: int):
	play_again_button.set_pressed_no_signal(false)
	rand_spor_button.set_pressed_no_signal(false)
	game_over_panel.hide()
	new_game(type, size)

func start_autoplay() -> void:
	if _autoplay_active:
		return                  # already running — don't start a second loop
	_autoplay_active = true
	_autoplay_loop()            # fire-and-forget coroutine

func stop_autoplay() -> void:
	_autoplay_active = false

func _autoplay_loop() -> void:
	while _autoplay_active:
		var moves := model.legal_moves()
		if moves.is_empty():
			_handle_game_over()
			return
		var move = moves.pick_random()
		_apply_move(move)
		
		# 3. Reset the toggles that _apply_move doesn't already reset.
		_reset_toggle(move[0])
		_reset_toggle(move[1])
		var d := _get_autoplay_interval()
		await get_tree().create_timer(d).timeout

# returns button object
func get_button(cell: Vector2i) -> Button:
	return buttons.get(cell)

# handler for game over
func _handle_game_over() -> void:
	if model.is_game_over():
		stop_autoplay()
		game_over_panel.show()
		_sporadic_active = false
		_autoplay_active = false
		autoplay_button.set_pressed_no_signal(false)
		rand_spor_button.set_pressed_no_signal(false)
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

# starts/stops the randomizer loop
func randomize_sporadically(toggled: bool) -> void:
	if toggled and not _sporadic_active:
		_sporadic_active = true
		_sporadic_loop()
	elif not toggled:
		_sporadic_active = false

# main randomizer loop
func _sporadic_loop() -> void:
	while _sporadic_active:
		randomize_board(30)
		_handle_game_over()
		var d := _get_random_interval()
		await get_tree().create_timer(d).timeout

# replays recorded events including the randomized events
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
		var d := replay_manager.get_playback_delay()
		await get_tree().create_timer(d).timeout
	replay_manager.end_suppress()

# getters and setters for the 
func _get_autoplay_interval() -> float:
	return _autoplay_interval

func _get_random_interval() -> float:
	return _random_interval
	
func _set_autoplay_interval(seconds: float) -> void:
	_autoplay_interval = seconds
	
func _set_random_interval(seconds: float) -> void:
	_random_interval = seconds
