# Another World — Godot 4 version (work in progress)

Isekai life simulator. This is the Godot 4.8 remake of the web game.
Renderer: Mobile. Main scene: `main.tscn`. Everything is built in code (`scripts/`).

## Open it on a phone

1. On GitHub, tap **Code → Download ZIP**.
2. Unpack the zip on the phone (for example with ZArchiver).
3. Open the Godot editor → **Import** → pick `project.godot` inside the folder.
4. Press **Play**.

## Controls

- Phone: left stick to move, drag the screen to look, buttons Jump / E / Sneak / Crawl.
- Keyboard: WASD, Shift run, Space jump, V view, C sneak, X crawl, B debug, E door.

## What is in it

- Login page: username and password only, no email. Accounts are saved on this device only (in `user://another_world.cfg`).
- Main menu with **Play** and **Settings** (look speed, tester buttons on/off, full screen) and **Log out**.
- Character maker with Mazat parts: Body (Girl / Boy), Hairstyle (6 per body), Hair color (8), Eye color (6), Skin (5), Outfit (3 per body), Height. All clothes are open for now. The look is saved to the account.
- City opening: Sakura City street, school, truck cutscene.
- Rebirth screen: random family in Elden Village.
- Village: 16 simple houses and the player's own detailed house with a real interior.
- Walk in and out of the house with E on the door. No teleport.
- Mother carries the baby, puts the child down, chases a toddler who leaves the house, and carries them back to bed.
- One male character (the father) walks in circles around the house.
- Tester buttons: Debug (family lines), View, Age ×10, Fly, Freeze, +3h, -1y, Cry.

## Updates in the game

- The app checks `version.json` on GitHub (`main` branch) at start. GitHub address: `https://raw.githubusercontent.com/DarkShmellow/Isekai-game/main/version.json`.
- If `version` is higher than the version in the app, it downloads the small patch file `pck` (a `.pck` held in the repo under `updates/`), checks `pck_sha256` and `pck_size`, and saves it in `user://updates/v<version>.pck`.
- A small panel shows the download progress at the bottom left. When it is done, close the game and open it again: the new patch loads before the game starts.
- No internet: the game starts as usual and tries again later (every 2 minutes).
- `scripts/updater.gd` is the updater (autoload `Updater`). `BUILT_VERSION` there is the version built into the app; bump it when you make a new full APK or zip.
- `scripts/boot.gd` (`main.tscn`) is the small entry scene; it loads `game.tscn` (real game) after the patch is loaded. A patch cannot change `boot.gd` or `updater.gd`.
- A patch is made with Godot export: preset `Patch`, `exclude_filter="Assets/*"`, `--export-pack`. It holds `scripts/*.gdc` and `.remap` files, so it is small (about 10 KB now).

## Files

- `scripts/main.gd` — game flow, input, camera, lighting, HUD, debug view.
- `scripts/world.gd` — colors, materials, box and collision helpers.
- `scripts/city.gd` — city and truck.
- `scripts/village.gd` — ground, simple houses, work places, path graph.
- `scripts/house.gd` — the player's house: walls, door, roof, windows, furniture, grass.
- `scripts/human.gd` — villager rig. `scripts/hero.gd` — detailed male character.
- `scripts/mazat_char.gd` — the player character, built from the Mazat part files in `Assets/mazat/` (face + skin, hair, outfit) with a simple walk cycle.
- `scripts/profile.gd` — local accounts, saved looks and settings (`user://another_world.cfg`).
- `Assets/mazat/` — character parts made with Mazat (https://github.com/maravillalabs/mazat, MIT License, Copyright Maravilla Labs LLC): `face_*.glb`, `hair_*.glb`, `outfit_*.glb`, `hair_color_*.png`, `eye_color_*.png`.
- `scripts/npc.gd` — villagers and their daily life.
- `scripts/player.gd` — player movement, growth stages, camera.
- `scripts/ui.gd`, `scripts/stick.gd` — interface and touch stick.
