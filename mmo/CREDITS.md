# Credits — third-party free assets and shaders

World Visual Overhaul 001 (update 11) uses only free assets. No paid pack, no paid dependency.

## Quaternius — Stylized Nature MegaKit (Standard, free download) — CC0 1.0

- Author: Quaternius (https://quaternius.itch.io/stylized-nature-megakit)
- License: CC0 1.0 Universal (public domain). Credit is not required; given here with thanks.
- License file: `Assets/nature_pack/License_Standard.txt`
- Used in `Assets/nature_pack/` (40 glTF models + textures): bushes (`Bush_Common`, `Bush_Common_Flowers`),
  flowers (`Flower_3_*`, `Flower_4_*`), ferns and plants (`Fern_1`, `Plant_1*`, `Plant_7*`), clovers
  (`Clover_1`, `Clover_2`), mushrooms (`Mushroom_Common`, `Mushroom_Laetiporus`), tall grass
  (`Grass_*`), rounded rocks and slabs (`Rock_Medium_1..3`, `RockPath_*`, `Pebble_*`) and trees
  (`TwistedTree_3`, `TwistedTree_4`, `TwistedTree_5`, `DeadTree_1`).
- `Assets/nature_trees/` (trees already in the project from World Prototype 002) is also from the
  Quaternius Stylized Nature MegaKit (CC0).

## Francisco Cidade — Anime Toon Shader (Free) — CC0 1.0

- Author: Francisco Cidade (https://fcidade.itch.io/anime-godot-shader-free)
- License: CC0 1.0 Universal. License text: `shaders/anime/LICENSE.txt` (from the author's pack).
- Copied unchanged into `shaders/anime/`: `anime.gdshader` (cel bands, rim, highlights) and
  `anime_outline.gdshader` (ink outline by inverted hull). See `shaders/anime/CREDIT.txt`.

## heyheythere — Toon Look Free — CC BY 4.0 (credit only, pack not included)

- Author: heyheythere (https://heyheythere.itch.io/toon-look-free)
- License: Creative Commons Attribution 4.0 International (CC BY 4.0).
- Status: the author has restricted this free pack; its itch.io page now says the asset pack was
  folded into the paid "Toon Shader Suite" and there is no download link any more. It is therefore
  NOT included in this project. Credit to heyheythere for the toon look direction (cel shading,
  rim light, outlines, stylized water and wind) that inspired parts of this overhaul.
- The water colour bands/foam, wind sway, cel bands and outline fade in our shaders were written
  for this project (see `shaders/world/` and `scripts/visual/anime_style.gd`), not copied from it.

## Project-made for this update

- `shaders/world/*.gdshader` (terrain, foliage wind, grass, water, sky, outline alpha):
  made for Isekai MMO, no third-party code.
- `Assets/terrain/ground_detail.png`: made with `tools/make_ground_detail.py`.
