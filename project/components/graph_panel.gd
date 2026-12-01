@tool
extends PanelContainer
## A titled graph of one DataStore column over the range its page shows.
## What to plot and how is set on the instance; show_range() fills it in.

const Data := preload("res://scripts/data_store.gd")
const Palette := preload("res://scripts/palette.gd")
const LegendItem := preload("res://components/legend_item.gd")

@export var title := "Graph":
	set(v):
		title = v
		if is_node_ready():
			%Title.text = v
@export var color := Color.WHITE
## The DataStore column to plot: bat, volts, watts, cpu, mhz, temp, mem_pct, mem_mb, gpu_busy, gpu_temp
@export var series := "bat"
@export var decimals := 0

@export_group("Value axis")
## Each end is fixed at the value given, or follows the data (with a little room)
@export var fixed_min := true
@export var y_min := 0.0
@export var fixed_max := false
@export var y_max := 100.0

@export_group("Drawing")
## Which spans to shade behind the series, and show in the legend
@export var bands: Array[String] = ["plugged", "asleep", "app"]
## Draw straight across sleep and logging gaps instead of breaking the line,
## for values that keep changing while nothing is logged (the battery)
@export var connect_gaps := false

@onready var _plot := %Plot
@onready var _empty: Label = %Empty
@onready var _note: Label = %Note
@onready var _legend: HBoxContainer = %Legend


func _ready() -> void:
	%Title.text = title


## A note after the title, such as an average.
func set_note(text: String) -> void:
	_note.text = text


## Plots `series` over the page's range, and the compared sessions' behind it
## when there are any. ctx is what main.gd hands its pages.
func show_range(ctx: Dictionary) -> void:
	var data: Data = ctx.data
	var values: PackedFloat64Array = data.get(series)
	var i0: int = ctx.i0
	var i1: int = ctx.i1
	var cmp: Array = ctx.get("compare", [])
	var cmps: Array = []
	for c in cmp:
		var c_data: Data = c.data
		cmps.append({"times": c_data.ts, "values": c_data.get(series), "shift": float(c.shift), "color": c.color})

	var lo := INF
	var hi := -INF
	for k in range(i0, i1):
		var v := values[k]
		if not is_nan(v):
			lo = minf(lo, v)
			hi = maxf(hi, v)
	for c in cmps:
		for v in c.values:
			if not is_nan(v):
				lo = minf(lo, v)
				hi = maxf(hi, v)
	var has_data := lo != INF
	if not has_data:
		lo = 0.0
		hi = 1.0
	var pad := maxf((hi - lo) * 0.1, 0.5 * pow(10.0, -decimals))
	_plot.y_lo = y_min if fixed_min else (maxf(lo - pad, 0.0) if lo >= 0.0 else lo - pad)
	_plot.y_hi = y_max if fixed_max else hi + pad
	if _plot.y_hi - _plot.y_lo < 1e-6:
		_plot.y_hi = _plot.y_lo + 1.0

	_plot.color = color
	_plot.decimals = decimals
	_plot.times = data.ts
	_plot.values = values
	_plot.i0 = i0
	_plot.i1 = i1
	_plot.t0 = ctx.t0
	_plot.t1 = ctx.t1
	_plot.gap_s = INF if connect_gaps else maxf(ctx.interval * 4.0, Data.MAX_STEP_S)
	_plot.cmps = cmps
	_plot.elapsed_from = float(ctx.get("elapsed_from", NAN))
	_plot.bands = []
	var shown := {}
	# The bands are the viewed session's alone, so they're left off while
	# comparing: they'd say nothing about the other line
	for key in bands if cmp.is_empty() else []:
		for s in ctx.spans.get(key, []):
			_plot.bands.append([s[0], s[1], Palette.BANDS[key]])
			shown[key] = true
	for item in _legend.get_children():
		if item is LegendItem:
			item.visible = shown.has(item.band)
	_empty.visible = not has_data
	_plot.queue_redraw()
