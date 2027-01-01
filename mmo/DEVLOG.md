# Isekai MMO — development log

## Milestone 1 — Foundation (25 Dec 2026) — DONE (headless checks pass)

Goal: a playable 3D prototype: island environment, third-person player, follow camera, clean structure, tests.

### Built

- New separate Godot 4.8 project in `mmo/` (Mobile renderer, 1280x720, landscape). The old game `godot/` is untouched.
- World (`scripts/world/`):
  - `terrain.gd`: 256 m island from FastNoiseLite, 128x128 quads (2 m cells), vertex colours (sand, grass, rock, snow), trimesh collision that matches the mesh, flat spawn pad, `height_at(x, z)`.
  - `world.gd`: ProceduralSky + WorldEnvironment (AgX tonemap, sky ambient, distance fog), DirectionalLight3D sun with shadows, water plane at y = 0, spawn point, `kill_y` = -25.
  - `prop_scatter.gd`: 70 low-poly trees + 45 rocks, deterministic per seed, each a StaticBody3D (player and camera collide), kept off the spawn pad.
- Player (`scripts/player/`):
  - `player.gd`: CharacterBody3D simulation. Camera-relative move, walk 2.2 m/s, run 6.5 m/s, smooth accel/decel, jump 1.5 m (gravity 22), jump buffer 0.12 s, smooth turn, states idle/walk/run/air. No input or render code in it.
  - `player_avatar.gd`: anime character (Mazat parts, copied from Another World) + idle/walk/run clips; capsule fallback if files are missing.
  - `camera_rig.gd`: yaw/pitch pivot + SpringArm3D (sphere probe, excludes the player) + Camera3D, mouse/touch look, wheel zoom, pitch clamp.
- Input (`scripts/core/player_input.gd`): keyboard actions (WASD/arrows, Shift, Space), captured mouse look, wheel zoom, touch signals; touch and mouse can mix.
- Touch UI (`scripts/ui/touch_controls.gd`): drawn in code; left stick, drag-to-look, RUN toggle, JUMP; per-finger tracking (each touch index owned by one control).
- Wiring (`scripts/core/game.gd`): spawn, dependency injection, touch/desktop mode switch, Esc mouse toggle, fall-out-of-world respawn.
- Scenes: `main.tscn` → `scenes/world.tscn` + `scenes/player.tscn` + UI.
- Tests: `tests/test_foundation.gd` — 53 checks: scene, sky/sun/camera, anime avatar + clips, terrain land+sea, prop placement, raycast vs ground height, landing, walk speed, run speed, stop, jump height, camera behind player, look, camera-relative move, zoom, pitch clamp, multi-finger touch stick/look/jump/run. Runner exits 1 on any failed check.
- Map preview tool: `tools/render_map.gd` → `docs/world_map_preview.png` (CPU drawing, no GPU needed).

### Checks run

- `--import`: exit 0 (only the sandbox fontconfig warning).
- `tests/test_foundation.gd`: 53 passed, 0 failed, exit 0.
- Smoke run `--headless --fixed-fps 60 --quit-after 240 res://main.tscn`: exit 0, no errors, `ISEKAI_READY` printed once.
- Earlier failing run exited 1, so the test runner really fails on errors.
- Reported numbers: spawn (-4.5, 4.63, -7.79); walk 2.2 m/s; run 6.5 m/s; jump peak 1.57 m; camera 6.14 m behind and above; terrain height -9.0 .. 11.4 m.

### Not done / not verified

- Look on a real screen: no GPU and no display here, so nobody has seen the 3D view yet. Terrain colours, sky, fog, camera feel and touch layout need a check on a PC or phone.
- No jump / fall animation clip (avatar shows idle pose in the air).
- No swimming or water collision: walking into the sea means walking on the sea floor.
- Android APK build: not tested on an Android device here (no device, no screen).
- No multiplayer, no server, no accounts, no saving, no combat, no NPCs, no buildings, no tower.
- No gamepad mapping yet.

## Architecture notes (for the next milestones)

- One-way flow: `PlayerInput` (intent) → `Player` (simulation) → `PlayerAvatar` + `CameraRig` (presentation). `game.gd` is the only place that connects them.
- Where multiplayer goes later (not built yet, no placeholder code): the same `Player` simulation should run on an authoritative server. Client sends move/run/jump intent; server owns position, health and world state; the client only renders its copy and predicts its own avatar. `World` is seeded and deterministic so both sides can build the same terrain. `Net` code will get its own `scripts/net/` folder.
- Where saving goes later: player accounts and dorm room data are server-side (database), not inside the client scene.

## Next steps (suggested, not approved yet)

1. Look and feel pass on a real device: lighting, terrain colours, camera distance, touch button sizes.
2. Jump and fall poses for the avatar; maybe 1-2 extra clips.
3. Choose and set up the online plan: dedicated headless Godot server (ENet or WebSocket) with a lobby and one island, or a hosted backend. Needs a decision from the user because it costs money or needs a host that is free (e.g. a spare PC or a free host).
4. Android export preset + APK build for this project.
5. Then start real gameplay systems one at a time (combat, tower, professions...) as separate milestones.

## Milestone 1.5 — APK + automatic updates (2026-12-26)

- Android APK built: `IsekaiMMO-v1.apk` (28 MB, signed, arm64-v8a, Android 7+, package `com.anotherworld.mmo`). It installs next to Another World.
- In-game updater added: `scripts/core/updater.gd` (autoload `Updater`) checks `mmo/version.json` on GitHub, downloads a small patch `.pck` from `mmo/updates/`, checks sha256 + size, and loads it on the next start. It has its own version number, separate from Another World.
- Entry scene is now `boot.tscn` (`scripts/core/boot.gd`), which opens `main.tscn` after the patch is loaded. A patch cannot change `boot.gd` or `updater.gd`.
- Panel at the top shows download progress. Offline: the game starts normally and retries every 2 minutes.
- Tested on a Linux export (base v1 + test patch v2 served over local HTTP): version check, patch download, hash check, save to `user://updates/v2.pck`, applied on the next start, offline start, and bad hash rejected (no save). 53 headless checks still pass.
- Not tested: the APK on a real Android phone (no device here).
- Tool: `tools/make_mmo_patch.sh <N>` builds `mmo/updates/v<N>.pck`.

## Milestone 1.6 — Playtest fixes: joystick, collisions, jump pose (2026-12-26)

Feedback: stick forward moved the player backward; prop collisions did not match the models; jump needs an animation; RUN should force run, stick near center should still walk; turning should look like walking when speed drops.

### Changed

- `scripts/ui/touch_controls.gd`: the stick output `move` is now in intent space (x = right, y = forward). Screen y grows down, so `_update_stick` flips y. The stick knob drawing flips y back. Left/right, diagonals and look/jump/run are unchanged.
- `scripts/core/player_input.gd`: the touch stick gives a direction only (normalized above deadzone 0.15). Keyboard path unchanged.
- `scripts/player/player.gd`: fixed speeds (RUN on = `run_speed`, RUN off = `walk_speed`); a small tilt near the center walks at full walk speed. Run state (`run` clip) needs `horizontal_speed >= lerpf(walk_speed, run_speed, run_anim_fraction)` (0.8), so a speed drop during a hard turn shows the walk clip. Camera-relative direction math unchanged.
- `scripts/world/prop_scatter.gd`: tree collider is the trunk only (radius 0.26 * s, height 2.4 * s, down from 0.35 / 2.6). Rock collider is a `ConvexPolygonShape3D` built from the scaled rock mesh points (54 points), placed exactly on the visible rock; before it was a bigger sphere that reached above the rock.
- `scripts/character/mazat_char.gd`: new code-made jump pose (`mode == "jump"`, `jump_kind` = takeoff / air / land, `jump_phase`, `jump_vy`). The model has no jump clip, so the pose is built in code like the sneak / crawl poses.
- `scripts/player/player_avatar.gd`: listens to `jumped` / `landed`; plays takeoff pose 0.16 s, airborne pose (rise vs fall by vertical speed), landing pose 0.24 s, then idle / walk / run again.
- `tests/test_foundation.gd`: 53 -> 96 checks. Adds all stick directions (unit + end-to-end through PlayerInput and Player), camera turned 90 degrees, fixed walk speed near center, RUN on / off with small tilt, walk clip on speed drop during a turn, takeoff / air / land / back to idle, tree trunk cylinder vs mesh, ray through leaves hits nothing, player stopped at a trunk on the ground, rock hull top and side vs the visible rock.

### Checks run

- `tests/test_foundation.gd`: 96 passed, 0 failed, exit 0.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY` printed once.
- Patch v2 built with `tools/make_mmo_patch.sh 2`; `mmo/version.json` set to version 2.

### Not verified

- Nobody has looked at the new jump pose or the stick feel on a screen: no GPU, no display, no phone here. The pose angles are a first try and may need tuning after a playtest.
- The jump pose is code-made, not a motion-capture clip. A real jump clip would need a source animation (for example the Quaternius Universal Animation Library again) retargeted onto the skeleton like idle / walk / run.

## Milestone 2 — Village_Prototype_001 (26 Dec 2026) — DONE (headless checks pass)

Goal: one small, believable medieval fantasy village on a level pad in the middle of the
island, inside natural hills, rocks and woodland. No city, no NPCs, no new gameplay systems.

### Built

- `scripts/world/village_layout.gd`: one shared plan. Level pad radius 34 m + 14 m blend,
  woodland clearing 42 m, plaza radius 7 m, 11 dirt roads/paths (list of segments + width).
- `terrain.gd`: bigger level pad around the spawn point (`FLAT_RADIUS` / `FLAT_BLEND` from the
  plan); `dirt_at()` and `ground_color()` paint the plaza and roads into the terrain colours
  (no extra road meshes). Terrain outside the pad is unchanged: hills, rock and sea.
- `prop_scatter.gd`: clearing radius is now a parameter (`VillageLayout.CLEAR_RADIUS`);
  world has 120 trees + 55 rocks around the village.
- Reusable village scenes in `scenes/village/` + scripts in `scripts/world/village/`:
  - `house` (exported size, colours, roof, chimney, table): timber-frame walls on a stone
    base, gable roof, gable ends, windows, real 1.4 m x 2.2 m doorway on the +Z side,
    wood floor, corner table. The same scene makes 4 houses and 1 bigger inn.
  - `well`: stone ring (cylinder collider), water surface, posts, small roof, rope and bucket.
  - `blacksmith`: open front, back/side walls, roof, glowing forge + hood/chimney, anvil,
    workbench, tool rack, quench trough.
  - `market_stall`: posts, counter, sloped cloth awning (rotated box collider), goods.
  - `farm_plot`: 6 soil rows with alternating wheat and vegetable plants + scarecrow (visual).
  - `fence` (2 m, exact post/rail boxes, colliders), `barrel` (cylinder), `cart` (bed box,
    wheel cylinders, handle boxes, sacks), `bench` (seat, back, side frames).
  - `village_util.gd`: shared material cache + `box` / `cyl` / `collider_box` / `collider_cylinder`
    helpers, so every solid part gets a shape of the same size.
- `village.gd`: places 5 houses, 3 stalls, well, blacksmith, farm + 23 fences, 2 benches,
  5 barrels, 2 carts from plan arrays (local coordinates relative to the village center).
  Shared wall/roof palettes keep the settlement coherent. Saves `markers` (named world
  points: doors, inside each house, stalls, well, blacksmith, farm gate, roads) for the NPC
  milestone. `map_marks` feeds the map picture tool.
- `world.gd`: builds the village after terrain and props; `world.village` reference.
- `tools/render_map.gd`: uses `ground_color`; draws village marks; optional zoom argument.
  New picture: `docs/village_map_preview.png` (village, 42 m half span); island map updated.
- `docs/VILLAGE.md`: full description, expansion guide, markers table, known limits.
- `tests/test_foundation.gd`: 96 -> 139 checks. New: reusable scenes exist, counts, every
  object on ground, village level, hills outside, dirt + grass, clearing empty, markers,
  spawn in village, walk into house_1 and out again, wall blocks, walk into open blacksmith,
  collision vs visible size for well/fence/barrel/cart/stall/blacksmith, uneven terrain walk,
  camera pulls in near wall and stays out of the wall, rough mesh/shape budget.
- Delivered as in-game patch v3 (`mmo/updates/v3.pck`, scripts/scenes/docs only, no Assets).

### Checks run

- `tests/test_foundation.gd`: 139 passed, 0 failed, exit 0. Village report: houses=5 stalls=3
  fences=23 barrels=5 carts=2; whole world 1118 meshes, 408 collision shapes.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`, no errors.
- Map tool: island + zoomed village picture saved (viewed the village picture).

### Not verified / known issues

- No GPU/display/phone here: the 3D look of houses, roofs, farm, forge glow and colours has
  NOT been seen on a screen. Only the top-down map picture was viewed.
- No real phone performance measurement. Mesh/shape count is only a rough budget proxy.
- Doors are open gaps (no door leaves); windows are solid; no interior lights.
- Roads are colour only (soft 2 m edges); no gravel mesh.
- No NavMesh/avoidance yet; markers and wide paths are prepared for NPCs only.
- No city, no NPCs, no economy, no combat, no saving, no multiplayer yet (not part of this milestone).

## Milestone 2.5 — Village_Prototype_001_Polished (26 Dec 2026) — DONE (headless checks pass)

Goal: fix the first-village problems found in the playtest: scarecrow place, doorway line,
small empty houses, no doors, plain blacksmith interior, and air movement.

