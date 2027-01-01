#!/usr/bin/env python3
"""Drive the robot of "demo.py manual" with a joypad, or with the keyboard.

The keyboard is used when there is no joypad. It stands in for the left stick
and the two shoulder buttons, so everything after that is the same.
"""

import argparse
import fcntl
import json
import os
import select
import signal
import socket
import struct
import sys
import termios
import time
import tty
from contextlib import suppress

from teleop import CONFIG, SOCKET

RATE_HZ = 20
# Left and up are positive
STICK = {
    'u': (1.0, 1.0), 'i': (0.0, 1.0), 'o': (-1.0, 1.0),
    'j': (1.0, 0.0), 'l': (-1.0, 0.0),
    'm': (1.0, -1.0), ',': (0.0, -1.0), '.': (-1.0, -1.0),
}
SHIFTED = {'<': ',', '>': '.'}
# A terminal does not tell when a key is released, only that it stops repeating.
# The first repeat takes longer than the others.
FIRST_REPEAT_S = 0.6
REPEAT_S = 0.2
# struct js_event of linux/joystick.h: time, value, type, number
JS_EVENT = struct.Struct('IhBB')
JS_BUTTON, JS_AXIS, JS_INIT = 0x01, 0x02, 0x80

KEYBOARD_HELP = """\
The keyboard acts as a joypad. Hold a key to drive, release it to stop.

   u  i  o      left stick, together with LB (slow)
   j     l
   m  ,  .      with Shift: together with RB (fast)

   any other key: release at once      Ctrl+C: quit
"""
JOYPAD_HELP = """\
Hold LB (slow) or RB (fast) and move the left stick. Release the button to stop.
Ctrl+C: quit
"""


class Sender:
    """Sends the state to drive.py, and tells when nobody receives it."""

    def __init__(self):
        self._socket = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self._socket.setblocking(False)
        self._connected = None

    def send(self, stick=(0.0, 0.0), mode=None):
        try:
            self._socket.sendto(json.dumps({'stick': stick, 'mode': mode}).encode(), SOCKET)
            connected = True
        except OSError:
            connected = False
        if connected != self._connected:
            self._connected = connected
            print('connected' if connected else 'waiting for "demo.py manual"', flush=True)


def key_state(key):
    """Return the stick and the mode for a key, or a released joypad for others."""
    lower = SHIFTED.get(key, key.lower())
    if lower not in STICK:
        return (0.0, 0.0), None
    return STICK[lower], 'fast' if key != lower else 'slow'


def run_keyboard(sender, stopped):
    if not sys.stdin.isatty():
        sys.exit('the keyboard needs a terminal')
    print(KEYBOARD_HELP, flush=True)
    stdin = sys.stdin.fileno()
    settings = termios.tcgetattr(stdin)
    key, release_at = '', 0.0
    try:
        tty.setcbreak(stdin)
        while not stopped():
            begin = time.monotonic()
            if select.select([stdin], [], [], 0)[0]:
                data = os.read(stdin, 1024)
                if not data:  # The terminal is gone
                    break
                pressed = data.decode(errors='replace')[-1]
                release_at = begin + (REPEAT_S if pressed == key else FIRST_REPEAT_S)
                key = pressed
            elif begin >= release_at:
                key = ''
            sender.send(*key_state(key))
            time.sleep(max(0.0, begin + 1 / RATE_HZ - time.monotonic()))
    finally:
        termios.tcsetattr(stdin, termios.TCSADRAIN, settings)


def run_joypad(sender, stopped, device):
    try:
        joypad = os.open(device, os.O_RDONLY | os.O_NONBLOCK)
    except PermissionError:
        sys.exit(f'no permission to read {device}: check JOY_GID in .env, or use --keyboard')
    print(f'joypad: {device}\n{JOYPAD_HELP}', flush=True)
    config = CONFIG['joypad']
    axes, buttons = {}, {}

    def stick(number):
        # Raw values are positive to the right and down
        value = -axes.get(number, 0) / 32767
        return 0.0 if abs(value) < config['deadzone'] else max(-1.0, min(1.0, value))

    while not stopped():
        begin = time.monotonic()
        while select.select([joypad], [], [], 0)[0]:
            try:
                data = os.read(joypad, JS_EVENT.size * 64)
            except OSError:
                data = b''
            if not data:
                sys.exit('the joypad is gone')
            for _time, value, kind, number in JS_EVENT.iter_unpack(data):
                kind &= ~JS_INIT
                if kind == JS_AXIS:
                    axes[number] = value
                elif kind == JS_BUTTON:
                    buttons[number] = value
        mode = None
        if buttons.get(config['fast_button']):
            mode = 'fast'
        elif buttons.get(config['slow_button']):
            mode = 'slow'
        sender.send((stick(config['stick_x']), stick(config['stick_y'])), mode)
        time.sleep(max(0.0, begin + 1 / RATE_HZ - time.monotonic()))


def take_over():
    """End another joy.py and return the lock that only one of them can have.

    Two of them would send opposite commands in turn. The other one may be left
    over: when a terminal is closed, Docker does not end the program in it.
    """
    lock = open('/dev/shm/hakoniwa/joy.lock', 'a+')
    for _ in range(40):
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            lock.seek(0)
            pid = lock.read()
            if pid:
                with suppress(ProcessLookupError):
                    os.kill(int(pid), signal.SIGTERM)
            time.sleep(0.05)
        else:
            lock.truncate(0)
            lock.write(str(os.getpid()))
            lock.flush()
            return lock
    sys.exit('another joy.py does not end')


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument('--device', default='/dev/input/js0')
    parser.add_argument(
        '--keyboard', action='store_true', help='use the keyboard even if there is a joypad'
    )
    args = parser.parse_args()

    lock = take_over()  # Held until the end

    # Only a flag, so that the released state can still be sent
    stop = []
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, lambda *_: stop.append(True))
    sender = Sender()
    try:
        if args.keyboard or not os.path.exists(args.device):
            run_keyboard(sender, lambda: stop)
        else:
            run_joypad(sender, lambda: stop, args.device)
    finally:
        sender.send()
        lock.close()


if __name__ == '__main__':
    main()
