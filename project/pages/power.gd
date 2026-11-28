extends "res://pages/page.gd"


func _show(ctx: Dictionary) -> void:
	var w := col(ctx, "watts", true)
	%Average.value = Fmt.num(w.avg, 2, " W")
	%Peak.value = Fmt.num(w.max, 2, " W")
	%Peak.sub = "low " + Fmt.num(w.min, 2, " W")