### Changed / created

- `scripts/world/village/farm_plot.gd`: scarecrow moved to the middle of the field (local
  (0, 0, 0)), in the gap between the two centre crop rows; no collision.
- `scripts/world/village/house.gd`: the lower front timber beam was one box across the
  whole front wall at y = 1.25, straight through the doorway. It is now split into a left
  and a right piece around the opening (real geometry fix). Houses are bigger (6.2 x 5.2 m
  to the 9.4 x 6.8 m inn), taller walls, and each has one of 5 furniture layouts
  (`interior_style`: cottage, farmhouse, tradesman, inn, small home).
- `scripts/world/village/village_furniture.gd` (new): shared furniture builders: bed, table
  with 1/2/4 chairs and tableware, chair, cabinet, wall shelf, hanging herbs, stone hearth
  with cauldron and fire glow, woodpile, rug, wall lantern (emissive), crate, sack, stool,
  barrel, wall and floor weapon racks, tool board, ingot stack, material shelf, coal pile,
  anvil. Big items get one box or cylinder collider; small decorations have none.
- `scripts/world/village/door.gd` + `scenes/village/door.tscn` (new): reusable hinged door
  (AnimatableBody3D). `interact(who)`, `open_door()`, `close_door()`, `toggle()`,
  `can_interact(who)`, `is_open`, `center_global()`, signal `state_changed(is_open)`.
  Leaf turns 100 degrees around its hinge in 0.5 s; its collider turns with the leaf.
  Group `interactable` (and `doors`). Every house adds one in `house.gd` (`house.door`).
- `scripts/world/village/village_util.gd`: collider helpers now attach the shape to the
  nearest physics body with the pivot transform folded in. Before this, shapes created under
  a rotated furniture pivot Node3D were not registered with the body at all.
- `scripts/world/village/village.gd`: new house sizes, styles, barrel moved off the inn door
  path, door hinge markers `house_N_door_hinge`.
- `scripts/world/village_layout.gd`: paths to the houses updated for the new door positions.
- `scripts/world/village/blacksmith.gd`: added floor weapon rack, wall tool board, material
  shelf, coal pile, two crates (one stacked), barrel, two sacks, two ingot stacks on the
  workbench. Middle lane from the open front stays clear.
- `scripts/player/player.gd`: separate ground and air movement values: ground
  `acceleration` 26 / `deceleration` 32 / `turn_speed` 12; air `air_acceleration` 6 /
  `air_deceleration` 2 / `air_turn_speed` 4. Air keeps momentum and cannot reverse at once.
- `scripts/core/player_input.gd`, `scripts/ui/touch_controls.gd`, `scripts/core/game.gd`,
  `project.godot`: new `interact` action (E / F), on-screen USE button, nearest-interactable
  search (2.2 m, group `interactable`). Touch stick, look, RUN and JUMP unchanged.
- `tests/test_foundation.gd`: 139 -> 176 checks (scarecrow, doorway geometry, bigger and
  furnished houses, door open/close/collision, all 5 houses walk in/out, blacksmith
  details, air control numbers, USE button, furniture collider ray checks).
- `docs/VILLAGE.md`, `mmo/README.md`: updated structure, doors, air movement, checks, limits.

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: 176 passed, 0 failed, exit 0 (about 4 s).
  Report: houses=5 stalls=3 fences=23 barrels=5 carts=2 meshes=1695 shapes=461.
  Air numbers: after 0.2 s reverse at run speed, ground leaves 1.30 m/s forward, air 5.30 m/s.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`, no errors.
- Map tool: zoomed village picture regenerated.
- Patch v4 built with `tools/make_mmo_patch.sh 4`; `version.json` set to version 4.

### Not verified / known issues

- No GPU/display/phone here: the new houses, furniture, door look and blacksmith details
  have NOT been seen in 3D. Nobody has tried the door animation, USE button or air control
  on a screen or phone yet.
- No real phone performance measurement. Mesh count went from 1118 to 1695 (budget 1700),
  collision shapes from 408 to 461 (budget 900). No real FPS measurement.
- Interior lights are emissive meshes (lantern, hearth, candle), not real lights.
  (Fixed in Milestone 2.6: houses and blacksmith now have warm OmniLight3D lights.)
- NPC door use is prepared (API, groups, markers) but no NPC AI exists yet.
  (Built in Milestone 2.6: village life.)

## Milestone 2.6 — Village_Life_001 (27 Dec 2026) — DONE (headless checks pass)

Goal: make the village feel alive: walking villagers who use the house doors, talk to the
player, and warm lights inside the houses and at the forge. Still no city, no crafting,
no combat, no saving, no multiplayer.

### Created / changed

- `scripts/npc/village_nav.gd` (new): walking graph (`VillageNav`, RefCounted). 42 nodes:
  22 named village markers plus helper nodes (two rings around the plaza, road points).
  Two nodes are linked when three physics rays between them (0.45, 1.0 and 1.65 m high)
  hit nothing. House doors are left out of the ray test (vetoed RIDs), because a villager
  opens the door before walking through it. `route(from, to)` returns the world points to
  walk along (AStar3D); `named_point`, `nearest_named`, `node_count`, `edge_count`.
- `scripts/npc/villager.gd` (new): one villager (`Villager`, CharacterBody3D). Walks the
  route points at 1.55 m/s, opens the door of the house it enters or leaves, waits for the
  leaf, walks through, closes the door again when 2.0 m clear of the doorway (new
  `VillageDoor.doorway_global()` gives a doorway point that does not move with the leaf).
  Talks to the player with short lines (bubble above the head, 4 s), faces the player when
  near, re-plans when stuck. Same interaction API as the door (`interact`, `can_interact`,
  `center_global`, `interact_hint`), group `interactable` + `npcs`. Collision layer 0,
  mask 1: the player and rays never hit a villager, but a villager still hits walls, doors
  and props.
- `scripts/npc/villager_visual.gd` (new): anime look (`MazatCharacter`, same part as the
  player; one look exists, so villagers differ by body scale, name and lines), a name tag
  (`Label3D`) and a speech bubble (`Label3D`, hidden until a line is said).
- `scripts/npc/village_life.gd` (new): roster of 8 villagers with name, role, home house,
  work marker, stay times and 3 lines each: Mira (innkeeper, inn -> market 2), Toma
  (baker, house 1 -> market 1), Sena (herb seller, house 2 -> market 3), Bran (blacksmith,
  house 3 -> smithy), Lina (farmer, house 5 -> farm), Pell (elder, house 2 -> house 2
  door), Nia (water carrier, house 1 -> well), Kito (traveler, house 3 -> south road).
  Day loop: work spot (stay) -> walk home -> stay -> walk to work -> repeat. Builds the
  path graph two physics frames after setup (the physics space must be ready for the
  rays), then emits `npcs_ready`. Helpers `villager_named`, `walking_count`, `set_paused`,
  `reset_day`.
- `scripts/core/game.gd`: adds the `VillageLife` node, refreshes the interactable list
  when villagers are ready, and shows the current action in the hint line
  (`... | open door`, `... | close door`, `... | talk to Mira`).
- `scripts/world/village/door.gd`: new `interact_hint()` and `doorway_global()`.
- `scripts/world/village/house.gd`: `_add_interior_lights()`: one warm `OmniLight3D` next
  to the wall lantern (two in the inn), no shadows, range 4.2 m, energy 0.85;
  `interior_lights` array, `interior_lights_enabled` export.
- `scripts/world/village/blacksmith.gd`: `_add_forge_light()`: one warm `OmniLight3D`
  in front of the forge (range 5.0 m, energy 1.0, no shadows), `forge_light`.
- `project.godot`: description updated.
- `tests/test_foundation.gd`: 176 -> 199 checks. New section I: path graph node/edge counts,
  18 marker pairs all reachable, path steps clear of walls, villagers placed/named/anime
  look/on ground/own layer, house lights + forge light settings, a villager in reach
  becomes the use target, hint text, E/USE makes the villager talk with a bubble that
  hides again, villagers walk by themselves and stay on the ground, a villager opens the
  inn door, walks in, closes it, opens it from inside, walks out and closes it. The
  static village checks now park the villagers first (and close doors) so nobody opens a
  test door; section I calls `reset_day()`.

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: 199 passed, 0 failed, exit 0 (about 9 s).
  Report: houses=5 stalls=3 fences=23 barrels=5 carts=2 meshes=1695 shapes=461 (world
  only; villagers are outside the world node and add no collision shapes).
  Path graph: 42 nodes, 359 edges. One probe run (deleted): all 5 residents walk into
  their own house, the door closes, they walk out and the door closes again.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`, no errors.
- Patch v5 built with `tools/make_mmo_patch.sh 5`; `version.json` set to version 5.

### Not verified / known issues

- No GPU/display/phone here: the look of the villagers (anime model, name tags, talk
  bubbles), walking animation, door timing and the new interior lights have NOT been seen
  on a screen. Nobody has tried talking to a villager on a phone yet.
- No real phone FPS measurement. New cost: 8 villagers, 6 house lights + 1 forge light
  (no shadows), two Label3D per villager. Mesh/shape counts of the world are unchanged.
- Villagers use a hand-built path graph (ray-tested straight lines), not a NavMesh. They
  have no collision with each other and no avoidance; the player walks through them.
- All villagers share one look (only one boy character part set exists in `Assets/mazat`),
  so they differ by size, name, role and lines only.
- No city, no crafting, no shop or money, no saving, no combat, no multiplayer yet.

## Milestone 2.7 — Village_Update_006 (27 Dec 2026) — DONE (headless checks pass)

Goal: smarter villager navigation (whole-body clearance, steering around obstacles, the
player and each other) and a graphics settings menu for phones. No new villager systems,
no hunger/thirst/economy, no city, terrain expansion not started.

### Created / changed

- `scripts/npc/village_nav.gd`: the path graph now links two nodes only when a capsule
  with the villager body size (`BODY_RADIUS` 0.36 m, height 1.6 m) can sweep between
  them without touching anything (`segment_clear`, `cast_motion`). A gap narrower than
  the body is never a link. New `spot_blocked()` (same capsule) for run-time checks and
  `edge_pairs()` for tests. Doors and the player stay excluded. Links: 359 -> 250; all
  18 test routes and every house/smith/farm door still connect. Same 42 nodes.
- `scripts/npc/villager.gd`: steering before each step (`_steer`, `_way_clear`,
  `_spot_free`). The way ahead is checked every frame with the body capsule; when it is
  blocked the villager tries directions turned 28, 56 and 85 degrees to one side and then
  the other, and keeps the chosen side for 0.75 s so it does not jitter. People (player +
  other villagers) are avoided as circles of 0.38 m plus a 0.06 m pad by position, so the
  villager walks around a player who stands in its path. If no direction is free it waits,
  then re-plans the route (0.7 s), and after 3 failed routes uses `_small_step()` as a
  last resort: at most 0.3 m toward the next path point, never into a solid. The old
  teleport-to-waypoint is gone. Destination, day loop, doors, talk and walk animation are
  unchanged.
- `scripts/npc/village_life.gd`: gives every villager the list of the others (`others`).
- `scripts/core/game_settings.gd` (new): `GameSettings`, one place for load/save/clamp/
  apply of `quality` (Low: no MSAA, no sun shadows; Medium: 2x MSAA, 45 m shadows; High:
  4x MSAA, 90 m shadows), `render_scale` (0.5-1.0, `Window.scaling_3d_scale`, works on
  Android) and `render_distance` (50-220 m: camera far plane + depth fog start 55 % / end
  98 % so far things fade into the haze instead of popping; sun shadow distance is capped
  by it). Saved with ConfigFile in `user://settings.cfg`. First-run defaults: High / 100 %
  / 180 m on PC, Medium / 85 % / 130 m on phones.
- `scripts/ui/settings_menu.gd` (new): `SettingsMenu`, drawn in code (same style as
  TouchControls): SETTINGS button in the top-left corner, panel with Graphics quality
  buttons, two sliders with live preview and Close (X and Close button). Handles touch
  and mouse itself, because the project does not emulate mouse clicks from touch. While
  open it takes all input (`open_changed`), so the joystick, camera and other buttons do
  not react behind it.
- `scripts/ui/touch_controls.gd`: `set_blocked(true)` releases every finger, ignores
  input and shows the controls dimmed while the settings panel is open.
- `scripts/core/player_input.gd`: `reset_pending()` clears queued look, zoom, jump and use.
- `scripts/core/game.gd`: adds the settings menu under `UI`, wires `open_changed` to
  `touch_controls.set_blocked` and `player_input.reset_pending`, and ignores Esc while
  the menu is open. `main.tscn`: hint line moved right of the SETTINGS button.
- `tests/test_foundation.gd`: 199 -> 244 checks. New section J: every path link passes the
  body clearance test, a 0.50 m gap is rejected and a 1.10 m gap is accepted, a villager
  walks around the player (min gap 0.78 m, largest step 0.026 m), around a static box
  (min 0.75 m), two villagers pass each other (min 0.82 m) and keep their destinations,
  the last-resort step is at most 0.30 m. New section K: SETTINGS button position and
  finger size, not on the joystick, touch tap opens the panel, joystick is dead behind
  the open panel, Low/Medium/High change MSAA + sun shadows, render scale drag sets 60 %
  on the 3D viewport, render distance drag sets 70 m on camera far plane + fog start/end
  + shadow clamp, settings are saved, a fresh menu (restart) loads and applies them,
  Close returns to gameplay and the joystick works again, mouse click opens and X closes,
  original settings restored after the test. Sections I, G and the door/house checks still
  pass, so houses, doors and talk are unchanged.

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: 244 passed, 0 failed, exit 0.
  Report: houses=5 stalls=3 fences=23 barrels=5 carts=2 meshes=1695 shapes=461 (world
  only; the settings UI adds no meshes). Path graph: 42 nodes, 250 links.
