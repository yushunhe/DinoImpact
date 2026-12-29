DINO IMPACT - replacement art folder

Put your own PNG sprites here using these exact names. Any file that exists
replaces the generated placeholder at runtime; missing files keep the
placeholder.

  dino_idle.png      player idle frame A, facing up / away from the camera
  dino_idle2.png     player idle frame B (breathing bob)
  dino_run0.png      run frame 0 (left foot forward)
  dino_run1.png      run frame 1 (pass)
  dino_run2.png      run frame 2 (right foot forward)
  dino_run3.png      run frame 3 (pass)
  rider.png         rider at rest with a full quiver
  rider_idle_*.png  rider at rest with 0–2 arrows
  rider_shoot_*.png rider releasing the bow with 0–3 arrows in the quiver
  shadow.png         soft ground shadow under the player
  egg.png            collectible egg
  rock.png           large obstacle
  rock_small.png     small obstacle
  log.png            fallen log obstacle
  bush.png           bush obstacle
  tree.png           large tree decoration
  grove.png          小树林: a dense grove composed from the plant sprites
                     (grove_2.png ~ grove_4.png are further variants)
  fern.png           fern decoration
  flower.png         small flower decoration
  pebble.png         small ground detail
  ground_grass.png   seamless moss, short meadow grass, windswept grass and dry grass
  terrain_fern_0.png ... terrain_fern_3.png    four fern beds on transparent ground
  terrain_swamp_0.png ... terrain_swamp_3.png  four marsh pools with painted shorelines
  terrain_floodplain_0.png ... terrain_floodplain_3.png  sandy shallows with reeds and driftwood
  marsh_tree_fern.png, marsh_cycad_bed.png       tree ferns and paired cycads
  marsh_giant_horsetail.png, marsh_sword_palm.png   jointed stems and sword-shaped leaves
  ground_fern.png    fallback tile for missing fern bed variants
  ground_swamp.png   fallback tile for missing marsh pool variants
  ground_path.png    tiling dirt-path texture

The in-run HUD uses transparent sprites from Hud/ with Point filtering,
no mipmaps and no compression. Each 88×88 mount portrait is named after
its key in dino_data.lua. Keep the lower right clear for the separate
counter badge. The quiver uses arrows_0 through arrows_3. The 60×20 stat
plates include the icon on the left, with room for live numbers on the
right. Layout and state changes live in dino_ui.lua.

Regenerate the grassland with `python3 tools/art/make_grassland.py` (NumPy and
Pillow). The 1024 px texture repeats every 64 world units. Import it with
16 pixels per unit, Point filtering and Repeat wrapping on both axes.

Regenerate the four 768 px floodplain patches and four marsh sprites with
`python3 tools/art/make_floodplain.py` (NumPy and Pillow). Run this again
after rebuilding the grove plants, since the banks use the same sprites.
The soil is drawn at 16 pixels per unit and the foliage at 32. The separate
stands vary in scale and position between pools. Use Point filtering and
Clamp wrapping. Adjust the entrance, length and bank plants in
`C.terrain.floodplain` in dino_config.lua.

Regenerate the aligned 40×48 px rider sprites with `python3 tools/art/make_rider.py`
(Pillow). It cuts both poses from `tools/art/rider-poses.png`, the pixel-art
adaptation of the artist's rider, and adds the visible arrows for each count.
Import at 32 pixels per unit with Point filtering and a saddle pivot at (0.5, 0.34).

Rebuild the artist's Ornithomimus (mount_comps_*), Triceratops (mount_trike_*)
and Ankylosaurus (mount_ankylo_*) with `python tools/art/make_mount_poses.py`
(Pillow). The transparent originals live in tools/art/dinosaur-poses/.
Wild and ridden dinosaurs share the same fixed-crop running poses.
ornithomimus-plumage.png supplies the Ornithomimus body and tail. The
exporter layers the overhead head in comps-head.txt and the claw poses
in comps-feet.txt over an eight-frame stride. The legs run four frames
apart. The same head uses a closed-eye palette for sleep.
The two sanjiaolong drawings supply the Triceratops body poses. Each block
in trike-front-feet.txt and trike-hind-feet.txt draws one left foot in the
eight-frame cycle (0, 0a, 0b, 0c, 1, 1a, 1b, 1c). The exporter mirrors the
feet for the right side and offsets diagonal pairs by half a cycle.
The shaded adaptation supplies skin colors. Resting poses close
the eyes on the same registered body. Import at 64 pixels per unit, Point,
uncompressed, pivot (0.5, 0.40). Each swap point measures the scaled sprite
in Unity to set its ring diameter, interaction radius and marker height.

