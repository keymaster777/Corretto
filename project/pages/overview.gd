extends "res://pages/page.gd"

const Palette := preload("res://scripts/palette.gd")

var _drain_rate := NAN


func _show(ctx: Dictionary) -> void:
	var a: Dictionary = ctx.stats
	_drain_rate = a.drain_rate
	%Drain.value = Fmt.num(a.drain_rate, 1, " %/h")
	%Drain.sub = "full charge: " + (Fmt.dur(100.0 / a.drain_rate * 3600.0) if a.drain_rate > 0.0 else "--")
	%SleepDrain.value = Fmt.num(a.sleep_rate, 2, " %/h")
	%SleepDrain.sub = "over %s asleep" % Fmt.dur(a.sleep_s)

	var w := col(ctx, "watts", true)
	%Power.value = Fmt.num(w.avg, 2, " W")
	%Power.sub = "peak " + Fmt.num(w.max, 2, " W")
	var c := col(ctx, "cpu")
	%Cpu.value = Fmt.num(c.avg, 0, " %")
	%Cpu.sub = "peak " + Fmt.num(c.max, 0, " %")
	var t := col(ctx, "temp")
	%Temp.value = Fmt.num(t.avg, 0, " °C")
	%Temp.sub = "peak " + Fmt.num(t.max, 0, " °C")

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
	%Battery.sub = battery_status(live)
	var bat: float = live.get("bat", NAN)
	%TimeLeft.value = Fmt.dur(bat / _drain_rate * 3600.0) if _drain_rate > 0.0 and not is_nan(bat) else "--"
