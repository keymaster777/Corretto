extends "res://pages/page.gd"
## Memory in use: the session's average and peak, in MB out of all memory
## ("432/5128 MB") and as a percent of it.


func _show(ctx: Dictionary) -> void:
	var mb := col(ctx, "mem_mb")
	var pct := col(ctx, "mem_pct")
	var data = ctx.data
	var total: float = data.mem_total_mb
	var of_total := " MB" if is_nan(total) else "/%d MB" % roundi(total)
	%AvgMemory.value = Fmt.num(mb.avg, 0, of_total)
	%AvgMemory.sub = "peak " + Fmt.num(mb.max, 0, of_total)
	%AvgPercent.value = Fmt.num(pct.avg, 0, "%")
	%AvgPercent.sub = "peak " + Fmt.num(pct.max, 0, "%")
