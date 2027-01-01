"""How closely the programs share the time of the simulation: config/time.json.

max_delay_ms  how far the time may go ahead of the slowest program
step_ms       the step of the control and of Godot. MuJoCo always takes 1 ms.

A program moves on when the time has reached the end of its next step. So with a
step above max_delay_ms, all would wait forever.
"""

import json
import sys
from pathlib import Path

CONFIG = Path(__file__).resolve().parents[1] / 'config' / 'time.json'
MUJOCO_STEP_US = 1000  # timestep in config/world.xml


def load():
    """Return max_delay_ms and step_ms, or end the program if they cannot work."""
    config = json.loads(CONFIG.read_text())
    delay, step = config['max_delay_ms'], config['step_ms']
    if not all(type(value) is int for value in (delay, step)) or not 1 <= step <= delay:
        sys.exit(f'{CONFIG}: needs whole numbers with 1 <= step_ms <= max_delay_ms')
    return delay, step
