# Dependencies: qs, noctalia

# Set waybar colors
write_atomic "$CACHE_DIR/colors.css" <<EOF
@define-color highlight $GRADIENT_FROM;
EOF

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
niri msg -j outputs | jq -r 'keys[]' | while read -r MONITOR; do
  if command -v noctalia >/dev/null 2>&1; then
    noctalia msg wallpaper-set "$MONITOR" "$IMAGE" || echo "noctalia wallpaper-set failed for $MONITOR" >&2
  elif command -v qs >/dev/null 2>&1; then
    qs -c noctalia-shell ipc call wallpaper set "$IMAGE" "$MONITOR"
  else
    echo "No noctalia CLI (noctalia/qs) found; cannot set the wallpaper" >&2
  fi
done
