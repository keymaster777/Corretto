extends VBoxContainer
## The saved sessions, newest first, as rows (session_row.tscn) in a scrolling
## list, with the buttons for `mode` (see session_row.gd). Used on the Home
## page ("manage") and in the compare overlay ("compare", session_list.gd);
## main.gd does the work the signals ask for and hands back new entries.

signal view_requested(start: int)
signal compare_requested(start: int)
signal delete_requested(start: int)

const Row := preload("res://components/session_list/session_row.tscn")

@export_enum("manage", "compare") var mode := "manage"


## Replaces the rows (see session_row.gd's setup for entries). Keeps the focus
## on the same row position when it was on a row.
func fill(entries: Array) -> void:
	var at := focused_row()
	# Out of the tree now, so the focus can't land on an old row, but freed
	# later: a row's own Delete press is what brings us here
	for row in %Rows.get_children():
		%Rows.remove_child(row)
		row.queue_free()
	for entry in entries:
		var row := Row.instantiate()
		%Rows.add_child(row)
		row.setup(entry, mode)
		row.view_pressed.connect(func(start): view_requested.emit(start))
		row.compare_pressed.connect(func(start): compare_requested.emit(start))
		row.delete_pressed.connect(func(start): delete_requested.emit(start))
	%Empty.visible = entries.is_empty()
	if at >= 0:
		focus_row(at)


## The row holding the focus, or -1.
func focused_row() -> int:
	var rows := %Rows.get_children()
	for i in rows.size():
		if rows[i].has_focus_inside():
			return i
	return -1


## Focuses row i (clamped); false when there are no rows.
func focus_row(i: int) -> bool:
	var rows := %Rows.get_children()
	if rows.is_empty():
		return false
	rows[clampi(i, 0, rows.size() - 1)].focus_first()
	return true


## Focuses the row of the session starting at start; false when there's none.
func focus_session(start: int) -> bool:
	var rows := %Rows.get_children()
	for i in rows.size():
		if rows[i].start == start:
			return focus_row(i)
	return false
