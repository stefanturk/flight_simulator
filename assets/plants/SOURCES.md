# Scanned plants and stones
All from Poly Haven (polyhaven.com), license CC0 (public domain).
- Firs: fir_tree_01 (a, b, c), fir_sapling_medium (a, b)
- Leafy trees: island_tree_01, island_tree_02, tree_small_02, jacaranda_tree
- Desert tree: quiver_tree_01
- Undergrowth: searsia_burchellii, searsia_lucida, shrub_02, wild_rooibos_bush, fern_02, grass_medium_02
- Boulders: rock_moss_set_01

How they were made: `tools/photograph_plant.py` (Blender, processor only, about 10 s a plant) takes 48 pictures of each,
`tools/pack_plants.py` packs them into NN_color.png (colour, coverage) and NN_shape.png (direction, depth, shading),
and `tools/make_boulders.py` makes boulders.glb.