- Probe runs (deleted): inn entry with steering works; a 1-hour-village-day simulated run
  of all 8 villagers (3600 frames) had no long freeze.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`,
  no script errors.
- Patch v6 built with `tools/make_mmo_patch.sh 6`; `version.json` set to version 6.

### Not verified / known issues

- No GPU/display/phone here: the settings panel (drawing, touch drag of the sliders,
  screen fit on a real phone), render-scale look, fog look, MSAA and shadow changes, and
  the villagers steering in 3D have NOT been seen on a screen. No real phone FPS has been
  measured; renderer cost of the steering is 1-2 capsule queries per walking villager per
  physics frame (plus a few more only while steering).
- Steering avoids the player and other villagers softly (they never push each other);
  player and villagers can still stand in the same spot if the player walks into one.
- Still a hand-built path graph, not a NavMesh. Villagers do not guarantee passing a
  completely boxed-in corridor; after 3 failed routes they use a 0.3 m step at most.
- Render distance only controls the far plane, fog and shadows; all village objects are
  still in the scene (no per-object distance hiding yet).
- All villagers share one look; no city, crafting, shop, money, saving, combat or
  multiplayer.

## Milestone 2.8 — Village_Update_007 (27 Dec 2026) — DONE (headless checks pass)

Goal: lower the horizontal speed and loose momentum of the player in the air (ground
movement unchanged), and finish the larger two-storey villager house that was missing.
Only these two changes; no new NPC behaviour, no roster change, no terrain change.
The two suggested helper agents are web-research only (no file or shell tools), so all
code was written and checked directly.

### Created / changed

- `scripts/player/player.gd`: new `air_walk_speed` 1.6 and `air_run_speed` 4.0 m/s (top
  speed while not on the floor, RUN off / on), lower than the ground speeds 2.2 / 6.5.
  `air_deceleration` 2.0 -> 7.0 m/s² so loose momentum drops after the stick is released
  in the air (still softer than the ground 32). `air_acceleration` stays 6 (ground 26),
  `air_turn_speed` stays 4 (ground 12), jump, gravity, jump buffer, poses, landing,
  collision and all ground constants are unchanged. Holding a direction in the air now
  settles at the air top speed; air control still steers and can never reverse at once.
- `scripts/world/village/village_furniture.gd`: four new reusable builders: `wardrobe`
  (1.1 x 0.6 x 2.0 m), `shower` (0.9 x 0.9 tray + two wall panels + curtain rail),
  `toilet` (tank, bowl, lid, handle), `sink` (pedestal, basin, tap, small mirror). Each
  is its own pivot with its own mesh parts and collider, like the existing furniture.
- `scripts/world/village/two_storey_house.gd` (new, class `TwoStoreyHouse`, extends
  StaticBody3D) + `scenes/village/two_storey_house.tscn` (new): 10 x 8 m, walls 6.4 m,
  roof 2.0 m. Ground floor clear height 3.2 m (upper slab bottom) and upper floor clear
  height 3.0 m to the wall top (roof above). Ground floor: living room + kitchen, compact
  bathroom 2.0 x 2.1 m in the back-left corner with structure partition walls and its own
  hinged door. Front door and back door (both hinge doors that open inward), 16 windows on
  the two floors. Staircase: 1.2 m wide, from z +2.675 to -2.675 (run 5.35 m, rise 3.4 m,
  about 32 degrees), visible wood ramp with tread strips, smooth ramp collider (so the
  CharacterBody3D walks up/down without snagging on steps), balustrade on the open side,
  newel post (visual). Upper slab is solid with a stairwell opening and railings around
  it; the slab is also the ground floor ceiling, the roof is the upper ceiling.
  `Structure` (Node3D) holds all structural meshes, `Furniture` (Node3D) holds one
  separate pivot per furniture item (`furniture_items`, `furniture_named(tag)`); all
  collision shapes belong to the house body. 20 furniture items: hearth, table with 2
  chairs, cabinet, rug, stool, sack, woodpile, lantern, herbs, shower, toilet, sink on the
  ground floor; 2 beds, wardrobe, table with 2 chairs, rug, shelf, 2 lanterns upstairs.
  Four warm OmniLight3D lights (2 per floor, no shadows, range 4.6 m).
- `scripts/world/village/village.gd`: `TWO_STOREY_PLAN` (one entry: house_6 at local
  (-20.5, 16.5), yaw 125, door faces the plaza), `two_storey_houses` array, new build step
  and markers `house_6_door`, `house_6_back_door`, `house_6_inside`, `house_6_stair_front`,
  `house_6_stair_base`, `house_6_stair_top`, `house_6_landing`, `house_6_upstairs`.
  `houses` still holds the five small houses (unchanged).
- `scripts/world/village/door.gd`: new export `closed_angle_deg` (default 0, closed leaf
  rotation); open target is `closed_angle_deg + open_angle_deg`, closed target is
  `closed_angle_deg`. Existing doors behave the same. Needed for doors on the -Z wall and
  the bathroom door (hinge at 180 degrees). Doors of the new house set their position
  before `add_child` (AnimatableBody3D with `sync_to_physics` ignores a position set after
  it is in the tree).
- `scripts/npc/village_nav.gd`: new anchor keys for the house_6 markers; `_ground()` now
  keeps a point's own height when it is more than 0.25 m above the terrain (upper floor,
  stair top), so routes can go to the second floor; ground-level points behave as before.
  Two helper nodes on the open ground west of the plaza (`house_6_junction` at (-8, 11.5),
  `house_6_path` at (-13.5, 11.9)) connect the new door to the graph. Graph: 42 -> 52
  nodes, 250 -> 298 body-clearance links, every link still passes the body capsule test.
- `tests/test_foundation.gd`: 244 -> 295 checks (new section L), plus a `count_meshes`
  helper. Air: ground speeds unchanged, air top speeds lower than ground, air rates lower
  than ground, holding forward + RUN in the air drops below run speed and settles at the
  air run speed (4.0), less distance covered in the air, releasing the stick in the air
  drops momentum, holding forward without RUN is slower than walking, sideways air control
  still works, ground walk/run speeds return after landing. House: scene + placement on
  the ground, size, floor clearances, Structure/Furniture separation, every furniture item
  is its own pivot (20 items), beds/tables+chairs/wardrobe/shower/toilet/sink exist, a
  fresh house loses one furniture item and keeps all structure meshes, ground ceiling ray
  hits the slab at 3.2 m, upper room ray hits the roof, stairwell opening has no slab,
  windows on both floors (8 + 8 glass panes), three hinged doors in the group
  `interactable`, E/USE opens the front door, player walks in and out, E closes it, back
  door blocks when closed and is clear when open, bathroom items are inside the bathroom,
  player walks through the bathroom door, 4 cheap interior lights, player walks up the
  stairs to the upper floor (smooth, grounded, largest height step < 0.11 m per frame)
  and back down, upper floor is solid, path graph has the 8 new nodes and routes from the
  plaza to the door and up to the upper floor and back, stairs fit the villager capsule,
  5 small houses and 8 villagers unchanged, camera rig and touch controls present.
  Mesh budget raised from 1700 to 2100 meshes in the same check (one two-storey house was
  added); shape budget stays 900.
- `docs/VILLAGE.md`, `README.md`, `pending_additions.md`, `docs/village_map_preview.png`
  (rendered again: shows the new house south-west of the plaza).

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: 295 passed, 0 failed, exit 0.
  Report: houses=5 stalls=3 fences=23 barrels=5 carts=2 meshes=2019 shapes=510 (was
  1695 / 461; the two-storey house adds about 324 meshes and 49 shapes). Path graph:
  52 nodes, 298 links.
- Probe runs (deleted): stair climb trace y 0.00 -> 3.40 local while z goes 3.30 -> -2.6,
  walk down 3.40 -> 0.00; upper floor standing check; route spawn -> house_6_door ->
  house_6_inside -> stair_front -> stair_base -> stair_top -> landing -> upstairs and back.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`, no
  script errors.
- Patch v7 built with `tools/make_mmo_patch.sh 7`: 251544 bytes, sha256
  497c8bbf27d69e7d2524ce271a5794d6a29ce15aeca69f1cb7e4af74d5b1b958; `version.json` set to 7.

### Not verified / known issues

- No GPU/display/phone here: the look of the two-storey house (walls, windows, roof,
  staircase, railings, bathroom and furniture) and the new air feel on a real phone have
  NOT been seen or felt on a screen. The stairs, doors, rooms and navigation were checked
  by headless physics only.
- Villagers can plan a route to the upper floor, and the stairs fit their body capsule,
  but `villager.gd` walks in XZ with gravity at ground level and does not climb stairs
  yet. No villager lives in house_6 and no roster entry was changed.
- The new house has 4 extra OmniLight3D lights (no shadows) and about 320 meshes; mesh
  count is now 2019 of the 2100 test budget. No real phone FPS has been measured.
- The older larger request also listed first-person camera and Shift Lock; those were not
  part of update 7 and are still open in `pending_additions.md`.

## Milestone 2.9 (Village_Update_008): camera modes, door fix, modular staircase

Scope from the user: first-person camera (earlier request), mobile Shift Lock camera
(earlier request), fix the two-storey back door spinning 360 degrees, and separate the
staircase from the building structure. Nothing else was changed. Helper agents are
web-research only (no file or shell tools), so all work was done directly.

### What changed

- `scripts/player/camera_rig.gd`: three modes (`THIRD`, `FIRST`, `SHIFT_LOCK`).
  - FIRST: camera at the character's eye level (1.62 m; the rig node rises from 1.5 to
    1.62), spring arm length goes to 0, avatar hidden so the head can never clip into the
    camera. Look (mouse / touch) works as before. Zoom is ignored in first person.
  - SHIFT_LOCK: same behind-character orbit camera; character always faces the camera's
    horizontal direction and moves relative to it.
  - Mode changes blend smoothly (`mode_blend_speed` 5.0, about 0.2 s; spring length and
    rig height lerp, avatar hides below blend 0.5). `toggle_first_person()` and
    `toggle_shift_lock()` never leave both on: turning one on from the other switches.
  - Third-person camera, SpringArm collision, zoom and pitch limits are unchanged.
- `scripts/player/player.gd`: in FIRST / SHIFT_LOCK the character turns toward
  `camera_rig.yaw + PI` (the camera forward direction) also when idle or strafing.
  Normal third-person still turns to the move direction. Movement math is unchanged
  (already camera-relative through `camera_rig.yaw`).
- `scripts/ui/touch_controls.gd`: two new top-right buttons, `3P/1P` (blue and `1P` in
  first person) and `LOCK` (amber when on). Clear mode text near the top centre
  ("FIRST PERSON" blue / "SHIFT LOCK ON" amber). New signals `view_toggled`,
  `lock_toggled`; state `view_on`, `lock_on` set by Game each physics step through
  `set_camera_state()`. The buttons sit 2.6 button radii apart, away from the joystick,
  RUN, JUMP, USE and the SETTINGS button.
- `scripts/core/player_input.gd`: latches + `consume_view()` / `consume_lock()`; V and C
  keys on PC; connected to the two touch buttons.
- `scripts/core/game.gd`: applies the latches (not while the settings panel is open),
  keeps the touch buttons in sync with the camera mode, and adds the mode text to the
  hint line. Hint base text lists the new controls.
- `scripts/world/village/door.gd`: tween a continuous float angle with `tween_method`
  and copy it to `rotation.y` (wrapped) instead of tweening `rotation:y`. Root cause
  confirmed in the real game: the closed 180 degree leaf reads as -180 degree, so the old
  tween went -180 -> +280 = 460 degrees (one full 360 spin plus the intended 100). New
  code sweeps exactly 100 degrees. All doors use this script; the public API is unchanged.
- `scripts/world/village/village_staircase.gd` (new, class `VillageStaircase`, extends
  `StaticBody3D`) + `scenes/village/staircase.tscn` (new): the staircase is now its own
  scene with its own collision body. Origin = foot centre of the ramp; exports `width`,
  `run`, `rise`, `steps`, `with_upper_railings`, `opening_pad`, `opening_len` and colours.
  Same geometry code as before (ramp collider + wood ramp, 15 tread strips, balustrade,
  newel, 4 stairwell rail parts, 3 posts = 26 meshes, 4 colliders). Still one smooth ramp;
  no individual-step traversal.
- `scripts/world/village/two_storey_house.gd`: `_build_stairs()` removed; `_build_staircase()`
  instantiates the reusable scene at the same position (`stair_cx`, 0, `stair_bot_z`) with
  the same size and colours, under the house as `Staircase` (not under `Structure`).
  House position, plan, slab opening, markers and nav points are unchanged.
