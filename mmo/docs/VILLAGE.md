# Village Prototype 001 — how the village is built

The first village of Isekai MMO. It stands on a level pad in the middle of the island,
around the player spawn point. Huts, hills, woodland and sea surround it.

![Village map](village_map_preview.png)

Top-down map of the village (`docs/village_map_preview.png`): orange = houses,
yellow = market stalls, blue = well, dark square = blacksmith, brown outline = farm field.
The red-brown lines are dirt roads and paths; the white cross marks the spawn point.

## The parts

```
mmo/
  scripts/world/world.gd              builds sky, sun, terrain, water, props, then the village
  scripts/world/terrain.gd            island mesh + collision; level village pad; dirt road colours
  scripts/world/prop_scatter.gd       trees and rocks outside the village clearing
  scripts/world/village_layout.gd     ONE plan file: village size, clearing, plaza, road list
  scripts/world/village/village.gd    places every reusable scene from the plan; saves named markers
  scripts/world/village/village_util.gd  shared materials; box/cylinder + exact collision helpers
  scripts/world/village/village_furniture.gd  shared furniture builders for house and workshop interiors
  scripts/world/village/house.gd      reusable house (walls, gable roof, chimney, doorway, hinged door, 5 furniture layouts)
  scripts/world/village/two_storey_house.gd  reusable two-storey house (ground floor, bathroom, stairs, upper floor, roof; separate Structure and Furniture nodes)
  scripts/world/village/door.gd       reusable hinged door (open/close, hinge animation, collision follows leaf)
  scripts/world/village/village_staircase.gd  reusable staircase (own StaticBody3D: ramp collider, balustrade, optional stairwell railings)
  scripts/world/village/well.gd       reuseable well (stone ring, posts, roof, rope)
  scripts/world/village/blacksmith.gd open-front workshop (forge, chimney, anvil, workbench, trough, weapon rack, tools, ingots, crates, coal)
  scripts/world/village/market_stall.gd stall with counter, awning and goods
  scripts/world/village/farm_plot.gd  crop rows and centred scarecrow (visual, walk over it)
  scripts/world/village/fence.gd      one 2 m fence segment
  scripts/world/village/barrel.gd     barrel
  scripts/world/village/cart.gd       cart with wheels and handles
  scripts/world/village/bench.gd      plaza bench
  scenes/village/*.tscn               small reusable scenes (one per script above, plus door.tscn and staircase.tscn)
```

## What is in the village

- **5 houses** (sizes 6.2 x 5.2 m up to the 9.4 x 6.8 m inn), each with a different
  interior layout: bed, table and chairs, storage cabinet, wall shelf, stone cooking
  hearth with cauldron, rug, glowing wall lantern, woodpile, sacks and small items.
  The middle lane from the door is kept clear for the player and future NPCs.
  Every house has a hinged **door** that opens and closes (see below).
- **Two-storey villager house** (`house_6`, south-west of the plaza at local (-20.5, 16.5), yaw 125):
  10 x 8 m, 6.4 m walls and a gable roof. Ground floor: living room and kitchen with a
  compact 2.0 x 2.1 m bathroom in the back-left corner (structure partition walls, own
  hinged door). Front door (+Z) and back door (-Z). A wooden staircase (1.2 m wide, about
  32 degrees, with a smooth ramp collider and a balustrade) rises along the right wall
  through a stairwell opening in the upper floor slab; the opening has railings on the
  upper floor. Upper floor: about 8.1 x 6.5 m main room plus the back landing, 3.0 m clear
  height under the roof. Ground floor clear height under the slab is 3.2 m. Windows on both
  floors. The slab is the ground floor ceiling; the roof is the upper ceiling.
  **Staircase (update 8):** the staircase is an independent reusable scene
  (`scenes/village/staircase.tscn`, `VillageStaircase`) placed as `house_6/Staircase`.
  It has its own `StaticBody3D` and colliders (ramp, balustrade, stairwell railings), its
  origin is the foot of the ramp, and its exported `width`, `run`, `rise`, `opening_pad`
  and `opening_len` let other buildings place it. Look, size and position are unchanged.
  Walking over it is one smooth ramp; real single-step walking is a later task.
  **Structure and furniture are separate:** `Structure` (Node3D) holds every wall, floor,
  slab, window and roof mesh (not the staircase); `Furniture` (Node3D) holds one separate
  `VillageFurniture.*` pivot per item (beds, tables with chairs, wardrobe, cabinet, hearth,
  rugs, lanterns, shelf, woodpile, sack, stool, and bathroom items shower, toilet, sink).
  House structure and furniture collision shapes sit on the house `StaticBody3D`; the
  staircase keeps its own shapes on its own body. Removing a furniture item does not
  change the structure. Markers: `house_6_door`, `house_6_back_door`, `house_6_inside`,
  `house_6_stair_front`, `house_6_stair_base`, `house_6_stair_top`, `house_6_landing`,
  `house_6_upstairs`.