The same exporter registers the Deinonychus (mount_dein_*) frames from the
original chilong poses and applies the blue palette from dein-blue-palette.png.
The two sets of eight poses share the claws in dein-talons.txt. The running
cycle alternates the legs and trails the tail fan behind the hips. The jump
tracks time in the air, spreading the wings and drawing up both feet.
dein-tail-whip.png supplies the coil and release.
Feathers leave the extended tail along local +X.

The same command calls ground_strides.py for the T-Rex chase, hatchling
run and jump, Parasaurolophus family and Ankylosaurus. The trex-* and
para-* key drawings in tools/art/dinosaur-poses/ preserve the painted
adaptations of Assets/Art/yazuilong+baolong.zip. The first frames of
the adult chase and wild chicks use enemy_trex and enemy_para_baby.
The exporter also calls pterosaur.py. Keep the five painted keys in
tools/art/dinosaur-poses/ (pter-down, pter-flight, pter-folded, pter-step,
pter-rest). The flight cycle keeps both original extremes and adds six
inbetweens. On the ground, the folded wing finger pivots around the wrist
in all eight poses. The forearm and web follow the wrist while the shoulder
stays aligned with the chest.
The mount uses fly_open0 and fly_open1 in reverse on landing. Wild flocks
share the flight loop with staggered wingbeats. Import mount_pter_* and
mount_trex_* at 64 pixels per unit, mount_para_* and enemy_trex* at 96,
and enemy_para_baby* at 192. These ratios preserve world size across
poses. Use Point filtering, no compression and a (0.5, 0.40) pivot.

Rebuild the 16 enemy_sauropod_walk*.png frames with
node tools/art/make_sauropod.mjs (Node and ImageMagick 7). The source in
tools/art/dinosaur-poses/sauropod.png is a repaint of xijiao1.png from
xijiaolong.zip. The exporter moves one pair of feet at a time and lets the
tail follow the hips. The four keys play in order 1, 2, 4, 3. Each key is
followed by its a, b and c inbetweens, including the return from 3 to 1.
Keep the trimmed 2560x480 canvas, Point
filtering, 4096 max size, no compression, 48 pixels per unit and the torso
pivot (0.4375, 0.5). dino_data.lua pairs each pose with four foot ellipses in
source pixels. dino_dinos.lua mirrors both the art and contacts for travel
to the right. Tune speed, cadence, herd size and fading in C.sauropod.

Current vegetation set
----------------------
Rebuild the current plant sprites, fern beds, and grove compositions with
`python3 tools/art/make_vegetation.py` (Pillow). The transparent source atlases
are under `tools/art/`, named canopy-atlas.png, understory-atlas.png, and
fern-atlas.png. The tree fern uses its own tree-fern.png in the same folder.
The export uses one foliage palette, with separate accent
colors for bark, cones and clubmoss. Upright sprites retain their existing
world heights and bottom-center pivots.

Preview: tools/art/preview/gemini_plants_sheet.png

Check for white speckles with `python3 tools/art/pixelate_gemini_plants.py --check`.

The 小树林 grove sprites (grove.png plus grove_2.png ~ grove_4.png) are
composed from the same plants. The four silhouettes are a tall canopy with
an understory, a pair of overlapping trees, a low fan-palm edge and a
fern-covered young stand. Rebuild the sprites and their contact sheet with:

  python tools/art/make_grove.py

Sprite sheet: tools/art/preview/grove_preview.png
In-game landmark: tools/art/preview/grove_field_preview.png

C.groveField.layouts arranges the crowns into connected, asymmetric woods.
On the surrounding plain, dino_world.lua groups plants by habitat along the
edges of fern beds and swamp patches and leaves gaps between meadow clusters.

The dino_* files in this folder are generated white-feathered Ornithomimus
frames with a hide-clad rider and quiver (46x56, Pixels Per Unit 22, pivot at
the feet). Regenerate them with:

  python3 tools/art/make_ornithomimus.py

Import settings: Texture Type = Sprite (2D and UI), Filter Mode = Point (no
filter), Compression = None, Pixels Per Unit around 16-24. The player faces up
and the game re-pivots the player sprite to its feet, so a centered sprite is
fine.

After adding art, open Assets/StreamingAssets/Lua/dino_config.lua if you want
to use different sprite names or sizes.
