# Stage 1: flight and looks test
Plan: ~/.claude/plans/acca6841-4394-4cfb-bfd2-907c9d0fcee2-drafts/plan-for-review.md
Rules: work on main, commit each working step, no push, stop after stage 1.

- [x] Godot and Blender installed; add-ons read, license-checked, and run on this Mac
- [x] Round ocean test (riskiest): works at 10 and 100 km, 7-11 ms at 1080p. Fallbacks: near-only waves, then flat repeating maps
- [ ] Round terrain at 10, 40, 100 km with origin shifting and realistic materials
- [ ] Atmosphere and clouds, ground to space
- [ ] Ship built in Blender
- [ ] Flight: glide/boost, rolls, landing, diving, cruise, chase camera, keyboard
- [ ] Full lap completed by an automated test pilot
- [ ] Fixed test shots reviewed; frame time per effect measured; 60 fps
- [ ] Mac app exported, launched, and checked; how-to-play written

## Notes
- Add-on source clones for review: session scratchpad `repos/` (re-clone if gone). All four MIT, no native binaries, no network or shell calls.
- **Core design: moving tangent frame.** The ship stays near the world origin, world +Y is always local up, and the planet node is moved and ROTATED underneath. Ship position is kept in planet space as 64-bit floats.
  - Tidewater ocean and sky assume flat, Y-up water, so they work locally. Add curvature in the water vertex shader: y -= dist^2 / (2R). Wave coordinates follow accumulated travel so waves stay continuous.
  - Terrain: cube-sphere quadtree (ideas from cuberact), heights in metres, own PBR shader. cuberact's own shader is unshaded with height-band colours, so it is not realistic enough to reuse.
  - Collision and landing need the same height function on the CPU as on the GPU.
- Frame limit: 16.7 ms on this M3 (aim for a 15 ms median). Use fixed_shots.gd from the gamedev skill.
- Ocean: patched copy in addons/tidewater (search "round planet"). LOD runs in wave coordinates so the mesh does not swim. Known: detail noise pops once per 16 km travelled; no wave damping near shores yet.
- Sky: Tidewater's sky assumes an Earth-size planet (grey band under the horizon) and paints clouds on a dome. Replace with own full-screen pass: Rayleigh + Mie on the real radius, plus ray-marched fly-through clouds. Keep Tidewater's sky only for water reflections and light colour.
- Terrain plan: GPU compute per tile into texture arrays, quadtree on 6 cube faces, geomorph, probes read back for collision (one height function only).
- Shots: godot --path . --resolution 1920x1080 -- shot=name r=100000 alt=30 pitch=-5 yaw=0 time=16.8 speed=0
- Terrain works (src/terrain): 200 tiles at low altitude, 13 ms at 1080p. TO FIX: visible texture tiling from mid altitude, flat one-colour lowlands, crater-like ranges, black shadows, no plants.
- Sky plan: own CompositorEffect (half resolution, depth-aware upsample) = atmosphere march + fly-through clouds + cloud shadows on ground and in air. Custom sky shader: Tidewater radiance in the cubemap pass (reflections, ambient), only stars and sun disk in the camera pass. Sun direction fixed in planet space so flying around the planet changes the time of day.
- Sky works (src/sky): atmosphere from ground to space, fly-through clouds, cloud shadows, stars. MetalFX temporal at 0.6 scale (option scale=) took the low view from 28 to 18 ms. TO FIX: 18 -> 15 ms, land overbright yellow at 90 km altitude (fine at 40 km, also without clouds).
- Test shots: use frames=150 to keep runs short. Run GPU timings one at a time.
