#!/usr/bin/env python3
"""Start the TurtleBot3 demo, or check that it works.

run     drive a figure of eight, then stop. Ctrl+C stops it earlier.
manual  wait for joy.py in another terminal to drive. Ctrl+C stops it.
check   drive once, and compare the robot and the obstacles in MuJoCo with
        those in Godot. With --manual, drive with a simulated keyboard and
        joypad, and check that the robot stops when it should. The exit code is
        0 only if everything is right.
"""

import argparse
import json
import math
import os
import re
import subprocess
import sys
from pathlib import Path

from check_world import check_world
from teleop import simulator_env

LAUNCH = Path(__file__).resolve().parents[1] / 'launch' / 'demo.json'
LOG = Path('/hakoniwa_ws/log')
NUMBER = r'(-?[\d.]+(?:e-?\d+)?)'
MIN_DISTANCE = 0.05  # m, between the start and the farthest position
MAX_ERROR = 0.01  # m, between MuJoCo and Godot after the stop


def start(args, controller, loops=1):
    """Start the launcher with one of the two controllers, route or drive."""
    launch = json.loads(LAUNCH.read_text())
    others = {'route', 'drive'} - {controller}
    launch['assets'] = [a for a in launch['assets'] if a['name'] not in others]
    path = LOG / 'launch.json'
    path.write_text(json.dumps(launch, indent=2))
    env = dict(
        os.environ,
        PYTHONUNBUFFERED='1',
        TB3_LOOPS=str(loops),
        TB3_MUJOCO_VIEWER='1' if args.mujoco_viewer else '0',
        TB3_GODOT_DISPLAY='headless' if args.headless else 'x11',
    )
    if controller == 'drive':
        env.update(simulator_env())
    command = [sys.executable, '-m', 'hakoniwa_pdu.apps.launcher.hako_launcher', str(path)]
    return subprocess.Popen(command, env=env)


def wait(process):
    while True:
        try:
            return process.wait()
        except KeyboardInterrupt:
            pass  # The launcher got it too, and stops the other programs


def clear_logs():
    for name in ('mujoco', 'godot', 'route', 'drive'):
        for suffix in ('out', 'err'):
            (LOG / f'{name}.{suffix}').unlink(missing_ok=True)


def find(name, pattern):
    """Return the numbers of every match in a log."""
    try:
        text = (LOG / f'{name}.out').read_text(errors='replace')
    except FileNotFoundError:
        return []
    return [tuple(map(float, match)) for match in re.findall(pattern, text)]


def mujoco_positions():
    return find('mujoco', rf'pos=\({NUMBER}, {NUMBER}, ')


def check_godot():
    """Compare the last positions, and look for errors of Godot."""
    mujoco = find('mujoco', rf'pos=\({NUMBER}, {NUMBER}, {NUMBER}\)')
    # Godot: x is right, y is up, z is back. ROS: x is forward, y is left, z is up.
    godot = find('godot', rf'TB3_GODOT_POSE position=\({NUMBER}, {NUMBER}, {NUMBER}\)')
    if mujoco and godot:
        x, y, z = godot[-1]
        error = math.dist(mujoco[-1], (-z, -x, y))
        detail = f'mujoco={mujoco[-1]} godot={(-z, -x, y)} error={error:.4f} m'
        yield 'same position in Godot', error <= MAX_ERROR, detail
    else:
        yield 'same position in Godot', False, 'no position in the logs'
    try:
        text = (LOG / 'godot.err').read_text(errors='replace')
        errors = [line for line in text.splitlines() if 'ERROR' in line]
    except OSError as error:
        errors = [str(error)]
    yield from check_world(LOG / 'godot.out')
    yield 'no errors in Godot', not errors, errors[0] if errors else ''


def check_route(args):
    code = wait(start(args, 'route'))
    yield 'launcher', code == 0, f'exit code {code}'
    positions = mujoco_positions()
    distance = max((math.dist(positions[0], p) for p in positions), default=0.0)
    yield 'robot moved', distance >= MIN_DISTANCE, f'{distance:.3f} m'
    yield from check_godot()


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument('command', choices=['run', 'manual', 'check'])
    parser.add_argument('--headless', action='store_true', help='no window of Godot')
    parser.add_argument(
        '--mujoco-viewer',
        action='store_true',
        help='also show the window of MuJoCo. Without a GPU, it slows the simulation down',
    )
    parser.add_argument('--loops', type=int, default=3, help='rounds of "run" (default: 3)')
    parser.add_argument('--manual', action='store_true', help='"check" the manual operation')
    args = parser.parse_args()
    if args.command == 'run':
        return wait(start(args, 'route', args.loops))
    if args.command == 'manual':
        return wait(start(args, 'drive'))

    clear_logs()
    if args.manual:
        from check_manual import check_manual as check
    else:
        check = check_route
    results = list(check(args))
    print()
    for name, ok, detail in results:
        print('OK' if ok else 'NG', name, detail)
    return 0 if all(ok for _, ok, _ in results) else 1


if __name__ == '__main__':
    sys.exit(main())
