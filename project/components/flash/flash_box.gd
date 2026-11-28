extends VBoxContainer
## Stacks status messages, newest at the bottom; each fades on its own.

const FlashMessage := preload("res://components/flash/flash_message.tscn")
## Older messages make way past this many
@export var max_messages := 3


func add_message(text: String, secs := 3.0, warn := false) -> void:
	var msg := FlashMessage.instantiate()
	msg.setup(text, secs, warn)
	add_child(msg)
	while get_child_count() > max_messages:
		var old := get_child(0)
		remove_child(old)
		old.queue_free()
