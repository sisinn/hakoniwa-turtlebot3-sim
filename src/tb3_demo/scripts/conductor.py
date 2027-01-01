#!/usr/bin/env python3
"""Move the time of the simulation on, as config/time.json says.

The simulator could do this itself, but only with a fixed difference of 100 ms.
The launcher starts this before all others, and ends it after them.
"""

import signal
import sys

import hakopy
import timing


def main():
    # Python would notice Ctrl+C too, but with a traceback
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    delay, step = timing.load()
    if not hakopy.conductor_start(timing.MUJOCO_STEP_US, delay * 1000):
        sys.exit('conductor: cannot start')
    print(f'conductor: max_delay={delay} ms step={step} ms', flush=True)
    while True:
        signal.pause()


if __name__ == '__main__':
    main()
