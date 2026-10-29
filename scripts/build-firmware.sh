#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
variant=${1:-simple}
case "$variant" in
    simple) switches=0 ;;
    switched) switches=1 ;;
    *) printf 'Usage: %s simple|switched\n' "$0" >&2; exit 2 ;;
esac
cli=${ARDUINO_CLI:-arduino-cli}
# ARDUINO_CONFIG_FILE can select an isolated CLI installation without changing user settings.
if [ -n "${ARDUINO_CONFIG_FILE:-}" ]; then
    set -- --config-file "$ARDUINO_CONFIG_FILE"
else
    set --
fi
"$cli" compile "$@" --fqbn rp2040:rp2040:rpipico \
    --build-property "compiler.cpp.extra_flags=-DFAN_POWER_SWITCHES=$switches" \
    --build-path "$PWD/.build/firmware/$variant" \
    --output-dir "$PWD/dist/firmware/$variant" \
    firmware/dual_fan_controller
