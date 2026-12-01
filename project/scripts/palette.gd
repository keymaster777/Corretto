extends RefCounted
## Colors the scripts need: the graph bands, which the plot draws and the
## legend shows. Everything else is styled by theme/corretto_theme.tres and the
## scenes.

const BANDS := {
	"plugged": Color(0.29, 0.87, 0.5, 0.13),
	"asleep": Color(0.6, 0.65, 0.75, 0.16),
	"app": Color(0.22, 0.74, 0.97, 0.13),
}
const BAND_LABELS := {
	"plugged": "charger",
	"asleep": "asleep",
	"app": "Corretto open",
}
## The compared sessions' lines, on every graph, in the order they were
## picked (the viewed session's keeps each graph's own color)
const COMPARE: Array[Color] = [Color(0.9, 0.92, 0.96, 0.85), Color(0.96, 0.45, 0.71, 0.9)]
const GOOD := Color("4ade80")
const BAD := Color("f87171")
