#!/usr/bin/env python3
# v.0.1
"""
setfontty - Browse and change TTY console fonts interactively.
Requires: setfont (kbd package), /etc/kbd/consolefonts/*.gz
"""

import glob
import os
import subprocess
import sys
import termios
import tty


FONT_DIR = "/etc/kbd/consolefonts"
FONT_GLOB = os.path.join(FONT_DIR, "*.gz")

BOX_WIDTH = 49  # total width including border chars

def clear_screen():
    sys.stdout.write("\033[2J\033[H")
    sys.stdout.flush()

def draw_menu(fonts, index):
    font_name = os.path.basename(fonts[index])
    # Strip .gz extension for display
    display_name = font_name[:-3] if font_name.endswith(".gz") else font_name

    position = f"{index + 1:04d}/{len(fonts):04d}"
    dir_display = FONT_GLOB

    inner = BOX_WIDTH - 2  # width between the border chars

    def pad(s):
        return s.ljust(inner)

    top    = "┌" + "─" * inner + "┐"
    sep    = "├" + "─" * inner + "┤"
    bot    = "└" + "─" * inner + "┘"

    title_text = "setfontty"
    title_line = "│" + title_text.center(inner) + "│"

    def field_line(label, value):
        content = f"  {label:<14}{value}"
        return "│" + pad(content) + "│"

    blank  = "│" + " " * inner + "│"

    hint_left  = "[enter] select"
    hint_right = "[q] quit"
    hint_content = f"  {hint_left}" + " " * (inner - 2 - len(hint_left) - len(hint_right) - 2) + f"{hint_right}  "
    hint_line  = "│" + hint_content + "│"

    lines = [
        top,
        title_line,
        sep,
        field_line("dir:", dir_display),
        field_line("font:", display_name),
        field_line("position:", position),
        blank,
        hint_line,
        bot,
    ]

    clear_screen()
    print("\n".join(lines))

def set_font(font_path):
    """Call setfont with the given .gz font file."""
    try:
        subprocess.run(
            ["setfont", font_path],
            check=True,
            stderr=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass  # Silently ignore errors (e.g. not running in a real TTY)

def read_key(fd):
    """Read a keypress, handling escape sequences for arrow keys."""
    ch = os.read(fd, 1)
    if ch == b"\x1b":
        # Possible escape sequence
        rest = os.read(fd, 2)
        if rest == b"[A":
            return "UP"
        elif rest == b"[B":
            return "DOWN"
        elif rest == b"[C":
            return "RIGHT"
        elif rest == b"[D":
            return "LEFT"
        return "ESC"
    elif ch in (b"\r", b"\n"):
        return "ENTER"
    elif ch == b"q" or ch == b"Q":
        return "QUIT"
    elif ch == b"\x03":  # Ctrl+C
        return "QUIT"
    return ch.decode("utf-8", errors="replace")

def exit_program():
    print("exiting...")
    sys.exit(0)

def main():
    print(f'indexing "{FONT_GLOB}" ...')

    fonts = sorted(glob.glob(FONT_GLOB))

    if not fonts:
        print(f"No fonts found in {FONT_GLOB}")
        sys.exit(1)

    index = 0

    # Set up raw terminal input
    fd = sys.stdin.fileno()
    old_settings = termios.tcgetattr(fd)

    try:
        tty.setraw(fd)

        draw_menu(fonts, index)

        while True:
            key = read_key(fd)

            if key in ("QUIT", "ENTER"):
                termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)
                exit_program()

            elif key == "RIGHT":
                index = (index + 1) % len(fonts)
                set_font(fonts[index])
                draw_menu(fonts, index)

            elif key == "LEFT":
                index = (index - 1) % len(fonts)
                set_font(fonts[index])
                draw_menu(fonts, index)

    except KeyboardInterrupt:
        termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)
        exit_program()
    finally:
        try:
            termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)
        except Exception:
            pass

if __name__ == "__main__":
    main()
