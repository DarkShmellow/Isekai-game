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
