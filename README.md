# Bulwark

![Bulwark](docs/cover/cover_title_630x500.jpg)

Top-down maze and trap defense game with a real-time economy. Build walls, traps and towers around your Keep, put woodcutters, quarries and farms to work, and hold out against hordes coming through the mountain passes.

Early alpha. All art and sound are placeholders.

![A wave walking into a kill lane: tar, fire, spikes and a blade wheel between walls topped with archer posts and ballistas](docs/screenshots/battle.jpg)

![Keep, walls, traps and economy buildings](docs/screenshots/buildings.jpg)

![Level menu](docs/screenshots/menu.jpg)

## Play

Download a build for Linux (x86-64), Windows (x86-64) or macOS (Apple silicon) from the [releases page](https://github.com/rleroi/rts-defence/releases).

- **Windows**: unzip, run `Bulwark.exe`. Windows may warn about an unknown publisher: "More info", then "Run anyway".
- **Linux**: unzip, `chmod +x Bulwark.x86_64`, run it.
- **macOS** (Apple silicon): paste this into Terminal. It downloads the newest build into `~/Applications` and starts it:

  ```
  curl -fsSL https://raw.githubusercontent.com/rleroi/rts-defence/main/install-macos.sh | bash
  ```

  The build is not notarized by Apple, so a copy downloaded with a browser is blocked ("damaged" or "cannot be opened"). If you downloaded the zip yourself: unzip it and run `xattr -dr com.apple.quarantine Bulwark.app`, or try to open it once and then allow it under System Settings, Privacy & Security, "Open Anyway".

Controls are listed at the foot of the pause menu (Esc).

## Run from source

Needs [Godot 4.8](https://godotengine.org/).

```
godot --path .
```

Tests: `godot --headless --path . --script tests/run_tests.gd`

`CLAUDE.md` holds the design notes and the developer commands.
