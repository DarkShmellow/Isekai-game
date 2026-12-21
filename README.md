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

- City opening: Sakura City street, school, truck cutscene.
- Rebirth screen: random family in Elden Village.
- Village: 16 simple houses and the player's own detailed house with a real interior.
- Walk in and out of the house with E on the door. No teleport.
- Mother carries the baby, puts the child down, chases a toddler who leaves the house, and carries them back to bed.
- One male character (the father) walks in circles around the house.
- Tester buttons: Debug (family lines), View, Age ×10, Fly, Freeze, +3h, -1y, Cry.

## Files

- `scripts/main.gd` — game flow, input, camera, lighting, HUD, debug view.
- `scripts/world.gd` — colors, materials, box and collision helpers.
- `scripts/city.gd` — city and truck.
- `scripts/village.gd` — ground, simple houses, work places, path graph.
- `scripts/house.gd` — the player's house: walls, door, roof, windows, furniture, grass.
- `scripts/human.gd` — villager rig. `scripts/hero.gd` — detailed male character.
- `scripts/npc.gd` — villagers and their daily life.
- `scripts/player.gd` — player movement, growth stages, camera.
- `scripts/ui.gd`, `scripts/stick.gd` — interface and touch stick.
