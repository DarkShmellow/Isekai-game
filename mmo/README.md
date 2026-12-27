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
Milestone 2.8 (Village_Update_007): a larger two-storey villager house (ground floor with
compact bathroom, real staircase, upper floor, separate reusable furniture) and lower air
speed with softer air momentum (ground movement unchanged).
Milestone 2.9 (Village_Update_008): first-person camera and mobile Shift Lock camera with
smooth switches and two new top-right touch buttons, fixed back door of the two-storey
house (it spun a full 360 degrees; now it stops at the open angle), and the staircase is
now an independent reusable scene with its own collision.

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

- PC: WASD or arrows move, Shift run, Space jump, E or F uses the nearest thing (open / close a door, talk to a villager), mouse looks, mouse wheel zooms, V switches third-person / first-person, C toggles Shift Lock, Esc frees the mouse (click to capture again).
- Phone: left stick moves (push it up to go forward, where the camera looks), drag anywhere else to turn the camera, RUN toggles walk / run, JUMP jumps, USE opens / closes a door or talks to a villager in reach. The top-right **3P/1P** button switches third-person / first-person; the **LOCK** button turns Shift Lock on / off (amber button and "SHIFT LOCK ON" text when on). The hint line shows the camera mode and what USE does right now.
- Villagers: 8 named people walk between their home house and their work spot. They open a house door, walk in, close it behind them, and do the same when they leave. Talk to one (E / USE) to see one short line in a bubble above the head.
- Smart villagers (update 6): they check that their whole body fits before they choose a way, go around walls, props, the player and other villagers, keep their destination, and only use a small last-resort step (max 0.3 m) when no way is free. They never squeeze through a gap that is too narrow for them.
- Graphics settings (update 6): SETTINGS button in the top-left corner opens a panel with Graphics quality (Low / Medium / High), Render scale (50-100 %) and Render distance (50-220 m). Changes apply at once and are saved in `user://settings.cfg`, so they stay after a restart. Touch and mouse both work. The panel blocks gameplay input while it is open; Close or X returns to the game.
- Air movement (update 7): ground movement is unchanged (fixed walk 2.2 m/s, run 6.5 m/s). In the air the top speed is lower (air walk 1.6 m/s, air run 4.0 m/s), the acceleration and turn rates are lower, and loose momentum drops faster when the stick is released. Air control still lets the player steer and adjust the direction slowly, so the player never reverses at once. Landing restores normal ground movement.
- Cameras (update 8): three modes. **Third person** is the normal orbit camera. **First person** puts the camera at the character's eye level (1.62 m) and hides the avatar, so the head cannot clip into the view; movement stays camera-relative and the character faces the camera direction. **Shift Lock** keeps the camera behind the character, the character always faces the camera direction and moves relative to it (strafing and walking backward keep the character facing forward). Touch drag rotates the camera in every mode. Changes blend smoothly (about 0.2 s). Shift Lock and first person never run at the same time: turning one on inside the other switches to it.
- Back door fix (update 8): the two-storey house back door used to spin a full 360 degrees when opened. The leaf now turns the short way: 100 degrees into the house, then back to the closed angle. All other doors use the same script and still work.
- Staircase (update 8): the two-storey staircase is now its own reusable scene `scenes/village/staircase.tscn` (`VillageStaircase`, own `StaticBody3D` and colliders) with the same look, size and placement. Walking over it is still one smooth ramp (real single-step walking is a later task).
- Two-storey house (update 7): a large villager home south-west of the plaza. It has a ground floor with a compact bathroom (own door), a real wooden staircase, an upper floor with a stairwell opening and railings, a front door, a back door, windows on both floors and a roof. Beds, tables, chairs, wardrobe, shower, toilet, sink and the other furniture are separate reusable objects, not part of the building mesh. Both floors are reachable by walking up the stairs.
- Movement speed is fixed: RUN on = run speed, RUN off = walk speed. The stick gives a direction only, so a small tilt near the center still walks at full walk speed.
- The run clip shows only near full run speed; when the speed drops a bit during a hard turn, the walk clip shows instead.

## What is in it

