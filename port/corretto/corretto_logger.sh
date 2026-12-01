#!/bin/sh
# Corretto background logger.
#
# Each run records one session: a sample of battery, power, CPU, thermal and
# memory readings every `interval` seconds into DATA_DIR/sessions/<start>.csv,
# where <start> is the session's start time (Unix seconds). It ends after
# `length` seconds, or with the device when length is 0. Corretto.sh and
# Corretto start it in its own session (setsid) so it keeps running after
# Corretto quits; Corretto reads the sessions the next time it opens.
#
#   corretto_logger.sh DATA_DIR [NAME]
#
# NAME, the session's name, is kept in DATA_DIR/sessions/<start>.name; without
# one Corretto shows the session by its start time.
#
# DATA_DIR/logger.conf    interval=<s>, length=<s, 0 until power off>, max_rows;
#                         re-read every sample, so changes apply to the session
# DATA_DIR/logger.pid     this logger's pid while it runs (one logger at a time)
# DATA_DIR/app_open       present while Corretto is open, logged in the app column
#
# Nothing runs while the device is suspended, the logger included. Each
# sample records `slept`, the seconds the logger slept before it: sleep counts
# awake time only, so whatever more the clock moved on was spent suspended.
# (/proc/uptime is no help there: it counts time suspended too.)
#
# Sessions are kept until they're deleted from Corretto's session list. Plain
# POSIX sh with no forks in the sampling loop beyond `date`, so it runs on
# BusyBox and costs next to nothing.

DATA_DIR="$1"
NAME="$2"
[ -n "$DATA_DIR" ] || { echo "usage: $0 DATA_DIR" >&2; exit 1; }
SESS_DIR="$DATA_DIR/sessions"
mkdir -p "$SESS_DIR" || exit 1

PIDFILE="$DATA_DIR/logger.pid"
CONF="$DATA_DIR/logger.conf"
HEADER="ts,uptime,slept,bat_pct,bat_status,volt_uv,curr_ua,power_uw,ac_online,cpu_pct,cpu_mhz,temp_mc,mem_used_kb,mem_total_kb,app,gpu_busy,gpu_temp_mc"

logger_alive() {
	[ -n "$1" ] && [ "$1" != "$$" ] && [ -r "/proc/$1/cmdline" ] \
		&& grep -q corretto_logger "/proc/$1/cmdline" 2>/dev/null
}
old_pid=
[ -r "$PIDFILE" ] && read -r old_pid < "$PIDFILE"

# Corretto before sessions logged everything to DATA_DIR/samples.csv. Stop that
# logger if it still runs, and keep its log as a session under this header.
LEGACY="$DATA_DIR/samples.csv"
if [ -f "$LEGACY" ]; then
	if logger_alive "$old_pid"; then
		kill "$old_pid" 2>/dev/null
		sleep 1
	fi
	start=
	{ read -r _; IFS=, read -r start _; } < "$LEGACY"
	case "$start" in
		'' | *[!0-9]*) ;;
		*) awk -F, -v want="$HEADER" '
			NR == 1 { for (i = 1; i <= NF; i++) at[$i] = i; n = split(want, w, ","); print want; next }
			{ o = ""; for (j = 1; j <= n; j++) o = o (j > 1 ? "," : "") (w[j] in at ? $(at[w[j]]) : ""); print o }
			' "$LEGACY" > "$SESS_DIR/$start.csv" 2>/dev/null || rm -f "$SESS_DIR/$start.csv" ;;
	esac
	rm -f "$LEGACY" "$DATA_DIR/disabled"
fi

# One logger at a time: leave if the pid file names a live logger
logger_alive "$old_pid" && exit 0
echo $$ > "$PIDFILE"

cleanup() {
	p=
	[ -r "$PIDFILE" ] && read -r p < "$PIDFILE"
	[ "$p" = "$$" ] && rm -f "$PIDFILE"
	[ -n "$SLEEP_PID" ] && kill "$SLEEP_PID" 2>/dev/null
	exit 0
}
trap cleanup INT TERM HUP

# rdv VAR FILE: first line of FILE into VAR ("" if unreadable), without a fork
rdv() {
	_v=
	[ -r "$2" ] && read -r _v < "$2" 2>/dev/null
	eval "$1=\$_v"
}

