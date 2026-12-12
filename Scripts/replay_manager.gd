class_name ReplayManager
extends Node

signal replay_requested(delay: float, type: String, size: int, events: Array)

var save_dialog: FileDialog = null
var load_dialog: FileDialog = null

var event_history: Array = []
var _suppress_history : bool = false
const REPLAY_DIR := "user://Saved_Plays"
const REPLAY_DELAY := 0.3
var _playback_delay := REPLAY_DELAY

# system initialization
func _ready() -> void:
	# Safely look for the dialogs only if they exist in the scene tree
	if has_node("../SaveDialog"):
		save_dialog = get_node("../SaveDialog")
	if has_node("../LoadDialog"):
		load_dialog = get_node("../LoadDialog")
	
	if save_dialog:
		save_dialog.access = FileDialog.ACCESS_FILESYSTEM
		save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		save_dialog.current_dir = ProjectSettings.globalize_path(REPLAY_DIR)
		save_dialog.add_filter("*.json", "Replay files")
		save_dialog.file_selected.connect(_on_save_path_chosen)
	if load_dialog:
		load_dialog.access = FileDialog.ACCESS_FILESYSTEM
		load_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		load_dialog.current_dir = ProjectSettings.globalize_path(REPLAY_DIR)
		load_dialog.add_filter("*.json", "Replay files")
		load_dialog.file_selected.connect(_on_load_path_chosen)

# sets the replay directory for both saving and loading
func _ensure_replay_dir() -> void:
	if not DirAccess.dir_exists_absolute(REPLAY_DIR):
		DirAccess.make_dir_recursive_absolute(REPLAY_DIR)

# clear movement and event history
func clear() -> void:
	event_history.clear()

# records movements made into the .json save
func log_move(from: Vector2i, to: Vector2i) -> void:
	if _suppress_history: return
	event_history.append({"type": "move", "from": [from.x, from.y], "to": [to.x, to.y]})

# records randomization events into the .json save
func log_randomize(probability: int, rng_seed: int) -> void:
	if _suppress_history: return
	event_history.append({"type": "randomize", "probability": probability, "seed": rng_seed})

func begin_suppress() -> void: _suppress_history = true
func end_suppress() -> void: _suppress_history = false

# saves replay
func save_replay(type: String, size: int) -> void:
	if event_history.is_empty():
		push_warning("Nothing to save")
		return
		
	if save_dialog == null:
		push_warning("Save dialog is not configured (running in test mode?).")
		return
		
	_pending_save_type = type
	_pending_save_size = size
	save_dialog.popup_centered()

var _pending_save_type := ""
var _pending_save_size := 5

# execute saving file
func _on_save_path_chosen(path: String) -> void:
	var payload := {
		"type": _pending_save_type,
		"size": _pending_save_size,
		"events": event_history,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Could not open %s for writing (err %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	print("Saved replay (%d events) to %s" % [event_history.size(), path])

# popup file dialog for loading
func load_replay() -> void:
	load_dialog.popup_centered()

# loading .json save
func _on_load_path_chosen(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Could not read %s" % path); return
	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("Invalid replay JSON (expected object) in %s" % path); return
	if not parsed.has("type") or not parsed.has("size") or not parsed.has("events"):
		push_error("Replay missing keys (type/size/events) in %s" % path); return
	var type: String = str(parsed["type"])
	var size: int = int(parsed["size"])
	var events: Array = parsed["events"]
	replay_requested.emit(_playback_delay, type, size, events)

# playback speed getter
func get_playback_delay() -> float:
	return _playback_delay

func set_playback_delay(seconds: float) -> void:
	_playback_delay = max(seconds, 0.01)   # guard against 0 / negative
