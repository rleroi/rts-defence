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
- Enemy types: grunt, runner, brute, sapper (breaks through structures whenever that is quicker for it than walking around), flyer (straight line over everything, ignores floor traps, only ranged structures hit it), scuttler (tiny, fast), shieldbearer (armor: taken off every hit, except fire and piercing shots), shaman (heals others nearby), brood mother (releases scuttlers on death), siege ram (armored sapper, cannot be snared), warlord (boss), raider (burns economy buildings it can see).
- Traps and towers combine: tar marks enemies as tarred, fire burns tarred enemies harder; snares hold; swinging maces (type id `swing_log`) and mortars hit groups; ballistas pierce armor.
- Left click on a built structure selects it: details stay bottom right with Upgrade / Repair / Sell buttons (Esc or a click elsewhere deselects). Keys U, F and right mouse still work on the structure under the pointer.
- Archer posts and ballistas can be built on top of a stone wall (`mount {on, range_bonus}` in `data/structures.json`): one structure with the health of both (`structure.base` keeps the wall), more range, and tower hunters cannot reach it. Selling the tower leaves the wall.
- Every structure has upgrades (`upgrades` in `data/structures.json`: name, cost, `set` merged over the definition). U upgrades the structure under the cursor.
- A structure enemies are hitting cannot be repaired until `repair_lockout_seconds` (`data/economy.json`) after the last hit.
- People, Stronghold style: every working building needs one worker, workers need housing (houses), eat food (farms) and pay gold tax while fed. Iron (mines on iron sites) pays for heavy weapons and upgrades. A market trades resources for gold in lots. Numbers in `data/economy.json`.
- A work building that is not producing says why: `workforce.status(cell)` gives `housing` (no free bed), `route` (no way there from the stronghold; nobody is hired, retried every 2 s), `walking` or `no_trees`. Shown as a coloured "!" over the building (`scripts/view/vacancy_view.gd`), a HUD warning line and the hover text.
- Enemies ignore workers. Buildings are treated like barricades: attacked only when no open route exists. Exception: hunters (`hunts {what: tower|economy, radius}` in `data/enemies.json`) leave the route to wreck a structure of their kind when it is within the radius and nothing stands between. Brutes and the warlord hunt towers, raiders hunt economy buildings. A wall in the line of sight protects the building.
- Build menu is split into groups (`group` in `data/structures.json`): Walls, Traps, Towers, Economy.
- HUD layout follows the owner's mockup: resource bar with income per minute top left, countdown / wave / Keep health top centre, minimap top right (click to move the camera; gates of the coming wave pulse), group tabs and structure cards bottom left, controls bottom right. Gates the coming wave uses also get a bright label listing what they send and a light beacon in the world.
- Full block is allowed: sealed-in enemies break player structures. Level terrain is never breakable and must look clearly different from player structures.

## Commands

- Run game: `godot --path .`
- Screenshot of a staged scene: `godot --path . --script tests/screenshot.gd -- /absolute/out.png [sealed] [traps] [wave <number>]`
- Regenerate level 1 after editing its layout: `python3 tools/make_level_01.py` (do not hand-edit `data/levels/level_01.txt`)
- Timings for pathing and the last wave: `godot --headless --path . --script tests/benchmark.gd`
- Scripted players on level 1, prints how each wave went (use for balance): `godot --headless --path . --script tests/playtest.gd -- [idle|economy|turtle|ring]`. Reference results (10 waves): idle loses in wave 2, turtle in wave 3, ring wins with 6 of 30 Keep left (loses 13 in wave 3, 11 in wave 8, and 15 archer posts to brutes in wave 10). A ring run takes about 2 minutes and also prints who got through and what was destroyed each wave, and kills and damage per structure type.
- Where enemies make poor progress (corner and lane bugs): `godot --headless --path . --script tests/stall_check.gd -- [barricades]`. Healthy is well under 1% stalled samples and every wave cleared.
- Mouse, drag, hotkeys and menu clicks through the real scene, no window: `godot --headless --path . --script tests/input_check.gd`
- Prefer the headless tools while the owner is playing: `tests/screenshot.gd` opens a window and takes focus.
- Recut HUD icons from the generated sheets in `assets/placeholder/source/` (boxes are in the script): `godot --headless --path . --script tools/cut_placeholder_icons.gd [-- /absolute/contact_sheet.png]`. Sheets a and b have a grey background that the tool keys out; c (frames), e (buttons, minimap frame, small UI icons) and f (structures, enemy badges) have real transparency and are only trimmed and scaled. Icons are named after the resource, the structure type id, `enemy_<type id>` or `tab_<group>`; frames are `placeholder_frame_<name>.png`; `scripts/ui/icons.gd` loads them and the HUD falls back to colour blocks when one is missing.
- Rebuild placeholder 3D models (needs Blender; edit shapes in the script, not in Blender): `blender --background --python tools/make_placeholder_models.py`, or run the file from Blender's Scripting tab. Writes `assets/placeholder/placeholder_model_<name>.glb` for every structure type id, `keep`, `tree`, `site_stone`, `site_iron`, `worker` and `enemy_<type id>`. Each model is one surface coloured by vertex colours (one shared material), people face +Y in Blender; `scripts/view/models.gd` loads them at run time and the view falls back to a plain box when one is missing. Look at them in game: `tests/screenshot.gd -- /absolute/out.png models`.
- Map materials are placeholder shaders in `assets/placeholder/placeholder_{ground,rock,water}.gdshader` (procedural, world-space, no textures), loaded through `Models.terrain()`; missing files fall back to flat colours.
- Enemies are drawn with one MultiMesh per type (`scripts/view/enemies_view.gd`), status as a per-instance tint. Keep it that way: no node per enemy.
- Replays: every game played in a window is logged to `user://replays/replay_<date>_<time>.jsonl` (on macOS `~/Library/Application Support/Godot/app_userdata/Bulwark/replays/`) by `scripts/replay_log.gd`: player actions, destroyed structures, a report and snapshot per wave, the result. Read them with `godot --headless --path . --script tests/replay_report.gd -- [latest|all|/absolute/file.jsonl]`. Use these to see how the owner actually plays before balancing.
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
