"""How a notification looks as data (notifications-backend.py): which glyph and color
stand for an app, and its text cleaned up.

Apps get their real icon from the icon theme (NotifIcon.qml looks it up). System
messages (battery, Wi-Fi, volume...) and apps without an icon get a Nerd Font glyph
on a rounded square in a palette color instead.
"""
import html
import re

from i18n import T

# Nerd Font glyphs (Material Design), written as escapes: editors drop them
G = {
    "discord": "\U000F066F", "spotify": "\U000F04C7", "steam": "\U000F04D3",
    "gamepad": "\U000F0297", "robot": "\U000F06A9", "wifi": "\U000F05A9",
    "bluetooth": "\U000F00AF", "images": "\U000F02F9", "web": "\U000F059F",
    "youtube": "\U000F05C3", "volume": "\U000F057E", "brightness": "\U000F00DF",
    "battery": "\U000F0079", "mail": "\U000F01EE", "download": "\U000F01DA",
    "console": "\U000F018D", "package": "\U000F03D6", "message": "\U000F0369",
    "camera": "\U000F0100", "usb": "\U000F0553", "calendar": "\U000F00ED",
    "clock": "\U000F0954", "update": "\U000F06B0", "music": "\U000F075A",
    "lock": "\U000F033E", "keyboard": "\U000F030C", "cog": "\U000F0493",
    "bell": "\U000F009A", "bell-outline": "\U000F009C", "bell-off": "\U000F009B",
    "bell-sleep": "\U000F00A0", "bell-sleep-outline": "\U000F0A93",
    "bell-ring": "\U000F009E", "bell-badge": "\U000F116B", "alert": "\U000F0026", "close": "\U000F0156",
    "check": "\U000F05E0", "delete": "\U000F0A7A",
}
# (words in app name / desktop entry / icon name, glyph, palette color, system)
# first match wins; system = always the glyph (no app icon fits a battery
# warning), the others try the app's real icon first
APPS = [
    (("claude",), "robot", "accent", True),
    (("wi-fi", "wifi", "wireless", "network", "nm-applet"), "wifi", "blue", True),
    (("bluetooth", "blueman"), "bluetooth", "cyan", True),
    (("wallpaper",), "images", "yellow", True),
    (("volume", "audio", "sound", "pipewire", "pulse"), "volume", "accent", True),
    (("bright", "backlight"), "brightness", "yellow", True),
    (("battery", "upower", "power"), "battery", "green", True),
    (("gamemode",), "gamepad", "magenta", True),
    (("screenshot", "grim"), "camera", "cyan", True),
    (("usb", "udisk", "drive", "mount"), "usb", "cyan", True),
    (("timer", "clock", "alarm"), "clock", "yellow", True),
    (("lock",), "lock", "slate", True),
    (("update", "pacman", "package"), "package", "magenta", True),
    (("discord", "vesktop", "webcord"), "discord", "blue", False),
    (("spotify",), "spotify", "green", False),
    (("steam",), "steam", "cyan", False),
    (("game", "lutris", "heroic"), "gamepad", "magenta", False),
    (("youtube",), "youtube", "red", False),
    (("vivaldi", "firefox", "chrom", "browser", "web"), "web", "accent", False),
    (("mail", "thunderbird"), "mail", "blue", False),
    (("download", "transmission", "qbittorrent"), "download", "green", False),
    (("camera",), "camera", "cyan", False),
    (("calendar", "kalender"), "calendar", "blue", True),
    (("music", "mpd", "player"), "music", "green", False),
    (("terminal", "kitty", "console", "shell"), "console", "slate", False),
    (("message", "chat", "telegram", "signal", "element"), "message", "blue", False),
    (("settings", "config"), "cog", "slate", False),
]
# icon names apps send that say nothing about the app
GENERIC_ICONS = ("dialog-", "utilities-", "notification", "emblem-", "user-", "mail-",
                 "appointment-", "audio-", "battery", "network-", "media-", "preferences-")


def pick(app, entry="", icon=""):
    """Glyph, palette color and system flag for an app."""
    text = " ".join(n.lower() for n in (app, entry, icon) if n and not n.startswith("/"))
    for words, glyph, color, system in APPS:
        if any(w in text for w in words):
            return G[glyph], color, system
    return G["bell"], "accent", False


def body_markup(text):
    """The spec's small markup subset for Pango: keep <b> <i> <u>, links
    become their text, other tags go, everything else is escaped."""
    out = []
    for part in re.split(r"(<[^>]*>)", text):
        if re.fullmatch(r"</?[biu]>", part):
            out.append(part)
        elif not (part.startswith("<") and part.endswith(">")):
            out.append(html.escape(html.unescape(part), quote=False))
    return "".join(out).strip()


def tidy(app, summary, body, has_value):
    """No echoes: "Volume / Volume / 62 %" becomes the header plus the bar."""
    app_name = app or T("notif.fallback_app")
    if app_name.islower():                  # "discord" -> "Discord"
        app_name = app_name[0].upper() + app_name[1:]
    lines = [t for t in (summary.strip(), body.strip()) if t]
    if lines and lines[0].lower() == app_name.lower():
        lines.pop(0)
    if has_value:
        lines = [t for t in lines if not re.fullmatch(r"\d+\s*%?", t)]
    return app_name, (lines[0] if lines else ""), (lines[1] if len(lines) > 1 else "")