- `main.tscn` — root scene: World, Player, PlayerInput, UI. Only `scripts/core/game.gd` connects all of them.
- `scripts/world/` — `world.gd` (sky, sun, fog, water, spawn, village), `terrain.gd` (island heightmap mesh + collision, level village pad, dirt roads), `prop_scatter.gd` (trees and rocks outside the village clearing; tree collision is only the trunk, rock collision is a small convex hull from the rock shape), `village_layout.gd` (one shared plan: flat radius, clearing, roads).
- `scripts/world/village/` + `scenes/village/` — reusable village scenes: house, two_storey_house, staircase, door, well, blacksmith, market stall, farm plot, fence, barrel, cart, bench; `village_furniture.gd` builds the shared furniture (bed, chair, table, cabinet, wardrobe, shelf, hearth, rug, lantern, shower, toilet, sink and more); `village.gd` places everything from the plan and saves named location markers (used by the villagers).
- `scripts/npc/` — `village_life.gd` (roster of 8 villagers, day loop, builds the path graph), `villager.gd` (walks, steers around obstacles/people, opens/closes doors, talks), `villager_visual.gd` (anime look, name tag, talk bubble), `village_nav.gd` (path graph: 52 nodes, 298 body-capsule clearance links, AStar3D route, `segment_clear` / `spot_blocked`; multi-level points for the two-storey house stairs).
- `scripts/player/` — `player.gd` (movement simulation), `player_avatar.gd` (anime character visual + jump states), `camera_rig.gd` (third-person, first-person and Shift Lock camera modes).
- `scripts/core/player_input.gd` — keyboard, mouse and touch intent.
- `scripts/ui/touch_controls.gd` — on-screen stick and buttons (stick, JUMP, RUN, USE, 3P/1P view, LOCK); `set_blocked()` stops it while the settings panel is open.
- `scripts/ui/settings_menu.gd` + `scripts/core/game_settings.gd` — SETTINGS button and panel (drawn in code), and load/save/apply of graphics quality, render scale and render distance.
- `scripts/character/` — `mazat_char.gd`, copied from Another World: anime character with real idle / walk / run clips (`anim/loco.res`, Quaternius Universal Animation Library, CC0). The jump poses (takeoff, airborne, landing) are made in code because the model has no jump clip.
- `scripts/core/updater.gd` — in-game updater; `scripts/core/boot.gd` + `boot.tscn` — entry scene; `version.json` — latest version for the updater.
- `tests/test_foundation.gd` — headless checks (349 checks: scene, world, movement, every joystick direction, camera-relative movement, fixed speeds, air control, jump poses, prop collisions, village layout, bigger furnished houses, doorway geometry, doors open/close and collision, house entry/exit for all 5 houses, wall blocking, object collisions, detailed blacksmith, scarecrow, uneven terrain walk, camera near walls, mesh/shape budget, village life: path graph, villagers, talk bubble and hint, villager door use, warm interior lights; update 6: body-clearance links, narrow gap rejected/accepted, walking around the player and a static box, two villagers passing, small last-resort step, settings button/panel, touch + mouse input, quality presets, render scale, render distance + fog, saving and loading settings, joystick blocked behind the panel; update 7: air speed lower than ground speed, momentum drop when the stick is released in the air, air control, ground speeds unchanged, two-storey house structure and furniture separate, removing one furniture item leaves the structure, ceiling/floor/stairwell opening, windows on both floors, front/back/bathroom doors, walking in and out, bathroom entry, walking up and down the stairs, upper floor solid, nav route to the upper floor; update 8: third person default, V and 3P/1P first-person switch, eye-level camera, avatar hidden, camera-relative movement, facing the camera, jump in first person, touch look in first person and Shift Lock, smooth camera transition, 3P/1P <-> Shift Lock switches, Shift Lock indicator and hint, camera buttons fit and do not overlap other controls at four screen sizes; back door sweep 100 deg open and close (not 360/460), hinge side, open direction, collision follows leaf, other doors still work; staircase is a separate scene and body with its own shapes, unchanged look/position, ramp ray hits the staircase, and it works alone when placed elsewhere). Run with `--fixed-fps 60` for a quick run.
- `tools/render_map.gd` — dev tool that draws a top-down map picture (works headless). Add a second argument (for example `42`) for a zoomed village picture.
- `docs/world_map_preview.png` — whole island picture; `docs/village_map_preview.png` — village picture; `docs/camera_modes_preview.png` — mockup of the three camera modes and the new touch buttons; `docs/two_storey_house_preview.png` — mockup floor plan of the two-storey house; `docs/VILLAGE.md` — village structure, expansion notes and limits.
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
- The two-storey house, its staircase and the bathroom have not been seen on a screen. They were checked by headless physics walks only (player walks up and down the stairs and into the bathroom). Villagers can plan a path to the upper floor (the stairs fit their body), but the villager walking code does not climb stairs yet, and no villager lives in the new house.
- The camera modes (first person, Shift Lock), their smooth blends and the new 3P/1P and LOCK touch buttons have not been seen on a phone screen. They were checked by headless physics, input events and layout numbers only.
- No multiplayer code yet, no saving, no combat, no city, no crafting, no shop or money.