- Tests: `tests/test_foundation.gd` new section M (54 new checks) and one relabelled
  update 7 check (structure no longer includes the stairs). Docs: README, VILLAGE.md,
  DEVLOG.md, pending_additions.md. New mockup picture `docs/camera_modes_preview.png`
  (drawn from the code, not a screenshot).

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: **349 passed, 0 failed**, exit 0.
  Report: houses=5 stalls=3 fences=23 barrels=5 carts=2 meshes=2019 shapes=510 (same as
  update 7; the staircase moved to its own body, so the count did not change).
  New checks cover: third person default; V and 3P/1P first person; eye-level camera;
  avatar hidden; camera-relative strafe and facing lock in first person; jump and landing
  in first person; touch drag in first person and Shift Lock; smooth first-to-third move
  (0.39 m after 2 frames, not a jump); normal third person unchanged; LOCK button turns
  Shift Lock on/off, indicator, hint text, camera behind character, camera-relative move,
  facing lock, rotates with touch and stays behind; FIRST <-> SHIFT_LOCK switches; touch
  buttons fit and do not overlap the joystick / RUN / JUMP / USE / SETTINGS at 1280x720,
  720x1280, 800x480 and 2400x1080.
  Door: back door starts at 180, opens 100.0 degrees total (not 360/460), one way, max
  5.2 degrees per frame, stops at 280 (inside the house), closes 100.0 degrees back one
  way, blocks when closed and clear when open; front, bathroom and a small house door
  still reach their open and closed angles.
  Staircase: separate scene and `StaticBody3D`, own colliders (4), not under Structure or
  Furniture, same position/size/rise/railings and 26 meshes, ramp ray hits the staircase
  body at half height; a fresh staircase scene placed alone away from the house builds,
  collides and has 26 meshes. Existing houses, 8 villagers and graphics settings are
  still present; all earlier checks (movement, air, stairs walk, doors, villagers,
  settings) still pass.
- Probe runs (deleted): old-style tween in the real game swept 460.0 degrees on the back
  door (root cause confirmed); the new door sweeps 100.0 degrees. Standalone door probe
  and AnimatableBody3D probe used for the root cause.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY`, no
  script errors.
- Patch v8 built with `tools/make_mmo_patch.sh 8`: 258168 bytes, sha256
  4279ebeb8d1d11a59d0236793be464a5c5f645bbfe0ed202364e658f8c139d7a; `version.json` set to 8.
  `export_presets.cfg` restored after the build (not in the repo or zip).

### Not verified / known issues

- No GPU, display or phone here: first-person view, Shift Lock view, the smooth camera
  blends, the new touch buttons and their labels have NOT been seen on a screen or felt
  with fingers. They were checked by headless physics, real input events and layout
  numbers at four screen sizes only.
- No individual-step stair walking (the user asked to keep it as a smooth ramp for now).
- Villager walker still does not climb stairs; no villager lives in house_6.
- Camera modes are not saved between sessions (not requested).

## Milestone 3.0 (World_Prototype_001): huge island world, independent vegetation, FAST travel

Scope from the user: first large-scale world environment. Huge island surrounded by water,
simple brown terrain, empty black central tower placeholder, 2-3 future settlement sites,
independent reusable tree and rock objects, system separation, phone performance
techniques, temporary FAST hold button, preserve all earlier systems. Nothing else was
added (no villages/houses/NPCs/tower/harvesting/fire/economy/combat). Swarm helpers are
web-research only here (no file or shell tools), so all work was done directly.

### What changed

- `scripts/world/world_layout.gd` (new): one shared plan of the island: 1600 m square,
  200 cells (8 m), 20 cells per chunk (10 x 10 chunks of 160 m), sea level 0, water depth
  9 m, island full radius 560 m, sea radius 690 m, coast noise 45 m, warp 55 m, central
  tower circle (0, 0) radius 60 m (pad 66 + blend 30, clear 72), existing village site
  (-360, 300), three future sites with 44 m flat radius, 26 m blend and 60 m reserve:
  North Field (320, -340), East Field (280, 380), West Field (-260, -410).
- `scripts/world/terrain.gd` (rewritten) + `scripts/world/terrain_chunk.gd` (new):
  Terrain is now a Node3D holding 100 `TerrainChunk` StaticBody3D bodies, each with its own
  21 x 21 vertex mesh and trimesh shape (cells 20 x 20). Heights: domain-warped organic
  island mask, rolling hills, flat basins (`_flats`), highland ridges (`_region`,
  `_ridges`), terrace shelves with cliffs, two detail noises; pads flatten the village,
  tower and three site areas to natural pad heights. Colours: basic brown only
  (`COLOR_BROWN`, `COLOR_BROWN_LIGHT`, `COLOR_BROWN_DARK`, `COLOR_CLIFF`) plus the existing
  village dirt; no grass textures. Chunks are hidden by distance from the camera
  (check every 0.25 s, camera far + margin). `height_at`, `slope_at`, `dirt_at`,
  `ground_color`, `spawn_position`, `spawn_point_xz` keep their old names.
- `scripts/world/water.gd` (new, `WorldWater`): separate transparent water plane
  (3600 m square) at sea level, no collision. `world.water` still points at the mesh.
- `scripts/world/world_sites.gd` (new, `WorldSites`): builds the empty unshaded near-black
  disc at the map centre (CylinderMesh radius 60 m, 4 cm thin, on the flat pad) and the
  empty settlement site marker nodes; `is_reserved()` keeps vegetation and rocks out.
- `scripts/world/vegetation/tree_object.gd` + `scenes/vegetation/tree.tscn` (new):
  reusable independent tree (pine / broadleaf / tall pine), own trunk collision, own
  transform, near meshes + `FarLOD` (5-sided, no shadow) with visibility ranges, group
  `vegetation`, plain `resource_yields`, `move_to()`, `remove_object()`.
- `scripts/world/vegetation/vegetation_system.gd` (new): deterministic placement of 1200
  trees using forest density noise, min gap 4.2 m; avoids sea, steep slopes, village
  clearing (42 m), tower clear radius and settlement reserves. Trees live in per-chunk
  container nodes (hidden beyond 150 m); no per-frame code on trees.
- `scripts/world/environment_objects/rock_object.gd` + `scenes/vegetation/rock.tscn`
  (new): reusable independent rock, convex-hull collision from the visible shape, near
  mesh + `FarLOD`, group `environment_objects`, `resource_yields`, `move_to()`,
  `remove_object()`.
- `scripts/world/environment_objects/environment_object_system.gd` (new): 420 rocks,
  min gap 3.4 m, more on slopes/highlands; same chunk containers and visibility rules.
- `scripts/world/world.gd`: builds Terrain, WorldWater, WorldSites, VegetationSystem,
  EnvironmentObjectSystem and the unchanged Village; `prop_scatter.gd` removed.
- `scripts/player/player.gd`: temporary FAST helper (`fast_test_enabled`, default true;
  `fast_speed_multiplier` 8.0). Top speed is multiplied only while FAST is held; releasing
  on the ground clamps back to the normal speed at once. Walk 2.2 / run 6.5 / air 1.6 and
  4.0 / jump / gravity are unchanged.
- `scripts/ui/touch_controls.gd`: new hold button `FAST` above USE (`fast_center()`,
  `fast_held`), green while held; no overlap with stick, RUN, JUMP, USE, 3P/1P, LOCK or
  SETTINGS at 1280x720, 720x1280, 800x480 and 2400x1080.
- `scripts/core/player_input.gd`: `fast_wanted()` (touch `fast_held` or hold X on PC).
- `scripts/core/game.gd`: hint text lists FAST / X.
- `tests/test_foundation.gd`: updated world checks to the new island, village-centred
  uneven-terrain grids, terrain chunk RIDs in rays, village-only budget check, FAST in the
  touch layout check; new section N (world 1-7) with 61 new checks: island size/sea/
  landmass/elevation/slope mix/brown colour, tower circle position/size/black/level/
  empty/nothing solid, three sites flat/dry/empty/separated (>550 m), existing village
  kept, 1200 trees + 420 rocks (2 added in probes, removed again) as independent bodies
  with collision and far LOD, move/remove/replace single tree and rock leave terrain
  unchanged, system separation, chunk visibility hiding, mesh/shape budget print, FAST
  button label/off state/walk 8x/run 8x/release restore/jump still works/normal speeds
  unchanged. Result: **410 passed, 0 failed**, exit 0.
  Report: village meshes=1482 shapes=334; world chunks=100 trees=1200 rocks=420
  meshes_total=7713 meshes_visible_at_spawn~2269 shapes=2052.
- `tools/render_map.gd`: updated for the new world (draws tower black circle, settlement
  rings, trees and rocks from their systems). New `tools/make_world_preview.py` builds
  `docs/world_prototype_preview.png` (map + labels + distances + legend, drawn from real
  world data, not a screenshot). `docs/world_map_preview.png` re-rendered.

### Checks run

- `--import`: exit 0.
- `tests/test_foundation.gd --fixed-fps 60`: 410 passed, 0 failed, exit 0.
- World probe (deleted): build 1.6 s in headless GDScript for 100 chunks + 1200 trees +
  420 rocks; coast radius 580-670 m in 8 directions; 2175 of 3600 samples dry; dry slope
  samples flat=390, hills=788, steep=275; heights -9 .. 42.5 m; water surrounds = true;
  pads: village 3.5 m, tower 6.0 m, sites 5.2-8.2 m.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY
  spawn=(-360.0, 3.55, 300.0)`, no script errors (local test user data with old patch v8
  cleared first; that old patch would override scripts).
- Patch v9 built with `tools/make_mmo_patch.sh 9`: 284240 bytes, sha256
  607e264eb54b185e2cd6de2e18bfe2e341a197cbcad58de7fb35747e237fe5b4; `version.json` v9.
  `export_presets.cfg` restored after the build (not in the repo or zip).

### Not verified / known issues

- No GPU, display or Android phone here: the brown island look, the black circle, the
  settlement clearings, the forests, LOD popping, chunk hiding, draw-call cost and phone
  FPS have NOT been seen or measured on a device. Only headless checks, probes and the
  drawn CPU map were made. Draw-call estimates are node counts, not real GPU frames.
- Draw calls were not measured. All trees/rocks share a few materials, but each tree has
  its own small mesh resources (build time and memory are fine in headless; phone memory
  was not measured).
- No simple collision LOD: every tree trunk and rock hull keeps its collision shape even
  when hidden in the distance (2052 shapes total). Hidden far chunks keep collision.
- Trees/rocks avoid the settlement sites and the tower circle, so those areas are empty
  clearings; no paths, bridges or roads lead to the future sites yet.
- Villages beyond the existing one are not built (by scope). No harvesting, cutting,
  burning, regrowth, tower, NPC, hunger, economy or combat was added.
- Player can walk into the sea and along the sea bed; there is no swim system. Deep water
  is 9 m below sea level.

## World_Prototype_002 (update 10) — the great island expansion

### What changed

- `scripts/world/world_layout.gd` (rewritten): world 6400 m x 6400 m, 640 terrain cells
  (10 m), 40 cells per chunk (16 x 16 = 256 chunks of 400 m), island base radius 2300 m
  with 260 m coast variation, 90 m detail and 180 m warp. Tower: radius 100 m, pad 106 m,
  blend 44 m, clear 112 m. Sites: 19 total (3 original kept, 16 new), flat 66 m, blend
  40 m, reserve 104 m. Great Forest: centre (1150, 1150), radius 840 m, wobble 210 m,
  feather 190 m, two path polylines. 5 streams with sources, guides and widths.
- `scripts/world/terrain.gd` (rewritten): heightfield on a 641 x 641 grid with bilinear
  `height_at`; organic height formula (warped hills, curved ridged mountain belts in
  N/NW/W/NE, valleys, plateaus, rolling local hills, cliff coast mask); slope limiter
  (0.36 per axis, 24 passes, cliff cells kept); streams routed downhill with Dijkstra
  cost-to-sea on a 160 x 160 flow grid, smoothed and resampled every 6 m; channel and
  bank carving; flat pads for village, tower and 19 sites; grass/soil/rock vertex
  colours (`ground_color`) with new tileable detail texture `Assets/terrain/ground_detail.png`
  (UV = world / 14 m); keeps `height_at`, `slope_at`, `dirt_at`, `ground_color`.
- `scripts/world/streams.gd` (new, `WorldStreams`): water ribbon meshes along each
  stream (half width = water width + 3.5 m bank), blue water material, white foam
  quads on drops (83 waterfall sections); `waterfall_count` and `streams`.
- `scripts/world/world_sites.gd`: tower radius 100 m, 19 site records, `is_reserved()`.
- `scripts/world/world.gd`: builds streams, 5200 trees, 1100 rocks; keeps village.
- `Assets/nature_trees/` (new): 12 models from the existing Quaternius Stylized Nature
  MegaKit (CC0) already in the old project (`godot/Assets/Quaternius/...`) with their
  `.bin` and textures (downscaled to 512), plus the license file.
- `scripts/world/vegetation/tree_object.gd` + `vegetation_system.gd`: trees use the
  pack meshes and materials with a shared mesh cache; near mesh to 48 m, cone `FarLOD`
  (no shadow) after that to 280 m; trunk `CylinderShape3D`; `set_active()` turns
  collision off for hidden chunks; 5200 trees, 1872 in the Great Forest (wobbly edge,
  noise clearings, two tree-free paths), min gaps 3.0 / 3.8 m, stream distance >= 8 m.
- `scripts/world/environment_objects/rock_object.gd` + `environment_object_system.gd`:
  1100 rocks in 400 m chunks, `view_distance` 250 m, `set_active()` for hidden chunks.
