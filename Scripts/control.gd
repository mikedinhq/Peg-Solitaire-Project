extends Control
@onready var board = $Board
@onready var board_type_menu = $Board_Type_Selection
@onready var board_size_menu = $Board_Size_Selection
@onready var playback = $Playback
@onready var delay = $Replay_Manager/Delay
@onready var replay_manager = $Replay_Manager
@onready var play_button = $Playback
@onready var speed_slider = $Speed_Controls/Replay_Speed_Slider
@onready var speed_input = $Speed_Controls/Replay_Speed_Display
@onready var rand_spor_button = $Rand_Spor
@onready var randomized_slider = $Speed_Controls/Randomizer_Speed_Slider
@onready var rand_input = $Speed_Controls/Rand_Speed_Display
@onready var autoplay_button = $Autoplay
@onready var autoplay_speed_input = $Speed_Controls/Autoplay_Speed_Display
@onready var autoplay_speed_slider = $Speed_Controls/Autoplay_Speed_Slider
var board_type = "English"
var board_size: int = 5
var timer: float

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

# Our main function
func _ready() -> void:
	board.new_game(board_type, board_size)
	speed_input.text = str(speed_slider.value)
	rand_input.text = str(randomized_slider.value)
	autoplay_speed_input.text = str(autoplay_speed_slider.value)

# changes board size
func _on_board_type_selection_item_selected(index: int) -> void:
	board_type = board_type_menu.get_item_text(index)   # no var
	board.new_game(board_type, board_size)

# changes board type
func _on_board_size_selection_item_selected(index: int) -> void:
	board_size = int(board_size_menu.get_item_text(index))
	board.new_game(board_type, board_size)

# resets game
func _on_new_game_pressed() -> void:
	board.new_game(board_type, board_size)

# autoplay toggle
func _on_autoplay_toggled(toggled_on: bool) -> void:
	if toggled_on:
		board.start_autoplay()
	else:
		board.stop_autoplay()

# instant 1 time randomize
func _on_randomize_pressed() -> void:
	board.randomize_board(30)

# periodic randomizer
func _on_rand_spor_toggled(toggled_on: bool) -> void:
	if toggled_on:
		board.randomize_sporadically(true)
	else:
		board.randomize_sporadically(false)

# start over when game is complete
func _on_play_again_pressed() -> void:
	print("play again button pressed")
	board.play_again(board_type, board_size)

# playback
func _on_playback_toggled(toggled_on: bool) -> void:
	if toggled_on == false:
		return
		
	if replay_manager.event_history.is_empty():
		play_button.set_pressed_no_signal(false)
		return
	
	playback.text = "Playing back..." if toggled_on == true else "Playback"
	
	board.replay_events(replay_manager.get_playback_delay(), board_type, board_size, replay_manager.event_history.duplicate())

# saving the completed gameplay
func _on_save_replay_pressed() -> void:
	replay_manager.save_replay(board_type, board_size)

# loading completed gameplay
func _on_load_replay_pressed() -> void:
	board.game_over_panel.hide()
	replay_manager.load_replay()   # pops dialog; callback handles the rest

# alter replay speed of the playback
func _on_replay_speed_slider_value_changed(value: float) -> void:
	replay_manager.set_playback_delay(value)
	speed_input.text = str(value)     # update the LineEdit display

# alter period interval of randomization
func _on_randomizer_speed_slider_value_changed(value: float) -> void:
	board._set_random_interval(value)
	rand_input.text = str(value)
	
# alter speed of autoplay
func _on_autoplay_speed_slider_value_changed(value: float) -> void:
	autoplay_speed_input.text = str(value)
	board._set_autoplay_interval(value)
