# Corretto

A PortMaster app that monitors a handheld's battery, power draw, CPU, temperature and memory over time.

![Picture of a kind of mid stat page for resource usage](https://github.com/keymaster777/Corretto/blob/main/port/corretto/screenshot.png)

- `port/corretto/corretto_logger.sh` is the logger, in plain POSIX sh for BusyBox. Each run records one session to `data/sessions/<start time>.csv`, a row every `interval` seconds (15 by default), and ends after `length` seconds or with the device. It keeps the newest 5 sessions. Nothing runs while the device is suspended, so each row also records `slept`, how long the logger slept before it: `sleep` counts awake time only, so any more time on the clock was spent suspended. That's how the app tells time asleep from time awake (`/proc/uptime` counts suspended time too, so it can't). Only one logger runs at a time (`data/logger.pid`), and a session left running until power off is trimmed to its newest rows past `max_rows`. A `samples.csv` from before sessions is converted into a session.
- `project/` is the Godot app. It uses stock Godot 4.3 classes only, so PortMaster's runtime can run it. It shows a session's drain rates while awake and asleep, estimated runtime and graphs, with live readings from sysfs. Averages leave out samples taken while Corretto was open.

## Build

```
./build.sh                      # build/corretto.zip
GODOT=/path/to/godot-4.3 ./build.sh
```

## Data files (on the device, in `ports/corretto/data/`)

| File | |
|---|---|
| `sessions/<start>.csv` | `ts,uptime,slept,bat_pct,bat_status,volt_uv,curr_ua,power_uw,ac_online,cpu_pct,cpu_mhz,temp_mc,mem_used_kb,mem_total_kb,app` |
| `logger.conf` | `interval=15`, `length=3600` (0: until power off), `max_rows=50000`, which Corretto's sidebar writes |
| `logger.pid` | the running logger |
| `app_open` | present while Corretto is open |


## Todo
- Bring keyboard over from songo, let sessions be named instead of just using a date/time stamp.
- Clean up arrows in buttons
- Add env var check for max session count, assume 5 if its missing
- Maybe have option to use cfw specific batt percentage curves, I think its just muos and knulli doing this
- Add an action button for exporting an image report, maybe even allow it to export a comparison image set between two sessions
- Show memory usage in mb with percent in parens
- Double check bevahior of session ending while in-app
- Maybe have the logger emit a tone when a session is done recording
- Calculate the last digit of pi
