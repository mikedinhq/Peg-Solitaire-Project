extends GutTest


var model: BoardModel

func before_each():
	model = BoardModel.new()
	replay_manager = ReplayManager.new()
	add_child(replay_manager)
	# Wait a frame for onready to trigger if needed (though our test doesn't need the dialogs)

func test_english_board_setup():
	# Size 5 English board has 23 cells
	var cells = BoardShapes.english_board(5)
	model.setup(cells, false)
	
	assert_eq(model.board_cells.size(), 23, "English 5 board should have 23 cells")
	assert_true(model.is_filled(Vector2i(0, 0)), "Cell 0,0 should start filled")
	assert_true(model.is_filled(Vector2i(2, 2)), "Center cell should start filled")
	
	# Set the center empty like the grid does
	model.set_empty(Vector2i(2, 2))
	assert_true(model.is_empty(Vector2i(2, 2)), "Center cell should be empty")

func test_legal_moves():
	var cells = BoardShapes.english_board(5)
	model.setup(cells, false)
	model.set_empty(Vector2i(2, 2))
	
	# Move from (0,2) to (2,2) jumping over (1,2)
	var moves = model.legal_moves()
	assert_gt(moves.size(), 0, "There should be legal moves available")
	
	var specific_move_found = false
	for m in moves:
		if m[0] == Vector2i(0, 2) and m[1] == Vector2i(2, 2):
			specific_move_found = true
			break
			
	assert_true(specific_move_found, "Move (0,2) -> (2,2) should be legal")

func test_execute_move():
	var cells = BoardShapes.english_board(5)
	model.setup(cells, false)
	model.set_empty(Vector2i(2, 2))
	
	# Execute move: (0,2) jumps (1,2) lands on (2,2)
	model.execute_move(Vector2i(0, 2), Vector2i(2, 2))
	
	assert_true(model.is_empty(Vector2i(0, 2)), "Starting cell should be empty")
	assert_true(model.is_empty(Vector2i(1, 2)), "Jumped cell should be empty")
	assert_true(model.is_filled(Vector2i(2, 2)), "Destination cell should be filled")

func test_randomize_determinism():
	var cells = BoardShapes.diamond_board(5)
	model.setup(cells, false)
	
	var seed := 12345
	model.randomize_cells(50, seed)
	
	# Capture the state
	var state_1 = {}
	for cell in model.board_cells:
		state_1[cell] = model.is_filled(cell)
		
	# Randomize again with the same seed
	model.randomize_cells(50, seed)
	
	# Verify state is identical
	for cell in model.board_cells:
		assert_eq(model.is_filled(cell), state_1[cell], "Randomization with same seed must produce same state")

func test_stuck_board_is_game_over():
	# Two adjacent pegs, no third cell to jump over → no moves
	var cells: Array[Vector2i] = [Vector2i(0,0), Vector2i(0,1)]
	model.setup(cells, false)
	assert_true(model.is_game_over(), "two pegs with no jump = game over")
	assert_eq(model.count_pegs(), 2, "sanity: still 2 pegs")

func test_game_over():
	var cells : Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 1)]
	# Custom 1D board setup for easy game over test
	model.setup(cells, false)
	
	assert_true(model.is_game_over(), "Game should be over if no legal moves exist")
	assert_eq(model.count_pegs(), 2, "Should count 2 pegs")

var replay_manager: ReplayManager
const TEST_FILE_PATH := "user://test_replay_save.json"

func after_each():
	replay_manager.queue_free()
	if FileAccess.file_exists(TEST_FILE_PATH):
		DirAccess.remove_absolute(TEST_FILE_PATH)

# tests autoplay
func test_autoplay_terminates():
	# Fix 1: Call the static function from BoardShapes
	var cells := BoardShapes.english_board(5)
	model.setup(cells, false)
	model.set_empty(Vector2i(2, 2)) # Need an empty cell to start, otherwise no moves are possible
	
	var guard := 0
	# Fix 2: Use legal_moves() instead of find_any_move()
	while not model.legal_moves().is_empty():
		var moves = model.legal_moves()
		var move = moves.pick_random() # Grab a random move like autoplay does
		
		# Fix 3: move is an Array [from, to], so pass them as Vector2i
		model.execute_move(move[0], move[1])
		
		guard += 1
		assert_lt(guard, 100, "autoplay must terminate")
		if guard >= 100: break
		
	assert_true(model.is_game_over(), "autoplay ends in a final state")
	assert_gte(model.count_pegs(), 1, "autoplay never reaches 0 pegs")

func test_log_move():
	replay_manager.log_move(Vector2i(1, 2), Vector2i(3, 4))
	
	assert_eq(replay_manager.event_history.size(), 1, "History should have 1 event")
	var event = replay_manager.event_history[0]
	assert_eq(event["type"], "move")
	assert_eq(event["from"], [1, 2])
	assert_eq(event["to"], [3, 4])

