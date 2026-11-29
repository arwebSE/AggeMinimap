# AggeMinimap

**[Download on CurseForge](https://www.curseforge.com/wow/addons/aggeminimap)** · [GitHub release](https://github.com/arwebSE/AggeMinimap/releases/latest)

A clean square or rectangular minimap for **WoW Forever**.

![AggeMinimap](assets/screenshots/square-minimap-in-game.png)

<details>
<summary>Settings and wide layout</summary>

![Map layout and button settings](assets/screenshots/map-size-and-spacing-settings.png)

![Wide minimap layout](assets/screenshots/wide-minimap-in-game.png)

</details>

- Separate width and height sliders from 100 to 400 px, linked by default, plus spacing from −80 to 40 px.
- Compact header above or below the map.
- Default-on **Minimap icon compatibility fix** for draggable buttons that use circular positioning. Hover the setting for details; turn it off if an addon needs its own layout.
- Move and scale with Blizzard Edit Mode.

Right-click the minimap, type **`/amm`**, or open **Options → AddOns → AggeMinimap** for settings. Defaults are **200 × 200** with **0 px spacing**; use **Reset defaults** to restore them.

Use **Show day/night icon** to hide or show the sun and moon. Adjust **Day/night icon size** from 50% to 150%, with 100% as the default. Turn off **Right-click to open settings** to disable that shortcut. The icon and shortcut are on by default.

For **Forever 1.60.1**. Use one minimap skin at a time.

Wide maps automatically draw terrain across the full rectangle outdoors in supported zones with Rotate Minimap off. They can sit against the top or bottom edge. Blizzard's markers and pings use a centered square and may appear at its edge when their locations are farther away. HereBeDragons waypoints can use the full rectangle. Other layouts use the native terrain renderer. Cropped native rectangles need an inset along their cropped edges.

Turn off **Use custom terrain rendering** to use Blizzard's outdoor terrain on wide maps. A wide map may need an inset from the screen edge in this mode.

[Report an issue](https://github.com/arwebSE/AggeMinimap/issues) · [AggeHealBot](https://www.curseforge.com/wow/addons/aggehealbot)

<details>
<summary>Manual installation</summary>

Extract the addon ZIP into your Forever client's `Interface/AddOns` folder. The path should be `Interface/AddOns/AggeMinimap/AggeMinimap.toc`. Restart the game after first installation.

</details>

<details>
<summary>Development and verification</summary>

Requires Lua 5.1 (including `luac`), Python 3, and PowerShell 7. Some systems name the Lua commands `lua5.1` and `luac5.1`.

```powershell
luac -p AggeMinimap/AggeMinimap.lua tests/runtime.lua
lua tests/runtime.lua
lua tests/runtime.lua delayed
python tests/check-inputs.py
python tests/check-release.py
./scripts/package.ps1
```

Automated tests check Lua syntax, manifests, rectangular dimensions, aspect linking, negative spacing, scaled header layouts, settings, load order and combat deferral in a simulated WoW environment. Client behavior and appearance also require in-game verification when changes are made. See [release testing](docs/TESTING.md).

The WoW simulation and behavior tests live in `tests/runtime.lua` and run directly with Lua. CI uses the native Lua 5.1 compiler for syntax checks and the interpreter for both loading modes. Python checks manifests, textures, and release packages without third-party dependencies.

The package script includes the addon, license, README and changelog. Local backups, development dependencies and submission assets are excluded. No external libraries or polling timers are required by the addon.

</details>

[MIT license](LICENSE).
