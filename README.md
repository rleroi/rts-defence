# Mazekeep

![Mazekeep](docs/cover/cover_plain_630x500.jpg)

Top-down maze and trap defense game with a real-time economy. Build walls, traps and towers around your Keep, put woodcutters, quarries and farms to work, and hold out against hordes coming through the mountain passes.

Early alpha. All art and sound are placeholders.

![The last wave of the Four Passes inside a maze of spikes, fire and blade wheels](docs/screenshots/battle.jpg)

![The same stronghold from above between two waves: walls with ballistas and archers, trap corridors, houses, farms and a market](docs/screenshots/maze.jpg)

![Crowds from three gates meet at the entrance of the maze](docs/screenshots/entrance.jpg)

![Level menu](docs/screenshots/menu.jpg)

## Play

Download a build for Linux (x86-64), Windows (x86-64) or macOS (Apple silicon) from the [releases page](https://github.com/rleroi/rts-defence/releases).

- **Windows**: unzip, run `Mazekeep.exe`. Windows may warn about an unknown publisher: "More info", then "Run anyway".
- **Linux**: unzip, `chmod +x Mazekeep.x86_64`, run it.
- **macOS** (Apple silicon): paste this into Terminal. It downloads the newest build into `~/Applications` and starts it:

  ```
  curl -fsSL https://raw.githubusercontent.com/rleroi/rts-defence/main/install-macos.sh | bash
  ```

  The build is not notarized by Apple, so a copy downloaded with a browser is blocked ("damaged" or "cannot be opened"). If you downloaded the zip yourself: unzip it and run `xattr -dr com.apple.quarantine Mazekeep.app`, or try to open it once and then allow it under System Settings, Privacy & Security, "Open Anyway".

Controls are listed at the foot of the pause menu (Esc). What changed per version: [CHANGELOG.md](CHANGELOG.md).

## Run from source

Needs [Godot 4.8](https://godotengine.org/).

```
godot --path .
```

Tests: `godot --headless --path . --script tests/run_tests.gd`

`CLAUDE.md` holds the design notes and the developer commands.
