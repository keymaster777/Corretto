extends Control
## A red light that blinks, beside a session that's being recorded.

const COLOR := Color("f87171")
const PERIOD := 1.2

var _tween: Tween


func _ready() -> void:
	visibility_changed.connect(_blink)
	_blink()


func _draw() -> void:
	draw_circle(size / 2.0, minf(size.x, size.y) / 2.0, COLOR, true, -1.0, true)


## Fades out and back in for as long as it shows; idle while hidden.
func _blink() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	modulate.a = 1.0
	if is_visible_in_tree():
		_tween = create_tween().set_loops()
		_tween.tween_property(self, "modulate:a", 0.15, PERIOD / 2.0).set_trans(Tween.TRANS_SINE)
		_tween.tween_property(self, "modulate:a", 1.0, PERIOD / 2.0).set_trans(Tween.TRANS_SINE)
