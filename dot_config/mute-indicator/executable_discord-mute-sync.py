#!/usr/bin/env python3
"""Keep Discord's tray Mute toggle in step with the global mic mute state.

The global mute is the mute state of the virtual source "mic" (the loopback
Discord captures as its default input). Discord owns its own mute flag, exposed
only through its StatusNotifierItem tray menu: the dbusmenu item labelled
"Mute" has toggle-type "checkmark" and toggle-state 0 (unmuted) or 1 (muted).
Clicking that item (dbusmenu Event "clicked") is exactly Discord's Ctrl+Shift+M
self-mute toggle.

Invoked by handle-mute-events.sh only when the mic source mute state actually
changes (keyboard mute/unmute events). There is no polling or startup sync, and
unrelated source changes do not resync, so clicking Discord's own tray Mute
toggle can intentionally desync until the next mute-key press. Serialised with
flock against overlapping event calls.
"""

import fcntl
import os
import re
import subprocess

from gi.repository import Gio, GLib

WATCHER_BUS = "org.kde.StatusNotifierWatcher"
WATCHER_PATH = "/StatusNotifierWatcher"
WATCHER_IFACE = "org.kde.StatusNotifierWatcher"
PROPS_IFACE = "org.freedesktop.DBus.Properties"
ITEM_IFACE = "org.kde.StatusNotifierItem"
MENU_IFACE = "com.canonical.dbusmenu"
TIMEOUT_MS = 2000
ITEM_RE = re.compile(r"^org\.freedesktop\.StatusNotifierItem-(\d+)-\d*/")
MUTE_LABELS = ("Mute", "Unmute")


def mic_muted():
    out = subprocess.run(
        ["pactl", "get-source-mute", "mic"],
        capture_output=True, text=True, timeout=2, check=False,
    )
    return out.returncode == 0 and "Mute: yes" in out.stdout


def prop_get(conn, bus, path, iface, name):
    reply = conn.call_sync(
        bus, path, PROPS_IFACE, "Get",
        GLib.Variant("(ss)", (iface, name)),
        GLib.VariantType.new("(v)"),
        Gio.DBusCallFlags.NONE, TIMEOUT_MS, None,
    )
    return reply.get_child_value(0).get_variant().unpack()


def prop_of(node, name):
    """Read a property from an (i a{sv} av) layout node."""
    props = node.get_child_value(1)
    val = props.lookup_value(name)
    if val is None:
        return None
    if val.get_type_string() == "v":
        val = val.get_variant()
    return val.unpack()


def iter_menu(node):
    """Yield every layout node, descending into submenus."""
    yield node
    children = node.get_child_value(2)
    for i in range(children.n_children()):
        child = children.get_child_value(i)
        if child.get_type_string() == "v":
            child = child.get_variant()
        yield from iter_menu(child)


def is_discord(pid):
    try:
        with open(f"/proc/{pid}/comm") as f:
            return f.read().strip().lower() == "discord"
    except OSError:
        return False


def click_item(conn, bus, menu_path, item_id):
    conn.call_sync(
        bus, menu_path, MENU_IFACE, "Event",
        GLib.Variant(
            "(isvu)",
            (item_id, "clicked", GLib.Variant("v", GLib.Variant("a{sv}", {})), 0),
        ),
        GLib.VariantType.new("()"),
        Gio.DBusCallFlags.NONE, TIMEOUT_MS, None,
    )


def sync():
    muted = mic_muted()
    desired = 1 if muted else 0
    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)

    try:
        registered = prop_get(
            conn, WATCHER_BUS, WATCHER_PATH, WATCHER_IFACE,
            "RegisteredStatusNotifierItems",
        )
    except GLib.Error:
        return 0

    changed = False
    for entry in registered or []:
        m = ITEM_RE.match(entry)
        if not m or not is_discord(int(m.group(1))):
            continue
        bus, obj_path = entry.split("/", 1)
        obj_path = "/" + obj_path
        try:
            menu_path = prop_get(conn, bus, obj_path, ITEM_IFACE, "Menu")
            if not menu_path:
                continue
            reply = conn.call_sync(
                bus, menu_path, MENU_IFACE, "GetLayout",
                GLib.Variant("(iias)", (0, 3, ["label", "toggle-type", "toggle-state"])),
                GLib.VariantType.new("(u(ia{sv}av))"),
                Gio.DBusCallFlags.NONE, TIMEOUT_MS, None,
            )
        except GLib.Error:
            continue

        root = reply.get_child_value(1)
        for node in iter_menu(root):
            label = prop_of(node, "label")
            toggle_type = prop_of(node, "toggle-type")
            state = prop_of(node, "toggle-state")
            if label not in MUTE_LABELS or toggle_type != "checkmark" or state is None:
                continue
            if int(state) == desired:
                continue
            item_id = node.get_child_value(0).unpack()
            try:
                click_item(conn, bus, menu_path, item_id)
                print(f"Discord tray Mute set to {desired} (global mic mute={muted})", flush=True)
                changed = True
            except GLib.Error as exc:
                print(f"discord-mute-sync: click failed: {exc}", flush=True)
            break
    return changed


def main():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    lock_path = os.path.join(runtime_dir, "discord-mute-sync.lock")
    with open(lock_path, "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        sync()


if __name__ == "__main__":
    main()
