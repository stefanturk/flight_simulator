# Flight Simulator

Open `build/Flight Simulator.app`.

| Key | Does |
|---|---|
| Arrows (or A / D to turn) | Steer. Up lifts the nose |
| W | Go fast: wings fold, engines burn. When the bar is empty you sink, so let go to glide and refill |
| S | Brake |
| Q / E | Barrel roll |

- **Land:** come in slowly over flat ground (hold S). W takes off again.
- **Dive:** point steeply at the sea. Flat and fast skips off it instead. Aim up and hold W to burst back out.
- **Cruise:** climb above 6 km and keep holding W. Once around the big planet takes about 3 minutes.
- **Esc** pauses and shows the test keys: 1 2 3 planet size, T time of day, I flip up and down, H hide the display.

## For building
- Build the app: `godot --headless --path . --export-release Mac`
- Tests: `godot --headless --path . -s tests/test_flight.gd` and `tests/test_frame.gd`
- Pictures: `tools/shot.sh "shot=name at=coast fly=level alt=350"`; more options at the top of `src/main.gd`
- What each part costs: `godot --path . -- shot=x profile=1 at=coast fly=level alt=350`
- Rebuild the ship: `blender -b --factory-startup -P tools/build_ship.py`

Free parts used: Tidewater ocean (MIT, `addons/tidewater`), Poly Haven textures and OpenGameArt sounds (CC0; see the SOURCES.md files).
