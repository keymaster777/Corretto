extends "res://pages/page.gd"


func _show(ctx: Dictionary) -> void:
	var a: Dictionary = ctx.stats
	%Drain.value = Fmt.num(a.drain_rate, 1, " %/h")
	%Drain.sub = "over " + Fmt.dur(a.drain_s)
	%SleepDrain.value = Fmt.num(a.sleep_rate, 2, " %/h")
	%SleepDrain.sub = "over " + Fmt.dur(a.sleep_s)
	%Charging.value = Fmt.num(a.charge_rate, 1, " %/h")
	%Charging.sub = Fmt.plural(a.charges, "charge")
	%VoltageGraph.set_note("avg " + Fmt.num(col(ctx, "volts").avg, 2, " V"))


func _show_live(live: Dictionary) -> void:
	%Now.sub = battery_status(live)