- **Central plaza** with a **well**, two **benches** and **3 market stalls**.
- **Blacksmith workshop** with an open front, glowing forge, chimney, anvil, workbench and
  quench trough, plus a weapon rack, wall tool board, material shelf with ingots, coal
  heap, crates, barrel and sacks. The player can walk in.
- **Farm field** (fenced, 15 x 10 m, gate on the west side) with six crop rows and a
  scarecrow in the middle of the field, between the two centre crop rows (no collision).
- **Dirt roads and paths** from the plaza to the north, south, east and west, plus a path to
  every door and to the farm gate. Roads are painted into the terrain colours, so no
  extra meshes are drawn.
- **Props**: 5 barrels, 2 carts, 23 fence segments.
- **Woodland** outside the clearing: 120 trees and 55 rocks, placed with the old rules
  (away from water, steep slopes, each other, and the village clearing of 42 m).

## Doors and interaction

- `scenes/village/door.tscn` + `scripts/world/village/door.gd` is the reusable door.
  The node origin is the hinge. `open_door()`, `close_door()`, `toggle()`, `interact(who)`,
  `can_interact(who)`, `is_open`, `center_global()` and the signal `state_changed(is_open)`
  are the public API. A house adds its door in `house.gd` (`house.door`).
- The leaf is an `AnimatableBody3D`. It turns on its hinge over 0.5 s to 100 degrees.
  `closed_angle_deg` (default 0) is the leaf rotation when closed; a door on the -Z wall
  uses 180, and the open target is `closed_angle_deg + open_angle_deg`.
  The collision shape is part of the leaf, so it turns with the leaf: closed blocks the
  doorway, open leaves the doorway clear.
- **Angle tween fix (update 8):** the door now tweens a plain float angle and copies it
  to `rotation.y`. Before, it tweened `rotation:y` directly. A closed door at 180 degrees
  reads back from physics as -180 degrees, so the tween went from -180 to +280: 460
  degrees (a full 360 spin plus the intended 100). The back door of the two-storey house
  showed this; now every door turns the short way to its open angle and back.
- **Player use:** near a door (within 2.2 m of the leaf centre), press **E** or **F** on PC,
  or the on-screen **USE** button on a phone. `Game._update_target()` finds the nearest
  node in the group `interactable` (doors, and later chests, NPCs, signs). The USE button
  is bright when a door is near.
- **NPC use (Village_Life_001):** villagers call `door.open_door()` / `close_door()`
  themselves when they walk into or out of a house. `door.doorway_global()` gives the
  middle of the doorway opening; it does not move when the leaf turns (used to decide
  when a villager is clear of the doorway). `door.interact_hint()` says `open door` or
  `close door` for the hint line.

## Villagers (Village_Life_001)

- `scripts/npc/village_life.gd` adds 8 villagers to the village from one roster:
  Mira (innkeeper, house 4 -> market 2), Toma (baker, house 1 -> market 1), Sena (herb
  seller, house 2 -> market 3), Bran (blacksmith, house 3 -> smithy), Lina (farmer,
  house 5 -> farm), Pell (elder, house 2 -> house 2 door), Nia (water carrier, house 1 ->
  well), Kito (traveler, house 3 -> south road).
- Day loop: stay at the work spot (20-36 s), walk home, open the door, walk in, close the
  door (when 2.0 m clear of the doorway), stay home (12-20 s), open the door from inside,
  walk out, close it, walk back to work. Walk speed 1.55 m/s. Timers are staggered so
  people are not all in the same place at the same time.
- Talk: a villager in reach (2.2 m, same as a door) becomes the USE target. E / F / USE
  makes it stop, face the player and say one of 3 short lines in a bubble above the head
  for 4 s. The hint line shows `talk to <name>`. Villagers are in the groups
  `interactable` and `npcs`.
