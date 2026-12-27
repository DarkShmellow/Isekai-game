# Isekai MMO — foundation prototype

Godot 4.8 project for the online 3D isekai fantasy MMORPG.
Milestone 1: one island you can walk, run and jump around in third person, on PC and on a phone.
Milestone 2 (Village Prototype 001): a small medieval fantasy village on a level pad in the
middle of the island: 5 enterable furnished houses with hinged doors, plaza with well and
benches, 3 market stalls, an open blacksmith workshop, a fenced farm field, dirt roads and
paths, barrels, carts and fences, with woodland and hills around it. See `docs/VILLAGE.md`.
Milestone 2.5 (Village_Prototype_001_Polished): bigger furnished houses with 5 layouts,
interactive doors, fixed doorway beam, centred scarecrow, detailed blacksmith interior and
momentum-based air control.
Milestone 2.6 (Village_Life_001): 8 named villagers walk the village paths, open and close
the house doors, talk to the player when you use E / USE, and warm lantern lights now
light the houses and the forge.

The old single-player game "Another World" lives in `../godot` and is not changed by this project.

## Run it

- Editor: open `project.godot` in Godot 4.8 and press Play. Main scene: `boot.tscn` (loads `main.tscn`).
- Command line (this is also the headless test command):

```
godot --headless --path . --import
godot --headless --path . --script res://tests/test_foundation.gd
```

`-- --touch` on the command line forces the touch controls on a PC (mouse acts as one finger).

## Controls

- PC: WASD or arrows move, Shift run, Space jump, E or F uses the nearest thing (open / close a door, talk to a villager), mouse looks, mouse wheel zooms, Esc frees the mouse (click to capture again).
- Phone: left stick moves (push it up to go forward, where the camera looks), drag anywhere else to turn the camera, RUN toggles walk / run, JUMP jumps, USE opens / closes a door or talks to a villager in reach. The hint line shows what USE does right now.
- Villagers: 8 named people walk between their home house and their work spot. They open a house door, walk in, close it behind them, and do the same when they leave. Talk to one (E / USE) to see one short line in a bubble above the head.
- Smart villagers (update 6): they check that their whole body fits before they choose a way, go around walls, props, the player and other villagers, keep their destination, and only use a small last-resort step (max 0.3 m) when no way is free. They never squeeze through a gap that is too narrow for them.
- Graphics settings (update 6): SETTINGS button in the top-left corner opens a panel with Graphics quality (Low / Medium / High), Render scale (50-100 %) and Render distance (50-220 m). Changes apply at once and are saved in `user://settings.cfg`, so they stay after a restart. Touch and mouse both work. The panel blocks gameplay input while it is open; Close or X returns to the game.
- Air movement: the ground is responsive. In the air the control is low, so a jump keeps most of the momentum and changing direction takes much longer. Landing restores normal ground control.
- Movement speed is fixed: RUN on = run speed, RUN off = walk speed. The stick gives a direction only, so a small tilt near the center still walks at full walk speed.
- The run clip shows only near full run speed; when the speed drops a bit during a hard turn, the walk clip shows instead.

## What is in it

