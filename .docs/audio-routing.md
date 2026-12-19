# Audio Routing

PipeWire/WirePlumber setup with Focusrite Scarlett 8i6 USB Gen 3, supporting separate comms audio and MacBook integration via the Scarlett's hardware mixer.

## Architecture

```
┌─────────────┐       USB (direct, always on)       ┌──────────────┐
│  Linux PC   │────────────────────────────────────→ │  Scarlett    │
│             │       PCM 1–6 in/out                 │  8i6 USB     │
└──────┬──────┘                                      │              │
       │ DP/HDMI                                     │  HP1 ──→ 🎧  │
       │                                             │              │
┌──────┴──────┐       3.5mm jack                     │  Line In     │
│  M32U       │─────────────────────────────────────→│  3/4         │
│  Monitor    │       (audio from active input)      │              │
│  (KVM)      │                                      │  HP2 ──→ ┐   │
└──────┬──────┘                                      └──────────┼───┘
       │ USB-C (video + KVM hub)                                │
       │                                              RCA cable │
┌──────┴──────┐       KVM USB hub                    ┌──────────┴───┐
│  MacBook    │╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌→ │  Behringer   │
│             │       (only when KVM = MacBook)       │  UCA         │
└─────────────┘                                      └──────────────┘
```

**Key design:** The Scarlett is direct-connected to the Linux PC (not on the KVM). This eliminates USB bounce issues and xHCI deadlock risk. MacBook audio reaches the Scarlett via the monitor's headphone jack → analogue inputs.

## PipeWire virtual sinks and mic loopback

Defined declaratively in `~/.config/pipewire/pipewire.conf.d/10-virtual-sinks.conf` using `libpipewire-module-loopback`.

| Node | Type | Purpose |
|------|------|---------|
| `system-audio` | Sink | All apps (default sink) |
| `comms` | Sink | Discord/comms (via stream-restore) |
| `mic` | Source | Loopback from Scarlett (default source); mute hotkey mutes this |

## Mic mute

```
Scarlett mic → [mic loopback] → apps (default source)
                  ↑ mute here
Scarlett mic → handy (direct, bypasses mute)
```

**Mute hotkey** (XF86AudioMicMute, or F23/F24 from the Go60): the Go60 sends F23 (mute) and F24 (unmute).
These are handled by `xremap`'s global `keymap` via `launch` actions (`pactl set-source-mute mic 1/0`),
which match even when modifiers are held; the matched key is suppressed, so holding Shift/Ctrl/Alt/Super
while pressing mute still works and cannot double-trigger with the bare-key niri fallback binds. On Linux
the keyboard's own top-row mic key works this way (macOS still maps F13 to Hyper+M in hammerspoon).

**Handy bypass**: The `mute-events-handler` watches for handy's capture stream and rewires it directly to the raw Scarlett via `pw-link`. WirePlumber's policy engine can't resolve raw hardware as a stream target (find-defined-target consistently fails to match SiLinkable nodes), so we bypass it at the PipeWire graph level.

**Discord tray sync**: Discord has its own tray "Mute" toggle, visible only through its
StatusNotifierItem dbusmenu. `handle-mute-events.sh` invokes `discord-mute-sync.py` only
when the `mic` source mute actually changes (the Go60 mute/unmute hotkeys change it).
There is deliberately no startup sync, no polling, and unrelated source changes do not
resync: clicking Discord's own Mute toggle lets Discord intentionally desync from the
mic state until the next mute-key press. The script reads Discord's "Mute" toggle-state
and clicks it only when it disagrees with `mic` mute; Discord's Deafen flag is never
touched.

## Scarlett hardware mixer

Configured via `alsa-scarlett-gui` or `amixer -c USB`. The internal mixer combines Linux PCM + MacBook analogue input:

```
Mixer Inputs:
  01 = Analogue 3   (MacBook L, via monitor headphone jack)
  02 = Analogue 4   (MacBook R, via monitor headphone jack)
  03 = PCM 1        (Linux L)
  04 = PCM 2        (Linux R)
  08 = Analogue 1   (mic)

Mix A = Input 01 + Input 03  →  Analogue Output 01 (HP1 L) + S/PDIF Out 1
Mix B = Input 02 + Input 04  →  Analogue Output 02 (HP1 R) + S/PDIF Out 2
Mix H                        →  Analogue Output 03/04 (HP2, return to MacBook)
```

Full ALSA mixer state saved in `.docs/scarlett-mixer.state` (load via `alsa-scarlett-gui` import or `alsactl restore -f`). Runtime state persisted with `sudo alsactl store USB`.

## WirePlumber config

`~/.config/wireplumber/wireplumber.conf.d/51-audio-routing.conf`:
- Sets `system-audio` as the default configured sink
- Sets `mic` (loopback) as the default configured source
- Disables unused devices: Behringer UCA, NVIDIA HDMI/DP
- Deprioritizes Sunshine sinks (`priority.session = 0`)

Discord routing to `comms` is persisted via stream-restore in `~/.local/state/wireplumber/stream-properties`.

## Sunshine streaming

Sunshine creates `sink-sunshine-stereo` and sets it as default. Apps follow the default there. `~/.local/bin/sunshine-audio-fix` restores `system-audio` as default when the session ends.

## MacBook integration

When the KVM switches to the MacBook:
- MacBook audio → USB-C → monitor → 3.5mm headphone jack → Scarlett Line In 3/4
- Scarlett hardware mixer combines it with Linux PCM in Mix A/B → HP1
- Behringer UCA (on KVM hub) provides mic return: Scarlett HP2 → RCA → Behringer → MacBook

When KVM is on Linux: MacBook audio doesn't flow (monitor jack follows active input). Linux audio works normally.

## Volume control

Per-sink volume available in pwvucontrol or via CLI:

```sh
wpctl set-volume system-audio 0.8   # games/music
wpctl set-volume comms 1.0          # comms
```

## Troubleshooting

```sh
# Check routing
wpctl status

# Check links
pw-link -l

# Reset default sink
pactl set-default-sink system-audio
# ...and check it stuck: the persisted default in
# ~/.local/state/wireplumber/default-nodes overrides 51-audio-routing.conf, so a
# drifted default survives reboots. audio-default-guard.service (niri.service.wants)
# reasserts system-audio/mic and restores the mic source to 100% if its persisted
# volume is 0% (0% makes the mic loopback digital silence even while unmuted).
pactl get-default-sink

# Silent system-audio track in a gpu-screen-recorder clip: the sink is IDLE and
# nothing plays into it (check "pactl list short sinks" and "pactl list short
# sink-inputs"), which means apps went to the hardware card instead.

# An app pinned to the hardware sink by stream-restore carries a "target" entry in
# ~/.local/state/wireplumber/stream-properties. Move it while it is playing
# (pactl move-sink-input <index> system-audio); WirePlumber then drops the pin.

# If Discord isn't on comms, play audio and move it manually:
pactl list sink-inputs short | grep -i chromium
pactl move-sink-input <index> comms
# Persists via stream-restore
```
