#!/bin/bash
trap 'echo "Error on line $LINENO: $BASH_COMMAND" >&2' ERR
set -Eeuo pipefail

# plocate's updatedb reads /etc/updatedb.conf declaratively: redefining a
# variable is a hard error ("variable 'PRUNEPATHS' was already defined", exit 1),
# which is why a stray PRUNEPATHS="$PRUNEPATHS ..." line makes
# plocate-updatedb.service fail every night. Fold those extra paths into the
# single PRUNEPATHS assignment instead.

CONF=${1:-/etc/updatedb.conf}

[ -f "$CONF" ] || exit 0

# Root is needed only to write /etc; running against a copy needs no sudo.
if [ "$CONF" = "/etc/updatedb.conf" ] && [ "$(id -u)" -ne 0 ]; then
    sudo "$0" "$@"
    exit $?
fi

python3 - "$CONF" <<'PY'
import re
import sys

path = sys.argv[1]
lines = open(path).read().splitlines(True)

stray_re = re.compile(r'^\s*PRUNEPATHS\s*=\s*"?\$PRUNEPATHS\s*(.*?)"?\s*$')
base_re = re.compile(r'^(\s*PRUNEPATHS\s*=\s*)"(.*?)"\s*$')

extra = []
kept = []
for line in lines:
    stripped = line.rstrip("\n")
    m = stray_re.match(stripped)
    if m:
        extra.append(m.group(1).strip())
        continue
    kept.append(line)

if not extra:
    sys.exit(0)

out = []
folded = False
for line in kept:
    if not folded:
        m = base_re.match(line.rstrip("\n"))
        if m:
            folded = True
            merged = " ".join([m.group(2).strip()] + extra).strip()
            out.append('%s"%s"\n' % (m.group(1), merged))
            continue
    out.append(line)

new = "".join(out)
if new != "".join(lines):
    open(path, "w").write(new)
    print("updatedb.conf: folded %d stray PRUNEPATHS line(s) into one" % len(extra))
PY
