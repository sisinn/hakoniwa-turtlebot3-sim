#!/usr/bin/env python3
"""Drive the robot along a course, in the time of the simulation.

The courses and the arguments are those of tb3_route_demo.py of
hakoniwa-mujoco-robots. That program itself changes from one phase to the next
by the real time, so the course is wrong when the simulation is slower.
"""

import sys

import controller
from controller import tb3


def main():
    args = tb3.parse_args()
    phases = tb3.build_route(args)
    phases.append(tb3.RoutePhase('hold', args.hold_sec, 0.0, 0.0))

    def loop(step):
        now = end = 0.0
        for phase in phases:
            print(f'route: {now:.2f} s {phase.name}', flush=True)
            end += phase.duration_sec
            while now < end - 1e-6:
                now = step(phase.linear_axis, phase.yaw_axis)
        print(f'route: {now:.2f} s finished', flush=True)

    return controller.run('route', loop)


if __name__ == '__main__':
    sys.exit(main())
