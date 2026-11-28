@tool
extends PanelContainer
## A stat: a title, a big value and a line under it. Set `live_key` to make
## the value a live reading (a key of sys_reader.gd's read()), refreshed by
## its page.

const Fmt := preload("res://scripts/fmt.gd")

@export var title := "Title":
	set(v):
		title = v
		_apply()
@export var value := "--":
	set(v):
		value = v
		_apply()
@export var sub := "":
	set(v):
		sub = v
		_apply()
@export var accent := Color.WHITE:
	set(v):
		accent = v
		_apply()

@export_group("Live reading")
@export var live_key := ""
@export var live_decimals := 0
@export var live_suffix := ""

@onready var _title: Label = %Title
@onready var _value: Label = %Value
@onready var _sub: Label = %Sub


func _ready() -> void:
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	_title.text = title.to_upper()
	_value.text = value
	_value.add_theme_color_override("font_color", accent)
	_sub.text = sub


func show_live(live: Dictionary) -> void:
	if not live_key.is_empty():
		value = Fmt.num(live.get(live_key, NAN), live_decimals, live_suffix)
