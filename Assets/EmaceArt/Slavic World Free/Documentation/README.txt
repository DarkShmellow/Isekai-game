Slavic World Free
Maciej EmacEArt
================================================================

HOW TO ADD IT TO YOUR PROJECT
  The zip holds a complete Godot project. You can open the
  "SlavicWorldFree" folder straight in Godot 4.7 and walk through the
  demo scenes before you take anything out of it.

  To put the pack into a project of your own, copy the whole "Assets"
  folder from the zip into the root of your project, so the pack ends
  up at exactly this path:

      res://Assets/EmaceArt/Slavic World Free/

  Your own folders stay untouched -- everything the pack owns lives
  under that one path, next to your own work instead of mixed into it.

  IMPORTANT -- keep that path. Every reference inside the pack
  (prefabs, meshes, materials, shaders) is stored as a path counted
  from the project root, so the pack works at
  res://Assets/EmaceArt/Slavic World Free/ and nowhere else. Moving or
  renaming those folders afterwards cuts every prefab at once, and
  nothing repairs the references for you -- not Windows Explorer, and
  not Godot's FileSystem dock either. Measured on this pack in
  Godot 4.7.1: 243 of 243 scenes load from the path above, 0 of 243
  once the content is moved somewhere else.

  The pack is self-contained: no plugins, no add-ons, nothing to
  install.

WHAT IS WHERE
  Everything below sits inside
  Assets/EmaceArt/Slavic World Free/ :

  Prefabs/        ready-to-use object scenes (.scn) -- these are
                  what you instance in your own scenes
  Objects/        source FBX files and the meshes extracted from
                  them (Objects/extracted)
  Materials/      materials
  Textures/       palette and terrain textures
  Shaders/        grass wind, skybox and water shaders
  Skybox/         skybox material and cubemap textures
  Terrain/        terrain meshes, splatmaps and terrain materials
  SourceFiles/    alternative palette texture and materials
  Demo/           showcase scenes
  Documentation/  this file, license, contents list

HOW TO USE
  Drag a .scn file from Prefabs/ into your scene, or use
  "Instantiate Child Scene". Every object already comes with its
  mesh and material.

COLLISION
  Buildings, props, fences, rocks, roads, trees, stumps and both
  terrain scenes have collision (StaticBody3D with a trimesh
  collision shape), so the player walks on them and bumps into them
  straight away. Counted in this release: 209 of the 238 object
  scenes carry a collision shape.

  The remaining 29 -- grass, bushes, sweet flag, moss and the trunk
  plant -- have NO collision on purpose. They are meant to be walked
  through, and thousands of scattered plants with collision shapes
  would cost performance for nothing.

RECOLOURING THE WHOLE PACK
  The pack uses one shared material with a single palette texture.
  Replace the texture in Textures/ and every object changes at once.

TESTED ON
  Godot 4.7.1

LICENSE
  EmacEArt Asset License - free to use in your own projects, personal and
  commercial alike. No credit is required, though it is always welcome.
  One favour in return: please do not resell the assets or pass them on as
  standalone files or inside another asset pack. This is a one-person studio,
  and that goodwill is what pays for the next pack.
  See LICENSE.txt in this folder.

CONTACT
  Website: emaceart.dev
  Discord: https://discord.com/invite/ctXaf5Ftqw

================================================================
