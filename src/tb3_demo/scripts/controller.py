"""Run a control loop on the time of the simulation, for route.py and drive.py.

The program is an asset of Hakoniwa, like MuJoCo and Godot. So its time stands
still or runs slowly when theirs does, and the simulation waits for it too. How
far they may be apart is in config/time.json.
"""

import signal
import sys
import traceback
from pathlib import Path

import timing

ROBOTS = Path('/hakoniwa_ws/src/hakoniwa-mujoco-robots')
PDU_CONFIG = str(Path(__file__).resolve().parents[1] / 'config' / 'pdu' / 'pdudef.json')
sys.path.insert(0, str(ROBOTS / 'python'))
import tb3_route_demo as tb3  # noqa: E402


def run(name, loop):
    """Register the asset and call loop(step) when the simulation starts.

    step(linear, yaw) sends the command, as fractions of the highest speeds, and
    returns the time of the simulation in seconds after one more step. Returns
    the exit code when the loop or the simulation has ended.
    """
    # While it waits in Hakoniwa, Python would not notice Ctrl+C
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    runtime = tb3.load_runtime()
    hakopy = runtime['hakopy']
    manager = runtime['PduManager']()
    manager.initialize(config_path=PDU_CONFIG, comm_service=runtime['ShmCommunicationService']())
    manager.start_service_nowait()
    step_us = timing.load()[1] * 1000
    result = 1
    elapsed_us = largest_us = 0

    class Stopped(Exception):
        pass

    def step(linear, yaw):
        nonlocal elapsed_us, largest_us
        tb3.send_command(manager, tb3.DEFAULT_ROBOT, tb3.DEFAULT_PDU, tb3.build_gamepad(linear, yaw))
        if not hakopy.usleep(step_us):
            raise Stopped
        elapsed_us += step_us
        # In this order, because both only grow
        world_us = hakopy.simulation_time()
        largest_us = max(largest_us, world_us - hakopy.min_asset_time())
        return elapsed_us / 1e6

    def control(_context):
        nonlocal result
        try:
            loop(step)
            print(f'{name}: at most {largest_us / 1000:.0f} ms ahead of the slowest', flush=True)
            result = 0
        except Stopped:
            print(f'{name}: the simulation has stopped', flush=True)
            result = 0
        except Exception:  # It would get lost in Hakoniwa
            traceback.print_exc()
        return 0

    callbacks = {
        'on_initialize': lambda _context: 0,
        'on_simulation_step': None,
        'on_manual_timing_control': control,
        'on_reset': lambda _context: 0,
    }
    if not hakopy.asset_register(
        name, PDU_CONFIG, callbacks, step_us, hakopy.HAKO_ASSET_MODEL_CONTROLLER
    ):
        print(f'{name}: cannot register the asset', file=sys.stderr)
        return 1
    hakopy.start()
    return result
