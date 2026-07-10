#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_DIR=${SCRIPT_DIR:h}
PROBE=/tmp/scuf-gfn-sdl-probe
CALIBRATION="$PROJECT_DIR/Config/sdl-calibration.json"
SCUFCTL="$PROJECT_DIR/.build/debug/scufctl"

clang "$PROJECT_DIR/Tools/gfn_sdl_probe.c" -o "$PROBE"

if [[ -f "$CALIBRATION" && -x "$SCUFCTL" ]]; then
  export SDL_GAMECONTROLLERCONFIG=$("$SCUFCTL" sdl-mapping "$CALIBRATION")
fi

exec "$PROBE"
