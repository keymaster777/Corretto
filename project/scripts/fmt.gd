extends RefCounted
## Number and duration formatting.


## v to `decimals` places with `suffix`, or "--" when there's no value.
static func num(v: float, decimals: int, suffix := "") -> String:
	if is_nan(v) or is_inf(v):
		return "--"
	return ("%." + str(decimals) + "f") % v + suffix


static func dur(s: float) -> String:
	if is_nan(s) or is_inf(s) or s < 0.0:
		return "--"
	if s < 60.0:
		return "%ds" % int(s)
	if s < 3600.0:
		return "%dm" % int(s / 60.0)
	if s < 172800.0:
		return "%dh %02dm" % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0)]
	return "%dd %dh" % [int(s / 86400.0), int(fmod(s, 86400.0) / 3600.0)]


static func thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func plural(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]
