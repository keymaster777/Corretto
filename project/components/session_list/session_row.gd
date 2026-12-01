extends PanelContainer
## One session in a session list: its name and details, and buttons for the
## list's mode. "manage" (the Home page): Show views it, Delete deletes it,
## with a second press within CONFIRM_MS (leaving the button disarms it).
## "compare" (the compare overlay): Compare overlays it on the viewed
## session's graphs, or stops on the session already compared; it's off on
## the viewed session.

signal view_pressed(start: int)
signal compare_pressed(start: int)
signal delete_pressed(start: int)

const CONFIRM_MS := 3000

var start := 0
var _confirm_until := 0


## entry: {start, name, details, recording, viewing, comparing} (see main.gd's
## _session_entries); mode: "manage" or "compare"
func setup(entry: Dictionary, mode: String) -> void:
	start = entry.start
	%Name.text = entry.name
	%Details.text = entry.details
	%Details.theme_type_variation = &"Recording" if entry.recording else &"Dim"
	%RecDot.visible = entry.recording
	var manage := mode == "manage"
	%ViewButton.visible = manage
	%DeleteButton.visible = manage
	%CompareButton.visible = not manage
	%CompareButton.text = "Comparing" if entry.comparing else "Compare"
	%CompareButton.theme_type_variation = &"StartButton" if entry.comparing else &""
	%CompareButton.disabled = entry.viewing


## Focuses the row's first button.
func focus_first() -> void:
	if %ViewButton.visible:
		%ViewButton.grab_focus()
	else:
		%CompareButton.grab_focus()


func has_focus_inside() -> bool:
	return %ViewButton.has_focus() or %CompareButton.has_focus() or %DeleteButton.has_focus()


func _ready() -> void:
	%DeleteButton.focus_exited.connect(_disarm)


func _on_view_button_pressed() -> void:
	view_pressed.emit(start)


func _on_compare_button_pressed() -> void:
	compare_pressed.emit(start)


func _on_delete_button_pressed() -> void:
	if Time.get_ticks_msec() < _confirm_until:
		_disarm()
		delete_pressed.emit(start)
		return
	_confirm_until = Time.get_ticks_msec() + CONFIRM_MS
	%DeleteButton.text = "Sure?"
	get_tree().create_timer(CONFIRM_MS / 1000.0).timeout.connect(func():
		if Time.get_ticks_msec() >= _confirm_until:
			_disarm())


func _disarm() -> void:
	_confirm_until = 0
	if is_instance_valid(%DeleteButton):
		%DeleteButton.text = "Delete"