- `main.tscn` — root scene: World, Player, PlayerInput, UI. Only `scripts/core/game.gd` connects all of them.
- `scripts/world/` — `world.gd` (sky, sun, fog, water, spawn, village), `terrain.gd` (island heightmap mesh + collision, level village pad, dirt roads), `prop_scatter.gd` (trees and rocks outside the village clearing; tree collision is only the trunk, rock collision is a small convex hull from the rock shape), `village_layout.gd` (one shared plan: flat radius, clearing, roads).
- `scripts/world/village/` + `scenes/village/` — reusable village scenes: house, door, well, blacksmith, market stall, farm plot, fence, barrel, cart, bench; `village_furniture.gd` builds the shared interior furniture; `village.gd` places everything from the plan and saves named location markers (used by the villagers).
- `scripts/npc/` — `village_life.gd` (roster of 8 villagers, day loop, builds the path graph), `villager.gd` (walks, steers around obstacles/people, opens/closes doors, talks), `villager_visual.gd` (anime look, name tag, talk bubble), `village_nav.gd` (path graph: 42 nodes, body-capsule clearance links, AStar3D route, `segment_clear` / `spot_blocked`).
- `scripts/player/` — `player.gd` (movement simulation), `player_avatar.gd` (anime character visual + jump states), `camera_rig.gd` (third-person camera).
- `scripts/core/player_input.gd` — keyboard, mouse and touch intent.
- `scripts/ui/touch_controls.gd` — on-screen stick and buttons; `set_blocked()` stops it while the settings panel is open.
- `scripts/ui/settings_menu.gd` + `scripts/core/game_settings.gd` — SETTINGS button and panel (drawn in code), and load/save/apply of graphics quality, render scale and render distance.
- `scripts/character/` — `mazat_char.gd`, copied from Another World: anime character with real idle / walk / run clips (`anim/loco.res`, Quaternius Universal Animation Library, CC0). The jump poses (takeoff, airborne, landing) are made in code because the model has no jump clip.
- `scripts/core/updater.gd` — in-game updater; `scripts/core/boot.gd` + `boot.tscn` — entry scene; `version.json` — latest version for the updater.
- `tests/test_foundation.gd` — headless checks (244 checks: scene, world, movement, every joystick direction, camera-relative movement, fixed speeds, air control, jump poses, prop collisions, village layout, bigger furnished houses, doorway geometry, doors open/close and collision, house entry/exit for all 5 houses, wall blocking, object collisions, detailed blacksmith, scarecrow, uneven terrain walk, camera near walls, mesh/shape budget, village life: path graph, villagers, talk bubble and hint, villager door use, warm interior lights; update 6: body-clearance links, narrow gap rejected/accepted, walking around the player and a static box, two villagers passing, small last-resort step, settings button/panel, touch + mouse input, quality presets, render scale, render distance + fog, saving and loading settings, joystick blocked behind the panel). Run with `--fixed-fps 60` for a quick run.
- `tools/render_map.gd` — dev tool that draws a top-down map picture (works headless). Add a second argument (for example `42`) for a zoomed village picture.
- `docs/world_map_preview.png` — whole island picture; `docs/village_map_preview.png` — village picture; `docs/VILLAGE.md` — village structure, expansion notes and limits.
- `DEVLOG.md` — what is done, what is unfinished, what is next.

## Updates in the game

- Isekai MMO has its own updater, separate from Another World. It checks `mmo/version.json` on GitHub (`main` branch) at start.
- If `version` is higher than the version in the app, it downloads the small patch file `pck` (a `.pck` kept in the repo under `mmo/updates/`), checks `pck_sha256` and `pck_size`, and saves it in `user://updates/v<version>.pck`.
- A small panel at the top shows the download progress. When it is done, close the game and open it again: the new patch loads before the game starts.
- No internet: the game starts as usual and tries again later (every 2 minutes).
- `scripts/core/updater.gd` is the updater (autoload `Updater`). `BUILT_VERSION` there is the version built into the APK; bump it for every new full APK.
- `scripts/core/boot.gd` (`boot.tscn`) is the small entry scene; it loads `main.tscn` (real game) after the patch is loaded. A patch cannot change `boot.gd` or `updater.gd`.
- Make a patch with `tools/make_mmo_patch.sh <N>` (from the workspace root). Then put `mmo/updates/v<N>.pck` in the repo and set `version`, `pck`, `pck_sha256`, `pck_size` in `mmo/version.json`.

## Known limits

- Not tested on a phone screen. This sandbox has no GPU or display, so the 3D look of the village, the jump poses and the joystick feel are not checked on screen here.
- The APK installs and the update flow was tested on a Linux build, not on an Android device.
- Villagers use a hand-built path graph (body-capsule clearance), not a navigation mesh. They steer around each other and the player softly; the player can still walk through a villager who stands still.
- The settings panel, render scale, fog, MSAA and shadows have not been seen on a phone screen. No real phone FPS has been measured. Render distance controls the camera far plane, fog and shadow distance only (no per-object hiding yet).
- All villagers share one look (only one boy character part set exists); they differ by size, name, role and lines.
- No multiplayer code yet, no saving, no combat, no city, no crafting, no shop or money.