- Look: `scripts/npc/villager_visual.gd` uses `MazatCharacter` (the same anime character
  as the player), a `Label3D` name tag and a `Label3D` bubble. Only one boy character part
  set exists, so villagers differ by body scale (0.94-1.05), name, role and lines.
- Collision: villagers are on collision layer 0 with mask 1. The player, rays and the
  path graph never hit them (no pushing or blocking), but villagers still hit walls,
  doors, fences and props, and they use the player capsule idea (radius 0.3, height 1.7).
- Paths: `scripts/npc/village_nav.gd` builds a graph of 42 nodes: the 22 named markers
  plus two rings of 8 points around the plaza, `plaza_mid`, `road_north_mid`,
  `road_south_mid` and `road_farm`. Two nodes are linked only when a capsule with the
  villager body size (radius `BODY_RADIUS` 0.36 m, height 1.6 m, mask 1) can sweep
  between them without touching anything (`segment_clear`, `cast_motion`). A gap narrower
  than the body is never a link. Door bodies and the player are left out of the sweep, so
  a link can go through a doorway; the villager opens the door itself before it walks
  through. Routes use AStar3D. `VillageLife.setup()` builds the graph two physics frames
  after the game starts (the physics space must be ready). The same capsule is used for
  `spot_blocked()`.
- Obstacle avoidance (Village_Update_006): each frame a walking villager checks the way
  ahead with its body capsule (`villager.gd`: `_steer`, `_way_clear`, `_spot_free`). If it
  is blocked, it tries the next ways turned 28, 56 and 85 degrees left and right and keeps
  the chosen side for 0.75 s. The player and the other villagers count as circles of
  0.38 m + 0.06 m pad by position, so a villager walks around a player who stands in its
  path. When no direction is free it waits, re-plans (0.7 s) and after 3 failed routes uses
  `_small_step()` as a last resort: at most 0.3 m toward the next path point, never into
  a solid. There is no teleport-to-waypoint anymore.
- Graphics settings (Village_Update_006): `scripts/core/game_settings.gd` + `scripts/ui/
  settings_menu.gd`. SETTINGS button top-left: quality Low/Medium/High (MSAA + sun
  shadows), render scale 50-100 % (`Window.scaling_3d_scale`), render distance 50-220 m
  (camera far plane + depth fog 55 %..98 %, shadow distance capped). Saved in
  `user://settings.cfg`.
- The graph is made at run time from the real village geometry: if a house moves or a new
  path is added, the graph follows without editing any node list by hand.
- Interior lights: each house has one warm `OmniLight3D` next to its wall lantern (two in
  the inn), the blacksmith has one at the forge. No shadows, range 4.2-5.0 m.

## Air movement

`player.gd` has separate ground and air values:

| Value | Ground | Air |
|---|---|---|
| top speed, RUN off | `walk_speed` 2.2 m/s | `air_walk_speed` 1.6 m/s |
| top speed, RUN on | `run_speed` 6.5 m/s | `air_run_speed` 4.0 m/s |
| acceleration toward wish speed | `acceleration` 26 m/s² | `air_acceleration` 6 m/s² |
| slow down with no input | `deceleration` 32 m/s² | `air_deceleration` 7 m/s² |
| body turn (`turn_speed`) | 12 | `air_turn_speed` 4 |

Update 7 (`Village_Update_007`) lowered the air top speed and made loose momentum drop
faster: holding a direction in the air never gives full ground speed (after 0.45 s of a
jump the speed settles at the air run speed 4.0 m/s instead of 6.5 m/s), and releasing the
stick in the air slows the player by 7 m/s² (still softer than the ground 32 m/s²).
Because air acceleration is low, a direction change takes much longer: after 0.2 s of
holding the opposite direction at run speed, the player still moves 1.3 m/s forward on the
ground, but about 5.3 m/s forward in the air. The player can never reverse in midair.
Air control still works (a sideways push steers the fall). Landing switches back to the
ground rates and ground speeds on the next physics step. Ground values are unchanged.

## Ground and terrain

- `VillageLayout.FLAT_RADIUS` = 34 m: the village ground is level inside that circle.
- `VillageLayout.FLAT_BLEND` = 14 m: from 34 m to 48 m the ground blends back into the hills.
  Inside the village the terrain is flat on purpose; outside it is still hills, rocks and sea.
