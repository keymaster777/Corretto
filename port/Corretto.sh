#!/bin/bash
# PORTMASTER: corretto.zip, Corretto.sh

# PortMaster preamble
XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi
source $controlfolder/control.txt
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"

get_controls

# Adjust these to your paths and desired godot version
GAMEDIR=/$directory/ports/corretto
godot_runtime="godot_4.3"
godot_executable="godot43.$DEVICE_ARCH"
pck_filename="corretto.pck"
gptk_filename="corretto.gptk"

# Logging
> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1

# Create directory for save files
CONFDIR="$GAMEDIR/conf/"
$ESUDO mkdir -p "${CONFDIR}"

# Background logger: records a session of battery, power, CPU, thermal and
# memory samples into data/sessions/. It runs in its own session, outside
# Weston, so it keeps going after Corretto quits; Corretto reads what it logged
# on the next launch. Sessions are started from Corretto's sidebar; this only
# starts the very first one (and converts a log from before sessions). The
# logger itself makes sure only one runs.
DATADIR="$GAMEDIR/data"
LOGGER="$GAMEDIR/corretto_logger.sh"
mkdir -p "$DATADIR" 2>/dev/null || $ESUDO mkdir -p "$DATADIR"
touch "$DATADIR/app_open" 2>/dev/null || $ESUDO touch "$DATADIR/app_open"
if [ ! -d "$DATADIR/sessions" ] || [ -f "$DATADIR/samples.csv" ]; then
  if command -v setsid >/dev/null 2>&1; then
    setsid sh "$LOGGER" "$DATADIR" </dev/null >/dev/null 2>&1 &
  else
    nohup sh "$LOGGER" "$DATADIR" </dev/null >/dev/null 2>&1 &
  fi
fi

# Mount Weston runtime
weston_dir=/tmp/weston
$ESUDO mkdir -p "${weston_dir}"
weston_runtime="weston_pkg_0.2"
if [ ! -f "$controlfolder/libs/${weston_runtime}.squashfs" ]; then
  if [ ! -f "$controlfolder/harbourmaster" ]; then
    pm_message "This port requires the latest PortMaster to run, please go to https://portmaster.games/ for more info."
    sleep 5
    exit 1
  fi
  $ESUDO $controlfolder/harbourmaster --quiet --no-check runtime_check "${weston_runtime}.squashfs"
fi
if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "${weston_dir}"
fi
$ESUDO mount "$controlfolder/libs/${weston_runtime}.squashfs" "${weston_dir}"

# Mount Godot runtime
godot_dir=/tmp/godot
$ESUDO mkdir -p "${godot_dir}"
if [ ! -f "$controlfolder/libs/${godot_runtime}.squashfs" ]; then
  if [ ! -f "$controlfolder/harbourmaster" ]; then
    pm_message "This port requires the latest PortMaster to run, please go to https://portmaster.games/ for more info."
    sleep 5
    exit 1
  fi
  $ESUDO $controlfolder/harbourmaster --quiet --no-check runtime_check "${godot_runtime}.squashfs"
fi
if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "${godot_dir}"
fi
$ESUDO mount "$controlfolder/libs/${godot_runtime}.squashfs" "${godot_dir}"

cd $GAMEDIR
# gptokeyb maps the buttons to the keys Corretto reads (corretto.gptk); Select+Start quits
$GPTOKEYB "$godot_executable" -c "$GAMEDIR/$gptk_filename" &
pm_platform_helper "$godot_dir/$godot_executable"

# Start Westonpack and Godot
# CORRETTO_DATA / CORRETTO_LOGGER tell Corretto where the samples and the logger are.
# LD_PRELOAD is put here because Godot runtime links against libEGL.so, and crusty is interfering with that on some systems.
$ESUDO env $weston_dir/westonwrap.sh headless noop kiosk crusty_x11egl \
LD_PRELOAD= XDG_DATA_HOME=$CONFDIR \
CORRETTO_DATA="$DATADIR" CORRETTO_LOGGER="$LOGGER" \
$godot_dir/$godot_executable \
--resolution ${DISPLAY_WIDTH}x${DISPLAY_HEIGHT} -f \
--rendering-driver opengl3_es --audio-driver ALSA --main-pack "$GAMEDIR/$pck_filename"

# Clean up after ourselves. The logger is left running on purpose.
rm -f "$DATADIR/app_open" 2>/dev/null || $ESUDO rm -f "$DATADIR/app_open"
$ESUDO $weston_dir/westonwrap.sh cleanup
if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "${weston_dir}"
    $ESUDO umount "${godot_dir}"
fi
pm_finish
