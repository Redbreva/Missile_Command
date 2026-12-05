#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Missile_Command/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${MISSILE_COMMAND_BUILD_DIR:-$HOME/Developer/Builds/Missile_Command}/.build" "$@"
