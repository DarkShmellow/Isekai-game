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
  scripts/world/village/house.gd      reusable house (walls, gable roof, chimney, door opening, table)
  scripts/world/village/well.gd       reuseable well (stone ring, posts, roof, rope)
  scripts/world/village/blacksmith.gd open-front workshop (forge, chimney, anvil, workbench, trough)
  scripts/world/village/market_stall.gd stall with counter, awning and goods
  scripts/world/village/farm_plot.gd  crop rows and scarecrow (visual, walk over it)
  scripts/world/village/fence.gd      one 2 m fence segment
  scripts/world/village/barrel.gd     barrel
  scripts/world/village/cart.gd       cart with wheels and handles
  scripts/world/village/bench.gd      plaza bench
  scenes/village/*.tscn               small reusable scenes (one per script above)
```

## What is in the village

- **5 houses** (one is a bigger inn) with timber-frame fronts, stone bases, gable roofs,
  chimneys, windows and an open doorway. The player can walk in and out of each house.
- **Central plaza** with a **well**, two **benches** and **3 market stalls**.
- **Blacksmith workshop** with an open front, glowing forge, chimney, anvil, workbench and
  quench trough. The player can walk in.
- **Farm field** (fenced, 15 x 10 m, gate on the west side) with six crop rows and a scarecrow.
- **Dirt roads and paths** from the plaza to the north, south, east and west, plus a path to
  every door and to the farm gate. Roads are painted into the terrain colours, so no
  extra meshes are drawn.
- **Props**: 5 barrels, 2 carts, 23 fence segments.
- **Woodland** outside the clearing: 120 trees and 55 rocks, placed with the old rules
  (away from water, steep slopes, each other, and the village clearing of 42 m).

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

## Places for future NPCs

`Village.markers` holds named world positions. Nothing uses them yet (no NPC code in this
milestone), but the next milestone can look them up by name:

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
2.2 m high, open floor inside every house, and no colliders on crops (NPCs can cut across
the field). Furniture is small and pushed to the corners, so a person can walk around it.

## Collision

Every solid building part has a collision shape of the same size as its visible mesh:

- walls and wall bases: boxes, with a real gap at the doorway;
- roof slabs, awning, forge, anvil, workbench, cart bed, fence posts and rails, bench parts:
  boxes (roofs and awnings use the same tilt as the mesh);
- well ring, barrels, cart wheels: cylinders;
- trees: trunk cylinder only (leaves are soft); rocks: convex hull from the rock shape;
- terrain: trimesh of the visible ground mesh.

Visual-only parts (timber beams, windows, door frames, steps, floors, crops, scarecrow,
goods, sacks, rope, river of water discs, gable triangles) have no collision.

## Checks run (headless, no phone here)

`tests/test_foundation.gd`: **139 passed, 0 failed**, exit 0. New village checks:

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
12. rough mobile budget: 1118 meshes, 408 collision shapes in the whole world.

Smoke run `--headless --fixed-fps 60 --quit-after 240`: exit 0, `ISEKAI_READY` printed,
no script errors.

## Not done / known limits

- **Not seen on a screen.** There is no GPU, display or phone in this build environment.
  The look of the houses, roofs, farm and colours has not been viewed in 3D; only the
  top-down CPU map picture was checked. Please look at it on a phone or PC.
- **Not measured on a real phone.** The mesh/shape count is a rough budget proxy only.
  No real FPS, memory or heat measurement yet.
- Doors have no door leaves (open doorways only); windows are solid.
- No furniture besides a table, no interior lights, no NPCs, no signs, no names.
- The village ground is flat inside the circle by design. Small terrain relief inside the
  village could be added later with a path/collider-safe design.
- Roads are colour-only (no gravel mesh or footprint decals); at 2 m terrain cells the road
  edges look soft and stepped.
- Player and NPC navigation (Yuka-style avoidance, NavMesh) is not set up yet. The layout
  leaves wide paths and open doors for it, but no navigation mesh is baked.
- Music, sounds and animated props (flapping cloth, smoke) are not included.
- The APK installs the same base build; this milestone is delivered as an in-game patch
  (patch v3) and as source files.
