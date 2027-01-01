#!/usr/bin/env python3
"""Pass the joypad state from joy.py on to the simulated robot.

The simulator keeps the last command forever. So this program sends one all the
time, and it sends zero when nothing arrives from joy.py for a while. If this
program itself ends, the launcher stops the simulation. demo.py starts it.
"""

import json
import socket
import sys
import time
from contextlib import suppress
from pathlib import Path

from teleop import CONFIG, SOCKET

ROBOTS = Path('/hakoniwa_ws/src/hakoniwa-mujoco-robots')
sys.path.insert(0, str(ROBOTS / 'python'))
import tb3_route_demo as tb3  # noqa: E402

RATE_HZ = 50


def command(state):
    """Return the command for the robot, as fractions of its highest speeds."""
    speed = CONFIG['speed'].get(state['mode'])
    if speed is None:
        return 0.0, 0.0
    limit = CONFIG['limit']
    x, y = state['stick']
    return y * speed['linear'] / limit['linear'], x * speed['yaw'] / limit['yaw']


def main():
    runtime = tb3.load_runtime()
    manager = runtime['PduManager']()
    manager.initialize(
        config_path=str(ROBOTS / 'config' / 'tb3-pdudef-compact.json'),
        comm_service=runtime['ShmCommunicationService'](),
    )
    manager.start_service_nowait()
    if not runtime['hakopy'].init_for_external():
        sys.exit('hakopy.init_for_external() failed')

    Path(SOCKET).unlink(missing_ok=True)
    receiver = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    receiver.bind(SOCKET)
    receiver.setblocking(False)
    print('drive: ready', flush=True)

    linear = yaw = 0.0
    connected, last_time = False, 0.0
    while True:
        begin = time.monotonic()
        data = None
        with suppress(BlockingIOError):
            while True:  # Only the newest state counts
                data = receiver.recv(1024)
        if data is not None:
            linear, yaw = command(json.loads(data))
            last_time = begin
            if not connected:
                connected = True
                print('drive: joy.py is connected', flush=True)
        elif connected and begin - last_time > CONFIG['timeout_sec']:
            linear = yaw = 0.0
            connected = False
            print('drive: nothing from joy.py, stop', flush=True)
        tb3.send_command(manager, 'TB3', 'hako_cmd_game', tb3.build_gamepad(linear, yaw))
        time.sleep(max(0.0, begin + 1 / RATE_HZ - time.monotonic()))


if __name__ == '__main__':
    main()
