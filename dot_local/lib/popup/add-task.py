"""Writes a task for Claude into the Obsidian task list (section "## Offen"),
which `/todo` in Claude Code works through.

    add-task.py TAG TEXT [DETAILS]

Used by the task menu (SUPER+T, ~/.config/quickshell/slate/menus/TaskMenu.qml).
Text and details get a capital first letter. An error ends up on stderr.
"""
import os
import sys

TASKS = os.path.expanduser("~/Nextcloud/Obsidian/02 - Linux/Arch Setup/Aufgaben.md")
SECTION = "## Offen"


def capital(text):
    """First letter upper case (the rest as typed): tasks start like sentences."""
    return text[:1].upper() + text[1:]


def add_task(text, tag, details):
    """Append the task at the end of the open section, keeping the blank lines
    before the next heading. No section (or no file): append at the end."""
    line = f"- [ ] {text} #{tag}\n"
    if details:
        line += f"\t- {details}\n"
    try:
        with open(TASKS) as f:
            lines = f.readlines()
    except FileNotFoundError:
        lines = []
    start = next((i for i, l in enumerate(lines) if l.strip() == SECTION), None)
    if start is None:
        if lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        lines.append(line)
    else:
        end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")),
                   len(lines))
        at = end
        while at > start + 1 and not lines[at - 1].strip():
            at -= 1
        if at > 0 and not lines[at - 1].endswith("\n"):
            lines[at - 1] += "\n"
        lines.insert(at, line)
    os.makedirs(os.path.dirname(TASKS) or ".", exist_ok=True)
    # written in place (not replaced): Nextcloud and Obsidian see a plain change
    with open(TASKS, "w") as f:
        f.writelines(lines)


if __name__ == "__main__":
    tag, text, details = (sys.argv[1:] + [""])[:3]
    try:
        add_task(capital(" ".join(text.split())), tag, capital(" ".join(details.split())))
    except OSError as e:
        sys.exit(e.strerror)
