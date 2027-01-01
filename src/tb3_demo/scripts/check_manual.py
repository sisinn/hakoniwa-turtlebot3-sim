"""The part of "demo.py check --manual". See demo.py."""

import math
import os
import pty
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import demo
from joy import JS_AXIS, JS_BUTTON, JS_EVENT
from teleop import CONFIG

JOY = [sys.executable, str(Path(__file__).with_name('joy.py'))]
LOG_S = 0.6  # The simulator logs every 0.5 s
BRAKE_S = 1.0  # Enough to brake
LOST_S = CONFIG['timeout_sec'] + 0.3  # Real time, enough to notice a lost input
DRIFT = 0.002  # m, that a standing robot may move


def wait(seconds, action=None):
    """Wait in the time of the simulation, which may be slower than the real one.

    It is known only from the log, so this takes up to 0.5 s longer.
    """
    end = demo.simulated_time() + seconds
    limit = time.monotonic() + 60
    while demo.simulated_time() < end:
        if time.monotonic() > limit:
            raise TimeoutError('the simulation does not go on')
        if action:
            action()
        time.sleep(0.03)


def latest():
    """Return the last logged position and the speeds that the simulator applies."""
    n = demo.NUMBER
    lines = demo.find('mujoco', rf'pos=\({n}, {n}, .*? cmd=\(v={n}, yaw={n}\)')
    x, y, linear, yaw = lines[-1]
    return (x, y), linear, yaw


def stopped(name, begin):
    """Wait until the robot must have stopped, and check that it stays there."""
    time.sleep(LOST_S)
    wait(BRAKE_S + LOG_S)
    position, linear, yaw = latest()
    wait(2 * LOG_S)
    drift = math.dist(position, latest()[0])
    ok = linear == yaw == 0 and drift <= DRIFT
    return name, ok, f'v={linear} yaw={yaw}, {math.dist(begin, position):.3f} m after the last log'


def driving(name, linear, yaw):
    position, v, w = latest()
    ok = math.isclose(v, linear, abs_tol=0.005) and math.isclose(w, yaw, abs_tol=0.02)
    return position, (name, ok, f'v={v} yaw={w}, expected v={linear} yaw={yaw}')


def check_keyboard():
    terminal, stdin = pty.openpty()
    process = subprocess.Popen([*JOY, '--keyboard'], stdin=stdin, stdout=subprocess.DEVNULL)

    def hold(key, seconds):
        wait(seconds, lambda: os.write(terminal, key))

    try:
        time.sleep(0.5)
        slow, fast = CONFIG['speed']['slow'], CONFIG['speed']['fast']
        begin = latest()[0]
        hold(b'i', 2.0)
        position, result = driving('keyboard: i drives forward', slow['linear'], 0.0)
        yield result
        yield 'keyboard: the robot moved', position[0] - begin[0] > 0.1, f'{position[0] - begin[0]:.3f} m'
        yield stopped('keyboard: releasing the key stops', position)
        hold(b'J', 1.5)
        position, result = driving('keyboard: Shift+j turns left, fast', 0.0, fast['yaw'])
        yield result
        process.send_signal(signal.SIGINT)
        yield stopped('keyboard: Ctrl+C stops', position)
    finally:
        process.kill()
        process.wait()


def check_joypad():
    config = CONFIG['joypad']
    with tempfile.TemporaryDirectory() as folder:
        device = os.path.join(folder, 'js0')
        os.mkfifo(device)
        joypad = os.open(device, os.O_RDWR)  # Like the kernel, writes struct js_event
        process = subprocess.Popen([*JOY, '--device', device], stdout=subprocess.DEVNULL)

        def event(kind, number, value):
            os.write(joypad, JS_EVENT.pack(0, value, kind, number))

        try:
            time.sleep(0.5)
            event(JS_AXIS, config['stick_y'], -32767)
            wait(1.0)
            _, result = driving('joypad: nothing happens without a button', 0.0, 0.0)
            yield result
            event(JS_BUTTON, config['fast_button'], 1)
            wait(1.5)
            position, result = driving('joypad: RB and the stick drive', CONFIG['speed']['fast']['linear'], 0.0)
            yield result
            process.kill()
            yield stopped('joypad: stops when joy.py is killed', position)
        finally:
            process.kill()
            process.wait()
            os.close(joypad)


def check_manual(args):
    launcher = demo.start(args, 'drive')
    try:
        end = time.monotonic() + 60
        log = demo.LOG / 'drive.out'
        while not (log.exists() and 'drive: ready' in log.read_text()):
            if launcher.poll() is not None or time.monotonic() > end:
                yield 'start', False, 'drive.py is not ready'
                return
            time.sleep(0.1)
        wait(LOG_S)
        yield from check_keyboard()
        yield from check_joypad()
        yield from demo.check_godot()
        subprocess.run(['pkill', '-KILL', '-f', 'scripts/drive.py'], check=False)
        try:
            launcher.wait(10)
            names = subprocess.run(['pgrep', '-l', 'tb3_sim|godot'], capture_output=True, text=True)
            yield 'the simulation ends when drive.py is killed', not names.stdout, names.stdout.strip()
        except subprocess.TimeoutExpired:
            yield 'the simulation ends when drive.py is killed', False, 'it still runs'
    finally:
        if launcher.poll() is None:
            launcher.send_signal(signal.SIGINT)
            launcher.wait()
