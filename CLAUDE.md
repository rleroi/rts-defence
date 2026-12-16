# Bulwark

Top-down maze and trap defense game. Godot 4, GDScript. Milestones: setup, grid + building + path preview, enemies + waves + breaching, traps + gold, economy (wood/stone), content.

## Design direction (from the owner)

- Feel: trap-defense planning plus castle walls plus horde survival. Only building is tile based; enemies move freely as a crowd, never one per tile.
- Maps are large (level 1 is 150x96) with room for RTS-style economy. Main roads are 4 to 5 cells wide or open fields.
- The stronghold (Keep) always sits in the middle of the map; enemies come from several spawn gates (mountain passes) on the edges.
- One route per gate, shown as one animated line. The line decides which side of each obstacle and which turn the crowd takes; enemies spread a few cells to either side of it in the open and need not walk on it. A crowd never forks around an obstacle (`scripts/core/gate_route.gd`). Enemies knocked off the route fall back to the shared flow field.
- Hordes should grow large over time, so keep the enemy step loop cheap.
- Economy runs in real time, Stronghold style, with no direct unit control: placing a woodcutter hut or quarry hires a worker who walks out from the stronghold and works alone. Woodcutters fell trees in reach and carry wood back to their hut; quarries sit on stone sites and never run out. Gold comes from kills.
- Forests block movement and building until felled, and stay felled. Cutting can open a new enemy route.
- Waves arrive on a countdown (`prep_seconds` in the level header); calling one early pays bonus gold.
- Enemy types: grunt, runner, brute, sapper (breaks through structures whenever that is quicker for it than walking around), flyer (straight line over everything, ignores floor traps, only ranged structures hit it).
- Enemies ignore workers. Buildings are treated like barricades: attacked only when no open route exists.
- Build menu is split into groups (`group` in `data/structures.json`): Defense and Economy.
- Full block is allowed: sealed-in enemies break player structures. Level terrain is never breakable and must look clearly different from player structures.

## Commands

- Run game: `godot --path .`
- Screenshot of a staged scene: `godot --path . --script tests/screenshot.gd -- /absolute/out.png [sealed] [traps] [wave <number>]`
- Regenerate level 1 after editing its layout: `python3 tools/make_level_01.py` (do not hand-edit `data/levels/level_01.txt`)
- Timings for pathing and the last wave: `godot --headless --path . --script tests/benchmark.gd`
- Scripted players on level 1, prints how each wave went (use for balance): `godot --headless --path . --script tests/playtest.gd -- [idle|economy|turtle|ring]`. Reference results: idle loses in wave 2, turtle in wave 3, ring wins with about a third of the Keep left.
- Where enemies make poor progress (corner and lane bugs): `godot --headless --path . --script tests/stall_check.gd -- [barricades]`. Healthy is well under 1% stalled samples and every wave cleared.
- Mouse, drag, hotkeys and menu clicks through the real scene, no window: `godot --headless --path . --script tests/input_check.gd`
- Prefer the headless tools while the owner is playing: `tests/screenshot.gd` opens a window and takes focus.
- Run tests: `godot --headless --path . --script tests/run_tests.gd` (exit code 1 on failure)

## Layout

- `scripts/core/` pure game logic, no nodes: `grid.gd` (terrain + structures), `flow_field.gd` (enemy pathing), `gate_route.gd` (one line per gate), `pathfinder.gd` (worker paths), `level_loader.gd`, `data.gd`
- `scripts/sim/` rules without rendering: `simulation.gd` (building, resources, countdown, waves, enemy steering, traps), `workforce.gd` + `worker.gd` (gathering), `enemy.gd`, `waves.gd`
- `scripts/view/` 3D rendering and camera; `scripts/ui/` HUD; `scripts/main.gd` builds the scene in code
- `data/` balance numbers (JSON) and ASCII levels (`data/levels/*.txt`)
- `tests/` headless suites; add new suite paths to `SUITES` in `tests/run_tests.gd`

## Conventions

- Scripts reference each other with `const X = preload(...)`, not `class_name`, so headless runs need no editor import.
- Every test ends with `done()`; the runner fails tests that stop early on a script error.
- Logic in `scripts/core` and `scripts/sim` must stay runnable headless: no node or rendering dependencies.
- No balance numbers in code; put them in `data/*.json`.
- Rock, water and pits never change and are never breakable. Trees change only by felling. Only player structures block and break.
- Pathing rule: enemies follow the solid flow field while a route exists; only when sealed do they follow the breach field and attack structures.
- Placeholder art (mflux-generated 2D textures, quick Blender models) goes only in `assets/placeholder/`, every file named `placeholder_*`. Final art goes elsewhere in `assets/`. `grep -r placeholder_` must find every use.