- The terrain mesh has 2 m cells (128 x 128 quads, same as before). Dirt is a colour blend on
  the terrain vertices (`Terrain.dirt_at`, `Terrain.ground_color`).

## How to expand later

- **Change a building** (look, roof, size): edit its one reusable scene or script. All
  instances update.
- **Add a house**: add a line to `Village.PLAN` lists (`HOUSE_PLAN`) with a position and yaw.
  The `_build_houses` function sets size and palette from the entry.
- **Add a new kind of building**: copy `house.gd` or `blacksmith.gd`, expose sizes as
  `@export` values, and make a new small `.tscn` in `scenes/village/`.
- **Add a new road**: add `[ax, az, bx, bz, half_width]` to `VillageLayout.ROADS`. The terrain
  colour follows it automatically. Keep roads inside the flat radius.
- **Move the whole village**: nothing else needs to change. The village is placed on the
  terrain spawn point and all lists are local to it.

## Named markers

`Village.markers` holds named world positions. The villagers look them up by name
(`VillageNav`), and later systems can use the same names:

| Marker | Meaning |
|---|---|
| `spawn`, `plaza` | village center / gathering area |
| `well` | spot in front of the well |
| `house_1_door` ... `house_5_door` | standing spot in front of each house door |
| `house_1_inside` ... `house_5_inside` | inside the house |
| `market_1`, `market_2`, `market_3` | in front of each stall counter |
| `blacksmith_door`, `blacksmith_inside` | blacksmith entrance / inside |
| `farm_gate`, `farm_inside` | farm gate on the west fence / middle of the field |
| `road_north`, `road_south` | points on the main roads |

Other things already friendly to NPCs: wide paths (dirt, no colliders), doors 1.4 m wide and
2.2 m high, open floor inside every house, no colliders on crops (NPCs can cut across
the field), and a clear lane from every door. Furniture is against the walls, so a person
can walk around it; every house also has a `house_N_door_hinge` marker. Doors are in the
groups `interactable` and `doors`.

## Collision

Every solid building part has a collision shape of the same size as its visible mesh:

- walls and wall bases: boxes, with a real gap at the doorway;
- roof slabs, awning, forge, anvil, workbench, cart bed, fence posts and rails, bench parts:
  boxes (roofs and awnings use the same tilt as the mesh);
- well ring, barrels, cart wheels: cylinders;
- trees: trunk cylinder only (leaves are soft); rocks: convex hull from the rock shape;
- terrain: trimesh of the visible ground mesh.

Furniture colliders are attached to the building body (with the furniture rotation folded
in), because a `CollisionShape3D` only works on the physics body itself. Beds, tables,
chairs, cabinets, hearths, stools, crates, sacks, barrels and the blacksmith racks have one
simple box (or cylinder) collider each. Small decorations and wall shelves have none.

Visual-only parts (timber beams, windows, door frames, steps, floors, crops, scarecrow,
rugs, lanterns, wall shelves, rope, gable triangles) have no collision. Inside lights are
emissive lantern / ember meshes only: no extra real lights, to stay cheap on phones.

## Checks run (headless, no phone here)

`tests/test_foundation.gd`: **199 passed, 0 failed**, exit 0 (`--fixed-fps 60`, about 9 s).
Village checks from the first milestone (1–12 above) still pass, with these changes and
new checks (Village_Life_001 adds 23):

- path graph: 42 nodes, 359 edges, 18 marker pairs all reachable (doors, houses, smithy,
  farm, stalls, roads), every straight step of 4 real routes clear of walls and props;
- 8 villagers placed, named, anime look with name tag, on the ground, on their own layer;
- 6 house lantern lights + 1 forge light: no shadows, range <= 5.5 m, energy 0.5-1.5;
- a villager in reach becomes the use target, the hint says `talk to Mira`, E/USE makes
  her talk with a bubble that hides after a few seconds;
- villagers walk by themselves and stay on the ground;
- a villager opens the inn door, walks in, closes it, opens it from inside, walks out and
  closes it. (A separate probe run, deleted, did the same for all 5 houses.)

Village_Life_001 also parks the villagers (and closes all doors) while the static village
checks run, then calls `VillageLife.reset_day()` for its own checks.

