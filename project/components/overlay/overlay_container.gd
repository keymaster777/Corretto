extends MarginContainer
## Overlays over the main UI, from Songo #5. They're drawn in their own window
## (OverlayWindow, window_overlay.gd), which has its own focus: whatever was
## focused in the main UI keeps its focus while an overlay is up and has it
## again once it closes. DarkOut dims the main UI behind them. One overlay
## shows at a time: the keyboard, the session list, or a status message
## (show_status) for work the app is busy with, which back doesn't dismiss.
##
## main.gd leaves the pad alone while is_open(), as the window takes the
## focused input but Input's polled actions still see every press.

@onready var keyboard := %Keyboard
@onready var session_list := %SessionList


func _ready() -> void:
	%Keyboard.shown_changed.connect(func(_shown): _refresh_overlay())
	%SessionList.shown_changed.connect(func(_shown): _refresh_overlay())


func is_open() -> bool:
	return %OverlayWindow.visible


## Shows "title" with a detail line under it, until hide_status().
func show_status(title: String, detail := "") -> void:
	%StatusTitle.text = title
	%StatusDetail.text = detail
	%StatusDetail.visible = not detail.is_empty()
	if not %Status.visible:
		%Status.show()
		_refresh_overlay()
		# Take the focus off the main UI so nothing there can be pressed
		%OverlayWindow.grab_focus()


func hide_status() -> void:
	%Status.hide()
	_refresh_overlay()


func _process(_delta: float) -> void:
	# Back dismisses whichever overlay is up, the keyboard without a result
	if Input.is_action_just_pressed("ui_cancel"):
		if %Keyboard.visible:
			%Keyboard.dismiss()
		elif %SessionList.visible:
			%SessionList.dismiss()


# The window and darkout stay up while any overlay content is showing.
func _refresh_overlay() -> void:
	var any_open: bool = %Keyboard.visible or %SessionList.visible or %Status.visible
	%OverlayWindow.visible = any_open
	%DarkOut.visible = any_open
