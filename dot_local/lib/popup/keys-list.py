"""The shortcuts for the overview (menus/KeybindsMenu.qml, SUPER+H) as JSON:
{"system": [{"title", "rows": [{"text", "keys", "words"}]}], "nvim": [...]}

System: every bind of the running Hyprland that has a description. Neovim: the
mappings of the config, asked from Neovim itself (nvim-keys.lua), plus hand-picked
basics from the language file. In "keys" a "+ " joins keys held together, "" is a gap
between alternatives.
"""
import json
import os
import re
import subprocess

import hypr
from i18n import T

# Hyprland modmask bits, in the order they are shown
MODS = [(64, "SUPER"), (4, "CTRL"), (8, "ALT"), (1, "SHIFT")]
KEY_NAMES = {
    "mouse:272": T("keys.drag"), "mouse:273": T("keys.right_drag"),
    "mouse_down": T("keys.wheel_down"), "mouse_up": T("keys.wheel_up"),
    "space": T("keys.space"), "Return": "Enter", "Escape": "Esc",
    # arrows and workspaces: only the first bind of each set has a description
    "left": "← ↑ → ↓", "1": "1 … 0",
}


# binds by keycode (layout independent) have no key name
KEYCODES = {49: "^"}


NVIM_DUMP = os.path.expanduser("~/.local/lib/popup/nvim-keys.lua")
VIM_NAMES = {"cr": "Enter", "esc": "Esc", "bs": "⌫", "tab": "Tab", "space": T("keys.space"),
             "lt": "<", "bar": "|", "up": "↑", "down": "↓", "left": "←", "right": "→"}
VIM_MODS = {"c": "CTRL", "s": "SHIFT", "m": "ALT", "a": "ALT", "d": "SUPER"}


def vim_keys(lhs):
    """Vim notation -> steps to press one after the other, each a list of
    keys held together: "<C-w>d" -> [["CTRL", "W"], ["d"]], " sf" ->
    [["Leertaste"], ["s"], ["f"]]. Plain letters keep their case (G is not g)."""
    steps = []
    for tok in re.findall(r"<[^<>]+>|.", lhs):
        if tok == " ":
            steps.append([VIM_NAMES["space"]])
        elif len(tok) == 1:
            steps.append([tok])
        else:
            *mods, key = tok[1:-1].split("-") if tok != "<->" else ["-"]
            name = VIM_NAMES.get(key.lower(), key.upper() if len(key) == 1 and mods else key)
            steps.append([VIM_MODS.get(m.lower(), m) for m in mods] + [name])
    return steps


def nvim_maps():
    """The config's mappings with a description, from a headless Neovim
    (~30 ms). [] when Neovim or the config is not there."""
    try:
        out = subprocess.run(["nvim", "--headless", "-c", "luafile " + NVIM_DUMP, "-c", "q"],
                             capture_output=True, text=True, timeout=5).stdout
        return json.loads(out[out.index("["):])
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []


def nvim_group(m):
    """which card a mapping goes on"""
    lhs, desc, mode = m["lhs"], m["desc"].lower(), m["mode"]
    if mode == "i":
        return "insert"
    if "hunk" in desc or lhs.startswith(" g"):
        return "git"
    if lhs[:2] in (" s", "  ", " b", " e"):
        return "search"
    if (m.get("lsp") or lhs[:2] in (" c", " q", "gc", "gr") or lhs == "gO"
            or "diagnostic" in desc or "lsp" in desc):
        return "code"
    if mode == "x":
        return "select"
    return "other"


def load_nvim(maps):
    """-> {card title: [(steps, text), ...]}: basics from the language file,
    then the config's own mappings. Left out: built-in defaults that only
    point to :help or an Ex command, and the auto-pair helpers."""
    groups = {}
    for key in ("modes", "move", "edit"):
        rows = groups.setdefault(T("nvim.g_" + key), [])
        lines = T("nvim." + key)
        for line in lines if isinstance(lines, list) else []:
            keys, _, text = line.partition("|")
            rows.append(([step for alt in keys.split(" ") for step in vim_keys(alt) + [None]][:-1],
                         text))
    order = ("search", "git", "code", "insert", "select", "other")
    found = {k: {} for k in order}
    seen = set()
    for m in sorted(maps, key=lambda m: (not m["lhs"].startswith(" "), m["lhs"].lower())):
        desc = m["desc"]
        if desc.startswith((":", "Mini")) or " action for " in desc or m["lhs"] in ("<BS>",):
            continue
        if desc.startswith("vim.lsp."):         # "vim.lsp.buf.code_action()" -> "LSP: code action"
            parts = desc.rstrip("()").split(".")[2:]
            desc = "LSP: " + " ".join(p for p in parts if p != "buf").replace("_", " ")
        if m["lhs"] not in seen:                # normal and visual mode: once
            seen.add(m["lhs"])
            found[nvim_group(m)][m["lhs"]] = (vim_keys(m["lhs"]), desc)
    for k in order:
        if found[k]:
            groups[T("nvim.g_" + k)] = list(found[k].values())
    return groups


def load_binds(raw):
    """hyprctl binds JSON -> {group: [(steps, text), ...]} in the order of
    binds.lua (steps as in vim_keys: here always one, the whole combination)"""
    try:
        binds = json.loads(raw or "[]")
    except ValueError:
        binds = []
    groups = {}
    for b in binds:
        if not b.get("has_description"):
            continue
        group, _, text = b["description"].partition(": ")
        if not text:
            group, text = T("binds.group_other"), group
        keys = [name for bit, name in MODS if b["modmask"] & bit]
        key = b["key"] or KEYCODES.get(b.get("keycode"), "")   # bound by keycode: no key name
        keys.append(KEY_NAMES.get(key, key.upper() if len(key) == 1 else key))
        groups.setdefault(group, []).append(([keys], text))
    return groups


def rows(groups):
    def flat(steps):
        keys = []
        for step in steps:
            for i, key in enumerate(step or [""]):
                keys += ["+ ", key] if i else [key]
        return keys

    def words(title, text, keys):
        typed = [k for k in keys if k not in ("", "+ ")]
        return f"{title} {text} {' '.join(typed)} {''.join(typed)}".lower()
    return [{"title": title, "rows": [{"text": text, "keys": (keys := flat(steps)),
                                       "words": words(title, text, keys)} for steps, text in lines]}
            for title, lines in groups.items()]


if __name__ == "__main__":
    print(json.dumps({"system": rows(load_binds(hypr.request("j/binds"))),
                      "nvim": rows(load_nvim(nvim_maps()))}))
