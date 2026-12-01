# Corretto

A PortMaster app that monitors a handheld's battery, power draw, CPU, temperature and memory over time.

![Picture of a kind of mid stat page for resource usage](https://github.com/keymaster777/Corretto/blob/main/port/corretto/screenshot.png)

- `port/corretto/corretto_logger.sh` is the logger, in plain POSIX sh for BusyBox. Each run records one session to `data/sessions/<start time>.csv`, a row every `interval` seconds (15 by default), and ends after `length` seconds or with the device. Sessions are kept until they're deleted from Corretto's session list. Nothing runs while the device is suspended, so each row also records `slept`, how long the logger slept before it: `sleep` counts awake time only, so any more time on the clock was spent suspended. That's how the app tells time asleep from time awake (`/proc/uptime` counts suspended time too, so it can't). Only one logger runs at a time (`data/logger.pid`), and a session left running until power off is trimmed to its newest rows past `max_rows`. A `samples.csv` from before sessions is converted into a session the next time one starts.
- `project/` is the Godot app. It uses stock Godot 4.3 classes only, so PortMaster's runtime can run it. Its Home page shows live readings and the saved sessions, to show or delete; Select on a session's pages opens a list to compare up to two other sessions (their graphs drawn over the viewed one's, in white and pink, by time since each started) and Save Report. It shows a session's drain rates while awake and asleep, estimated runtime and graphs, with live readings from sysfs. Averages leave out samples taken while Corretto was open.

## Build

```
./build.sh                      # both of these
./build.sh portmaster           # build/corretto.zip
./build.sh spruce               # build/spruce/Corretto/
GODOT=/path/to/godot-4.3 RUNTIME=/path/to/sbc-template ./build.sh
```

- **PortMaster** runs on PortMaster's `godot_4.3` runtime in Weston, with gptokeyb turning the buttons into keys (`corretto.gptk`).
- **spruce** has no PortMaster, so `build/spruce/Corretto/` is a spruce app: spruce's `config.json`, `launch.sh` and icon (in `spruce/`), plus the same `corretto/` port with its own Godot 4.3 SBC runtime (SongoDevKit's `songodot-template-sbc` by default) in `corretto/runtime/`. Copy it over `/mnt/SDCARD/App/Corretto`. There's no gptokeyb, so `launch.sh` sets `CORRETTO_INPUT=joypad` and Corretto reads the pad itself: A accepts, L/R change page, Select opens Compare with, Select+Start quits.

## Data files (on the device, in `ports/corretto/data/`)

| File | |
|---|---|
| `sessions/<start>.csv` | `ts,uptime,slept,bat_pct,bat_status,volt_uv,curr_ua,power_uw,ac_online,cpu_pct,cpu_mhz,temp_mc,mem_used_kb,mem_total_kb,app,gpu_busy,gpu_temp_mc` (`gpu_busy` from Adreno's `gpu_busy_percentage`, a GPU devfreq `load` or Mali's `utilisation`; `gpu_temp_mc` the hottest `gpu`/`mali` thermal zone; both empty where the device has no such file, and the GPU page is hidden) |
| `sessions/<start>.name` | the name given when the session started (New Session asks for one, prefilled with the start time); without one it shows as its start time |
| `logger.conf` | `interval=15`, `length=3600` (0: until power off), `max_rows=50000`, which Corretto's sidebar writes |
| `../reports/<session>_<date>.png` | Save Report: the viewed session's pages (not Home) stacked top to bottom, drawn off screen at 960×480 each, wider than on screen (in `ports/corretto/reports/`). While comparing (`<session>_vs_<other>[_vs_<third>]_<date>.png`), the graphs have the compared sessions overlaid, and each one's stat cards follow, page by page |
| `logger.pid` | the running logger |
| `app_open` | present while Corretto is open |


## Todo
- Maybe have option to use cfw specific batt percentage curves, I think its just muos and knulli doing this
- Maybe have the logger emit a tone when a session is done recording
- Have settings page for various tweaks, like what graphs are included in saved reports, setting for playing a tone when session is done recording, etc...
- Calculate the last digit of pi

## AI Disclosure (2 out of 5 🤖)
This project is much more simple than it looks at first glance, the shell probing does the work, I just made a nice UI/UX to compliment it. I borrowed several UI components straight out of Songo, and used a similar backgroudn task approach. The Robot helped with some of the metrics probing.

## Distribution Note
This is configured to install like a Portmaster App but will not be merged into the PortMaster collection, I made this mostly to generate the exact kind of reports I wanted for my own dev work, and there is already a good tool that accomplishes what Corretto does and more. You can find that option [here](https://github.com/Knifethrower/DeviceHub).
