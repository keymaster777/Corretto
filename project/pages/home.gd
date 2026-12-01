extends "res://pages/page.gd"
## The first page: live readings over the saved sessions to Show or Delete
## (session_rows.gd, "manage"), where the one being recorded has a blinking
## light. main.gd fills it with set_sessions() and does what the list's
## signals ask. Not part of reports.

signal view_requested(start: int)
signal delete_requested(start: int)


func _ready() -> void:
	%Sessions.view_requested.connect(func(start): view_requested.emit(start))
	%Sessions.delete_requested.connect(func(start): delete_requested.emit(start))


func set_sessions(entries: Array) -> void:
	%Sessions.fill(entries)


## Focuses the session's row in the list, or the first; false when the list
## is empty.
func focus_session(start: int) -> bool:
	return %Sessions.focus_session(start) or %Sessions.focus_row(0)


func _show_live(live: Dictionary) -> void:
	var s: String = live.get("status", "")
	%Battery.sub = s if not s.is_empty() else "no battery found"
