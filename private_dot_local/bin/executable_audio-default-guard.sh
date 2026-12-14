#!/usr/bin/env bash
# Reassert the intended PipeWire defaults at session start.
#
# WirePlumber persists whichever default sink/source it last had (state file
# ~/.local/state/wireplumber/default-nodes), and that persisted value overrides
# wireplumber.settings from 51-audio-routing.conf. When the default drifts to the
# hardware card, every app plays straight to it, the system-audio loopback stays
# empty, and anything recorded from system-audio.monitor is digital silence.
# Cheap check: pactl get-default-sink must answer system-audio.
trap 'echo "Error on line $LINENO: $BASH_COMMAND" >&2' ERR
set -Eeuo pipefail

want_sink=system-audio
want_source=mic

# PipeWire may still be coming up when the session starts.
for _ in $(seq 1 30); do
    pactl info >/dev/null 2>&1 && break
    sleep 1
done

cur_sink=$(pactl get-default-sink)
if [ "$cur_sink" != "$want_sink" ]; then
    echo "default sink was '$cur_sink', restoring '$want_sink'"
    pactl set-default-sink "$want_sink"
fi

cur_source=$(pactl get-default-source)
if [ "$cur_source" != "$want_source" ]; then
    echo "default source was '$cur_source', restoring '$want_source'"
    pactl set-default-source "$want_source"
fi
