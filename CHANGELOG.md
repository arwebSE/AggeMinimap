# Changelog

## 1.3.9

- Resize the minimap from 100 to 400 px per side. The chain control between the sliders toggles the aspect lock. Header spacing now goes down to −80 px.
- Hide the day/night icon, resize it from 50% to 150%, or choose its position from a dropdown. The zoom button position also uses a dropdown.
- Disable the right-click settings shortcut if you prefer. `/amm` still opens settings.
- Turn off custom terrain rendering to use Blizzard's terrain on wide maps. Native terrain can require an inset near the screen edge.
- Reorganize settings and group the minimap icon compatibility fix under Map Icons.

## 1.3.8

- Keep wide maps in place when entering buildings. The indoor minimap uses a centered native square and fills the surrounding area with black to match the indoor background.

## 1.3.7

- Fix the offset of nearby Blizzard quest and tracking markers on wide maps by restoring a centered square for native markers and pings. Wide terrain still reaches the screen edge in supported outdoor zones. Distant native markers can still gather at the inner square's edge.

## 1.3.6

- Wide maps can sit flush against the screen edge in supported outdoor zones with Rotate Minimap off. The renderer starts automatically and matches the terrain and addon waypoints to Blizzard's tracking scale across the rectangle.
- RestedXP and other HereBeDragons pins refresh when the map resizes. In the wide outdoor renderer, waypoints outside the visible terrain are hidden.
- Edit Mode highlights the visible map and header and restores the saved position after outdoor terrain loads. The native fallback keeps its square canvas on-screen to preserve terrain and ping alignment.
- Added Square and 4:3 Rectangle presets while keeping custom sizes. Hover the visible wide map to reveal the zoom buttons.
- Added an experimental, default-off Quest-area outline fix toggle to hide the native decorative quest-area ring for visual comparison. Shaded objective areas and quest icons are unchanged; switching it off restores the ring.

## 1.3.5

- Use the selected bold gold navigation arrow over a simplified dark map, keeping the shared satin-gold family frame. No minimap behavior changes.

## 1.3.4

- Refine the family icon into a richly shaded golden compass with cyan light and a dark map background for stronger fantasy character and small-size contrast.

## 1.3.3

- Replace the icon with a bold navigation arrow and simplified high-contrast map, using the shared Agge addon satin-gold frame. No minimap behavior changes.

## 1.3.2

- Consolidated compatibility tests to reduce repeated setup and overlapping scenarios while preserving the key behavior checks.
- No in-game behavior changes from 1.3.1.

## 1.3.1

- Added default-on "Minimap icon compatibility fix" in both settings views. Detects small draggable addon buttons using centered circular positioning, including AutoStartAttack, and keeps them on square/rectangular edges while dragging or resizing. Hover the checkbox or its label for a short explanation.
- Turning alignment off restores the last position requested by each addon. Quest pins, protected frames, native zoom controls, and LibDBIcon-managed buttons are excluded.
- Use the same edge offset as LibDBIcon for aligned custom buttons, avoiding staggered button positions caused by different addons' radius defaults.

## 1.3.0

- Fixed settings-window layering so opening or clicking AggeMinimap brings the full dialog in front of other settings windows.

## 1.2.9

- Removed the black padding around the addon icon so its frame fills the icon area.
- Development checks now use native Lua 5.1 and Python, with no Node.js dependencies.

## 1.2.8

- Matched AggeHealBot's welcome-message format and color: "AggeMinimap: v1.2.8 loaded. /amm for settings."

## 1.2.7

- Fixed empty strips and detached borders after enlarging the map or changing its proportions by refreshing native rendering while preserving zoom.
- Added Reset defaults to both settings views, restoring dimensions, spacing, aspect linking, and icon positions.
- Added separate width and height sliders, with aspect ratio linked by default and an option to resize independently.
- New profiles default to 200 × 200 and 0 px spacing; defaults are shown beside the controls, and existing saved sizes carry over.
- Allowed spacing down to −20 px to overlap the header with the map while keeping the full map inside Edit Mode bounds.
- The AggeMinimap settings window can now be moved by dragging its title bar.
- Restyled settings to match AggeHealBot, with the native character-window frame, dark background, gold selection outlines, and a two-column layout.

## 1.2.6

- Right-click the minimap to open AggeMinimap options.
- Added saved options for the sun/moon corner and zoom button edge in both settings views.
- Moved the zoom buttons and their hover area to the minimap's left edge.
- Anchored the sun/moon indicator to the top-left corner across map sizes and Edit Mode scales.

## 1.2.5

- Enabled publishing to CurseForge from verified GitHub version tags.
- Release uploads now wait for addon tests, package-layout checks, and matching manifest versions.
- No in-game behavior changes.

## 1.2.4

- Changed the in-game AddOns category from Maps to Map.
- Added automatic-packager configuration with the correct addon folder layout.
- Added the CurseForge project ID to both manifests.
- Added a separate packager build check to CI.

## 1.2.3

- Added the project icon to the in-game AddOns list.
- Listed AggeMinimap under the Maps category.

## 1.2.2

- Login/reload message now includes the installed version, read from addon metadata.

## 1.2.1

- Added the Map size and Spacing sliders to Options → AddOns → AggeMinimap.
- Both settings views update the same saved values and stay synchronized.
- Added a single login/reload message: "AggeMinimap: Loaded. /amm for settings."

Automated checks cover Options registration, synchronization, and the login message. In-game verification of this update is pending.

## 1.2.0-beta.1

First public beta for WoW Forever (interface 16001).

- Square minimap with a thin dark border and reduced decorative artwork.
- Single-row header with tracking, zone name, clock, calendar, and addon compartment.
- Header above/below follows Blizzard Edit Mode; removed the old two-row gap.
- `/amm` opens saved Map size and Spacing sliders.
- Map width and height stay equal when resized.
- Reapplies the skin after minimap rotation changes; defers changes during combat.

Automated checks pass. The latest header layout still needs in-game visual verification.