- `scripts/core/game_settings.gd`: render distance max 600 m; defaults 360 m (PC) and
  200 m (phone) so distant mountains can be seen; settings tests updated to follow the
  slider value instead of a fixed 70 m.
- `tests/test_foundation.gd`: sections A and F updated for the new world; section N
  rewritten for World Prototype 002 (world 1-9 + FAST): 6400 m terrain, 256 chunks,
  coast, land/sea, heights, slopes/cliffs, ground colours, tower, 19 sites, village,
  tree pack, Great Forest, streams/falls/foam, navigability BFS (reachable > 80 %,
  all sites reachable, high ground reachable), object add/remove, chunk hiding,
  performance, system separation, FAST. Uneven-terrain walk test now picks a clear
  slope-crossing direction; hilly-spot grid still around the village.
- `tools/render_map.gd`: new 800 px map of the 6400 m world; `tools/make_world_preview.py`
  rewritten for 6400 m with all 19 site labels, coordinates, legend and stats;
  `docs/world_map_preview.png` and `docs/world_prototype_preview.png` regenerated.
- `tools/make_mmo_patch.sh`: exclude filter now `Assets/mazat/*,tests/*,tools/*,docs/*`
  so `Assets/nature_trees` and `Assets/terrain` go into the patch.
- `version.json` bumped to 10 (`World_Prototype_002`).

### Numbers (from probes and tests)

- Build about 18 s headless; 256 chunks; coast radius 2052-2508 m; heights -11 .. 118.9 m;
  land about 39 % of the square. 19 sites, flat and dry; nearest site pair about 406 m;
  closest site to the tower 466 m (North Field).
- Trees 5200 (forest 1872), rocks 1100, streams 5 (lengths about 1.8-3.1 km each),
  83 waterfall sections, all 5 mouths reach the sea. 11 steep non-cliff cells of 9826
  samples at 40 m grid (all other steep cells are kept cliffs or pads/streams).
- World prints: `chunks=256 trees=5200 forest=1872 rocks=1100 streams=5 falls=83
  meshes_total=14341 meshes_visible_at_spawn~2106 shapes=6888 terrain_visible=4
  tree_chunks_visible=7`.
- `tests/test_foundation.gd --fixed-fps 60`: **433 passed, 0 failed**, exit 0.
- Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0,
  `ISEKAI_READY spawn=(-360.0, 13.91436, 300.0)`, no script errors.
- Patch v10 built with `tools/make_mmo_patch.sh 10` (see `version.json` for size/sha).

### Not verified / known issues

- No GPU, display or phone here: the terrain look, grass/snow/rock colours, tree pack
  models, forest, streams and waterfalls, cliff coasts and distant views are NOT seen.
  No real FPS was measured. In particular: waterfall meshes are a simple ribbon with
  foam quads; they were checked by data and tests, not by eye. Some trees may float or
  sink a little on steep ground (trunk is placed at ground height).
- Collision LOD is only "hidden chunk -> collision off". All 5200 tree bodies and 1100
  rock bodies stay in the scene tree with their shapes (6888 shapes total), though
  shapes in hidden chunks are disabled from physics.
- Tree and rock draw distances are fixed (280 m / 250 m), independent of the render
  distance slider; terrain chunks follow the camera far plane.
- The tower circle and 19 settlement sites are empty clearings; no roads or paths
  connect the sites yet (only two paths inside the Great Forest).
- Streams are surface ribbons with a carved bed; there is no swimming, wading, water
  sound or fish. Waterfall drops are visual foam over steep stream steps.
- Player can still walk into the sea; no swim system. Deep sea is 11 m below sea level.
- No buildings, NPCs, gameplay or mechanics were added (per scope). The village is
  unchanged, only its terrain height moved with the new terrain (spawn y 13.91 m).

## World Visual Overhaul 001 — high-end anime fantasy art direction (update 11, 29 Dec 2026)

### What was done

- **Assets imported** (`Assets/nature_pack/`, 93 files, 32.6 MB, Quaternius Stylized Nature MegaKit Standard, CC0):
  bushes (`Bush_Common`, `Bush_Common_Flowers`), flowers (`Flower_3/4_*`), ferns/plants
  (`Fern_1`, `Plant_1*`, `Plant_7*`), clovers, mushrooms (`Mushroom_Common`, `Mushroom_Laetiporus`),
  tall grass (`Grass_*`), rounded rocks and slabs (`Rock_Medium_1..3`, `RockPath_*`, `Pebble_*`)
  and extra twisted trees (`TwistedTree_3/4/5`, `DeadTree_1`). All imported headless (`--import`),
  checked for scale, materials and Godot 4.8 load; the existing `Assets/nature_trees` tree pack
  was kept and extended with the 5 new tree models.
- **Anime Toon Shader (Free) by Francisco Cidade, CC0** (`shaders/anime/anime.gdshader`,
  `anime_outline.gdshader`, copied unchanged + LICENSE/CREDIT): base cel shading, rim, highlights and
  inverted-hull ink outline for bark and rocks.
- **Toon Look Free**: NOT downloadable any more (itch page: pack restricted by the author and
  folded into the paid Toon Shader Suite; `/purchase` 404). Credit to heyheythere/CC BY 4.0 is in
  `CREDITS.md`. Its look direction (cel bands, rim, outlines, stylized water/wind) was rebuilt in
  our own shaders instead: `shaders/world/{terrain_anime,foliage_wind,grass_anime,water_anime,sky_anime,outline_alpha}.gdshader`.
- **Chosen approach**: one shader system, no duplicates. `scripts/visual/anime_style.gd` is the
  single material factory (cache + palette + `build_sky_and_lights`): cel materials with cool
  violet-blue shadows and one outline pass (inverted hull, fading with distance; alpha cut-out
  outline for leaf cards). No screen-space outline (would outline sky and everything else).
- **Terrain**: same chunks/heights/collision; material swapped to `terrain_anime` (painterly colour
  drifts and dabs, tiled detail daubs, soft cel-banded sun, cool shade, sky rim); sand only near sea.
- **Grass**: new `GrassField` (`scripts/visual/grass_field.gd`, `grass_cluster_mesh.gd`): curved
  blades in 3 green shades and 3 heights, MultiMesh clusters in 12 m tiles around the camera,
  wind and sun rim in `grass_anime`. `GroundCover` (`scripts/visual/ground_cover.gd`): flowers,
  ferns, plants, clovers, mushrooms, wispy tall grass, bushes in 16 m MultiMesh tiles.
  Draw distance 46 m (30 m on mobile); 4 grass tiles / 2 cover tiles per update; far tiles freed.
- **Trees**: 15 models x 3 tints; anime bark, `foliage_wind` cel leaves with wind, alpha cut-out
  outline fading 14-46 m; FarLOD dome (broadleaf/ancient) or cone (pine) in painted green;
  `lod_distance` 70 m, `view_distance` 300 m. Twisted trees and bushes use the green leaf sheet
  (red autumn sheet looked wrong in green forests; `RED_LEAF_OVERRIDE` flag keeps the option).
- **Rocks**: 9 pack models x 4 tints (rounded boulders, slabs, pebbles), anime cel + outline,
  mesh centred on its position with base on the ground, convex hull collision (<= 56 points) from
  the real vertices; 60 % boulders / 40 % slabs, 10 % of boulders are large formations (2.8-5.0x).
- **Sky/light**: painted gradient sky with sun halo and drifting cumulus (`sky_anime`), warm sun
  with shadows + cool shadowless fill light (`world.fill_light`), ambient/glow/fog/tonemap in
  `build_sky_and_lights`.
- **New setting: Distant Tree LOD** (`game_settings.gd` key `distant_tree_lod`, default ON;
  `settings_menu.gd` toggle row above Close; `world.set_distant_tree_lod` ->
  `vegetation_system.set_distant_tree_lod` -> `tree_object.set_distant_lod`). ON: far trees switch
  to FarLOD after 70 m. OFF: `near_node.visibility_range_end = 0`, `far_lod.visible = false`, tree
  chunk reach = `max(view_distance, camera.far)`. Rocks, terrain, grass, cover untouched. Saved and
  restored with the other settings; independent of the Low/Medium/High preset buttons.
- **Visual test area**: `scenes/visual_test/visual_test.tscn` + `scripts/visual/visual_test_area.gd`
  (own ground with hill, path, rock top, pond and stream, 9 trees, rock formations, dense grass,
  flowers/bushes/ferns/mushrooms, sun and shadows). Tools: `tools/capture_visual_test.gd`,
  `tools/capture_view.gd`, `tools/make_ground_detail.py`.
- **Docs**: new `CREDITS.md`; `README.md` section; screenshots in `docs/screenshots/` regenerated
  (software Vulkan, Forward Mobile).

### Numbers

- Tests `tests/test_foundation.gd --fixed-fps 60`: **458 passed, 0 failed**, exit 0.
- Patch v11 built with `tools/make_mmo_patch.sh 11` (exclude filter unchanged: `Assets/mazat/*,tests/*,tools/*,docs/*`, so `Assets/nature_pack` and the new shaders go into the patch). `version.json` bumped to 11 (`World_Visual_Overhaul_001`).

### Not verified / known issues

- No phone and no real GPU here. Screenshots come from software Vulkan (Mesa llvmpipe, Forward
  Mobile renderer) on Linux: grass/cover tiles, shadows, outlines, water, sky and the settings
  panel were seen only in those images. Real phone FPS and look are NOT verified.
- Grass and ground cover are decorative (no collision). On mobile they draw to 30 m.
- Distant tree chunks reach further with Distant Tree LOD OFF (up to the camera far plane), so
  the far view is heavier in that mode (intended: full detail).
- Toon Look Free pack not included (restricted by its author).
- The visual test area is a dev scene only; it is not reachable in normal play.

## Update 11 APK + updater download fix (29 Dec 2026)

Feedback: the APK showed the old look on the phone. Cause: the updater used one 20 s total
time limit for both the tiny `version.json` check and the patch download. Earlier patches
were 0.1-4.2 MB; the v11 patch is 27.4 MB, so a slow link cut it off at 20 s and the game
kept the last good version (v10).

### Changed

- `scripts/core/updater.gd`: `BUILT_VERSION` is now 11. New `CHECK_TIMEOUT = 20.0` for the
  version check only. The patch request sets `timeout = 0.0` and `_process` cancels it only
  when no new bytes arrive for `STALL_SECONDS = 60.0`; a late callback after a cancel is
  ignored (`if not busy: return`).
- New full APK `IsekaiMMO-v11.apk` (55,554,415 bytes, versionCode 2, versionName 1.1,
  package `com.anotherworld.mmo`, arm64-v8a, signed with the same `anotherworld.keystore`
  key as `IsekaiMMO-v1.apk`): update 11 files and assets are built in, so no in-app
  download is needed. GitHub release `mmo-v11`, asset `IsekaiMMO-v11.apk`
  (sha256 `396ae88644bde938018a3100b293b111dba9f38f6b71b941f3064a4b4e5d8d1d`).
- Built with Godot 4.8 linux + Android export template 4.8.stable + build-tools 36.1.0 +
  platform android-36 + JDK 17 (tools under /tmp/tools, not in the repo). `export_presets.cfg`
  stays local and out of the repo and zip.
- Tests: `tests/test_foundation.gd --fixed-fps 60` -> 458 passed, 0 failed, exit 0.
- Not tested: the new APK on a real Android phone, and the patch download on a slow link.

## World City Update 001: first fantasy city + portal (29 Dec 2026)

Backup tag before the work: `World_City_Update_001` (commit db0478c).

### Built
- **City "Aurelia"** (`scripts/world/city/city_layout.gd`, `city.gd`, `city_building.gd`): ring city
  around the black circle, wall radius 200 m (footprint ~404 m = 2.02x the 200 m circle), clear
  radius 114 m untouched. Terrain: new level pad `city` (radius 214, blend 55) at the exact tower
  pad height; black circle disc unchanged. 34 buildings: 12 houses, 8 estates/townhouses, 6 shops,
  2 inns, 4 workshops, 2 guardhouses + 1 royal castle (64 x 34 m) + 8 stalls + 4 gatehouses + 32
  wall segments (merlons via MultiMesh) + 24 lamps + benches/carts/barrels/signposts + 2 royal
  gardens + flower beds + 11 garden trees. Interiors with VillageFurniture; every building has a
  hinged VillageDoor and box colliders. Labels and signs use Label3D.
- **Portal placeholder** (`scripts/world/portal/portal_structure.gd`, `shaders/world/portal_swirl.gdshader`):
  at (0, 330), own node and dais, flat pad `portal`, stone torus ring, veil shader, obelisks, braziers.
  No interaction, no teleport, no dungeon. `WorldLayout.PORTAL_SITE`, `PORTAL_RESERVE_RADIUS` = 20.
- **City life** (`scripts/npc/city_life.gd`): 20 NPCs with the existing Villager class/daily loop.
  `VillageNav.build(..., anchor_keys, add_defaults)` optional anchors; `Villager._house_door_here`
  accepts any parent with width/depth. Door approach helper nodes connect block-interior homes to
  the street graph. Game adds `CityLife` after `VillageLife`.
- **Cleanup**: `GrassField.build(t, blocker)`, `GroundCover.build(t, seed, blocker)`,
  `World._ground_blocked`, `Village.blocks_ground`, `City.blocks_ground`, `CityLayout.is_reserved`
  (used by WorldSites). No grass/cover in the black circle, city, portal dais or building footprints;
  no trees/rocks in the city ring or portal clearing. Streams untouched.
