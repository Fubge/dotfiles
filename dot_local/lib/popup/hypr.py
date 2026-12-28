"""Hyprland's IPC socket: what hyprctl does, without starting a process
(~0.3 ms instead of ~15 ms)."""
import json
import os
import socket

SOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr",
                    os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")


def request(text):
    """"j/cursorpos", "eval ...": the answer as text, "" without Hyprland."""
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(2)
            s.connect(SOCK)
            s.sendall(text.encode())
            data = b""
            while chunk := s.recv(65536):
                data += chunk
        return data.decode()
    except OSError:
        return ""


def read(text, default=None):
    """The answer to a "j/..." request, parsed."""
    try:
        return json.loads(request(text))
    except ValueError:
        return default


def option(name, default):
    d = read("j/getoption " + name, {})
    for key in ("int", "float", "str", "bool"):
        if key in d:
            return d[key]
    return default
