extends RefCounted
## Live readings from sysfs/procfs: the same sources corretto_logger.sh samples,
## for the "now" values while Corretto is open.

var bat_dir := ""
var ac_dirs := PackedStringArray()
var thermal_files := PackedStringArray()
var freq_files := PackedStringArray()
## The GPU busy % file and GPU thermal zones, as corretto_logger.sh finds
## them ("": none). The GPU page shows only when there's either.
var gpu_busy_file := ""
var gpu_temp_files := PackedStringArray()

var _prev_total := -1.0
var _prev_idle := -1.0


func _init() -> void:
	for n in _entries("/sys/class/power_supply"):
		var d := "/sys/class/power_supply/" + n
		if read_line(d + "/scope") == "Device":
			continue # a controller's or peripheral's battery
		var t := read_line(d + "/type")
		if t == "Battery" and bat_dir.is_empty() and FileAccess.file_exists(d + "/capacity"):
			bat_dir = d
		elif (t == "Mains" or t.begins_with("USB")) and FileAccess.file_exists(d + "/online"):
			ac_dirs.append(d)

	var all_zones := PackedStringArray()
	for n in _entries("/sys/class/thermal"):
		if not n.begins_with("thermal_zone"):
			continue
		var z := "/sys/class/thermal/" + n
		if not FileAccess.file_exists(z + "/temp"):
			continue
		all_zones.append(z + "/temp")
		var zt := read_line(z + "/type").to_lower()
		for key in ["cpu", "soc", "big", "little", "core"]:
			if zt.contains(key):
				thermal_files.append(z + "/temp")
				break
	if thermal_files.is_empty():
		thermal_files = all_zones

	for i in 32:
		var f := "/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq" % i
		if FileAccess.file_exists(f):
			freq_files.append(f)

	var busy := PackedStringArray(["/sys/class/kgsl/kgsl-3d0/gpu_busy_percentage"])
	for n in _entries("/sys/class/devfreq"):
		var l := n.to_lower()
		if l.contains("gpu") or l.contains("mali"):
			busy.append("/sys/class/devfreq/%s/load" % n)
	busy.append_array(["/sys/class/misc/mali0/device/utilisation", "/sys/class/misc/mali0/device/utilization"])
	for n in _entries("/sys/devices/platform"):
		var l := n.to_lower()
		if l.contains("gpu") or l.contains("mali"):
			busy.append("/sys/devices/platform/%s/utilisation" % n)
	for f in busy:
		if FileAccess.file_exists(f):
			gpu_busy_file = f
			break

	for n in _entries("/sys/class/thermal"):
		var z := "/sys/class/thermal/" + n
		if n.begins_with("thermal_zone") and FileAccess.file_exists(z + "/temp"):
			var zt := read_line(z + "/type").to_lower()
			if zt.contains("gpu") or zt.contains("mali"):
				gpu_temp_files.append(z + "/temp")


func has_gpu() -> bool:
	return not gpu_busy_file.is_empty() or not gpu_temp_files.is_empty()


static func _entries(path: String) -> PackedStringArray:
	# sysfs class entries are symlinks to directories, so take both lists
	var out := DirAccess.get_directories_at(path)
	out.append_array(DirAccess.get_files_at(path))
	return out


## First line of a file, or "" if it can't be read. Reads by line rather than
## by length, as procfs files report a length of 0.
static func read_line(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_line().strip_edges()


static func read_num(path: String) -> float:
	var s := read_line(path)
	return s.to_float() if s.is_valid_float() else NAN


## A snapshot of everything, in display units. NAN where unavailable.
func read() -> Dictionary:
	var r := {
		"bat": NAN, "status": "", "plugged": false, "volts": NAN, "watts": NAN,
		"cpu": NAN, "mhz": NAN, "temp": NAN, "mem_pct": NAN, "mem_mb": NAN,
	}
	if not bat_dir.is_empty():
		r.bat = read_num(bat_dir + "/capacity")
		r.status = read_line(bat_dir + "/status")
		var v := normalize_uv(read_num(bat_dir + "/voltage_now"))
		r.volts = v / 1e6
		r.watts = watts_from(read_num(bat_dir + "/power_now"), v, read_num(bat_dir + "/current_now"))
	var on_ac := false
	for d in ac_dirs:
		if read_line(d + "/online") == "1":
			on_ac = true
	r.plugged = on_ac or r.status == "Charging"

	var cpu_line := read_line("/proc/stat").split(" ", false)
	if cpu_line.size() >= 5:
		var total := 0.0
		for i in range(1, mini(cpu_line.size(), 9)):
			total += cpu_line[i].to_float()
		var idle := cpu_line[4].to_float() + (cpu_line[5].to_float() if cpu_line.size() > 5 else 0.0)
		if _prev_total >= 0.0 and total > _prev_total:
			var dt := total - _prev_total
			r.cpu = clampf(100.0 * (dt - (idle - _prev_idle)) / dt, 0.0, 100.0)
		_prev_total = total
		_prev_idle = idle

	for f in freq_files:
		var khz := read_num(f)
		if not is_nan(khz) and (is_nan(r.mhz) or khz / 1000.0 > r.mhz):
			r.mhz = khz / 1000.0

	for f in thermal_files:
		var t := normalize_temp(read_num(f))
		if not is_nan(t) and (is_nan(r.temp) or t > r.temp):
			r.temp = t

	var mem := {}
	var mf := FileAccess.open("/proc/meminfo", FileAccess.READ)
	if mf:
		while true:
			var line := mf.get_line()
			if mf.eof_reached() and line.is_empty():
				break
			var p := line.split(" ", false)
			if p.size() >= 2:
				mem[p[0].trim_suffix(":")] = p[1].to_float()
			if mem.size() > 60:
				break
	var total_kb: float = mem.get("MemTotal", 0.0)
	var avail_kb: float = mem.get("MemAvailable", mem.get("MemFree", 0.0))
	if total_kb > 0.0:
		r.mem_pct = 100.0 * (total_kb - avail_kb) / total_kb
		r.mem_mb = (total_kb - avail_kb) / 1024.0
	return r


# --- Unit handling, shared with data_store.gd --------------------------------

## voltage_now is µV by the sysfs ABI; some drivers report mV.
static func normalize_uv(v: float) -> float:
	if is_nan(v) or v <= 0.0:
		return NAN
	return v * 1000.0 if v < 20000.0 else v


## Battery discharge power in watts: power_now (µW) when the driver has it,
## otherwise voltage × |current|. current_now is µA by the ABI, signed either
## way depending on the driver; under 20000 it can only be mA.
static func watts_from(power_uw: float, volt_uv: float, curr_ua: float) -> float:
	var w := NAN
	if not is_nan(power_uw) and power_uw > 0.0:
		w = power_uw / 1e6
	elif not is_nan(volt_uv) and not is_nan(curr_ua):
		var i := absf(curr_ua)
		if i < 20000.0:
			i *= 1000.0
		w = volt_uv * i / 1e12
	if not is_nan(w) and (w < 0.0 or w > 60.0):
		return NAN
	return w


## Thermal zones report millidegrees; a few report degrees.
static func normalize_temp(t: float) -> float:
	if is_nan(t) or t <= 0.0:
		return NAN
	return t / 1000.0 if t > 1000.0 else t