read_conf() {
	INTERVAL=15
	LENGTH=3600
	MAX_ROWS=50000
	if [ -r "$CONF" ]; then
		while IFS='=' read -r k v; do
			case "$k" in
				interval) INTERVAL=$v ;;
				length) LENGTH=$v ;;
				max_rows) MAX_ROWS=$v ;;
			esac
		done < "$CONF"
	fi
	case "$INTERVAL" in '' | *[!0-9]*) INTERVAL=15 ;; esac
	case "$LENGTH" in '' | *[!0-9]*) LENGTH=3600 ;; esac
	case "$MAX_ROWS" in '' | *[!0-9]*) MAX_ROWS=50000 ;; esac
	[ "$INTERVAL" -lt 3 ] && INTERVAL=3
	[ "$MAX_ROWS" -lt 1000 ] && MAX_ROWS=1000
}

# --- The session's file ------------------------------------------------------
START=$(date +%s)
SAMPLES="$SESS_DIR/$START.csv"
echo "$HEADER" > "$SAMPLES"
[ -n "$NAME" ] && printf '%s\n' "$NAME" > "$SESS_DIR/$START.name"

# --- Find the sources once -------------------------------------------------
BAT=
AC=
for d in /sys/class/power_supply/*; do
	[ -r "$d/type" ] || continue
	rdv scope "$d/scope"
	[ "$scope" = "Device" ] && continue # a controller's or peripheral's battery
	rdv type "$d/type"
	case "$type" in
		Battery) [ -z "$BAT" ] && [ -r "$d/capacity" ] && BAT="$d" ;;
		Mains | USB*) [ -r "$d/online" ] && AC="$AC $d" ;;
	esac
done

# CPU/SoC thermal zones, or every zone if none is named that way
TZ=
TZ_ALL=
for z in /sys/class/thermal/thermal_zone*; do
	[ -r "$z/temp" ] || continue
	TZ_ALL="$TZ_ALL $z/temp"
	rdv ztype "$z/type"
	case "$ztype" in
		*cpu* | *CPU* | *soc* | *SOC* | *big* | *little* | *core*) TZ="$TZ $z/temp" ;;
	esac
done
[ -z "$TZ" ] && TZ="$TZ_ALL"

FREQS=
for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
	[ -r "$f" ] && FREQS="$FREQS $f"
done

# GPU busy %, from the first source the device has (sys_reader.gd looks for
# the same ones): Adreno's gpu_busy_percentage ("45 %"), a Rockchip-style
# devfreq load ("45@800000000Hz"), or Mali's utilisation (a plain percent)
GPU_BUSY=
for f in /sys/class/kgsl/kgsl-3d0/gpu_busy_percentage /sys/class/devfreq/*/load \
	/sys/class/misc/mali0/device/utilisation /sys/class/misc/mali0/device/utilization \
	/sys/devices/platform/*gpu*/utilisation /sys/devices/platform/*mali*/utilisation; do
	[ -r "$f" ] || continue
	case "$f" in
		/sys/class/devfreq/*) case "${f%/load}" in *gpu* | *GPU* | *mali*) ;; *) continue ;; esac ;;
	esac
	GPU_BUSY=$f
	break
done

# GPU thermal zones
GPU_TZ=
for z in /sys/class/thermal/thermal_zone*; do
	[ -r "$z/temp" ] || continue
	rdv ztype "$z/type"
	case "$ztype" in
		*gpu* | *GPU* | *mali* | *Mali*) GPU_TZ="$GPU_TZ $z/temp" ;;
	esac
done

# --- Sample loop ------------------------------------------------------------
ptot=
pidle=
slept=
rows_since_check=0
ts=$START

while :; do
	read_conf
	# The session is over (also checked after a suspend, by wall clock)
	[ "$LENGTH" -gt 0 ] && [ $((ts - START)) -ge "$LENGTH" ] && cleanup
	# Corretto deleted this session
	[ -f "$SAMPLES" ] || cleanup

	read -r up _ < /proc/uptime
	up=${up%%.*}

	cap= st= volt= curr= pw=
	if [ -n "$BAT" ]; then
		rdv cap "$BAT/capacity"
		rdv status "$BAT/status"
		case "$status" in
			Charging) st=C ;;
			Discharging) st=D ;;
			Full) st=F ;;
			Not*) st=N ;;
			*) st=U ;;
		esac
		rdv volt "$BAT/voltage_now"
		rdv curr "$BAT/current_now"
		rdv pw "$BAT/power_now"
	fi

	ac=
	for a in $AC; do
		rdv online "$a/online"
		[ "$online" = "1" ] && { ac=1; break; }
		ac=0
	done

	# CPU busy % since the last sample, to one decimal
	read -r _ u n s i w q sq stl _ < /proc/stat
	tot=$((u + n + s + i + w + q + sq + ${stl:-0}))
	idl=$((i + w))
	cpu=
	if [ -n "$ptot" ] && [ "$tot" -gt "$ptot" ]; then
		dt=$((tot - ptot))
		c10=$(((1000 * (dt - (idl - pidl))) / dt))
		[ "$c10" -lt 0 ] && c10=0
		cpu="$((c10 / 10)).$((c10 % 10))"
	fi
	ptot=$tot
	pidl=$idl

	# Fastest core, in MHz
	mhz=
	for f in $FREQS; do
		rdv khz "$f"
		case "$khz" in '' | *[!0-9]*) continue ;; esac
		[ -z "$mhz" ] || [ "$((khz / 1000))" -gt "$mhz" ] && mhz=$((khz / 1000))
	done

	# Hottest CPU zone, in millidegrees
	temp=
	for z in $TZ; do
		rdv t "$z"
		case "$t" in '' | *[!0-9]*) continue ;; esac
		[ -z "$temp" ] || [ "$t" -gt "$temp" ] && temp=$t
	done

	mt= ma= mf=
	while read -r k v _; do
		case "$k" in
			MemTotal:) mt=$v ;;
			MemAvailable:) ma=$v ;;
			MemFree:) mf=$v ;;
		esac
	done < /proc/meminfo
	[ -z "$ma" ] && ma=$mf
	mu=
	[ -n "$mt" ] && [ -n "$ma" ] && mu=$((mt - ma))

	app=0
	[ -f "$DATA_DIR/app_open" ] && app=1

	# GPU busy % (whole percent) and hottest GPU zone (millidegrees)
	gbusy=
	if [ -n "$GPU_BUSY" ]; then
		rdv gbusy "$GPU_BUSY"
		gbusy=${gbusy%%@*}
		gbusy=${gbusy%% *}
		gbusy=${gbusy%%%}
		case "$gbusy" in '' | *[!0-9]*) gbusy= ;; esac
		[ -n "$gbusy" ] && [ "$gbusy" -gt 100 ] && gbusy=
	fi
	gtemp=
	for z in $GPU_TZ; do
		rdv t "$z"
		case "$t" in '' | *[!0-9]*) continue ;; esac
		[ -z "$gtemp" ] || [ "$t" -gt "$gtemp" ] && gtemp=$t
	done

	echo "$ts,$up,$slept,$cap,$st,$volt,$curr,$pw,$ac,$cpu,$mhz,$temp,$mu,$mt,$app,$gbusy,$gtemp" >> "$SAMPLES"

	# Keep the newest rows once the session passes max_rows (checked now and
	# then; only a session left running until power off gets that long)
	rows_since_check=$((rows_since_check + 1))
	if [ "$rows_since_check" -ge 200 ]; then
		rows_since_check=0
		rows=$(wc -l < "$SAMPLES")
		if [ "$rows" -gt "$MAX_ROWS" ]; then
			keep=$((MAX_ROWS * 3 / 4))
			{ echo "$HEADER"; tail -n "$keep" "$SAMPLES"; } > "$SAMPLES.tmp" \
				&& mv -f "$SAMPLES.tmp" "$SAMPLES"
		fi
	fi

	# Backgrounded so a TERM is handled at once rather than after the sleep
	slept=$INTERVAL
	sleep "$INTERVAL" &
	SLEEP_PID=$!
	wait "$SLEEP_PID"
	SLEEP_PID=
	ts=$(date +%s)
done
