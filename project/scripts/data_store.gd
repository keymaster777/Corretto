extends RefCounted
## A session's samples (logger CSV), parsed into columns, and the stats over a range.

const Sys := preload("res://scripts/sys_reader.gd")

## Two samples further apart than this weren't logged back to back (the
## logger was stopped, or the device was off), so nothing is measured across.
const MAX_STEP_S := 900.0
## A gap between two samples this much longer than the logger slept for:
## the device was suspended in between (nothing is logged while it is).
const MIN_SLEEP_S := 20.0

var ts := PackedFloat64Array()
var uptime := PackedFloat64Array()
## Seconds the logger slept before each sample (NAN in logs from before it was logged)
var slept := PackedFloat64Array()
var bat := PackedFloat64Array()
var volts := PackedFloat64Array()
var watts := PackedFloat64Array()
var cpu := PackedFloat64Array()
var mhz := PackedFloat64Array()
var temp := PackedFloat64Array()
var mem_pct := PackedFloat64Array()
## Memory in use, in MB
var mem_mb := PackedFloat64Array()
## All the memory there is, in MB, from the last sample that has it (NAN: none)
var mem_total_mb := NAN
## GPU busy % and the hottest GPU zone, °C (NAN in logs from before they were
## logged, or where the device has neither)
var gpu_busy := PackedFloat64Array()
var gpu_temp := PackedFloat64Array()
## 1 when on a charger (or charging / full / not charging)
var plugged := PackedByteArray()
## 1 when Corretto itself was open
var app := PackedByteArray()


func size() -> int:
	return ts.size()


static func _num(s: String) -> float:
	return NAN if s.is_empty() else s.to_float()


## Loads `path`, replacing what was loaded. Rows the logger was still writing
## (too few fields) are skipped, and columns are found by the header so the
## logger can add some later.
func load_csv(path: String) -> bool:
	# Packed arrays copy on write, so each is replaced rather than cleared in a loop
	ts = PackedFloat64Array(); uptime = PackedFloat64Array(); slept = PackedFloat64Array(); bat = PackedFloat64Array()
	volts = PackedFloat64Array(); watts = PackedFloat64Array(); cpu = PackedFloat64Array()
	mhz = PackedFloat64Array(); temp = PackedFloat64Array(); mem_pct = PackedFloat64Array()
	mem_mb = PackedFloat64Array(); gpu_busy = PackedFloat64Array(); gpu_temp = PackedFloat64Array()
	plugged = PackedByteArray(); app = PackedByteArray()
	mem_total_mb = NAN
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var lines := f.get_as_text().split("\n", false)
	f.close()
	if lines.is_empty():
		return true

	var col := {}
	var header := lines[0].strip_edges().split(",")
	for i in header.size():
		col[header[i]] = i
	for need in ["ts", "uptime"]:
		if not col.has(need):
			push_warning("session log has no %s column" % need)
			return false
	var ncols := header.size()
	var c_ts: int = col.ts
	var c_up: int = col.uptime
	var c_sl: int = col.get("slept", -1)
	var c_bat: int = col.get("bat_pct", -1)
	var c_st: int = col.get("bat_status", -1)
	var c_v: int = col.get("volt_uv", -1)
	var c_i: int = col.get("curr_ua", -1)
	var c_p: int = col.get("power_uw", -1)
	var c_ac: int = col.get("ac_online", -1)
	var c_cpu: int = col.get("cpu_pct", -1)
	var c_mhz: int = col.get("cpu_mhz", -1)
	var c_t: int = col.get("temp_mc", -1)
	var c_mu: int = col.get("mem_used_kb", -1)
	var c_mt: int = col.get("mem_total_kb", -1)
	var c_app: int = col.get("app", -1)
	var c_gb: int = col.get("gpu_busy", -1)
	var c_gt: int = col.get("gpu_temp_mc", -1)

	var last_ts := -1.0
	for li in range(1, lines.size()):
		var p := lines[li].strip_edges().split(",")
		if p.size() < ncols or p[0] == "ts":
			continue
		var t := p[c_ts].to_float()
		if t <= last_ts:
			continue # a clock set backwards; keep the series ordered
		last_ts = t
		ts.append(t)
		uptime.append(p[c_up].to_float())
		slept.append(_num(p[c_sl]) if c_sl >= 0 else NAN)
		bat.append(_num(p[c_bat]) if c_bat >= 0 else NAN)

		var st := p[c_st] if c_st >= 0 else ""
		var ac := p[c_ac] if c_ac >= 0 else ""
		var on := ac == "1" or st == "C" or (ac.is_empty() and (st == "F" or st == "N"))
		plugged.append(1 if on else 0)

		var v := Sys.normalize_uv(_num(p[c_v])) if c_v >= 0 else NAN
		volts.append(v / 1e6)
		watts.append(Sys.watts_from(_num(p[c_p]) if c_p >= 0 else NAN, v, _num(p[c_i]) if c_i >= 0 else NAN))
		cpu.append(_num(p[c_cpu]) if c_cpu >= 0 else NAN)
		mhz.append(_num(p[c_mhz]) if c_mhz >= 0 else NAN)
		temp.append(Sys.normalize_temp(_num(p[c_t])) if c_t >= 0 else NAN)
		var mu := _num(p[c_mu]) if c_mu >= 0 else NAN
		var mt := _num(p[c_mt]) if c_mt >= 0 else NAN
		mem_pct.append(100.0 * mu / mt if mt > 0.0 else NAN)
		mem_mb.append(mu / 1024.0)
		if mt > 0.0:
			mem_total_mb = mt / 1024.0
		gpu_busy.append(_num(p[c_gb]) if c_gb >= 0 else NAN)
		gpu_temp.append(Sys.normalize_temp(_num(p[c_gt])) if c_gt >= 0 else NAN)
		app.append(1 if c_app >= 0 and p[c_app] == "1" else 0)
	return true