- scarecrow is in the middle of the farm, between the crop rows, and has no collision;
- all houses are bigger, each has its own furniture layout, min 132 meshes per house;
- no wall mesh or beam crosses any doorway opening (geometry box check, the old beam bug);
- every house has a door in the `interactable` group; closed door blocks by ray and stops
  the player, E/interact opens it (hinge turns 100 degrees), doorway clear by ray, open
  leaf keeps collision, player walks in and out, interact closes it and it blocks again;
  door API works for any caller; all 5 houses: open door, walk in, walk out;
- blacksmith is detailed (109 meshes, 23 shapes); weapon rack collides at the right side.
- air control: ground reversal leaves 1.30 m/s forward after 0.2 s, air leaves 5.30 m/s;
  player cannot reverse in midair; still steers in the air (5.30 -> 2.10 m/s); landing
  restores run speed; ground and air rates are separate.

Old village checks:

1. village node in the world; all 9 reusable scenes exist; 5 houses, 3 stalls, well,
   blacksmith, farm, 23 fences, 5 barrels, 2 carts, 2 benches;
2. every village object sits on the village ground; village ground is level;
   terrain outside the village still has hills (slope check);
3. dirt roads and grass both exist; no trees or rocks inside the village clearing;
4. all named markers exist;
5. player spawns in the village center, on the ground, without being pushed;
6. player walks into house_1 through the doorway, stands on the floor, and walks out again;
7. a solid wall part of the same house stops the player, no sideways slip;
8. player walks into the open blacksmith workshop;
9. collisions match the visible size: well ring top/side, fence rail top, barrel top/side,
   cart bed top/side, stall awning height and counter side, blacksmith back wall and open front;
10. player walks over uneven ground outside the village; height changes; stays on the ground;
11. camera pulls in near a wall inside a house and does not sit inside the wall;
12. rough mobile budget: 2019 meshes, 510 collision shapes in the whole world after
   update 8 (same count; the staircase moved to its own scene) (budget 2100 / 900; budget was 1700 meshes before the two-storey house was
   added; before the house polish: 1118 / 408).

Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY` printed,
no script errors.

## Not done / known limits

- **Not seen on a screen.** There is no GPU, display or phone in this build environment.
  The look of the houses, roofs, farm and colours has not been viewed in 3D; only the
  top-down CPU map picture was checked. Please look at it on a phone or PC.
- **Not measured on a real phone.** The mesh/shape count is a rough budget proxy only.
  No real FPS, memory or heat measurement yet.
- Doors are used by the player and by villagers (Village_Life_001).
- Interior lights: warm OmniLight3D lights next to lanterns / forge, plus the emissive
  meshes. Windows are still solid.
- Villagers: 8 people with one shared look (size varies), a hand-built path graph (no
  NavMesh), soft steering around obstacles, the player and each other (not hard
  collision: the player still walks through a villager who stands still), short lines only
  (no dialog menu, no quests, no shop). No signs, no crafting at the blacksmith.
- The village ground is flat inside the circle by design. Small terrain relief inside the
  village could be added later with a path/collider-safe design.
- Roads are colour-only (no gravel mesh or footprint decals); at 2 m terrain cells the road
  edges look soft and stepped.
- Player and NPC navigation uses a graph + steering (update 6), not a baked NavMesh.
  The settings menu, render scale and fog have not been seen on a real phone screen yet.
- Two-storey house (update 7): the upper floor and bathroom have not been seen on a
  screen. The path graph routes to the upper floor and the stairs fit the villager body,
  but the villager walker (`villager.gd`) only walks on the ground floor / terrain and
  does not climb stairs yet; no villager roster entry uses the new house.
- The villager path graph has 52 nodes and 298 links since update 7 (two helper points
  on the west side connect the two-storey house door to the plaza).
- Music, sounds and animated props (flapping cloth, smoke) are not included.
- Camera modes (update 8): third person, first person (eye height 1.62 m, avatar hidden)
  and Shift Lock (character faces the camera direction, moves relative to it). Switch
  with V (view) and C (Shift Lock) on PC, or the top-right 3P/1P and LOCK touch buttons.
  The modes have not been seen on a phone; layout numbers were checked at 1280x720,
  720x1280, 800x480 and 2400x1080.
- The APK installs the same base build; the milestones are delivered as in-game patches
  (latest: patch v8, `mmo/updates/v8.pck`) and as source files.
