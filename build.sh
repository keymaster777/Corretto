#!/usr/bin/env bash
# Builds Corretto's releases from the Godot project and port/:
#
#   ./build.sh                 both
#   ./build.sh portmaster      build/corretto.zip: Corretto.sh + corretto/
#   ./build.sh spruce          build/spruce/Corretto/: a spruce app folder,
#                              copied over /mnt/SDCARD/App/Corretto
#
#   GODOT    the editor to export with; defaults to SongoDevKit's Linux editor
#   RUNTIME  spruce only: a Godot 4.3 SBC arm64 export template to run
#            Corretto with; defaults to SongoDevKit's songodot-template-sbc
#
# Corretto only uses stock Godot 4.3, so any 4.3 editor exports it. Under
# PortMaster it runs on PortMaster's own godot_4.3 runtime; spruce has no
# PortMaster, so the spruce app ships a runtime, like Songo #5's.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVKIT="$ROOT/../SongoDevKit/out"
GODOT="${GODOT:-$DEVKIT/editor/linux_x86/godot.linuxbsd.editor.x86_64.llvm}"
RUNTIME="${RUNTIME:-$DEVKIT/components/songodot-template-sbc/godot.sbc.template_release.arm64.llvm}"
BUILD="$ROOT/build"

TARGETS=("$@")
[ ${#TARGETS[@]} -gt 0 ] || TARGETS=(portmaster spruce)
for t in "${TARGETS[@]}"; do
    case "$t" in
        portmaster | spruce) ;;
        *) echo "!! Unknown target '$t' (portmaster, spruce)" >&2; exit 1 ;;
    esac
done

[ -x "$GODOT" ] || { echo "!! No Godot editor at $GODOT (set GODOT)" >&2; exit 1; }
if [[ " ${TARGETS[*]} " == *" spruce "* ]]; then
    [ -f "$RUNTIME" ] || { echo "!! No SBC runtime at $RUNTIME (set RUNTIME)" >&2; exit 1; }
fi

# stage_port DIR: port/ into DIR with corretto.pck exported into DIR/corretto.
# Device-side files (data/, conf/, log.txt) are left out in case they were
# copied back off a device.
stage_port() {
    rm -rf "$1"
    mkdir -p "$1"
    rsync -a --exclude=/data --exclude=/conf --exclude=/log.txt "$ROOT/port/" "$1/"
    echo ">> Exporting corretto.pck"
    "$GODOT" --headless --path "$ROOT/project" --export-pack "Linux" "$1/corretto/corretto.pck"
    [ -s "$1/corretto/corretto.pck" ] || { echo "!! Export failed" >&2; exit 1; }
    chmod +x "$1/Corretto.sh" "$1/corretto/corretto_logger.sh"
}

build_portmaster() {
    local stage="$BUILD/stage"
    stage_port "$stage"
    rm -f "$BUILD/corretto.zip"
    # Python's zipfile rather than zip, which isn't always installed; it keeps
    # the scripts' executable bits
    python3 -I - "$stage" "$BUILD/corretto.zip" <<'PY'
import os, sys, zipfile
stage, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for top in ("Corretto.sh", "corretto"):
        path = os.path.join(stage, top)
        files = [path] if os.path.isfile(path) else sorted(
            os.path.join(d, f) for d, _, fs in os.walk(path) for f in fs)
        for f in files:
            z.write(f, os.path.relpath(f, stage))
            print("  " + os.path.relpath(f, stage))
PY
    echo ">> $BUILD/corretto.zip"
}

# The PortMaster port's corretto/, plus the runtime, in a Corretto folder with
# spruce's config.json, launch.sh and icon. Not zipped, like Songo #5's.
build_spruce() {
    local stage="$BUILD/spruce_stage" app="$BUILD/spruce/Corretto"
    stage_port "$stage"
    rm -rf "$app"
    mkdir -p "$app"
    cp -a "$stage/corretto" "$app/"
    # PortMaster's metadata and gptokeyb mapping, unused under spruce
    rm -f "$app/corretto/port.json" "$app/corretto/gameinfo.xml" \
        "$app/corretto/screenshot.png" "$app/corretto/corretto.gptk"

    # The runtime, under the name launch.sh runs
    local name
    name="$(sed -n 's/^runtime="\(.*\)"$/\1/p' "$ROOT/spruce/launch.sh" | head -n1)"
    [ -n "$name" ] || { echo "!! No runtime=\"...\" in spruce/launch.sh" >&2; exit 1; }
    echo ">> Adding the runtime -> corretto/runtime/$name"
    install -D -m 755 "$RUNTIME" "$app/corretto/runtime/$name"

    cp -a "$ROOT/spruce/config.json" "$ROOT/spruce/launch.sh" "$ROOT/spruce/corretto.png" "$app/"
    chmod +x "$app/launch.sh"
    rm -rf "$stage"
    echo ">> $app ($(du -sh "$app" | cut -f1))"
}

for t in "${TARGETS[@]}"; do
    "build_$t"
done
