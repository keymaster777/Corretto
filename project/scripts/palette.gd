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
const GOOD := Color("4ade80")
const BAD := Color("f87171")
