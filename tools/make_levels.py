#!/usr/bin/env python3
"""Writes data/levels/<id>.txt from the data modules tools/levels/<id>.py.
    python3 tools/make_levels.py                all levels
    python3 tools/make_levels.py four_passes    only that one
Edit the rectangles, sites, header and waves in the module. Play order and
menu text are in data/levels/index.json.
Each module sets WIDTH, HEIGHT, KEEP, the rectangle lists FLOOR, TREES,
CLEARINGS, WATER, PITS, ROCKS, GATES, the site lists STONE and IRON, and the
texts HEADER (up to and including "map:") and WAVES (from "waves:")."""
import glob
import importlib.util
import os
import sys
from collections import deque

ROOT = os.path.dirname(os.path.abspath(__file__))
WALKABLE = ".SKsi"


# Quarries and mines cover this many cells each way ("footprint" in data/structures.json).
SITE_SIZE = 2
# Cells the stronghold covers each way (written into the header as keep_size; one cell when a level leaves it out).
KEEP_SIZE = 3


def load(path):
    spec = importlib.util.spec_from_file_location(os.path.basename(path)[:-3], path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def build(level):
    grid = [["#"] * level.WIDTH for _ in range(level.HEIGHT)]
    layers = [("FLOOR", "."), ("TREES", "T"), ("CLEARINGS", "."), ("WATER", "~"), ("PITS", "^"), ("ROCKS", "#"), ("GATES", "S")]
    for name, symbol in layers:
        for left, top, right, bottom in getattr(level, name, []):
            for y in range(top, bottom + 1):
                for x in range(left, right + 1):
                    grid[y][x] = symbol
    # Behind every gate the mountain pass runs on to the rim of the map ("C"):
    # no rock wall at the enemy's back, and nothing to mount a trap on.
    for left, top, right, bottom in level.GATES:
        if left <= 2:
            behind = [(x, y) for x in range(0, left) for y in range(top, bottom + 1)]
        elif right >= level.WIDTH - 3:
            behind = [(x, y) for x in range(right + 1, level.WIDTH) for y in range(top, bottom + 1)]
        elif top <= 2:
            behind = [(x, y) for y in range(0, top) for x in range(left, right + 1)]
        else:
            assert bottom >= level.HEIGHT - 3, ("gate is not at the rim", left, top)
            behind = [(x, y) for y in range(bottom + 1, level.HEIGHT) for x in range(left, right + 1)]
        for x, y in behind:
            grid[y][x] = "C"
    # A site is a block of SITE_SIZE x SITE_SIZE cells that contains the cell the
    # module names: grown right and down when there is room, otherwise the other way.
    for name, symbol in (("STONE", "s"), ("IRON", "i")):
        for x, y in getattr(level, name):
            for left, top in ((x, y), (x - SITE_SIZE + 1, y), (x, y - SITE_SIZE + 1), (x - SITE_SIZE + 1, y - SITE_SIZE + 1)):
                block = [(left + dx, top + dy) for dy in range(SITE_SIZE) for dx in range(SITE_SIZE)]
                if all(grid[by][bx] == "." or (bx, by) == (x, y) for bx, by in block):
                    break
            else:
                raise AssertionError((name.lower() + " site has no room", x, y))
            for bx, by in block:
                grid[by][bx] = symbol
    # The stronghold covers KEEP_SIZE x KEEP_SIZE cells around its own: those must be open ground.
    for dy in range(-(KEEP_SIZE // 2), KEEP_SIZE // 2 + 1):
        for dx in range(-(KEEP_SIZE // 2), KEEP_SIZE // 2 + 1):
            x, y = level.KEEP[0] + dx, level.KEEP[1] + dy
            assert grid[y][x] == ".", ("no room for the Keep", x, y, grid[y][x])
    grid[level.KEEP[1]][level.KEEP[0]] = "K"
    return grid


def check(level, grid):
    """Every gate must reach the Keep over open ground, and the rim must be closed."""
    width, height = level.WIDTH, level.HEIGHT
    for x in range(width):
        assert grid[0][x] not in WALKABLE and grid[height - 1][x] not in WALKABLE, ("open rim at column", x)
    for y in range(height):
        assert grid[y][0] not in WALKABLE and grid[y][width - 1] not in WALKABLE, ("open rim at row", y)
    seen = {level.KEEP}
    queue = deque([level.KEEP])
    while queue:
        x, y = queue.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            near = (x + dx, y + dy)
            if near not in seen and 0 <= near[0] < width and 0 <= near[1] < height and grid[near[1]][near[0]] in WALKABLE:
                seen.add(near)
                queue.append(near)
    for left, top, right, bottom in level.GATES:
        assert (left, top) in seen, ("gate cannot reach the Keep", left, top)


def write(path):
    level = load(path)
    grid = build(level)
    check(level, grid)
    name = os.path.basename(path)[:-3] + ".txt"
    out_path = os.path.normpath(os.path.join(ROOT, "..", "data", "levels", name))
    with open(out_path, "w") as out:
        header = level.HEADER
        assert header.rstrip().endswith("map:"), "header must end with map:"
        header = header.rstrip()[:-len("map:")] + "keep_size: %d\nmap:\n" % KEEP_SIZE
        out.write(header + "\n".join("".join(row) for row in grid) + "\n" + level.WAVES)
    print("wrote", out_path)


if __name__ == "__main__":
    wanted = sys.argv[1:]
    paths = sorted(glob.glob(os.path.join(ROOT, "levels", "*.py")))
    if wanted:
        paths = [path for path in paths if os.path.basename(path)[:-3] in wanted]
    if not paths:
        sys.exit("no such level")
    for path in paths:
        write(path)
