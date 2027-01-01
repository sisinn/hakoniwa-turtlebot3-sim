#!/usr/bin/env python3
"""Pass the joypad state from joy.py on to the simulated robot.

The simulator keeps the last command forever. So this program sends one all the
time, and it sends zero when nothing arrives from joy.py for a while. If this
program itself ends, the launcher stops the simulation. If it hangs, the
simulation waits for it, see controller.py. demo.py starts it.
"""

import json
import socket
import sys
import time
from contextlib import suppress
from pathlib import Path

import controller
from teleop import CONFIG, SOCKET


def command(state):
    """Return the command for the robot, as fractions of its highest speeds."""
    speed = CONFIG['speed'].get(state['mode'])
    if speed is None:
        return 0.0, 0.0
    limit = CONFIG['limit']
    x, y = state['stick']
    return y * speed['linear'] / limit['linear'], x * speed['yaw'] / limit['yaw']


def main():
    Path(SOCKET).unlink(missing_ok=True)
    receiver = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    receiver.bind(SOCKET)
    receiver.setblocking(False)

    def loop(step):
        print('drive: ready', flush=True)
        linear = yaw = 0.0
        connected, last_time = False, 0.0
        while True:
            # The real time, because it is about the person and joy.py
            now = time.monotonic()
            data = None
            with suppress(BlockingIOError):
                while True:  # Only the newest state counts
                    data = receiver.recv(1024)
            if data is not None:
                linear, yaw = command(json.loads(data))
                last_time = now
                if not connected:
                    connected = True
                    print('drive: joy.py is connected', flush=True)
            elif connected and now - last_time > CONFIG['timeout_sec']:
                linear = yaw = 0.0
                connected = False
                print('drive: nothing from joy.py, stop', flush=True)
            step(linear, yaw)

    return controller.run('drive', loop)


if __name__ == '__main__':
    sys.exit(main())