- **Updater**: removed `CHECK_TIMEOUT`; both requests `timeout = 0.0`; stall stop 60 s kept;
  `BUILT_VERSION` = 12.
- **Docs/tools**: README section, `tools/render_city_map.gd` -> `docs/city_map_preview.png`.

### Numbers
- `tests/test_city.gd`: 82 passed, 0 failed.
- `tests/test_foundation.gd`: 458 passed, 0 failed.
- Patch v12: `mmo/updates/v12.pck`; `version.json` -> 12.
- APK `IsekaiMMO-v12.apk` (versionCode 3, versionName 1.2, same signing key), release `mmo-v12`.

### Not verified / known issues
- No GPU, display or phone in this sandbox: 3D look, shadow, shader animation and FPS are NOT
  verified on screen; only the CPU top-down preview exists. The APK was not installed on a phone.
- Upper floors of 2-storey city buildings are visual (floor slab, windows) with no stairs; ground
  floors have interiors and can be entered.
- The castle is a solid landmark (no walkable interior).
- City NPCs reuse the village loop (walk home <-> work, wait, talk); guards stand at their gate
  posts instead of a separate patrol route (no new AI system was added, per scope).


## Portal Travel, Dungeon Dimension & Client Performance (update 13, 29 Dec 2026)

Backup tag before the work: `Portal_Travel_Update_Backup` (commit 6f046ea = update 12).

### Built
- **Dungeon dimension**: `scenes/dungeon/dungeon.tscn` (root `Dungeon`, `scripts/dungeon/dungeon.gd`, extends `Dimension`),
  plan in `scripts/dungeon/dungeon_layout.gd` (`ROOMS`, `SPAWNS`, `DEFAULT_SPAWN`). Placeholder stone hall 18 x 24 m,
  6 m high, with floor, walls, ceiling, 4 pillars, 3 torches, dim light + own WorldEnvironment, spawn marker
  `Spawn_entrance` at (0, 0.08, 7.5). No monsters, loot, generation, instances or progression.
- **Portal link registry**: `scripts/world/portal/portal_link.gd` (`PortalLink.LINKS`: `aurelia_south` ->
  `res://scenes/dungeon/dungeon.tscn`, spawn `entrance`). `PortalStructure.set_link`, `center_global`,
  `can_interact`, `interact_hint`, `interact`, signal `used`; in group `interactable`; no hard-coded dungeon,
  no random destination.
- **Dimension transition**: `scripts/core/dimension.gd` (`Dimension` base: spawn, kill_y, sun, fill_light,
  world_environment, graphics hook). `World` and `Dungeon` extend it. `Game.enter_dimension(scene_path, spawn_id)`:
  removes and frees the old dimension (island terrain/water/streams/city/village/portal/grass/cover/trees/rocks and
  the two NPC managers, which are now children of World), loads the new scene by itself, teleports the SAME Player to
  its spawn, makes its camera current, calls `SettingsMenu.bind_dimension` (same saved settings) and refreshes targets.
  `GameSettings.apply` now takes any `Dimension`. Player, camera rig, input, touch UI and settings persist.
- **Performance fixes**:
  - `VegetationSystem.update_visibility(cam_pos, max_dist)` and `EnvironmentObjectSystem.update_visibility(cam_pos, max_dist)`:
    draw reach is capped by the camera far plane (render distance). Before, trees drew to 300 m and rocks to 250 m no
    matter how low the render distance was; tree chunk visibility also added 300 m of padding. GrassField and
    GroundCover cap their tile radius at 60 % of the camera far plane (never above their old values).
  - `World.apply_graphics_settings` pushes the camera far plane into vegetation, rocks and terrain on every settings
    change. `Terrain.update_visibility` also disables collision shapes of terrain chunks farther than
    `max(reach + 120, 640) m` (far chunks leave the physics broadphase).
  - `Villager` far-LOD: over 80 m from the player, people keep walking their route and opening doors, but skip
    obstacle shape queries and character animation. `VillageNav` reuses one query object and exclude array.
  - No visual downgrade at default settings.
- **Updater**: `BUILT_VERSION` = 13. New patch `updates/v13.pck` (27,525,720 bytes, sha256
  `bf34c7fd9afd049631ebbc0b43a3855f5f7b291ea64ef73e73c3dea6e9c66690`), `version.json` -> 13.
- **APK**: `IsekaiMMO-v13.apk` (55,646,402 bytes, sha256
  `2d15cd541dd65da2968e10a70bce3e243cda734cb3b71852e82b8a442699bcf3`, versionCode 4, versionName 1.3,
  same signing key as v1/v11/v12), GitHub release `mmo-v13`. Release zip `mmo-portal-travel-update-001.zip`
  in GitHub release `Portal_Travel_Update_001`.
- **Dev tool**: `tools/profile_perf.gd` (build stages, steady frame CPU, transition, dungeon).

### Measured (headless CPU, shared 4-vCPU test machine; no GPU, no phone)
- Before: world build 20.6-23.8 s (terrain heightfield 8.1 s = slope limiter 4.4 s + streams 2.8 s, terrain chunks
  7.8 s; vegetation 3.3-4.7 s; rocks 0.8 s; city 0.4-0.7 s), world free 0.3 s, headless frame ~7.4 ms at player spawn
  (6.9 ms floor with all world/player scripts off). Disabling NPC physics saved ~0-1.0 ms, grass+cover ~0.5-1.1 ms,
  tree/rock visibility ~0.2 ms.
- After: world build ~16-21 s (unchanged; worker-thread chunk build was tried and gave no gain, reverted), world free
  0.3 s, transition to dungeon 67 ms, dungeon build 2 ms (28 structure parts, 3 lights), dungeon steady frame
  0.24-0.32 ms vs island 2.7-2.9 ms (fixed-fps run), island game 41,823 nodes -> dungeon total 184 nodes.
- Settings test at player spawn: render distance 360 -> 50 m: visible tree chunks 7 -> 3, rock chunks 5 -> 3,
  terrain chunks 8 -> 2, grass tiles 69 -> 56, cover tiles 65 -> 41, terrain chunks with collision off 252.
- Tests: `tests/test_portal_dungeon.gd` 79 passed; `tests/test_city.gd` 83 passed; `tests/test_foundation.gd`
  458 passed (all headless, `--fixed-fps 60`, exit 0).

### Not verified / known issues
- No GPU/display/phone: the dungeon look, torch light, portal use and phone FPS are NOT seen; APK not tested on a
  phone. Render distance/settings fix measured by object counts, not by GPU frame time.
- Island start-up is still slow (~15-20 s on this VM; terrain colour/heightfield and vegetation build in GDScript).
- No return portal yet (not requested). Dungeon is a placeholder; no saving, no equipment/progression system exists
  yet (player node and any data on it are preserved).


## Dungeon Update: First Enemies, Player Health & M1 Combat (update 14, 30 Dec 2026)

Backup tag before the work: `Dungeon_Update_Backup` (workspace commit db05e4e = update 13 code).

### Built
- **Dungeon, exactly two rooms**: `DungeonLayout.ROOMS` = `entrance_hall` (centre 0,0, 18 x 24 m) and `slime_hall`
  (centre 18,0, 18 x 24 m). The entrance hall has no east wall and the slime hall has no west wall, so they share
  one open 24 m wide passage at x = 9 with one continuous floor (y = 0) and ceiling. `DungeonLayout.rooms_connected`
  reports the link. Wall torches are only added on sides that have a wall. Still temporary stone placeholder.
- **Three blue slimes** (`scripts/dungeon/blue_slime.gd`): `BlueSlime` (CharacterBody3D, layer 4, collides with world
  layer 1). Placeholder look: squashed sphere body (radius 0.55, height 0.95) in blue `Color(0.20, 0.50, 0.98)` with
  alpha 0.72 (slightly transparent), two small dark eyes, squash/stretch hop animation in code. Spawned from
  `DungeonLayout.SLIME_SPAWNS` (19,-5), (23,1), (20.5,6) under `Dungeon/Slimes`, exactly three, same type.
  - Detection: player inside 11 m, height difference under 3 m, and a clear line of sight (ray on world layer 1);
    walls hide the player. `Dungeon.bind_player(player)` gives them the persistent Player (called by Game).
  - Cycle: jump toward the player -> land -> wait 2-3 s (`wait_time` 2.0 / 2.5 / 3.0 s per slime) -> jump again.
    No walking or chasing; it only moves during a jump.
  - Jump length: `min(distance, 4.0)` m. Far player = fixed 4.0 m; closer player = shorter jump; closer than 2 m
    = short lower hop straight at the player (`last_jump_distance`). Gravity 18, arc height 1.9 m (full) or
    0.53-0.85 m (close hop).
  - Contact attack: landing within 1.25 m of the player (and within 2.2 m height, so landing on top of the player
    body also counts) calls `player.receive_hit(...)` once with 10 damage. No damage while waiting.
  - Stuck guard: a jump whose line is blocked by a wall is refused (`last_land_blocked`), and after two jumps that
    moved under 40 % of the intended distance it holds its turn until the player moves 1.5 m (`stuck_skips`).
- **Player health & defeat** (`scripts/combat/combat_health.gd`, `CombatHealth`): shared health component
  (max, current, clamp at 0, dead flag, `apply_damage`, `heal`, `restore`, signals `changed/damaged/healed/died`,
  `last_attacker`/`last_hit` for future server checks). Player has `max_health = 100`, a `Health` child created on
  ready, `receive_hit(attack, attacker, hit_pos)`, `is_defeated`, signals `defeated`/`revived`, `revive()`.
  Defeated: no input, no movement, no jump, no attack, gravity still applies; avatar falls forward (placeholder).
  UI: `scripts/ui/player_health_bar.gd` (`PlayerHealthBar`, drawn in code): `HP current / max`, bar under the
  settings button, plus a clear DEFEATED overlay. Added by Game, bound to the persistent Player.
- **Enemy health bars** (`scripts/ui/enemy_health_bar.gd`, `EnemyHealthBar`): two billboard quads (0.85 x 0.10 m,
  no textures), dark back + red fill with a left-anchored `QuadMesh.center_offset`; child of the slime at y = 1.55,
  so always above it and facing the camera; updates at once on `CombatHealth.changed`; hides when defeated.
- **M1 three-hit combo**: `scripts/combat/combat_combo.gd` (`CombatCombo`, pure RefCounted state machine:
  IDLE -> ATTACK(1..3) -> RECOVERY -> IDLE, `press()`, `tick(delta)`, `in_window()`, `window_left()`,
  `anim_active()`, `anim_phase()`, `cancel()`). Attack data in `scripts/combat/combat_attack.gd` (`CombatAttack`):
  - hit 1 `m1_slash_1`: hit_time 0.08, chain_time 0.18, end_time 0.30, damage 12, reach 1.9, half width 0.70;
  - hit 2 `m1_slash_2`: hit_time 0.09, chain_time 0.20, end_time 0.32, damage 14, reach 2.0, half width 0.75;
  - hit 3 `m1_smash_3`: hit_time 0.14, chain_time 0.44, end_time 0.44, damage 20, reach 2.2, half width 0.85,
    stun 0.8 s, knockback 0.35 m.
  - `INPUT_WINDOW` 0.4 s after the hit moment; early press is buffered and the next hit starts at chain_time
    (no dead time). Hits cannot be skipped. Press on hit 3 is refused. Hit 3 leads to `RECOVERY_TIME` 1.5 s where
    M1 is refused; then IDLE and the next M1 is hit 1. A missed window resets the combo to IDLE (next press = hit 1).
  - `scripts/player/player_combat.gd` (`PlayerCombat`, child node `Combat` of Player): consumes the attack latch,
    ticks the combo, runs `CombatAttack.hit_test` on the player's facing yaw at the hit moment, calls
    `CombatAttack.deliver_hit` for each unique target (dedupe by instance id, cleared per hit).
  - Input: `PlayerInput` creates the `attack` action (left mouse button) and handles the mouse click only while the
    mouse is captured; touch button **ATTACK** (`TouchControls.attack_center()`, above RUN, red when held) sends the
    same latch; `blocked` flag from the settings menu stops attack input too; `InputEventAction "attack"` works.
    Defeated player drops M1 presses.
  - Animations (temporary, code-made, no AI asset pipeline): `MazatCharacter` mode `attack` with `attack_kind` 1..3
    and `attack_phase` 0..1 -> `_attack_pose()` (right slash / left backhand / two-hand overhead smash), blended by
    `_attack`; `PlayerAvatar` drives it from `PlayerCombat` and adds a defeat fall pose.
- **Hitbox**: `CombatAttack.hit_test(space, origin, yaw, def, exclude)` builds a small `BoxShape3D` (size
  `2*half_width x height x reach`) at `origin + forward * reach/2 + up * height/2`, rotated by facing yaw, and runs
  `PhysicsShapeQueryParameters3D.intersect_shape` with mask layer 2 (hurtbox `Area3D` only). Front-only dot check
  and unique owner collection. `exclude` is built as a local `Array[RID]` and assigned once (changing `q.exclude`
  through the property does not write back). Slime hurtbox: Area3D layer 2, sphere radius 0.55 at y 0.5.
- **Stun**: `BlueSlime.apply_stun(seconds)` sets STUN, cancels a jump (no horizontal speed), stun 0.8 s from hit 3,
  then recovers to WAIT with the normal wait. Knockback is a decaying velocity for 0.12 s -> about 0.18 m move.
