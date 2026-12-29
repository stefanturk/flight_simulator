# Overnight, 2026-12-28 to 29

Asked for: better graphics and gameplay, and everything seamless. Tick an item only once it is checked and committed.

Baseline (median / slowest 1%, ms): star 0 town with display 28.6/64, star 0 sea 19.1/39.6, star 1 sea 17.3/32.8, star 16 town 16.7/27.4

- [x] 1. Smooth: find what causes the slow frames and the hitches (star 0 town first) and fix them
- [x] 2. Ground: hills look like smooth green plastic from a distance. Meadows, dry patches, gullies, woods on far slopes
- [x] 3. Sea: too blue and streaky. Sky reflection towards the horizon, turquoise shallows, foam at the shore
- [x] 4. Plane: too dark and flat. Sky reflections, bright edge, glowing engines, vapour in hard turns
- [x] 5. Rival ace: one enemy pilot who keeps coming back, remembers you, and gets better each time
- [x] 6. Fights feel better: hits, kills and near misses you can see and hear
- [x] 7. Seamless travel: no freeze or hard cut when jumping between worlds, landing or opening maps
- [x] 8. Volcanoes with lava on a few worlds
- [x] 10. Second round: picture tour of other worlds, fix the weakest looking things
- [x] 11. Second round: old slow spots (star 1 jungle, towns on 13, 12, 8)
- [x] 12. Vapour off the wings in hard turns
- [x] 9. LAST: full tests, build the app, check it, morning report, delete the cron job

## Log
- Chrome was using 60-90% of the graphics chip all night, so plain frame times are inflated. Compare with tools/ab.sh only. Closing it would make the game smoother.
- Slow frames came from making ground tiles all at once: now in strips (slowest 1%: 69 -> 62 ms under the same load).
- All enemy planes now brake into turns and hold their nose on you head-on. Before, they needed 10 s and 2 km to come back.
- Rival: src/world/rival.gd, picture option rival=N.
- Jumps froze 2 s because the ground textures were unpacked again each time: now kept (0.27 s left).
- Volcanoes: src/world/volcano.gd, on Home, ember worlds and every fourth world. Picture options volcano=<metres> erupt=1.
- Ground textures compressed at import (ASTC): jump freeze 2 s -> 0.2 s, inside the tunnel. Maps and pause: no freeze (switch=1 lists every frozen moment).
- The 85 ms freeze near the first town was main.gd _ease resizing the 3D picture on a busy Mac: now at most once.
- 00:11: first round done, every test passes, app built and checked (keys, crash). Second round added.
- Second round: alien plants with gills, dunes, turquoise teal seas, city parks, shaped flying cars, wing vapour and trails that show against the sky. Old slow spots with another app using 70-90% of the graphics chip: star 1 17.7 ms, star 12 19.7, star 13 19.0, star 8 16.0 (median).
- Third tour (worlds 2, 4, 7, 10, 17, 24): deserts lost their glaring snow, snow keeps its shape in the sun, dusk is bright enough to fly in. Then full tests and the final build.
- 00:28: all 33 tests pass, final app built and checked (keys, crash, pause, maps, jumps). Cron job and keep-awake stopped.
