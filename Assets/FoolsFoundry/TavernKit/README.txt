Medieval Tavern Kit 1.0
The Fool's Foundry, 2026-12-01

A whole two-story tavern and everything in it: 118 low-poly pieces on one grid, one texture.
Free, CC0 (see LICENSE.txt).

CONTENTS
  glTF/      118 .gltf files, each with its .bin
  FBX/       118 .fbx files
  OBJ/       118 .obj files, each with its .mtl
  Textures/  ff_tavern_atlas.png, the one 1024 x 1024 texture every piece uses. Every format points to it
             at ../Textures/ and none carries its own copy, so an engine imports it once and the pieces
             share it. Keep the folders as they are, or re-point the material to the atlas.
  Previews/  the models sheet and the built tavern

Each piece is named FF_Tavern_<Thing> in every format.

SCALE, GRID AND ORIGINS
  Units are meters. Every file is written +Y up (glTF's rule, and the FBX and OBJ exporters' default);
  engines and Blender convert on import. Sizes below are in Blender's axes after import (Z up).
  Building pieces snap on one grid: walls are 2 m long on a 2 m module, a story is 2.6 m, an upper floor
  0.28 m (so the next story starts at 2.88 m), and a roof slope rises 1.68 m over its 2 m run (40 degrees).
  Walls, corners, floors, roof pieces and the foundation keep their origin on the grid point, so they snap
  at whole meters. Every other piece has its origin at the center of its base, so it stands on the floor.
  Door hangs in Wall_Door's opening: place it at the wall's origin, 0.06 m up, on the step. It also hangs
  in Wall_Timber_Door, the upper story's door wall (the way out onto Balcony): at the wall's origin, on the
  floor.

