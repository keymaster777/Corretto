@tool
extends Button
## A sidebar option: its title over the current choice, between < > arrows.
## While it has focus, Left/Right step through the choices; the arrows do the
## same for a pointer. With press_cycles, there are no arrows: each press steps
## to the next choice, back to the first after the last, and Left/Right are
## left to move the focus. The choices are set on the instance (or by
## set_options for lists that change).

signal changed(index: int)

@export var title := "Option":
	set(v):
		title = v
		_apply()
## What each choice shows
@export var options: PackedStringArray = ["Off", "On"]:
	set(v):
		options = v
		_apply()
## What each choice stands for (see value()); optional
@export var values: PackedInt32Array = []
@export var index := 0:
	set(v):
		index = v
		_apply()
## Presses step through the choices, wrapping, in place of Left/Right
@export var press_cycles := false:
	set(v):
		press_cycles = v
		_apply()
## Shown when there are no choices
@export var empty_text := "--"


func _ready() -> void:
	_apply()


## The current choice's entry in `values`, or `fallback`.
func value(fallback := 0) -> int:
	return values[index] if index >= 0 and index < values.size() else fallback


## Picks the choice standing for v; false (and no change) if there's none.
func select_value(v: int) -> bool:
	var i := values.find(v)
	if i >= 0:
		index = i
	return i >= 0


func set_options(list: PackedStringArray, at: int) -> void:
	options = list
	index = clampi(at, 0, maxi(list.size() - 1, 0))


func step(by: int) -> void:
	if options.is_empty():
		return
	var i := clampi(index + by, 0, options.size() - 1)
	if i != index:
		index = i
		changed.emit(index)


func _pressed() -> void:
	if press_cycles and not options.is_empty():
		index = (index + 1) % options.size()
		changed.emit(index)


func _gui_input(event: InputEvent) -> void:
	if press_cycles:
		return
	# Taken here so Left/Right don't move the focus away
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		accept_event()


func _apply() -> void:
	if not is_node_ready():
		return
	%Title.text = title
	%Value.text = options[clampi(index, 0, options.size() - 1)] if not options.is_empty() else empty_text
	%Prev.visible = not press_cycles
	%Next.visible = not press_cycles
	%Prev.disabled = index <= 0 or options.is_empty()
	%Next.disabled = index >= options.size() - 1


func _on_prev_pressed() -> void:
	step(-1)
	grab_focus()


func _on_next_pressed() -> void:
	step(1)
	grab_focus()
