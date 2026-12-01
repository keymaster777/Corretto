#!/bin/bash
# Corretto for spruce: App/Corretto/launch.sh, run by spruce's menu (config.json).
# The same corretto/ port as the PortMaster release, launched without
# PortMaster: no Weston, no gptokeyb, and its own Godot 4.3 SBC runtime in
# corretto/runtime/ in place of PortMaster's godot_4.3. Corretto reads the pad
# itself (CORRETTO_INPUT=joypad).

. /mnt/SDCARD/spruce/scripts/helperFunctions.sh

# spruce sets its performance CPU mode to launch an app. Stay in it while
# Corretto boots and only then drop to smart, so the readings are closer to
# normal use. Does nothing if Corretto has already exited, so it can't override
# the CPU mode of whatever runs next.
SMART_DELAY_SEC=5
( sleep "$SMART_DELAY_SEC"; kill -0 "$$" 2>/dev/null && set_smart ) </dev/null >/dev/null 2>&1 &

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GAMEDIR="$SCRIPT_DIR/corretto"

runtime="godot_sbc_4_3"
pck_filename="corretto.pck"

# Logging. Process substitution needs /dev/fd, which BaseOS on the Anbernic XX
# line doesn't have: fall back to a plain redirect.
> "$GAMEDIR/log.txt"
if [ -e /dev/fd ]; then
	exec > >(tee "$GAMEDIR/log.txt") 2>&1
else
	exec >> "$GAMEDIR/log.txt" 2>&1
fi
echo "spruce platform: ${PLATFORM}"

# Create directory for save files
CONFDIR="$GAMEDIR/conf/"
mkdir -p "${CONFDIR}"

# Background logger: records a session of battery, power, CPU, thermal and
# memory samples into data/sessions/. Nothing starts it here: Corretto starts
# it from New Session in the sidebar, in its own session, so it keeps going
# after Corretto quits; Corretto reads what it logged on the next launch.
DATADIR="$GAMEDIR/data"
LOGGER="$GAMEDIR/corretto_logger.sh"
mkdir -p "$DATADIR"
touch "$DATADIR/app_open"

cd "$GAMEDIR"

# The Anbernic XX line isn't in SDL's built-in mapping database (every H700
# model reports the same GUID as "ANBERNIC-keys"), so spruce's cfg carries the
# map. Positional, as the runtime speaks SDL's vocabulary where "a" is the
# South button, matching spruce's other apps.
case "$PLATFORM" in
	"Anbernic"*) export_sdl_gamecontroller_map positional ;;
esac

# CORRETTO_DATA / CORRETTO_LOGGER tell Corretto where the samples and the
# logger are; CORRETTO_INPUT=joypad has it map the pad itself.
export XDG_DATA_HOME="$CONFDIR"
export CORRETTO_DATA="$DATADIR"
export CORRETTO_LOGGER="$LOGGER"
export CORRETTO_INPUT=joypad

# On KMSDRM only: rotates touch input on GLES3 (the picture is left alone).
# Devices without touch are unaffected
export SONGODOT_KMSDRM_ROTATION="270"

# Compatibility on GLES3, which the SBC runtime's "opengl3" driver creates. Its
# "opengl3_es" sets up no GL context and segfaults.
"$GAMEDIR/runtime/$runtime" --rendering-method gl_compatibility --rendering-driver opengl3 \
	--main-pack "$GAMEDIR/$pck_filename"

# Clean up after ourselves. The logger is left running on purpose.
rm -f "$DATADIR/app_open"
