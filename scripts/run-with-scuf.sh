#!/bin/zsh
set -euo pipefail

if (( $# == 0 )); then
  print -u2 "usage: $0 /path/to/game [arguments...]"
  exit 64
fi

SCRIPT_DIR=${0:A:h}
PROJECT_DIR=${SCRIPT_DIR:h}
CALIBRATION="$PROJECT_DIR/Config/sdl-calibration.json"
SCUFCTL="$PROJECT_DIR/.build/debug/scufctl"

if [[ -f "$CALIBRATION" && -x "$SCUFCTL" ]]; then
  export SDL_GAMECONTROLLERCONFIG=$("$SCUFCTL" sdl-mapping "$CALIBRATION")
else
  export SDL_GAMECONTROLLERCONFIG="03000000952e00004d43000000010000,SCUF Envision Pro,a:b1,b:b2,x:b3,y:b0,back:b6,guide:b10,start:b7,leftstick:b8,rightstick:b9,leftshoulder:b4,rightshoulder:b5,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5,platform:Mac OS X,"
fi
exec "$@"