- **Combat foundation**: `CombatHealth` (health), `CombatAttack` (data + hit test + deliver), `CombatCombo`
  (timing), `PlayerCombat` (input link), enemies implement `receive_hit` only. Player and enemies share
  `receive_hit`. No slime references in combo / attack / health / player combat code; a test dummy target proves
  any node with a hurtbox and `receive_hit` can be hit.
- **Updater**: `BUILT_VERSION` = 14. Patch `updates/v14.pck` (27,560,132 bytes, sha256
  `484fd55b1b22aed7f0a333e5bd6918648a50b35b38188408f1f0dac6d5f945d0`), `version.json` -> 14.
- **Tests**: new `tests/test_combat_dungeon.gd` 145 checks; `tests/test_portal_dungeon.gd` 79;
  `tests/test_city.gd` 83 (BUILT_VERSION check now 14); `tests/test_foundation.gd` 458. All headless,
  `--fixed-fps 60`, exit 0. Dungeon game nodes 251 (was 184), frame cost still far below the island.

### Not verified / known limits
- No GPU, display or phone in this sandbox: blue translucent slime look, squash/stretch, the three attack poses,
  the enemy health bars, the player health bar, the DEFEATED overlay and torch lighting in the new room were NOT
  seen on screen. Checked by headless physics/input tests and data checks only. No phone FPS measured. APK not
  tested on a real phone.
- Combat numbers (damage, timings, ranges, 60 slime health, 10 contact damage) are placeholder tuning values.
- Slime collision uses a sphere and collides with the player body, so a slime that jumps into the player can land
  on the player's head (counted as a contact hit); it has no sliding avoidance. No slime attack wind-up animation.
- No healing, respawn, weapon, boss, rewards, PvP or saving were added (not requested).

## Update 15 - Dungeon Run Update: Room Generation, Encounters, Final Boss & Performance (30 Dec 2026)

### What was inspected first
- Dungeon scene (`scenes/dungeon/dungeon.tscn` + `dungeon.gd` + `dungeon_layout.gd`): 2 fixed placeholder rooms, 3 slimes, 6 torches, 52 structure parts, all built in code.
- Combat / health / portal / settings code from updates 13-14 (`combat_*.gd`, `player_combat.gd`, `blue_slime.gd`, `game.gd`, `dimension.gd`, `game_settings.gd`, `camera_rig.gd`, `portal_*`).
- Performance probe (`tools/profile_perf.gd`, headless, update 14 baseline saved in /tmp/perf_before.txt): the island has 41,980 nodes, 22,832 MeshInstance3D, 6,801 collision bodies (5,200 tree bodies + 1,100 rock bodies + buildings/NPCs), 33 physics scripts, 35 processing scripts; build about 20.3 s; headless frame about 7.1 ms. The dungeon had 52 nodes and a 0.4-0.5 ms game frame. On Android the heavy parts are the number of tree/rock draw calls and collision bodies in range and the slow island build - not only the terrain.
- Existing optimisations kept: tree/rock chunk hiding by distance, per-object LOD, rock/tree collision off for hidden chunks, grass/cover tile streaming, villager far-LOD (80 m).

### Room generation
- New `DungeonGenerator` (pure data) with 4 patterns: `straight_gauntlet` (E-H-E1-H-B), `double_hall` (E-H-E1-H-E2-H-B), `bent_run` (E-H-E1-H-B with a bend), `zigzag` (E-H-E1-H-E2-H-B with two bends). Seed -> pattern + rotation (0..3) + mirror. Chain step 15 m horizontal / 18 m vertical; rooms 18 x 24 m; hallways 12 x 10 m; openings 10 m.
- Validation: no overlaps, aligned openings, full connectivity, boss last, spawns inside sections. 80 seeds tested valid, 4 patterns seen, many arrangements.
- Geometry: `_build_section_structure` builds rooms with wall parts beside each 10 m opening (full wall on other sides), 4 pillars, torches on existing walls and a ceiling; hallways get two side walls and open ends; visual meshes live under `Sections/Section_<id>` and collision shapes under `Structure` so visuals can be hidden without touching physics.

### Encounters, hallway, gates, boss
- `DungeonEncounter` (pure): slots, registered enemies, living count, started/cleared, `can_enter`, `frontier`, `all_before_boss_cleared`, `boss_cleared`.
- `Dungeon`: finds the player's section every physics frame, starts the encounter only when allowed (idx <= frontier), otherwise pushes the player back to the frontier centre (`blocked_entries`, `progression_blocked`). Gates open only through `DungeonEncounter.on_enemy_defeated` returning the single clearing result.
- `DungeonGate`: 10 x 6 x 0.6 m StaticBody3D slab with hot bars; collision layer 1; `open_gate()` disables the shape (deferred) and hides the slab, `close_gate()` does the reverse.
- Hallways have 2 slimes each; encounter rooms 3; all use `BlueSlime` (extra hallways/rooms only spawn more of the same slime, no new ordinary enemy types).
- `DungeonBoss` (Slime King): separate class, 300 HP, crimson body (radius 1.5, alpha 0.86) + 7 gold spikes + 2 glowing eyes, 2.2x scale, wide health bar. States DORMANT / IDLE / WINDUP / SLAM / RECOVER / STUN / DEAD. Walk 1.7 m/s, attack range 4.2 m, windup 0.7 s, slam radius 3.4 m, 18 damage, recover 1.3 s. Shared `CombatHealth`, hurtbox layer 2, `receive_hit`, `EnemyHealthBar`. Dormant = no processing, no collision shape, hidden bar.
- Completion: `run_completed`, `boss_defeated`, `dungeon_completed`; Game adds `UI/DungeonComplete` label ("DUNGEON COMPLETE"), hidden until the boss falls.

### Performance changes (measured)
- Island tree/rock systems: `update_visibility(cam_pos, max_dist, camera)` now also frustum-culls whole chunks (AABB corner test) and separates collision from rendering. Collision is on only within `physics_distance` (trees 55 m, rocks 45 m) of the camera, independent from the view direction. `visibility_report` gives render chunks, frustum-hidden chunks and near-solid count.
- Dungeon visibility: `update_visibility(camera)` hides a section when outside draw range (`clamp(camera.far, 25, 60)`), outside the view frustum (9 samples) or occluded by walls / closed gates (ray mask 1 to every sample). Player / camera section always drawn. Torch lights follow their section. Runs on a 0.15 s timer and on `apply_graphics_settings`.
- Slimes: `set_active(false)` turns off `_process` and `_physics_process`, hides the bar, and wakes to IDLE on `set_active(true)`. Dungeon spawns every encounter enemy inactive. Defeated slimes/boss stop processing.
- Rejected after measuring: throttling far villagers to 10 Hz. `CharacterBody3D.move_and_slide()` uses the engine physics step, so the far NPCs walked 6x slower and the city test failed (`0 of 20 moved`). Reverted; villagers keep their existing far-LOD (no steering shape queries, no animation) at full speed.
- Numbers (headless, fixed 60 fps; no GPU in this sandbox):
  - `tests/test_dungeon_run.gd`: island frame 4.0-7.0 ms (noise), dungeon idle 0.23-0.27 ms, 2 active slimes 0.28-0.33 ms, boss encounter 0.31-0.32 ms, moving between sections 0.23-0.25 ms, low vs high dungeon 0.22-0.24 ms.
  - Island collisions: 290 tree/rock bodies solid in range under the old render-range rule -> 4 with the near rule at the test viewpoint.
  - Island chunks drawn at 360 m: 4/119 tree chunks, 3/116 rock chunks; at 50 m: 1 tree chunk. Frustum-hidden chunks > 0 in the facing test.
  - Dungeon scene: 5 sections + 7 slimes = 363 nodes / 7 collision bodies / 137 meshes; 7-section zigzag = 444 nodes / 9 collision bodies / 192 meshes; island is 41,993 nodes / 6,801 collision bodies / 22,832 meshes.
  - `profile_perf.gd` after: world build 20,196 ms (before 20,270), island frame 7.43 ms (before 7.1, same noise), transition 68 ms (before 63), world freed = true; dungeon build 12 ms with 16 torches (before 4 ms, 6 torches), dungeon frame with full game 6.9 ms (before 6.9).
  - Honest conclusion: headless CPU frame time of the island did not change measurably. The supported wins are fewer active collision bodies, fewer drawn chunks, sleeping dungeon enemies / boss, isolated dungeon scene and smaller processing list. GPU draw calls and real phone FPS were NOT measured.

### Tests
- New `tests/test_dungeon_run.gd`: 151 checks, all 14 requested items, passes with random patterns (seen passing with straight_gauntlet, bent_run, zigzag / 5 and 7 sections).
- `tests/test_combat_dungeon.gd` updated for the generated layout (slimes parked in the entrance room, dynamic entrance wall for the wall-block test): 143 checks.
- `tests/test_portal_dungeon.gd` 79 (dungeon node limits raised for a full run), `tests/test_city.gd` 83 (BUILT_VERSION 15), `tests/test_foundation.gd` 459 (near-collision rule). All exit 0.
- Backup: `/tmp/mmo_v14` copy and `Dungeon_Run_Backup` tag.

### Not verified / limits
- No GPU / display / phone: generated rooms, hallways, gate look, Slime King look, torches, DUNGEON COMPLETE label, attack and culling behaviour were not seen on screen. APK not tested on a phone. Real FPS, GPU draw calls and battery were not measured.
- Boss health / damage / timing are placeholder values; the boss has one slam attack and no phases yet.
- No rewards, loot, saving, return portal, multiplayer instances or extra enemy / boss types were added.

## World Export Update — Export Building & Export Entire World (31 Dec 2026, update 16)

Backup tag before the work: `World_Export_Backup` (workspace commit `db05e4e`, update 15 code; copy in /tmp/mmo_v15).

### Goal
Add two separate export options inside the existing in-game Settings menu: **Export Building** (one reusable building template) and **Export Entire World** (the complete modified island world with every object, setting and placement data), saved as a zip on the device that can be uploaded to GitHub by the user. Android-friendly destination choice, clear success/failure messages, no automatic GitHub upload, no change to the working world, no project file overwritten on import.

### Built
- `scripts/export/world_export_builder.gd` (`WorldExportBuilder`):
  - `write_world_package(stage_dir, world)` collects the complete world and writes `World/`: `Terrain/` (terrain.json + heights.bin, cliff.bin, stream_dist.bin as float32 LE row-major 641 x 641), `WorldConfiguration/` (world.json, asset_references.json), `Buildings/` (Buildings.tscn, buildings.json, city_plan.json, city_structure.json), `Vegetation/` (Trees.tscn, trees.json, grass_cover.json), `Rocks/` (Rocks.tscn, rocks.json), `Furniture/` (Furniture.tscn, furniture.json), `NPCs/` (NPCs.tscn, npcs.json), `Templates/` (templates.json + one `<template_id>.tscn` per reusable building variant), `PlacementData/` (placements.json, markers.json, spawn_points.json).
  - Records: tree (model, variant, tint, size, LOD, trunk, yields, collision layer, transform, chunk, groups), rock (model, tint, size, LOD, yields, convex-hull point count read from the `RockShape` CollisionShape3D, transform), building/prop (scene + script reference, `@export` properties, transform, components with their scene references such as doors, collision summary, mesh/bounds counts, markers, furniture), city building (all `@export` parameters, furniture, markers, collision), furniture (building, name, path, meshes, collision shapes, bounds, local/world transform), NPC (display name, role, lines, home/work marker and positions, stay times, scale, destination, placement, system; village and city rosters), markers, spawn points, templates (kind, scene file, source scene, parameters, all instances, components, furniture, collision, markers, counts).
  - `_rock_record` originally read a non-existent `shape_node` property and recorded 0 hull points; fixed to read the real `RockShape` convex hull.
  - Template scenes (`save_template_scene`, `make_template_node`) are fresh city buildings / instanced scenes with their exported properties set and the original `building_id` kept (so the interior layout seeded by the id stays the same); packed with `PackedScene.pack`. The project scene/script rebuilds geometry, door, furniture and collision when the scene is loaded. Project assets are referenced by `res://` path and never copied.
- `scripts/export/world_exporter.gd` (`WorldExporter`):
  - `destination_options()`: `Shared Downloads` (`OS.get_system_dir(SYSTEM_DIR_DOWNLOADS, true)`, Android `/storage/emulated/0/Download`), `App external folder` (`/storage/emulated/0/Android/data/com.anotherworld.mmo/files/exports`), `App private folder` (`user://exports`), plus `auto`.
  - `validate_world`, `is_building`, `nearest_building(world, pos)`, `export_entire_world(world, dest_id, opts)`, `export_building(world, building, dest_id, opts)`.
  - Every export is zipped into `user://exports` first (`ZIPPacker`, compression level 6), then copied to the chosen folder with a write test; the result (ok, error, zip_path, private_zip, display_path, zip_name, zip_size, zip_sha256, file_count, counts, checks, missing_assets, warnings, elapsed_ms, uploaded_to_github = false) is returned to the UI. If the copy fails: `ok = false`, clear "Export FAILED: ... The zip is kept in the app folder: ..." message, and the reported path stays the app folder. A missing or non-island world (for example in the dungeon) fails with a clear error before doing anything.
  - World zip `IsekaiWorldExport_<date>_<time>.zip` (47+ files, about 2.1 MB) with `World/WorldConfiguration/manifest.json` (format `isekai_world_export`, version 1, counts, checks, missing assets, every file with size and sha256, `uploaded_to_github: false`, note that the user uploads the zip to GitHub), `asset_references.json` (exists flag + missing count) and `README_IMPORT.md`. Building zip `IsekaiBuildingExport_<template_id>_<date>_<time>.zip` with `Building/template.tscn`, `template.json`, `asset_references.json`, `manifest.json`, `README.md` (format `isekai_building_template`; `kind` and `parameters` aliases added for non-city buildings).
