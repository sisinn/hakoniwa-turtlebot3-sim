"""The part of "demo.py check" about the obstacles and the LiDAR. See demo.py.

MuJoCo measures the distances, and Godot draws them next to its own obstacles.
So the points lie on the obstacles of Godot only if both programs have the same
obstacles, and if Godot has the pose of the sensor and the angles right.
"""

import json
import math
from collections import Counter

MIN_ON_OBSTACLES = 0.99  # Share of the points
MIN_RAYS = 30  # Ignore the obstacles that should get fewer points in all
COUNT_TOLERANCE = 0.25
MARGIN = 0.005  # m


def noise(distance):
    """Return the largest error to expect, 4 sigma of config/lidar.json."""
    sigma = 0.01 if distance < 0.3 else distance * (0.03 if distance < 6 else 0.05)
    return 4 * sigma + MARGIN


def hit(obstacle, x, z, dx, dz):
    """Return the distance along a horizontal ray to an obstacle, or None."""
    x -= obstacle['position'][0]
    z -= obstacle['position'][2]
    if obstacle['type'] == 'cylinder':
        b = x * dx + z * dz
        d = b * b - (x * x + z * z - (obstacle['size'][0] / 2) ** 2)
        return -b - math.sqrt(d) if d >= 0 and b < 0 else None
    c, s = math.cos(obstacle['yaw']), math.sin(obstacle['yaw'])  # Into the axes of the box
    x, z, dx, dz = c * x - s * z, s * x + c * z, c * dx - s * dz, s * dx + c * dz
    near, far = 0.0, math.inf
    for p, d, half in ((x, dx, obstacle['size'][0] / 2), (z, dz, obstacle['size'][2] / 2)):
        if abs(d) < 1e-9:
            if abs(p) > half:
                return None
            continue
        a, b = sorted(((-half - p) / d, (half - p) / d))
        near, far = max(near, a), min(far, b)
    return near if near <= far else None


def nearest(obstacles, x, z, dx, dz):
    hits = [(d, o['name']) for o in obstacles if (d := hit(o, x, z, dx, dz)) is not None]
    return min(hits, default=(math.inf, None))


def check_world(log):
    lines = log.read_text(errors='replace').splitlines() if log.exists() else []

    def read(tag):
        return [json.loads(line[len(tag):]) for line in lines if line.startswith(tag + ' ')]

    obstacles, scans = read('TB3_GODOT_OBSTACLE'), read('TB3_GODOT_SCAN')
    if not obstacles or not scans:
        yield 'LiDAR in Godot', False, f'{len(obstacles)} obstacles and {len(scans)} scans in the log'
        return
    expected, measured = Counter(), Counter()
    total = 0
    for scan in scans:
        x, y, z = scan['sensor']
        level = [o for o in obstacles if abs(y - o['position'][1]) < o['size'][1] / 2]
        for degree in range(360):
            a = math.radians(degree)
            expected[nearest(level, x, z, math.cos(a), math.sin(a))[1]] += 1
        for px, pz in scan['points']:
            distance = math.hypot(px - x, pz - z)
            d, name = nearest(level, x, z, (px - x) / distance, (pz - z) / distance)
            total += 1
            if name and abs(d - distance) <= noise(d):
                measured[name] += 1
    share = measured.total() / total
    yield 'LiDAR points lie on the obstacles', share >= MIN_ON_OBSTACLES, f'{share:.1%} of {total}'
    del expected[None]
    names = [name for name, count in expected.items() if count >= MIN_RAYS]
    wrong = [
        f'{name}: {measured[name]} points, expected {expected[name]}'
        for name in names
        if abs(measured[name] / expected[name] - 1) > COUNT_TOLERANCE
    ]
    detail = ', '.join(wrong) or f'{len(names)} of {len(obstacles)} are in view'
    yield 'LiDAR sees every obstacle in view', names and not wrong, detail
