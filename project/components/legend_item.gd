@tool
extends HBoxContainer
## A graph legend entry for one band (a key of Palette.BANDS).

const Palette := preload("res://scripts/palette.gd")

@export_enum("plugged", "asleep", "app") var band := "plugged":
	set(v):
		band = v
		_apply()


func _ready() -> void:
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	$Swatch.color = Color(Palette.BANDS[band], 0.8)
	$Label.text = Palette.BAND_LABELS[band]
