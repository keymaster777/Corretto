@tool
extends PanelContainer
## A stat: a title, a big value and a line under it. Set `live_key` to make
## the value a live reading (a key of sys_reader.gd's read()), refreshed by
## its page. The value and the line under it scroll when they don't fit
## (carousel_label.gd).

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
@onready var _value: CarouselLabel = %Value
@onready var _sub: CarouselLabel = %Sub


func _ready() -> void:
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	_title.text = title.to_upper()
	_value.add_theme_color_override("font_color", accent)
	# CarouselLabel isn't a tool script, so the editor just gets the text
	if Engine.is_editor_hint():
		_value.text = value
		_sub.text = sub
		return
	_value.font_color = accent
	_sub.font_color = _sub.get_theme_color("font_color")
	if _value.text != value:
		_value.set_carousel_text(value)
	if _sub.text != sub:
		_sub.set_carousel_text(sub)


func show_live(live: Dictionary) -> void:
	if not live_key.is_empty():
		value = Fmt.num(live.get(live_key, NAN), live_decimals, live_suffix)
