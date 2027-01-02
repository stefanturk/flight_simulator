# Stage 1: flight and looks test
Plan: ~/.claude/plans/acca6841-4394-4cfb-bfd2-907c9d0fcee2-drafts/plan-for-review.md
Rules: work on main, commit each working step, no push. Since 2026-12-28: keep building without stopping for feedback.

- [x] Godot and Blender installed; add-ons read, license-checked, and run on this Mac
- [x] Round ocean test (riskiest): works at 10 and 100 km, 7-11 ms at 1080p. Fallbacks: near-only waves, then flat repeating maps
- [x] Round terrain at 10, 40, 100 km with origin shifting and realistic materials
- [x] Atmosphere and clouds, ground to space
- [x] Ship built in Blender
- [x] Flight: glide/boost, rolls, landing, diving, cruise, chase camera, keyboard
- [x] Full lap completed by an automated test pilot
- [x] Fixed test shots reviewed; frame time per effect measured; 60 fps
- [x] Mac app exported, launched, and checked; how-to-play written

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

## State at the end of stage 1 (2026-12-27)
- Frame times at 1080p output, scale 0.57: coast 14, sea 13-16, forest 17 (slowest), mountains with cloud 15, orbit 8 ms. Exported app full screen on the Retina display: steady 60 fps.
- Known: forest views sit at the limit; ship does not hit trees; the sun disk is small and plain; faint dot pattern in blue sky; clouds soft at a third of the resolution; no wake on the water surface; sound levels never judged by a person; no night check.
- Checks: main.gd options keys=1, lap=N, switch=1, trial=SECONDS, profile=1, log=1.
- STOP here: Stefan plays and picks a planet size before stage 2.

## Second night (2026-12-27): Stefan's first play notes, all built
- WASD flies, arrows look and aim, Shift/Control speed, Space fires, R rewinds, Enter restarts. W is nose down.
- flight.gd is a real force model (lift curve, stall, spin, momentum). Water keeps simple handling on purpose.
- Crash: Wreck.from_ship breaks the real meshes. History of 60 s in player.gd drives the rewind. Trees are solid (PlanetTerrain.hit_tree).
- Sea: src/sea. Reefs are placed by the tree pass (negative size = sea growth); swimmers wrap around the camera in the shader.
- Frame times at 1080p: reef 13, sea 15, forest 12, landing 13-16, crash 13-18 ms (short spikes near 36 while the sea explosion starts).
- Known: rounds only hit ground and sea, nothing to shoot yet; reefs and sea animals are not solid; ship is black at dusk; faint dot pattern in blue sky; feel and sounds not judged by a person.
- NEXT (plan, "A busy world"): enemies in sea, land, and air with lock-on; buildings and huge organic shapes. Wait for Stefan to play first.

## Combat (2026-12-28), in progress
- src/war: Unit, War, Fx. One 60 s air fight gave: 1 fighter downed, hull 44, 0.24 ms per step. Later AI changes, land, and sea fights are UNTESTED.
- THE MAC PANICKED TWICE (7:43 and 8:25) in the GPU driver ("No free block found for SKU stream") while tools/try.sh ran three copies at once. Likely cause, not proven; the new effects could be part of it.
- Rules since then: one copy at a time, 60 fps cap, 60 s limit, battles in tests/test_war.gd without graphics. Commit before every launch with graphics.

