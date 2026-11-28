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


func show_range(ctx: Dictionary) -> void:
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
