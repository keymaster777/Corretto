extends VBoxContainer
## Base of the pages in main.tscn's Pages tabs. Graph panels and live stat
## tiles fill themselves from what's set on them in the page's scene; a page
## script overrides _show() for the tiles it computes and _show_live() for
## any live text beyond a tile's value.
##
## ctx, built by main.gd for the session on screen:
##   data       DataStore, the session's samples   i0, i1  sample range [i0, i1)
##   t0, t1     the times the graphs span          interval the probe interval, s
##   stats      DataStore.analyze() over the range
##   spans      DataStore.spans() over the range
##   live       sys_reader.gd read()
##   recording  whether this session is still being recorded

const Data := preload("res://scripts/data_store.gd")
const Fmt := preload("res://scripts/fmt.gd")
const StatTile := preload("res://components/stat_tile.gd")
const GraphPanel := preload("res://components/graph_panel.gd")

## Whether Save Report includes the page
@export var in_report := true

## The battery at the start of the range and at its end (NAN: unknown), and
## whether the session is still being recorded, for battery_range()
var _bat_start := NAN
var _bat_end := NAN
var _recording := false


func show_range(ctx: Dictionary) -> void:
	var data: Data = ctx.data
	_bat_start = NAN
	_bat_end = NAN
	for k in range(ctx.i0, ctx.i1):
		if not is_nan(data.bat[k]):
			_bat_start = data.bat[k]
			break
	for k in range(ctx.i1 - 1, ctx.i0 - 1, -1):
		if not is_nan(data.bat[k]):
			_bat_end = data.bat[k]
			break
	_recording = ctx.recording
	for n in _all(self):
		if n is GraphPanel:
			n.show_range(ctx)
	_show(ctx)
	show_live(ctx.live)


func show_live(live: Dictionary) -> void:
	for n in _all(self):
		if n is StatTile:
			n.show_live(live)
	_show_live(live)


func _show(_ctx: Dictionary) -> void:
	pass


func _show_live(_live: Dictionary) -> void:
	pass


## Mean / min / max of a column over the range (DataStore.col_stats).
static func col(ctx: Dictionary, column: String, battery_only := false) -> Dictionary:
	var data: Data = ctx.data
	return data.col_stats(data.get(column), ctx.i0, ctx.i1, battery_only)


## The battery at the session's start and end, "65% -> 54%". While it's being
## recorded the end is the live reading.
func battery_range(live: Dictionary) -> String:
	var end := _bat_end
	if _recording and not is_nan(live.get("bat", NAN)):
		end = live.bat
	if is_nan(_bat_start) and is_nan(end):
		return "--"
	return "%s -> %s" % [Fmt.num(_bat_start, 0, "%"), Fmt.num(end, 0, "%")]


## Under battery_range(): the live battery status while recording, else what
## the two numbers are.
func battery_range_sub(live: Dictionary) -> String:
	return battery_status(live) if _recording else "at start -> at end"


## "Discharging, 3.91 V" from a live reading.
static func battery_status(live: Dictionary) -> String:
	var s: String = live.get("status", "")
	if s.is_empty():
		return "no battery found"
	var v: float = live.get("volts", NAN)
	return s if is_nan(v) else "%s, %s" % [s, Fmt.num(v, 2, " V")]


static func _all(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		out.append(n)
		stack.append_array(n.get_children())
	return out
