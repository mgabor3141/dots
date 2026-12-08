# Dependencies: niri (niri msg), noctalia (noctalia msg)

# Set niri colors — validate to prevent unparseable config from crashing niri
hex6='^#[0-9a-fA-F]{6}$'
int='^[0-9]+$'
if ! [[ "$GRADIENT_FROM" =~ $hex6 && "$GRADIENT_TO" =~ $hex6 && "$GRADIENT_ANGLE" =~ $int ]]; then
  echo "Refusing to write colors-niri.kdl: invalid values — from=$GRADIENT_FROM to=$GRADIENT_TO angle=$GRADIENT_ANGLE" >&2
  exit 1
fi

write_atomic "$CACHE_DIR/colors-niri.kdl" <<EOF
layout {
  focus-ring {
      active-gradient from="$GRADIENT_FROM" to="$GRADIENT_TO" angle=$GRADIENT_ANGLE in="oklab"
  }

  insert-hint {
      gradient from="${GRADIENT_FROM}80" to="${GRADIENT_TO}80" angle=$GRADIENT_ANGLE in="oklab"
  }
}
EOF

# noctalia 5 renamed the CLI: `qs -c noctalia-shell ipc call wallpaper set` is
# `noctalia msg wallpaper-set <connector> <path>` (note the argument order).
# The Quickshell-based v4 shell is gone, so there is no `qs` fallback any more.
if ! command -v noctalia >/dev/null 2>&1; then
  echo "No noctalia CLI on PATH; cannot set the wallpaper" >&2
  exit 1
fi

niri msg -j outputs | jq -r 'keys[]' | while read -r MONITOR; do
  noctalia msg wallpaper-set "$MONITOR" "$IMAGE" || echo "noctalia wallpaper-set failed for $MONITOR" >&2
done
