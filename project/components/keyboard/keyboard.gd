extends PanelContainer
## An on-screen keyboard for the pad, from Songo #5. It lives in the overlay
## window (components/overlay/), which has its own focus, so whatever was
## focused in the main UI keeps its focus and there's nothing to restore on
## dismiss. setup() opens it; Enter emits keyboard_result, back (handled by the
## overlay container) dismisses it without one.

const Palette := preload("res://scripts/palette.gd")

signal keyboard_result(string)
# OverlayContainer listens to show/hide the overlay window and darkout.
signal shown_changed(shown: bool)

@export var keyboard_title = "Enter your value"
enum Mode { LOWERCASE, UPCASE, SYMBOLS }
# Assigned to character keys in scene order: top row, middle row, bottom row.
const SYMBOLS = [
	"1", "2", "3", "4", "5", "6", "7", "8", "9", "0",
	"-", "!", "@", "#", "$", "%", "&", "(", ")",
	"'", "\"", ",", ".", "_", "/", ":",
]
var mode = Mode.LOWERCASE
var text = ""
var key_events_connected = false
## Set by setup(): whether Enter takes an empty (or all-space) value, and the
## longest value it takes (0: no limit)
var allow_blank := true
var max_length := 0


## Opens the keyboard holding initial_text. With initial_text the focus starts
## on Enter, so the value can be taken as it is with one press.
func setup(new_keyboard_title, initial_text := "", new_allow_blank := true, new_max_length := 0):
	keyboard_title = new_keyboard_title
	allow_blank = new_allow_blank
	max_length = new_max_length
	show()
	shown_changed.emit(true)
	text = initial_text
	mode = Mode.LOWERCASE
	update_mode()
	update_display_text()
	_show_title()
	if text.is_empty():
		%DeleteButton.grab_focus()
	else:
		%EnterButton.grab_focus()

	if key_events_connected: return

	for key in [%DeleteButton, %EnterButton, %ModeButton, %SpaceButton]:
		key.mouse_entered.connect(func(): key.grab_focus())

	for key in get_char_keys():
		key.set_meta("letter", key.text.strip_edges().to_lower())
		key.mouse_entered.connect(func(): key.grab_focus())
		key.pressed.connect(func():
			text = "%s%s" % [text, key.text]
			update_display_text()
		)
	key_events_connected = true


func get_char_keys() -> Array:
	return find_children("*", "Button", true, false).filter(
		func(node): return node.is_in_group("characterKey"))


func update_mode():
	var char_keys = get_char_keys()
	for i in char_keys.size():
		var char_key = char_keys[i]
		var letter: String = char_key.get_meta("letter", char_key.text.to_lower())
		match mode:
			Mode.LOWERCASE:
				char_key.text = letter
			Mode.UPCASE:
				char_key.text = letter.to_upper()
			Mode.SYMBOLS:
				char_key.text = SYMBOLS[i] if i < SYMBOLS.size() else letter


func dismiss():
	hide()
	shown_changed.emit(false)


func update_display_text():
	text = text.replace("\n", "").replace("\r", "")
	if max_length > 0:
		text = text.left(max_length)
	%KeyboardText.text = text
	%KeyboardText.caret_column = text.length()
	_show_title()
	# Upcase only applies to the next key, like a shift.
	if mode == Mode.UPCASE:
		mode = Mode.LOWERCASE
		update_mode()


## The title, or why Enter didn't take a blank value.
func _show_title(blank_refused := false):
	%KeyboardTitle.text = "%s can't be blank" % keyboard_title if blank_refused else keyboard_title
	if blank_refused:
		%KeyboardTitle.add_theme_color_override("font_color", Palette.BAD)
	else:
		%KeyboardTitle.remove_theme_color_override("font_color")


func _on_mode_button_pressed() -> void:
	mode = (mode + 1) % Mode.size()
	update_mode()


func _on_delete_button_pressed() -> void:
	text = text.left(text.length() - 1)
	update_display_text()


func _on_space_button_pressed() -> void:
	text = text + " "
	update_display_text()


func _on_enter_button_pressed() -> void:
	if not allow_blank and text.strip_edges().is_empty():
		_show_title(true)
		return
	keyboard_result.emit(text)
	dismiss()
