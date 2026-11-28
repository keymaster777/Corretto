#!/usr/bin/env bash
# Builds the PortMaster port: exports the Godot project to corretto.pck and
# zips it with the launcher and port files as build/corretto.zip.
#
#   ./build.sh            GODOT defaults to the SongoDevKit Linux editor
#   GODOT=/path/to/godot ./build.sh
#
# Corretto runs on PortMaster's own godot_4.3 runtime, so it only uses stock
# Godot 4.3: any 4.3 editor exports it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT="${GODOT:-$ROOT/../SongoDevKit/out/editor/linux_x86/godot.linuxbsd.editor.x86_64.llvm}"
BUILD="$ROOT/build"
STAGE="$BUILD/stage"

[ -x "$GODOT" ] || { echo "!! No Godot editor at $GODOT (set GODOT)" >&2; exit 1; }

rm -rf "$STAGE"
mkdir -p "$STAGE"
# Device-side files (data/, conf/, log.txt) are left out in case they were
# copied back off a device
rsync -a --exclude=/data --exclude=/conf --exclude=/log.txt "$ROOT/port/" "$STAGE/"

echo ">> Exporting corretto.pck"
"$GODOT" --headless --path "$ROOT/project" --export-pack "Linux" "$STAGE/corretto/corretto.pck"
[ -s "$STAGE/corretto/corretto.pck" ] || { echo "!! Export failed" >&2; exit 1; }

chmod +x "$STAGE/Corretto.sh" "$STAGE/corretto/corretto_logger.sh"
rm -f "$BUILD/corretto.zip"
# Python's zipfile rather than zip, which isn't always installed; it keeps
# the scripts' executable bits
python3 -I - "$STAGE" "$BUILD/corretto.zip" <<'PY'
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