THE TEXTURE
  One 1024 px gradient atlas, 32 color swatches; every piece's UVs point into it, so the whole kit can share
  one material.
  One exception: the flames of 9 lit pieces use two more materials, FF_Glow_flame_core (the flame's yellow core)
  and FF_Glow_flame (its orange tip, and the fireplace's embers): plain emissive colors with no texture, so they
  glow. If you merge materials, keep them (or give the flames your own emissive material), or the flames go
  dark. The 9 pieces:
  FF_Tavern_Candle_Dish, FF_Tavern_Candles_Group, FF_Tavern_Candelabra, FF_Tavern_Lantern,
  FF_Tavern_Lantern_Post, FF_Tavern_Torch_Wall, FF_Tavern_Chandelier, FF_Tavern_Fireplace, FF_Tavern_Lamp_Wall.

ENGINES TESTED
  Blender 5.3: every glTF, FBX and OBJ file imports as one mesh, at its size,
  origin where stated, with its texture found.
  Godot 4.5.1: every glTF and FBX file imports headless without errors, as plain 3D nodes
  named as the file; each glTF as one mesh at its size, every piece sharing the one atlas in Textures/.

PIECES (118): name, triangles, outer size in meters (width x depth x height, Blender axes: X, Y, Z up)
  Furniture (19)
    FF_Tavern_Table_Long                  1404 tris   1.90 x 0.90 x 0.80
    FF_Tavern_Table_Round                 1800 tris   1.14 x 1.13 x 0.78
    FF_Tavern_Table_Small                 1992 tris   0.75 x 0.75 x 0.72
    FF_Tavern_Counter                     7420 tris   2.10 x 0.81 x 1.05
    FF_Tavern_Chair_Slat                  1296 tris   0.46 x 0.46 x 1.00
    FF_Tavern_Chair_Spindle                854 tris   0.50 x 0.50 x 0.95
    FF_Tavern_Chair_Broken                1248 tris   1.17 x 1.07 x 0.46
    FF_Tavern_Stool_Three                  312 tris   0.48 x 0.48 x 0.49
    FF_Tavern_Stool_Square                 864 tris   0.36 x 0.36 x 0.45
    FF_Tavern_Stool_Bar                    816 tris   0.40 x 0.40 x 0.78
    FF_Tavern_Bench_Long                   540 tris   1.70 x 0.36 x 0.45
    FF_Tavern_Bench_Back                   972 tris   1.70 x 0.49 x 0.97
    FF_Tavern_Shelf                       9058 tris   1.14 x 0.38 x 1.75
    FF_Tavern_Shelf_Empty                 1836 tris   1.14 x 0.38 x 1.75
    FF_Tavern_Bed                         1476 tris   2.06 x 1.04 x 0.82
    FF_Tavern_Cupboard                    3008 tris   0.96 x 0.52 x 1.71
    FF_Tavern_Wall_Shelf                  3366 tris   1.00 x 0.23 x 0.46
    FF_Tavern_Coat_Rack                   1060 tris   0.61 x 0.68 x 1.88
    FF_Tavern_Rug                          852 tris   1.95 x 1.20 x 0.01
  Containers (16)
    FF_Tavern_Barrel                      1768 tris   0.90 x 0.88 x 1.00
    FF_Tavern_Barrel_Tub                  9102 tris   0.99 x 0.99 x 0.66
    FF_Tavern_Barrel_Open_Water           1744 tris   0.90 x 0.88 x 1.00
    FF_Tavern_Barrel_Broken               1284 tris   2.11 x 1.64 x 1.00
    FF_Tavern_Barrel_Stack                6816 tris   1.62 x 0.80 x 1.49
    FF_Tavern_Keg                         2028 tris   0.67 x 0.60 x 0.66
    FF_Tavern_Crate_Large                 3900 tris   0.80 x 0.80 x 0.82
    FF_Tavern_Crate_Produce               8222 tris   0.71 x 0.45 x 0.30
    FF_Tavern_Crate_Open                  6056 tris   0.88 x 0.70 x 0.73
    FF_Tavern_Crate_Stack                11700 tris   1.47 x 0.76 x 1.18
    FF_Tavern_Chest                       4388 tris   0.91 x 0.59 x 0.68
    FF_Tavern_Strongbox                   5392 tris   0.51 x 0.38 x 0.32
    FF_Tavern_Bucket                       744 tris   0.44 x 0.37 x 0.56
    FF_Tavern_Sack                         578 tris   0.43 x 0.40 x 0.67
    FF_Tavern_Sack_Open                   1324 tris   0.53 x 0.45 x 0.45
    FF_Tavern_Sack_Pile                   1156 tris   0.89 x 0.43 x 0.67
  Tableware (17)
    FF_Tavern_Tankard                      650 tris   0.19 x 0.14 x 0.19
    FF_Tavern_Mug_Clay                     300 tris   0.17 x 0.12 x 0.12
    FF_Tavern_Goblet                       560 tris   0.11 x 0.11 x 0.19
    FF_Tavern_Pitcher                      488 tris   0.30 x 0.20 x 0.29
    FF_Tavern_Bottle_Wine                  374 tris   0.11 x 0.11 x 0.33
    FF_Tavern_Bottle_Flask                 984 tris   0.19 x 0.07 x 0.24
    FF_Tavern_Bottle_Square                288 tris   0.11 x 0.11 x 0.29
    FF_Tavern_Bottle_Potion                356 tris   0.12 x 0.12 x 0.17
    FF_Tavern_Bottle_Jug                   320 tris   0.22 x 0.20 x 0.29
    FF_Tavern_Jar                          544 tris   0.18 x 0.17 x 0.20
    FF_Tavern_Plate_Empty                  252 tris   0.34 x 0.34 x 0.03
    FF_Tavern_Plate_Meal                  1568 tris   0.34 x 0.34 x 0.07
    FF_Tavern_Bowl_Stew                   1432 tris   0.22 x 0.22 x 0.09
    FF_Tavern_Cutlery                     1008 tris   0.25 x 0.13 x 0.02
    FF_Tavern_Tray_Drinks                 2490 tris   0.51 x 0.33 x 0.21
    FF_Tavern_Cauldron                    2392 tris   0.60 x 0.59 x 0.81
    FF_Tavern_Cutting_Board                844 tris   0.53 x 0.26 x 0.12
  Food (10)
    FF_Tavern_Food_Bread                  2088 tris   0.27 x 0.18 x 0.10
    FF_Tavern_Food_Rolls                   504 tris   0.20 x 0.19 x 0.06
    FF_Tavern_Food_Cheese_Whole            188 tris   0.33 x 0.34 x 0.10
    FF_Tavern_Food_Cheese_Wedge            120 tris   0.16 x 0.12 x 0.09
    FF_Tavern_Food_Apples                  432 tris   0.17 x 0.16 x 0.13
    FF_Tavern_Food_Ham                     388 tris   0.36 x 0.22 x 0.22
    FF_Tavern_Food_Fish                    364 tris   0.27 x 0.11 x 0.04
    FF_Tavern_Food_Carrots                4744 tris   0.29 x 0.17 x 0.12
    FF_Tavern_Food_Pie                    1944 tris   0.30 x 0.30 x 0.08
    FF_Tavern_Food_Sausages                524 tris   0.50 x 0.05 x 0.04
  Light (7)
    FF_Tavern_Candle_Dish                  689 tris   0.27 x 0.22 x 0.23
    FF_Tavern_Candles_Group               1288 tris   0.27 x 0.27 x 0.29
    FF_Tavern_Candelabra                  1911 tris   0.48 x 0.20 x 0.54
    FF_Tavern_Lantern                     1827 tris   0.20 x 0.20 x 0.43
    FF_Tavern_Lantern_Post                2335 tris   0.70 x 0.36 x 2.19
    FF_Tavern_Torch_Wall                   562 tris   0.10 x 0.24 x 0.50
    FF_Tavern_Chandelier                  5070 tris   0.98 x 0.99 x 1.08
  Clutter (17)
    FF_Tavern_Coin                         116 tris   0.06 x 0.06 x 0.01
    FF_Tavern_Coin_Stack                  1740 tris   0.16 x 0.07 x 0.05
    FF_Tavern_Key                          408 tris   0.19 x 0.07 x 0.02
    FF_Tavern_Book                         348 tris   0.18 x 0.24 x 0.05
    FF_Tavern_Book_Open                    528 tris   0.34 x 0.24 x 0.04
    FF_Tavern_Book_Stack                  1392 tris   0.22 x 0.24 x 0.16
    FF_Tavern_Scroll                       748 tris   0.26 x 0.09 x 0.08
    FF_Tavern_Rope_Coil                    856 tris   0.34 x 0.64 x 0.20
    FF_Tavern_Pouch                        560 tris   0.24 x 0.19 x 0.17
    FF_Tavern_Broom                        582 tris   0.26 x 0.18 x 1.40
    FF_Tavern_Dice                        2232 tris   0.09 x 0.06 x 0.03
    FF_Tavern_Cards                        900 tris   0.19 x 0.11 x 0.01
    FF_Tavern_Woodpile                    1320 tris   0.81 x 0.71 x 0.30
    FF_Tavern_Hay_Bale                   18540 tris   0.97 x 0.52 x 0.46
    FF_Tavern_Stump_Axe                    511 tris   0.55 x 0.49 x 1.08
    FF_Tavern_Sign_Hanging                1708 tris   1.00 x 0.09 x 0.95
    FF_Tavern_Notice_Board                1524 tris   1.16 x 0.32 x 1.91
  Building (32)
    FF_Tavern_Wall_Plank                  1620 tris   2.00 x 0.20 x 2.60
    FF_Tavern_Wall_Stone                  5508 tris   1.99 x 0.26 x 2.59
    FF_Tavern_Wall_Window                 5040 tris   1.99 x 0.37 x 2.59
    FF_Tavern_Wall_Door                   3660 tris   1.99 x 0.40 x 2.60
    FF_Tavern_Door                        1668 tris   0.98 x 0.12 x 1.82
    FF_Tavern_Floor_Plank                  864 tris   2.00 x 2.00 x 0.06
    FF_Tavern_Floor_Stone                 2388 tris   1.99 x 1.99 x 0.08
    FF_Tavern_Stairs                      2160 tris   1.10 x 1.86 x 1.37
    FF_Tavern_Pillar                       540 tris   0.80 x 0.34 x 2.60
    FF_Tavern_Fireplace                   7576 tris   1.96 x 0.96 x 2.50
    FF_Tavern_Wall_Timber                  972 tris   2.00 x 0.24 x 2.60
    FF_Tavern_Railing                     1242 tris   2.09 x 0.15 x 1.08
    FF_Tavern_Beam                         520 tris   2.00 x 0.21 x 0.26
    FF_Tavern_Corner_Stone                 984 tris   0.52 x 0.52 x 2.59
    FF_Tavern_Corner_Timber                324 tris   0.30 x 0.30 x 2.60
    FF_Tavern_Wall_Half                   2532 tris   2.04 x 0.34 x 1.23
    FF_Tavern_Wall_Timber_Stone           2628 tris   2.00 x 0.28 x 2.60
    FF_Tavern_Wall_Timber_Window          1524 tris   2.00 x 0.27 x 2.60
    FF_Tavern_Wall_Timber_Door            1620 tris   2.00 x 0.24 x 2.60
    FF_Tavern_Wall_Round_Window           6872 tris   1.99 x 0.27 x 2.59
    FF_Tavern_Shutters                    1924 tris   1.90 x 0.09 x 1.04
    FF_Tavern_Roof_Slope                  2448 tris   2.04 x 2.44 x 2.07
    FF_Tavern_Roof_Ridge                   324 tris   2.04 x 0.40 x 0.30
    FF_Tavern_Roof_Gable                  1000 tris   4.54 x 0.24 x 2.24
    FF_Tavern_Chimney                     4536 tris   0.96 x 0.96 x 2.90
    FF_Tavern_Floor_Upper                 1512 tris   2.02 x 2.00 x 0.28
    FF_Tavern_Floor_Stair_Hole            2910 tris   2.08 x 2.09 x 1.30
    FF_Tavern_Balcony                     4254 tris   2.09 x 1.12 x 2.04
    FF_Tavern_Steps_Outside                216 tris   1.50 x 0.76 x 0.24
    FF_Tavern_Stairs_Long                 4104 tris   1.12 x 3.78 x 3.10
    FF_Tavern_Lamp_Wall                   2055 tris   0.20 x 0.52 x 0.63
    FF_Tavern_Foundation                  1428 tris   2.35 x 0.37 x 0.23

HOW IT WAS MADE
  Every piece is built by code we wrote with an AI coding assistant, run in Blender. No image generator or
  3D model generator was used, and no outside model or texture.

LICENSE
  CC0 1.0 Universal: public domain dedication. Use the pieces in anything, commercial or not, with or
  without credit. Credit to The Fool's Foundry is welcome but not required. Full text: LICENSE.txt.

QUESTIONS
  Ask in the comments on the pack's itch.io page.
