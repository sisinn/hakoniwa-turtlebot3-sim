#!/usr/bin/env python3
"""Start the TurtleBot3 demo, or check that it works.

run     drive in squares, then stop. Ctrl+C stops it earlier.
manual  wait for joy.py in another terminal to drive. Ctrl+C stops it.
check   drive once, and compare the robot in MuJoCo with the one on the screen. With
        --manual, drive with a simulated keyboard and joypad, and check that the
        robot stops when it should. The exit code is 0 only if everything is
        right.
"""

import argparse
import json
import math
import os
import re
import subprocess
import sys
from pathlib import Path

import timing
from teleop import simulator_env

LAUNCH = Path(__file__).resolve().parents[1] / 'launch' / 'demo.json'
LOG = Path('/hakoniwa_ws/log')
NUMBER = r'(-?[\d.]+(?:e-?\d+)?)'
MIN_DISTANCE = 0.05  # m, between the start and the farthest position
MAX_ERROR = 0.01  # m, between MuJoCo and the screen after the stop
MAX_TIME_ERROR = 0.6  # s, besides max_delay_ms. The simulator logs every 0.5 s.
# Hakoniwa's programs sleep this long between two looks at the time. Without it, each of
# them keeps one core busy while it waits. With shorter steps than MIN_SLEEP_STEP, the
# sleep would make the simulation slower than real time, so they do not sleep.
IDLE_SLEEP_USEC = 200
MIN_SLEEP_STEP = 5  # ms
IDLE_SLEEP_NAMES = ('HAKO_CONDUCTOR_IDLE_SLEEP_USEC', 'HAKO_ASSET_IDLE_SLEEP_USEC')


def start(args, controller, loops=1):
    """Start the launcher with one of the two controllers, route or drive."""
    step_ms = timing.load()[1]  # Ends here if the settings cannot work
    launch = json.loads(LAUNCH.read_text())
    others = {'route', 'drive'} - {controller}
    launch['assets'] = [a for a in launch['assets'] if a['name'] not in others]
    path = LOG / 'launch.json'
    path.write_text(json.dumps(launch, indent=2))
    env = dict(
        os.environ,
        PYTHONUNBUFFERED='1',
        TB3_LOOPS=str(loops),
        TB3_GODOT_DISPLAY='headless' if args.headless else 'x11',
    )
    for name in IDLE_SLEEP_NAMES:  # A value set by the user wins
        env.setdefault(name, str(IDLE_SLEEP_USEC if step_ms >= MIN_SLEEP_STEP else 0))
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
    for name in ('conductor', 'godot', 'route', 'drive'):
        for suffix in ('out', 'err'):
            (LOG / f'{name}.{suffix}').unlink(missing_ok=True)


def find(name, pattern):
    """Return the numbers of every match in a log."""
    try:
        text = (LOG / f'{name}.out').read_text(errors='replace')
    except FileNotFoundError:
        return []
    return [tuple(map(float, match.groups())) for match in re.finditer(pattern, text)]


def simulated_time():
    """Return the time of the last log of the simulator, in seconds."""
    steps = find('godot', r'step=(\d+) ')  # Of 1 ms
    return steps[-1][0] / 1000 if steps else 0.0


def mujoco_positions():
    return find('godot', rf'pos=\({NUMBER}, {NUMBER}, ')


def check_godot():
    """Compare the last positions, and look for errors of Godot."""
    mujoco = find('godot', rf'pos=\({NUMBER}, {NUMBER}, {NUMBER}\)')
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
    yield 'no errors in Godot', not errors, errors[0] if errors else ''


def check_route(args):
    code = wait(start(args, 'route'))
    yield 'launcher', code == 0, f'exit code {code}'
    positions = mujoco_positions()
    distance = max((math.dist(positions[0], p) for p in positions), default=0.0)
    yield 'robot moved', distance >= MIN_DISTANCE, f'{distance:.3f} m'
    course, simulation = find('route', r'route: ([\d.]+) s finished'), simulated_time()
    delay = timing.load()[0]
    if course:
        detail = f'course={course[0][0]:.1f} s simulation={simulation:.1f} s'
        yield 'the course follows the simulated time', abs(course[0][0] - simulation) <= MAX_TIME_ERROR + delay / 1000, detail
    else:
        yield 'the course follows the simulated time', False, 'the course did not finish'
    ahead = find('route', r'route: at most (\d+) ms ahead')
    detail = f'{ahead[0][0]:.0f} ms, allowed {delay} ms' if ahead else 'not in the log'
    yield 'the programs stay together in time', bool(ahead) and ahead[0][0] <= delay, detail
    yield from check_godot()


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument('command', choices=['run', 'manual', 'check'])
    parser.add_argument('--headless', action='store_true', help='no window of Godot')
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
