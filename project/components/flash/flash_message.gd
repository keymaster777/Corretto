extends PanelContainer
## One status message in the FlashBox: shown for `secs`, then fades out and
## frees itself (after Songo-5's flash messages).

const FADE_S := 0.5


func setup(text: String, secs: float, warn := false) -> void:
	%Label.text = text
	if warn:
		theme_type_variation = &"FlashWarn"
	$Timer.wait_time = secs


func _on_timer_timeout() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, FADE_S)
	tween.tween_callback(queue_free)
