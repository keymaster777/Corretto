extends PanelContainer
## The compare overlay, in the overlay window (components/overlay/): Save
## Report for what's on screen, and the saved sessions (session_rows.gd in
## "compare" mode) to compare the viewed one with. main.gd does the work
## (compare_requested, save_report_requested) and hands back new entries with
## refresh(). Back (handled by the overlay container) or Close dismisses it.

signal compare_requested(start: int)
signal save_report_requested
# OverlayContainer listens to show/hide the overlay window and darkout.
signal shown_changed(shown: bool)


func _ready() -> void:
	%Rows.compare_requested.connect(func(start): compare_requested.emit(start))


## Shows entries (see session_row.gd's setup) with the focus on the session
## starting at focus_start (the one compared), or on Save Report.
func open(entries: Array, focus_start := 0) -> void:
	show()
	shown_changed.emit(true)
	%Rows.fill(entries)
	if not %Rows.focus_session(focus_start):
		%SaveButton.grab_focus()


## Replaces the rows while open.
func refresh(entries: Array) -> void:
	if visible:
		%Rows.fill(entries)


func dismiss() -> void:
	hide()
	shown_changed.emit(false)


func _on_save_button_pressed() -> void:
	save_report_requested.emit()


func _on_close_button_pressed() -> void:
	dismiss()
