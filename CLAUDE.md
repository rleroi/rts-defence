# Bulwark

Top-down maze and trap defense game. Godot 4, GDScript. Milestones: setup, grid + building + path preview, enemies + waves + breaching, traps + gold, economy (wood/stone), content.

## Commands

- Run game: `godot --path .`
- Run tests: `godot --headless --path . --script tests/run_tests.gd` (exit code 1 on failure)

## Layout

- `scripts/core/` pure game logic, no nodes: `grid.gd` (terrain + structures), `flow_field.gd` (pathing), `level_loader.gd`, `data.gd`
- `scripts/view/` 3D rendering and camera; `scripts/ui/` HUD; `scripts/main.gd` builds the scene in code
- `data/` balance numbers (JSON) and ASCII levels (`data/levels/*.txt`)
- `tests/` headless suites; add new suite paths to `SUITES` in `tests/run_tests.gd`

## Conventions

- Scripts reference each other with `const X = preload(...)`, not `class_name`, so headless runs need no editor import.
- Logic in `scripts/core` must stay runnable headless: no node or rendering dependencies.
- No balance numbers in code; put them in `data/*.json`.
- Level terrain (rock, water, pit) is never breakable. Only player structures block and break.
- Pathing rule: enemies follow the solid flow field while a route exists; only when sealed do they follow the breach field and attack structures.
- Placeholder art (mflux-generated 2D textures, quick Blender models) goes only in `assets/placeholder/`, every file named `placeholder_*`. Final art goes elsewhere in `assets/`. `grep -r placeholder_` must find every use.
