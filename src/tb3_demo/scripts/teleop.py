"""What joy.py, drive.py and demo.py share about manual operation."""

import json
from pathlib import Path

CONFIG = json.loads((Path(__file__).resolve().parents[1] / 'config' / 'teleop.json').read_text())
# joy.py sends the state of the joypad here, and drive.py receives it
SOCKET = '/dev/shm/hakoniwa/joy.sock'


def simulator_env():
    """Return the limits of config/teleop.json as settings of the simulator."""
    limit = CONFIG['limit']
    return {
        'HAKO_TB3_MAX_LINEAR_VELOCITY': str(limit['linear']),
        'HAKO_TB3_MAX_YAW_RATE': str(limit['yaw']),
        'HAKO_TB3_MAX_LINEAR_ACCELERATION': str(limit['linear_acceleration']),
        'HAKO_TB3_MAX_YAW_ACCELERATION': str(limit['yaw_acceleration']),
        # joy.py has its own. This one would also change the speeds.
        'HAKO_TB3_COMMAND_DEADZONE': '0',
    }
