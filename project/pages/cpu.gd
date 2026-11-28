extends "res://pages/page.gd"


func _show(ctx: Dictionary) -> void:
	var c := col(ctx, "cpu")
	%Average.value = Fmt.num(c.avg, 1, " %")
	%Average.sub = "peak " + Fmt.num(c.max, 0, " %")
	var m := col(ctx, "mhz")
	%AvgClock.value = Fmt.num(m.avg, 0, " MHz")
	%AvgClock.sub = "peak " + Fmt.num(m.max, 0, " MHz")
