"""Tells the slate shell when the keyboard light was changed with its key (Fn+Space):
the firmware does that alone, no key press arrives. The LED's brightness_hw_changed
file reports only the key, not the slider in the brightness menu.

Out: {"level": 1, "top": 2}, one line per key press. Ends when the shell closes its
standard input.
"""
import json
import os
import select
from pathlib import Path

led = next(Path("/sys/class/leds").glob("*kbd_backlight"), None)


def arm(fd):
    """sysfs only notifies again after a read; before the first key press there is
    nothing to read (ENODATA), which arms it just as well."""
    try:
        os.lseek(fd, 0, os.SEEK_SET)
        os.read(fd, 64)
    except OSError:
        pass


poll = select.poll()
poll.register(0, select.POLLIN | select.POLLHUP)
changed = None
try:
    changed = os.open(led / "brightness_hw_changed", os.O_RDONLY) if led else None
except OSError:
    pass            # this keyboard light does not report its key
if changed is not None:
    arm(changed)
    poll.register(changed, select.POLLPRI | select.POLLERR)
while True:
    for fd, _event in poll.poll():
        if fd == 0:
            if not os.read(0, 4096):
                raise SystemExit
            continue
        arm(fd)
        level, top = (int((led / name).read_text()) for name in ("brightness", "max_brightness"))
        print(json.dumps({"level": level, "top": top}), flush=True)
