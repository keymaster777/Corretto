extends Control
## The chart area of a GraphPanel: gridlines with value and time labels, the
## band spans behind, and the series, drawn one point per pixel column (the
## mean of the samples in it) and broken where samples are further apart than
## gap_s. GraphPanel sets everything here.
##
## While comparing, the other sessions' series (cmps) are drawn behind in
## their Palette.COMPARE colors, each shifted so all start at the left, and
## the time axis counts from elapsed_from instead of showing the clock.

const PAD_L := 34.0
const PAD_R := 2.0
const PAD_T := 4.0
const PAD_B := 16.0
const C_LABEL := Color(0.55, 0.6, 0.66)
const C_GRID := Color(1, 1, 1, 0.07)
const TIME_STEPS := [300, 600, 1800, 3600, 7200, 10800, 21600, 43200, 86400, 172800, 604800, 1209600, 2592000]

var color := Color.WHITE
var decimals := 0
var times := PackedFloat64Array()
var values := PackedFloat64Array()
var i0 := 0
var i1 := 0 # exclusive
var t0 := 0.0
var t1 := 1.0
var y_lo := 0.0
var y_hi := 1.0
var gap_s := 900.0
## [[t_start, t_end, Color], ...]
var bands: Array = []
## The compared sessions: [{times, values, shift, color}, ...]; each one's
## times + shift land on ours
var cmps: Array = []
## Time axis labels: elapsed since this (NAN: clock time)
var elapsed_from := NAN


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var plot := Rect2(PAD_L, PAD_T, size.x - PAD_L - PAD_R, size.y - PAD_T - PAD_B)
	if plot.size.x < 40.0 or plot.size.y < 20.0:
		return
	var font := get_theme_default_font()
	var span := maxf(t1 - t0, 1.0)

	for b in bands:
		if b[1] < t0 or b[0] > t1:
			continue
		var xa := plot.position.x + clampf((b[0] - t0) / span, 0.0, 1.0) * plot.size.x
		var xb := plot.position.x + clampf((b[1] - t0) / span, 0.0, 1.0) * plot.size.x
		draw_rect(Rect2(xa, plot.position.y, maxf(xb - xa, 1.0), plot.size.y), b[2])

	for g in 5:
		var v := y_lo + (y_hi - y_lo) * g / 4.0
		var y := _y(v, plot)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), C_GRID)
		draw_string(font, Vector2(0, y + 4), ("%." + str(decimals) + "f") % v,
			HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 5, 11, C_LABEL)
	_draw_time_axis(font, plot, span)
	# The first compared drawn last of them, nearest the viewed line
	for k in range(cmps.size() - 1, -1, -1):
		var c: Dictionary = cmps[k]
		var c_values: PackedFloat64Array = c.values
		_draw_series(plot, span, c.times, c_values, 0, c_values.size(), c.shift, c.color, false)
	_draw_series(plot, span, times, values, i0, i1, 0.0, color, true)


func _y(v: float, plot: Rect2) -> float:
	return plot.end.y - clampf((v - y_lo) / (y_hi - y_lo), 0.0, 1.0) * plot.size.y


func _draw_series(plot: Rect2, span: float, ts: PackedFloat64Array, vs: PackedFloat64Array,
		k0: int, k1: int, shift: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	var bx := -1
	var acc := 0.0
	var n := 0
	var last_t := -INF
	for k in range(k0, k1):
		var v := vs[k]
		if is_nan(v):
			continue
		var t := ts[k] + shift
		var x := int(plot.position.x + (t - t0) / span * plot.size.x)
		var gap := t - last_t > gap_s
		if gap or x != bx:
			if n > 0:
				pts.append(Vector2(bx, _y(acc / n, plot)))
			if gap:
				_draw_line(pts, plot, col, filled)
				pts.clear()
			bx = x
			acc = 0.0
			n = 0
		acc += v
		n += 1
		last_t = t
	if n > 0:
		pts.append(Vector2(bx, _y(acc / n, plot)))
	_draw_line(pts, plot, col, filled)


func _draw_line(pts: PackedVector2Array, plot: Rect2, col: Color, filled: bool) -> void:
	if pts.is_empty():
		return
	var fill := Color(col, 0.16)
	var bottom := plot.end.y
	for j in range(1, pts.size() if filled else 0):
		var a := pts[j - 1]
		var b := pts[j]
		if bottom - a.y > 0.5 or bottom - b.y > 0.5:
			draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, bottom), Vector2(a.x, bottom)]), fill)
	if pts.size() == 1:
		draw_circle(pts[0], 2.0, col)
	else:
		draw_polyline(pts, col, 2.0 if filled else 1.5, true)


func _draw_time_axis(font: Font, plot: Rect2, span: float) -> void:
	var step := float(TIME_STEPS[-1])
	for s in TIME_STEPS:
		if span / s <= 6.0:
			step = s
			break
	var elapsed := not is_nan(elapsed_from)
	# Ticks on the clock's round times, or on round times since elapsed_from
	var bias: float = -elapsed_from if elapsed else Time.get_time_zone_from_system().get("bias", 0) * 60.0
	var t := ceilf((t0 + bias) / step) * step - bias
	while t <= t1:
		var x := plot.position.x + (t - t0) / span * plot.size.x
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), C_GRID)
		var label := ""
		if elapsed:
			label = _elapsed_label(t - elapsed_from)
		else:
			var d := Time.get_datetime_dict_from_unix_time(int(t + bias))
			label = "%02d:%02d" % [d.hour, d.minute]
			if step >= 86400.0 or (d.hour == 0 and d.minute == 0 and span > 86400.0):
				label = "%d/%d" % [d.month, d.day]
		draw_string(font, Vector2(x - 30, plot.end.y + 13), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, C_LABEL)
		t += step


## "0", "30m", "2h", "1h30", "3d"
static func _elapsed_label(s: float) -> String:
	var m := roundi(s / 60.0)
	if m == 0:
		return "0"
	if m < 60:
		return "%dm" % m
	if m % 1440 == 0:
		return "%dd" % (m / 1440)
	return "%dh" % (m / 60) if m % 60 == 0 else "%dh%02d" % [m / 60, m % 60]