- `scripts/ui/settings_menu.gd`: Settings panel has two new separate buttons, `Export Building` (left) and `Export Entire World` (right), between Distant Tree LOD and Close. Panel height range 620..720 px (was 420..560). Each button opens its own export page: title, one-line description, destination folder list (tap to select, automatic by default), big export button, Back, and a wrapped status area. Export runs after two frames so "Exporting... please wait." is drawn first. Result: green `EXPORT COMPLETE ...` with counts, file name, size, folder, app-folder copy and "Saved on this device only. Nothing was uploaded to GitHub. Upload the zip yourself. Your live world was not changed.", or red `EXPORT FAILED` + reason. Export Building exports the building nearest to the player (`settings_menu.player` is set by Game). `export_dir_override` is a test/advanced hook that redirects the copy into a given folder.
- `scripts/core/game.gd`: passes the player node to the settings menu.
- `scripts/world/city/city_building.gd`: configuration variables (`building_id`, `district`, `display_name`, `width`, `depth`, `floors`, `style`, `wall_color`, `roof_color`, `with_chimney`, `has_interior`, `roof_pitch`) are now `@export` so template scenes keep them.
- `version.json` -> 16, `BUILT_VERSION` = 16, `tests/test_city.gd` expects 16. New patch `updates/v16.pck` (27,668,796 bytes, sha256 `1971a74e754bce2b6020c957fdee0833c98e0d6db86fc022843f98a34a1cc324`).

### Tests (headless, fixed 60 fps)
- New `tests/test_world_export.gd`: **200 passed, 0 failed**. Covers:
  - UI: panel fits, buttons finger sized, side by side, separate, below Distant Tree LOD and above Close, Export Building opens the building page, Back returns to settings, Export Entire World opens the world page, destination selection, touch on the export button runs the real export, zip written into the chosen folder, completion text with name/folder/not-uploaded note, Export Building makes its own package, working world still loaded, buttons available again after reopening.
  - Validation and failures: no world, a non-world node, non-building node, unwritable destination (ok = false, clear message, zip kept in app folder, no success flag).
  - Export Entire World: zip entries and folders, manifest format/version/hashes (sha256 recomputed for sampled files), counts against the live world (5200 trees, 1100 rocks, 34 city buildings, 12 village buildings, 289 furniture, 28 NPCs, 22 templates), no copied project assets in the zip, heights.bin size (641 x 641 float32) and heights compared with the live terrain at 5 points, cliff/stream grids, pads/streams, material texture/shader, spawn point, grass and ground cover configuration (12 species), world configuration, one tree and one rock compared field by field with the live objects (name, model, variant, tint, scale, position, rotation, yields, collision layer, rock hull points), village house and city building records compared with the live buildings (scene references, dimensions, colours, position, rotation, collision, markers, furniture), furniture list, NPC records (Mira: role, home house_4_inside, work market_2, lines, home position, stay times; all 20 city NPCs with homes), markers, spawn points per type, asset references exists flags.
  - Generated scenes extracted from the zip and loaded again: Trees.tscn (5200, model/scale/position/rotation, rebuilt model + trunk collision), Rocks.tscn (1100, rebuilt convex hull), Buildings.tscn (90 children, every building rebuilt, city building same id/size/parts/furniture/rotation, village house same size/parts/door), Furniture.tscn (289 markers with metadata), NPCs.tscn (28 markers, Mira present), Templates folder (22 scenes, each with scene, parameters, instances, collision; one city and one village template loaded and rebuilt with door and furniture).
  - World unchanged after export (counts, marker counts, terrain heights, live objects valid).
  - Export Building: village house and city building packages (template.tscn/template.json/manifest.json/README.md, template id, position, parameters, colours, components, furniture, collision, template.json aliases), template scene extracted and instantiated (house: same size, parts, colours, door; city: same id, size, door, furniture, children), no copied assets, live buildings still in the world, `nearest_building`.
- Existing tests re-run after the changes: `test_foundation` 459/459, `test_city` 83/83, `test_dungeon_run` 151/151, `test_combat_dungeon` 143/143, `test_portal_dungeon` 79/79. Exit 0.

### APK / release
- `IsekaiMMO-v16.apk`: versionCode 7, versionName 1.6, package `com.anotherworld.mmo`, same signing key; GitHub release `mmo-v16`. Project zip `mmo-world-export-update-001.zip` (GitHub release `World_Export_Update_001`).

### Not verified / limits
- No GPU / display / phone: the export page, buttons, colours and result texts were NOT seen on a screen. They were checked by headless touch-event tests and layout numbers only.
- Android storage behaviour (shared Downloads visibility, app external folder, scoped storage on Android 11+) was NOT tested on an Android device; only folder writes on Linux were tested. If a chosen folder cannot be written, the app shows the failure and keeps the zip in its private exports folder.
- No automatic GitHub upload: it is not implemented and is stated as not done in the UI, result, manifest and READMEs.
- The current update 15 project has no editor or saved edits, so the export captures the complete live generated island world (runtime snapshot plus the deterministic configuration).
- Exported template scenes rebuild with the existing project scene/script; a building whose script or assets are changed later must have that changed code in the project to look the same on import. Import does not overwrite any project file.

## Developer Mode & World Editor (31 Dec 2026, update 17)

- Problem: the World Editor was expected in the game, but no Developer Mode button or editor code existed in the project (all scripts, scenes, tests and the GitHub main branch were checked). There was no developer authorization logic to fix. The user chose to build a new in-game World Editor.
- Added `scripts/editor/developer_mode.gd` (`DeveloperMode`): owner account `DarkShmellow` authorized by default, account saved in `user://developer.cfg` (`[developer] account`, optional `extra_accounts`), case-insensitive name check; any other account is not authorized.
- Added `scripts/ui/developer_hud.gd` (`DeveloperHud`): green `DEVELOPER MODE` button on the normal gameplay screen (top-left under the health bar, 240 x 52 px), shown only when `DeveloperMode.is_authorized()`. Tap = enter Developer Mode + open the World Editor; tap again (`EXIT DEV MODE`) = close. Touch and mouse handled by hand; blocked while the settings menu is open.
- Added `scripts/editor/world_editor.gd` (`WorldEditor`): overlay Control in the game UI working on the live island World. Top bar (title, status, `EXIT DEV MODE`), right panel with five tool tabs (BUILD / PROPS / FURN / PLANTS / TERRAIN) and finger-sized palette buttons, a building edit row (WIDTH, DEPTH, FLOOR, STYLE, WALL, ROOF, EDIT PART), a part row (PART <, PART >) and a bottom action row (SELECT, MOVE, ROT -/+, SIZE -/+, COLOR, DELETE, BACK TO BUILDING in part mode). World taps use a physics ray from the live camera (player body excluded).
  - Build: `place_building` (CityBuilding with configure), `place_prop` (barrel/bench/cart/well/fence/market_stall scenes), `place_furniture` (VillageFurniture builders inside a StaticBody3D wrapper so collision works), `place_tree` (TreeObject scene with model by variant), `place_rock` (RockObject scene). Placed nodes go under a new `EditorObjects` node in the live World and are tracked in `placed`, group `editor_object`.
  - Select: existing city buildings, village houses/props, island trees and rocks can be selected by tap (collider resolved to CityBuilding / TreeObject / RockObject / editor object).
  - Modify: `move_selected_to`, `rotate_selected`, `scale_selected` (0.1..10), `modify_selected_color` / `cycle_selected_color`; works on the whole object or a single building part.
  - Buildings: `building_adjust(key, delta)` for width (4..24 m), depth (4..20 m), floors (1..3), style (0..5), wall / roof colour index; `rebuild_building(spec)` replaces the CityBuilding in place with the same transform/name/index and updates `city.buildings`, `city.buildings_by_id` and `placed`. Existing city buildings derive their spec from their current fields.
  - Parts: `building_components` (direct Node3D children except CollisionShape3D), `select_component_index`, `component_next`, `component_back`; MOVE / ROT / SIZE / COLOR / DELETE act on `sel_component`.
  - Destroy: `delete_selected`; trees use `VegetationSystem.remove_tree`, rocks use `EnvironmentObjectSystem.remove_rock`, city buildings removed from city lists, all others freed; component delete removes only that child.
  - Terrain: `Terrain.edit_height(x, z, delta, radius, level_to)` edits the height grid with smooth falloff and `Terrain._rebuild_chunk_now` rebuilds the affected chunk mesh + trimesh collision; raise/lower 2 m, radius 12 m, level pulls to the tapped height.
- `scripts/world/terrain.gd`: added `edit_height` and `_rebuild_chunk_now`.
- `scripts/core/game.gd`: creates `dev_editor` + `dev_hud` after the settings/health UI (HUD added last so it stays on top and its tap works while the editor is open); `_on_editor_active_changed` blocks touch controls, player input and mouse look, restores them on exit; settings open closes the editor and blocks the HUD button; dimension change exits/binds the editor and hides the button outside the island World; `_unhandled_input` ignores keys while the editor is open.
- `scripts/core/player_input.gd`: new `editor_blocked` flag gates move, run, fast, jump, attack and interact.
- Tests: new `tests/test_world_editor.gd` 222/222. Existing tests re-run: foundation 459/459, city 83/83 (BUILT_VERSION 17), world_export 200/200, dungeon_run 151/151, combat_dungeon 143/143, portal_dungeon 79/79.
- Not verified: no GPU / display / phone — the button, panels, buttons and selection ring were not seen on a screen; Android touch behaviour was not tested on a device. No undo/redo or save of editor changes (changes last for the running live world). Moving is MOVE + ground tap (no drag).

### APK / release
- `IsekaiMMO-v17.apk`: versionCode 8, versionName 1.7, package `com.anotherworld.mmo`, same signing key; GitHub release `mmo-v17`. Project zip `mmo-world-editor-update-001.zip` (GitHub release `World_Editor_Update_001`).


### Door Fix & Developer Mode Object Editor (1 Jan 2027, update 18)
### Goal
Fix the opening direction of doors on spawned houses and upgrade Developer Mode into a reusable object editor: EDIT on every buildable palette object, shape creation, type-specific properties, numeric fields, preview, Apply/Cancel, duplicate/delete/reset, saving and exporting of edited objects.

### Door fix
- `scripts/world/village/door.gd`: `interact(who)` now measures the caller side of the closed door plane in the door parent space (works for any house rotation / any spawned building). Outside -> leaf swings inward; inside -> leaf swings outward; the leaf turns away from the player. No caller (villager `open_door()` / `close_door()`) keeps the old direction from the sign of `open_angle_deg`. Leaf turns around the hinge (node origin), smooth sine ease tween on a continuous float angle (short way), collision follows the leaf. Added `base_yaw` / `set_base_yaw` for free-standing rotated doors; `closed_yaw()` helper.
- Verified on existing rotated village house, spawned CityBuilding house at 37 degrees, existing city building and a free-standing rotated editor door.

### Editor upgrade
- `scripts/editor/editor_props.gd` (`EditorProps`): shared config defaults per palette type, material presets (original/matte/wood/stone/metal/glass/glowing) with opacity/transparency and existing project textures, shape mesh + collision builders (cube, sphere, cylinder, cone, capsule, pyramid), config apply to any node, building override capture/apply (common + per-part edits and deletions).
- `scripts/editor/editor_object_library.gd` (`EditorObjectLibrary`): palette templates (defaults + saved edits) in `user://editor_objects.json`.
- `scripts/editor/object_editor_panel.gd` (`EditorObjectPanel`): reusable sectioned editor panel with numeric `LineEdit` fields, toggles, cycle rows, colour swatches, 2D preview, scrolling, APPLY / CANCEL / RESET / DUPLICATE / DELETE; modal input.
- `scripts/editor/world_editor.gd`: SHAPES tab (6 shapes), Door prop, EDIT button per palette object, `EDIT...` action, template/selected-object editing, live preview, duplicate, saved spawn (`spawn_saved_object`), building override recording for part edits, pointer reset when the panel opens.
- `scripts/world/city/city_building.gd`, `scripts/world/village/house.gd`, `scripts/world/village/two_storey_house.gd`: apply `editor_overrides` after building.
- `scripts/world/village/village_util.gd`: deterministic mesh/collider names so part edits stay attached to the same part across rebuilds and exports.
- `scripts/export/world_export_builder.gd`: `World/Editor/editor_objects.json` + `EditorObjects.tscn`, manifest counts/checks/index, `editor_overrides` / `editor_custom` in building records, metadata copied into template scenes.
- Tests: new `tests/test_editor_upgrade.gd` 104/104; `test_world_editor` 231, `foundation` 459, `city` 83 (BUILT_VERSION 18), `world_export` 200, `portal_dungeon` 79 all pass headless. Not seen on a screen or phone; Android keyboard and touch not tested on a device.

### APK / release
- `IsekaiMMO-v18.apk`: versionCode 9, versionName 1.8, package `com.anotherworld.mmo`, same signing key; GitHub release `mmo-v18`. Project zip `mmo-world-editor-upgrade-001.zip` (GitHub release `World_Editor_Upgrade_001`).