## Conquest and galaxy (2026-12-28)
- src/world: Campaign (strongholds, raids), Builder (makes the buildings), Town (streets and layout), City (downtowns), Shop (offers when you land), Galaxy (28 worlds, save in user://galaxy.json), Gear (weapons, abilities), Jump (tunnel), Landmarks (giant shapes, per-cell from the seed).
- Test runs never read or write the save: Galaxy.keep is only true with no command line options.
- Pictures: star=N picks a world, site=N or mark=arch|canopy|spire|ribs|crystal starts beside something, back= and over= move the start.
- Uncapped at 1080p beside the first town: 15.8 ms, so little room for more graphics. Trees 2.5, sun shadows 1.9, clouds 1.5 ms.
- The crash check needs land below: crash=1 at=coast site=0 back=2500 alt=600.

## Great ship, wingmen, halos, two players (2026-12-28)
- src/war/capital.gd (world 13), wingmen in war.gd (`_think_wing`), src/world/sky_life.gd, src/world/halo.gd, src/net.gd.
- Trees draw nearer or farther by themselves to hold 60 fps (PlanetTerrain.tune_trees). The raid with forest and three wingmen is the heaviest scene: 16.5 ms uncapped, so no room there.
- Two players: the host runs all enemies, the guest copies them, each game decides its own player's hits. Lower random number hosts.
- Checked only inside one process (tests/test_net.gd, friend=1). NOT tried between two real Macs: finding each other by broadcast, the macOS permission, and wifi delay are open.
- Hollow moons with rocks: src/world/hollow.gd (pictures: star=8 fly=moon_far|moon_mouth|moon_in). Skim and Sling are in flight.gd.
- Leviathan: src/war/leviathan.gd, worlds 4, 9, 21 (pictures: star=4 at=sea site=-1 back=3000 fly=beast|beast_near). Its path is worked out from war.clock and must match leviathan.gdshader.

## Gates, the Warden, storms, asteroids (2026-12-28)
- SPOILERS. Old gates (src/world/gates.gd): worlds 0, 3, 6, 10, 15, 19, 24. Five keys link star 28, The Quiet, to Home (Galaxy.unveil). Its boss is src/war/warden.gd: six seals, then the eye. Winning gives Bend.
- Oddities (src/world/oddity.gd): golden banana on 11, mirror ball on 17. Each gives a weapon from Gear.FOUND.
- Storms (src/world/storm.gd): worlds 4, 12, 22. Asteroids, radius 3 km: worlds 7 and 25; the camera tips down there (Player._move_camera).
- See-through things vanish in front of the sky, because the air effect is painted after them. Beams and rain are therefore solid.
- Pictures need at=coast, or the world stays empty: fly=gates_far|gates_in|warden_far|warden_near|warden_eye|warden_end|odd_far|odd_near|storm.
- Wingmen used to circle for ever with an equal enemy; now they pull harder until they get a shot (tests/diag_wing.gd shows nine fights).
- NEXT: solid reefs, more bosses or ruins on the ground, a try between two real Macs.

## Damage, effects, cities, trees and rocks (2026-12-28)
- Damage stays and changes the flying; repairs by landing. Fireballs, burning wrecks, falling buildings (Campaign.struck/fell), a look and sound per gun (Gear.look, tracer.gdshader), film finish (src/film.gdshader).
- Cities: src/world/city.gd. Worlds 18 and 27 have three; 3, 9, 14 and 23 have one.
- Trees: pines and leafy trees are separate lists per tile (PlanetTerrain.Grove). Boulders (rock.gdshader) come from the same GPU list, marked by a random number of 2 or more. Sea growth has a negative size.
- Giant trees have limbs and leaf clouds; everything below about 68 m under them is clear (tests/test_life.gd).
- Hidden 3D resolution is now 0.50 (was 0.57): no visible difference in side-by-side pictures, about 1 ms cheaper. Do not save time by shrinking tree detail further: trees turn into bare cones and lose their shadows.
- The sky's dot pattern and blocky cloud edges are gone: smooth 5x5 weights in PASS_COMPOSITE of air.glsl.
- Measuring: skip=rock,leaf,pine,shade,cut leaves parts out.
- Known: reefs are not solid; a guest who joins late does not see buildings that already fell; new sounds never judged by a person; not tried between two real Macs.

## Scanned plants (2026-12-28, evening)
- Every tree, bush, fern and leaf cluster is one flat card showing photographs of a CC0 scan from the nearest of 48 sides, shifted by its depth map (src/terrain/plants.gdshader, assets/plants/SOURCES.md). It is lit by the game's own sun. 16 plants share two texture arrays.
- Variants of that shader: near, FAR (over 350 m), THIN (over 850 m, half as many), CROWN (leaf clusters on giant trees, placed by landmarks.gd).
- Undergrowth reuses the tree and stone list: up to 7 small plants around each, worked out in the shader.
- Neighbouring photographs are mixed pixel by pixel; the temporal upscaler blends that. Leaf detail comes from strong baked shading; smoothing it makes flat lumps.
- Ground: moss and roots close by, dead leaves in patches, the large-scale texture from 170 m (nearer than that it showed repeating rows).
- World colours are softened by Galaxy.Star.soft_flora().
- On battery the graphics chip is slower and readings swing by 1-2 ms: compare versions only back to back.
- skip= also takes brush.

- Test windows stay off the screen and never take the keyboard (tools/quiet.m, used by one_copy.sh). SHOW=1 shows them.
- The plane is made by tools/build_ship.py; parts that move together are joined, and wreck.gd groups small parts by the start of their name.
- On a slow or busy Mac the game first draws fewer trees, then a smaller 3D picture (main.gd _ease).

- Bombs (war/bombs.gd), bought parts you can see (ship/kit.gd), stunts (world/stunts.gd), golden raider, visitor and duck (world/surprises.gd). Pictures: kit=1, meet=duck|visitor|gold.
- Nothing heals in the air but Mender. Parked and not shooting, Player.resting() keeps enemies off you.

## Civil life (2026-12-28, night)
- world/skyway.gd (roads), folk.gd (cars, balloons, airships, stolen car), law.gd (fines, stars, police), high_city.gd (bridges, gardens), space_lift.gd, secrets.gd (spoilers inside).
- Crimes are logged with the war clock, so going back in time undoes them. Civil life is local to each game in two-player.
- Flying cars move in traffic.gdshader; City.flyer() is the same sum for hits. Change both together.
- Without graphics a MultiMesh forgets what is put in it: keep your own copy (Site.sky_paths).
- Pictures: road=0.3, fly=road|airship|balloon|police|bridge|lift and those in pilot.gd. nolife=1 leaves civil life out, to measure it (about 0.1 ms).

## Free mayhem and new kinds of towns (2026-12-28, late)
- law.gd: no fines. did() = a kill, harm() = any scratch (at least one star). PLANES and GROUND say how many police by stars. campaign.docked, law.sunken: under water they send boats and submarines.
- fires.gd: a fire eats its building in 34 s and jumps; clocks are war.clock, so rewinding undoes it. B tries water first.
- culture.gd: STYLE per world, and which worlds have CLOUD, SUNKEN and PEAK towns. places.gd builds the platform and the sunken city. Site.form says which. These sites are planned LAST, so older sites and saves stay as they were.
- A cloud town is ground through Campaign.hold(), the way Skyway.hold() works.
- cableway.gd lives in its town's own space.
- strange.gd: plants. They cost about 2 to 6 ms in the thickest stands.
- Pictures: form=cloud|sunken|peak rise=120 back=600, cable=5, burn=1 site=0, wasted=1 fly=crash.

## The galaxy at war (2026-12-28, night)
- world/powers.gd: three powers, who owns what, wars, standing, aces (saved). A day passes with every jump and every 280 s of play. world/front.gd: one battle near you; teams HOLD and ATTACK. Shooting at one side joins the other.
- Arrays indexed by team need an entry for all six teams.
- Going back in time: Player._state holds hull, lost wing and pull; Shop._log refunds what was bought since; Law.forget clears stars once the police got you.
- Galaxy.carried: three weapons fly with you, the rest wait on the shelf "Your weapons".
- The laser (Gear.LASER, "beam") is Guns._shine, not rounds; anything that looks at rounds should use guns.touches().
- Pictures: front=front|sneak side=0|1, fly=guns gun=laser.

## Maps, railways, jobs (2026-12-28)
- hud.places() is the one list behind the compass, the radar and the planet map. outposts.gd: raider posts. railway.gd is a Skyway with trains. wards.gd: walls, moats, force fields.
- jobs.gd: one job at a time, not saved. Shop shelf 5; markers come from Jobs.mark().
- powers.gd also holds deals and the roaming dreadnought (a visiting "capital" site, planned last, that settling the world does not need).
- Gear.DEALT is what shops and victories pick from; old lances in a save still work.
- Flight._step_hover: hovering needs the upgrade "hover".
- Style.own(): your own paint, look.paint = -2.
- Pictures: world=1, stars=1, shop=1 shelf=5 fly=parked, race=1, hover=1, post=N, train=N, ward=wall|moat|shield, flagship=1.

## Weather and heists (2026-12-28)
- weather.gd: the kind comes from the real clock and the star (210 s each), so two players share it; tornado and falling stars are placed per player. Without Galaxy.keep it is always fair (storm on storm worlds). It owns storm.gd and drives air, sun, gale, and the shader globals weather_snow and weather_wet.
- heist.gd: one job kind "heist" with loot plane|gold|train|crown. Its _log undoes each step when war.clock goes back. campaign.quiet keeps raids away from the town being robbed.
- hangar.gd: stolen planes. Galaxy.planes is saved; Galaxy.look.plane is the one you fly.
- Pictures: weather=storm|snow|fog|dust|stars|tornado, heist=plane|gold|crown site=N plane=hammer.

## Smooth, volcanoes, the rival (2026-12-29, overnight; checklist and log in OVERNIGHT.md)
- Ground tiles are made in four strips over several frames. Each also bakes a land cover map (thickets, dry patches, shrubs, stony).
- The ground textures are imported ASTC with mipmaps; planet_terrain.gd stacks them unchanged and keeps them between worlds. A new one needs the same import settings.
- Changing the hidden 3D resolution stops the picture for 80 ms: main.gd _ease does it at most once, and goes back during a jump.
- Player.warm_up() draws every effect, vehicle and tracer once behind the cover. Add new ones there.
- tools/hitch.sh lists slow frames and their cause; tools/ab.sh compares with and without a part inside one flight (needed when other apps use the graphics chip); switch=1 lists frozen moments on maps, pause and jumps.
- volcano.gd: the cone is in terrain_gen.glsl ("peak"), lava and ash in terrain.gdshader; the crater floor sits at 0.70 of the height in all three. Volcano.wanted() says which worlds.
- rival.gd: Rival.tale is saved; its _log undoes a fight when war.clock goes back.
- Slow motion after a kill is Engine.time_scale, never with a friend; rewind() and leaving reset it.
- Pictures: volcano=<metres in front> erupt=1, rival=N.

## Story, set pieces, close-up detail (2026-12-29)
- src/story: story.gd runs the acts, act.gd is what they share, lines.gd holds all the text (spoilers). Saved as "story" in the galaxy file. Acts undo themselves with note() and rewound() when war.clock goes back.
- gorge.gd: a canyon cut into the ground of one world. tools/build_giants.py makes the big models.
- Grass: grass.gdshader and planet_terrain.gd _show_grass(): patches on the finest tiles within 56 m, made while loading (making them in flight froze the picture for 145 ms). nograss=1 leaves it out.
- builder.gd: Shape.shell() joins rings into smooth shapes (cars); furniture() and edge_light() are placed as MultiMesh with a visibility range.
- Pictures: act=0..7 ally=sunny|brakk, fly=look near= side= over= aim=, fly=canyon, fly=street x= z= up= turn=.

## Installing and loading time (2026-12-29)
- `tools/install.sh [planet|sunset|emblem|fire]` builds, installs in /Applications, and fills macOS's store of compiled graphics programs with hidden starts. Always use it: a plain export leaves that wait to the player.
- That store (`$(getconf DARWIN_USER_CACHE_DIR)local.flight.simulator/com.apple.metal`) stopped taking new entries just under 64 MB, full of old builds, and every start took 50 seconds. One build needs about 27 MB, 36 MB after some jumps. The limit is a guess from what was seen, not documented.
- The log of every start has "load ... ms" lines per step. `title=saved window=1 timing=1` quits once loaded; `slowload=1` turns the quicker loading off.
- Godot's Shader Baker needs Apple's metal tools (full Xcode), which are not on this Mac.

## Who sees whom, and what you hear (2026-12-29, evening)
- `war.sight_probes()` asks the ground height at 14 points on the line to two enemies at a time (the marked one every other time). `unit.hidden` is true while any of the last three looks found ground in the way, or a building stands there now (`campaign.hides`). Hidden enemies get no marker and no lock; they cannot lock on or shoot at you either (`war.blind`), and the police lose you. The radar still shows them. `unit.looks & 8` means nobody has looked yet.
- Missiles hit the ground on the way (`Missile.land`).
- `src/ship/world_sound.gd`: every sound that is not your own plane is placed in the world, with loops for sirens, trains, jets, tanks and boats, missiles, fires, towns and the sea. Entries in `fx.heard` may carry a fourth part, a function that gives the place of something moving.
- The main screen mutes everything (`sound.hush`); the first step of a flight fades it back in.
- S and W: `even` in `flight.gd` gives more when slow and less when fast. A tapped roll works out how far it is to upright (`_goal`).

## Cities and civilizations (2026-12-29, night)
- layout.gd: a town is one or two ovals (`lobes`). Use `Layout.far`, `half`, `reach` and `span`, never a round radius. `choose()` picks the capital. At most 24 level pads per world.
- wonder.gd: towns with a shape of their own (cave.gd, turtle.gd). campaign.gd asks them bump, blocks, shot, top and step, all in the town's own space. They are built while loading. SPOILERS: Stefan finds these himself.
- `Site.floats()`: the town stands on something above the ground or the sea (cloud, turtle).
- metro.gd: star 7 is one city. One level pad covers the world, streets lie on a cube blown up to a ball, `lots` says which building stands on a block, and all buildings live in `metro.town`, so falling and fire work as in any town. The districts are ordinary sites with only a runway. No skyways, railways or landmarks there.
- greens.gd: trees on level places of building meshes, on the worlds in Culture.GREEN. The climbing plants are `ivy` in the wall shaders.
- "Up" for a building is `Campaign.up_of(o)`, not Vector3.UP.
- Tests without graphics: a MultiMesh answers zero for every place. Check the data, or run that test once with graphics.
- Pictures: fly=street x= z= up= turn= tilt= uses the town's own directions (the runway lies along z).
- The town in the cave runs at about 23 ms a frame, more than other places (17 to 18). Lamps, rock, hanging towers and shadows each account for less than 1 ms of it.
- At night the picture is exposed longer, so everything that glows needs about a sixth of its daylight brightness (city.gdshader, street.gdshader, culture.gdshader, City.ring, Cave).

## Economy (2026-12-29, late)
- Galactic Credits are `Galaxy.salvage` in the code and in saved games. `player.earn()` never goes below zero.
- Nothing hands out gear. `Galaxy.learn()` adds a blueprint to `Galaxy.plans`, and `Shop.stock()` of great markets sells it.
- shop.gd: `price()` with `STEEP`, `native()` and `made_at()` (which world makes what), `taught()` (abilities), `season()` (stock changes every 1800 s of `Galaxy.played`, each town at its own moment).
- `player.toll()` is the price of starting over, `law.caught` the stars at the moment of the crash. `start_over()` also clears the undo lists of the shop and the thieves, so a later rewind cannot refund.
- thieves.gd, smugglers.gd, goods.gd, trinkets.gd. SPOILERS: Stefan finds the goods himself.
- Pictures: `smugglers=ship|market` begins beside them, `thief=1` brings a thief at once, `goods=idol,mask` puts goods on.
- Installing the version of that evening: one hidden start crashed in the engine's drawing step and the next hung until its time limit, both with empty logs. Six starts afterwards were fine. Cause unknown.

## Solid things and the robot player (2026-12-29, late)
- `src/war/blocks.gd`: one question, `cut(a, b)`: is anything solid between two places that is neither ground, house nor enemy? Used by all rounds, the laser, missiles, bombs and `War._look_at`. `roof()` keeps planes above giant rocks.
- `Campaign.hides()` now counts ordinary towns too, for buildings of 20 m and more.
- `War._bump()`: flying into other machines. Bombs measure the ground below themselves (`Bomb.ask`).
- Bug found by the robot: `_read_ground()` skipped an answer equal to the last one. On the city planet, which is level, no enemy ever got its ground height or could be locked. `terrain.answers` counts the answers now.
- `fly=play` + `watch=war`: see README. Oddities noted in the second after a crash come from going back in time, before new heights arrive.

## The galaxy, missions and the tone (2026-12-29)
- Tone: ruins, alien ships, technology. No gags. relic.gd builds dead ships and rings of old metal (relic.gdshader).
- routes.gd: `SPOTS` (ring, angle, distance, height) and `LANES` place the worlds, `WAYS` says what opens each. `Routes.grade()` (1 to 4) sets how hard and how well paid a world is. With `Galaxy.keep` false everything is open.
- missions.gd: `LIST` of missions, `Missions.tale` is what is saved. errand.gd does one step: douse, pick, drop, scan, dive, down, giant, steal, race, storm, high, guard. The story acts echo and seal use the same steps (act_steps.gd). On hostile worlds the character calls you, because you cannot land there.
- star_map.gd is a 3D scene in its own SubViewport; hud.gd `_map()` writes the labels over it. The world behind it is not drawn while it is open.
- A lambda in GDScript copies local numbers. Counting inside one needs an array.
- Something overridden that contains `await` cannot be called without it: start it in a function of its own (act_steps.gd `_start`).
- Pictures: `stars=1 pick=N turn= tilt= zoom= career=16,9`, `mission=<id> step=N near=<metres>`, `act=0..10`, `meet=odd|ring|drowned|visitor|gold`.

## Smaller worlds, and time that stops (2026-12-29)
- Worlds are at most 40 km in radius. `find_sites()` places extra towns in bands to the far side (`Site.remote`, not needed to settle a world). More towns need more level ground: `PADS` is 48 and must match `PAD_COUNT` and `pads[96]` in terrain_gen.glsl; test_layout checks it.
- `frame.go_to(dir)` jumps to any place in one step. One `advance()` to a far place misses, for the ground is round.
- `player.parked`: a shop is open. `war.rest()` replaces `war.step()`, the clock and `Galaxy.played` stand still, `sound.still` silences the world. test_parked.
- Slow starts with "timeout waiting for fence" (2026-12-29, from about 22:00): cause not settled. The previous installed version did not finish starting in 20 s either. The graphics chip was 50 to 90% busy with other programs then. Test windows were also visible, so they may have been closed by hand.
- Test windows were seen although tools/quiet.m should hide them. Until that is solved, one_copy.sh refuses anything that draws unless WINDOWS=1.

## Raids, and what the sea and clouds hide (2026-12-29)
- `Campaign.waves(site)` is 1 to 4, fixed by the town's name. `raid_size()` grows by one per wave, one wave is a swarm. `raid_low()` says how many are tanks or boats. `_dry()` moves tanks out of the sea. test_raids.
- Shops open during raids.
- water.gdshader: a thing beyond the horizon was seen through the sea, because it is higher than the surface and so the water counted as 0 m deep. Now the chord through the sphere counts.
- air.glsl: looking up from under water, air and clouds start at the surface and end at Godot's `back_depth` (the depth before the sea was drawn).

## Sky, colour and burnt ground (Dec 29 and 30)
- Every world has its own neighbours, moons and rings in the sky (`src/sky/heavens.gd`), northern lights, falling stars and a colour mood (`film.gd` `MOODS`). Contact shadows come from `film.gd` `corners()`. Explosions leave scorch marks (`src/war/scorch.gd`).
- The great ring that stood in the ground is gone.
- First pictures showed glaring planets at night, ripples in the clouds in front of them, rings cut off by a hard shadow, and smoke made of dots. Pictures confirm the night light and the clouds. The dots came from `src/ship/puff.gdshader` (now shreds instead of specks over the sky), and rings look cut off where the planet's dark side hides them (now it glows faintly); pictures confirm the rings.
- Smoke in front of the sky is truly see-through now. `src/sky/cover_effect.gd` clears the picture's alpha where only sky (or a planet beyond the air) lies, before see-through things are drawn; `air.glsl` then paints the sky by however much is left uncovered. So a new see-through effect needs no grains or shreds against the sky any more. Older ones (`src/world/puff.gdshader`, plume, twister) still use grains. Pictures confirm it.
- Measured at 1920x1080 over open country: 18.4 ms a frame with everything, 17.4 without contact shadows, 17.6 without shadows and planets. Low over a big city: 26.0 ms with contact shadows, 24.1 without.
- `tools/away.sh` takes test pictures and `tools/refill.sh` refills the graphics store, only while nobody uses the Mac.

## Lighter towns (Dec 30)
- `profile=1 uncapped=1` low over the first town: 25.0 ms a frame before, 19.6 ms after (1920x1080). Everything standing in the town cost 8.4 ms, now 3.0.
- The cause was 898 parked cars of 828 triangles each, drawn everywhere and again for shadows. They now come in groups (`CARS_WIDE`, `CARS_NEAR` in `src/world/town.gd`) with `Builder.far_car()` farther out. Anything placed by the hundred needs a plain far version and groups small enough to be skipped.
- What is left there: sun shadows 4.2 ms, land 4.3 ms, air and clouds 1.7 ms.

## 31 December: play feedback, sixteen things

- The "crash" was Command (flares) + Q (next target): the Mac's Quit. A guard existed since the key change but `auto_accept_quit` was never switched off, so it could not work. Now it does; Esc first, then Command + Q quits.
- Towns: `Campaign._spread()` moves all but the first (and those on peaks, under the sea and on the turtle) until they lie evenly round the planet. Names and order stay, so old saves fit. Outposts each stand near a town of their own.
- Clouds: `AirEffect.cloud_base/cloud_top` is the one place for their height (about 2.2 km). Storms, cloud towns and orbits follow it.
- `Hud.way_to()`: where to point for places round the planet.
- Wingmen have `role` and `skill`; raiders on the wanted list come in four sorts (`Jobs.WANTED`); aces throw flares (`War._their_flares`).

## 2 January: giant ships, powers, walking machines

- `src/war/giant.gd`: `ALL` lists the ten kinds; each is a list of parts in stages. `Campaign.visitors` / `big_kind` say which one comes; `Powers.flag_kinds` keeps them in the save. `Front.bring` forces one into a battle.
- Parts with `only: bomb` or `only: torpedo` cannot be hurt by anything else. `war.cause` says what hits; your own bombs never set it before, so check it when adding such a part.
- `src/world/mercs.gd`: a mission for a power is written in its id (`merc/power/kind/world/number`), so only the id is saved. Steps `visit`, `choose`, `bombard` are in `errand.gd`.
- `Powers.ruined()`: houses that `Campaign.lay_low()` puts down when a town is built.
- `src/world/hunters.gd`, `src/war/legs.gd` (kinds stalker and ogre).
- Names: `{name}` in anything said becomes the player's name (`Galaxy.named`).
- Not yet seen on a screen: the new giant ships, walking machines, battle ledger, name entry.