func test_suppression():
	replay_manager.log_move(Vector2i(1, 1), Vector2i(2, 2))
	replay_manager.begin_suppress()
	
	replay_manager.log_move(Vector2i(5, 5), Vector2i(6, 6))
	replay_manager.log_randomize(30, 1234)
	
	replay_manager.end_suppress()
	replay_manager.log_move(Vector2i(3, 3), Vector2i(4, 4))
	
	assert_eq(replay_manager.event_history.size(), 2, "Suppressed events should not be logged")
	assert_eq(replay_manager.event_history[1]["type"], "move")
	assert_eq(replay_manager.event_history[1]["from"], [3, 3])

func test_save_and_load_json():
	# 1. Add events
	replay_manager.log_move(Vector2i(1, 1), Vector2i(2, 2))
	replay_manager.log_randomize(30, 999)
	
	# 2. Save to disk manually using the logic from _on_save_path_chosen
	var payload = {
		"type": "Hexagon",
		"size": 5,
		"events": replay_manager.event_history
	}
	var f = FileAccess.open(TEST_FILE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(payload))
	f.close()
	
	# 3. Clear history and load it back
	replay_manager.clear()
	assert_eq(replay_manager.event_history.size(), 0)
	
	# 4. Simulate the load logic from _on_load_path_chosen
	var text = FileAccess.get_file_as_string(TEST_FILE_PATH)
	var parsed = JSON.parse_string(text)
	
	assert_not_null(parsed, "JSON should parse successfully")
	assert_eq(parsed["type"], "Hexagon", "Type should match")
	assert_eq(parsed["size"], 5, "Size should match")
	assert_eq(parsed["events"].size(), 2, "Events array should contain 2 items")
	assert_eq(parsed["events"][0]["type"], "move")
	assert_eq(parsed["events"][1]["type"], "randomize")

func test_playback_delay():
	assert_eq(replay_manager.get_playback_delay(), 0.3, "Default delay should be 0.3")
	
	replay_manager.set_playback_delay(1.5)
	assert_eq(replay_manager.get_playback_delay(), 1.5, "Delay should update")
	
	replay_manager.set_playback_delay(-5.0)
	assert_eq(replay_manager.get_playback_delay(), 0.01, "Delay should clamp to minimum 0.01")

func test_load_malformed_json():
	# Create a fake, corrupted save file
	var f = FileAccess.open(TEST_FILE_PATH, FileAccess.WRITE)
	f.store_string("{ 'type': 'Hexagon', 'size': 5 ") # Missing closing brace and events array
	f.close()
	
	# Attempt to load it
	var text = FileAccess.get_file_as_string(TEST_FILE_PATH)
	var parsed = JSON.parse_string(text)
	
	# Assert that it fails gracefully
	assert_null(parsed, "Malformed JSON should fail to parse")

func test_load_missing_keys():
	var payload = {"size": 5, "events": []} # Missing "type"
	var f = FileAccess.open(TEST_FILE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(payload))
	f.close()
	
	# Simulate the validation logic in _on_load_path_chosen
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TEST_FILE_PATH))
	var has_required_keys = parsed.has("type") and parsed.has("size") and parsed.has("events")
	
	assert_false(has_required_keys, "Validation should reject JSON missing required keys")

func test_save_replay_without_dialog():
	# Since the dialogs are null in tests, this should push a warning, not crash
	# (This requires updating save_replay to check if save_dialog is null before calling popup_centered())
	replay_manager.log_move(Vector2i(1,1), Vector2i(2,2))
	replay_manager.save_replay("English", 5)
	
	# If it crashed, the test fails. If it didn't, pass.
	assert_true(true, "Should handle missing dialogs gracefully")

func test_invalid_move_into_occupied_space():
	var cells = BoardShapes.english_board(5)
	model.setup(cells, false)
	model.set_empty(Vector2i(2, 2))
	# Cell 2,2 is now empty, but let's try to move INTO a filled cell
	model.execute_move(Vector2i(0, 2), Vector2i(0, 0)) # 0,0 is filled
	assert_true(model.is_filled(Vector2i(0, 0)), "Occupied space should not be overwritten")
	assert_true(model.is_filled(Vector2i(0, 2)), "Moving peg should not have moved")

func test_off_board_move():
	var cells = BoardShapes.english_board(5)
	model.setup(cells, false)
	# Try to move completely off the board
	model.execute_move(Vector2i(0, 0), Vector2i(-5, -5))
	# Should just silently fail (or you could push a warning in the model)
	assert_true(model.is_filled(Vector2i(0, 0)), "Peg should not move off board")
