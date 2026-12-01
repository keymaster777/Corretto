extends "res://pages/page.gd"

const Palette := preload("res://scripts/palette.gd")

var _drain_rate := NAN


func _show(ctx: Dictionary) -> void:
	var a: Dictionary = ctx.stats
	_drain_rate = a.drain_rate
	%Drain.value = Fmt.num(a.drain_rate, 1, " %/h")
	%Drain.sub = "over %s, full charge: %s" % [Fmt.dur(a.drain_s),
		Fmt.dur(100.0 / a.drain_rate * 3600.0) if a.drain_rate > 0.0 else "--"]
	%SleepDrain.value = Fmt.num(a.sleep_rate, 2, " %/h")
	%SleepDrain.sub = "over " + Fmt.dur(a.sleep_s)
	%Charging.value = Fmt.num(a.charge_rate, 1, " %/h")
	%Charging.sub = Fmt.plural(a.charges, "charge")
	%VoltageGraph.set_note("avg " + Fmt.num(col(ctx, "volts").avg, 2, " V"))

	var data: Data = ctx.data
	var recording: bool = ctx.recording
	%Session.value = "Live" if recording else "Ended"
	%Session.accent = Palette.GOOD if recording else Palette.BAD
	if data.size() == 0:
		%Session.sub = "no samples yet"
	elif recording:
		%Session.sub = "every %d s, %s ago" % [ctx.interval, Fmt.dur(Time.get_unix_time_from_system() - data.ts[-1])]
	else:
		%Session.sub = "ran " + Fmt.dur(data.ts[-1] - data.ts[0])

	%Summary.text = "%s awake, %s asleep   %s samples   %s   averages skip time Corretto was open" % [
		Fmt.dur(a.awake_s), Fmt.dur(a.asleep_s), Fmt.thousands(a.samples), Fmt.plural(a.charges, "charge")]


func _show_live(live: Dictionary) -> void:
	%Range.value = battery_range(live)
	%Range.sub = battery_range_sub(live)
	var bat: float = live.get("bat", NAN)
	%TimeLeft.value = Fmt.dur(bat / _drain_rate * 3600.0) if _drain_rate > 0.0 and not is_nan(bat) else "--"
