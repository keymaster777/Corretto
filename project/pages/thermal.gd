extends "res://pages/page.gd"


func _show(ctx: Dictionary) -> void:
	var t := col(ctx, "temp")
	%Average.value = Fmt.num(t.avg, 1, " °C")
	%Peak.value = Fmt.num(t.max, 0, " °C")
	%Coolest.value = Fmt.num(t.min, 0, " °C")