## Index of the first sample at or after time t.
func index_at(t: float) -> int:
	return ts.bsearch(t, true)


## Seconds the device was suspended between samples k - 1 and k, or 0. The
## gap between them is the logger's sleep plus any time suspended, which
## the logger can't sample (it doesn't run).
func asleep_before(k: int) -> float:
	var dt := ts[k] - ts[k - 1]
	# Logs from before `slept` was logged: the uptime gap (rarely tells)
	var awake := slept[k] if not is_nan(slept[k]) else uptime[k] - uptime[k - 1]
	var s := dt - awake
	return s if s > MIN_SLEEP_S else 0.0


## Battery, awake/asleep time and charging over samples [i0, i1).
func analyze(i0: int, i1: int) -> Dictionary:
	var r := {
		"samples": i1 - i0, "awake_s": 0.0, "asleep_s": 0.0,
		"drain_pct": 0.0, "drain_s": 0.0, # awake, on battery, Corretto closed
		"sleep_pct": 0.0, "sleep_s": 0.0, # asleep on battery
		"charge_pct": 0.0, "charge_s": 0.0, "charges": 0,
	}
	for k in range(i0 + 1, i1):
		var dt := ts[k] - ts[k - 1]
		var du := uptime[k] - uptime[k - 1]
		if dt <= 0.0 or du < 0.0:
			continue # rebooted in between
		var dp := bat[k - 1] - bat[k]
		var on_battery := plugged[k - 1] == 0 and plugged[k] == 0
		if plugged[k] == 1 and plugged[k - 1] == 0:
			r.charges += 1
		var asleep := asleep_before(k)
		if asleep > 0.0:
			r.asleep_s += asleep
			r.awake_s += minf(dt - asleep, MAX_STEP_S)
			if on_battery and not is_nan(dp):
				r.sleep_pct += dp
				r.sleep_s += dt
		elif dt <= MAX_STEP_S:
			r.awake_s += dt
			if is_nan(dp):
				continue
			if on_battery and app[k] == 0 and app[k - 1] == 0:
				r.drain_pct += dp
				r.drain_s += dt
			elif plugged[k - 1] == 1 and plugged[k] == 1:
				r.charge_pct -= dp
				r.charge_s += dt
	# %/hour, NAN without at least 10 minutes to go on
	r.drain_rate = r.drain_pct / (r.drain_s / 3600.0) if r.drain_s >= 600.0 else NAN
	r.sleep_rate = r.sleep_pct / (r.sleep_s / 3600.0) if r.sleep_s >= 600.0 else NAN
	r.charge_rate = r.charge_pct / (r.charge_s / 3600.0) if r.charge_s >= 600.0 else NAN
	return r


## Mean / min / max of a column over [i0, i1). Samples taken while Corretto was
## open are left out, and so are samples on a charger when battery_only.
func col_stats(values: PackedFloat64Array, i0: int, i1: int, battery_only := false) -> Dictionary:
	var n := 0
	var sum := 0.0
	var lo := INF
	var hi := -INF
	for k in range(i0, i1):
		var v := values[k]
		if is_nan(v) or app[k] == 1 or (battery_only and plugged[k] == 1):
			continue
		n += 1
		sum += v
		lo = minf(lo, v)
		hi = maxf(hi, v)
	if n == 0:
		return {"n": 0, "avg": NAN, "min": NAN, "max": NAN}
	return {"n": n, "avg": sum / n, "min": lo, "max": hi}


## Time spans [t_start, t_end] over [i0, i1): on a charger, asleep, and
## Corretto open, for the graphs' background bands.
func spans(i0: int, i1: int) -> Dictionary:
	var out := {"plugged": [], "asleep": [], "app": []}
	var start := {"plugged": -1.0, "app": -1.0}
	for k in range(i0, i1):
		for key in ["plugged", "app"]:
			var on: bool = (plugged[k] if key == "plugged" else app[k]) == 1
			# a span also ends at a logging gap
			var gap := k > i0 and ts[k] - ts[k - 1] > MAX_STEP_S
			if start[key] >= 0.0 and (not on or gap):
				out[key].append([start[key], ts[k - 1]])
				start[key] = -1.0
			if on and start[key] < 0.0:
				start[key] = ts[k]
		if k > i0 and uptime[k] >= uptime[k - 1]:
			var asleep := asleep_before(k)
			if asleep > 0.0:
				out.asleep.append([ts[k - 1], ts[k - 1] + asleep])
	for key in ["plugged", "app"]:
		if start[key] >= 0.0 and i1 > i0:
			out[key].append([start[key], ts[i1 - 1]])
	return out
