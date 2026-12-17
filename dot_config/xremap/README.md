# xremap

Per-application keyboard remapping on Niri Wayland. Sits after Kanata in the
input chain:

```
Physical keyboard -> Kanata -> xremap -> Niri
```

## Setup

Install with Niri support (required for app-specific remapping):

```bash
cargo install xremap --features niri
```

Then enable the systemd user service:

```bash
chezmoi apply
systemctl --user enable --now xremap.service
```

## Device Selection

xremap grabs ALL keyboards (no `--device` filter) so device names/event numbers
never break on Bluetooth reconnects. App-specific rules are application-scoped
(`application.only` / `application.not` / window title). The one unscoped
`keymap` entry is the Go60 top-row mic keys F23/F24, which launch idempotent
`pactl set-source-mute mic 1/0` commands and match even when Ctrl/Shift/Alt/
Super are held; they never fire on ordinary keyboards.

## App Names

xremap matches apps by their window/app name as reported by Niri's toplevel
management protocol. To discover the exact names your apps report, run xremap
with debug logging:

```bash
# Temporarily stop the service, run with debug, then restart
systemctl --user stop xremap.service
RUST_LOG=debug /home/mg/.cargo/bin/xremap ~/.config/xremap/config.yml (add --watch=config,device for hot-reload and hot-plug)
# Switch between your apps in the background, then Ctrl+C
systemctl --user start xremap.service
```

Common Niri app names (verify with debug output above):
- `Kitty`
- `Zed`
- `Firefox`
- `Google-chrome`
- `org.wezfurlong.wezterm` (wezterm)
- `zen-browser-bin` (Zen)

## Config

Config is at `~/.config/xremap/config.yml`. It supports:
- `modmap` - always-on key remapping
- `keymap` - combo-based remapping, can be scoped per-app. Includes global Go60 F23/F24 launch entries (mute/unmute) that match regardless of held modifiers; requires `--allow-launch true` in xremap.service
- `application.only` / `application.not` - restrict remaps to specific apps

See `config.yml` for the current rules and the xremap README for full syntax.
