extends "res://pages/page.gd"


func _show(ctx: Dictionary) -> void:
	var m := col(ctx, "mem_pct")
	%AvgMemory.value = Fmt.num(m.avg, 0, " %")
	%AvgMemory.sub = "peak " + Fmt.num(m.max, 0, " %")
