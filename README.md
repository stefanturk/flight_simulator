# Flight Simulator

Double-click `build/Flight Simulator.app`, or in Terminal: `open "build/Flight Simulator.app"`

| Key | Does |
|---|---|
| W / S | Nose down / nose up |
| A / D | Turn left / right |
| Q / E | Roll: tap for one roll, hold to keep rolling |
| Shift | Faster. Keep holding at full power for the afterburner |
| Control | Slower. Keep holding at zero power for the brakes |
| Arrows | Look around and aim. The view drifts back when you let go |
| Space | Fire |
| F | Homing missile (waits for the brackets to close) |
| C | Flares, against missiles |
| G | Next weapon |
| M | Star map: arrows choose, Enter jumps |
| R | Go back in time about 9 seconds (any time, more than once) |
| Enter | Start over after a crash |
| Esc | Pause and show more keys: T time of day, I flip up and down, H hide the display |

- **Stall:** too slow, or pulling too hard, and the wing lets go. Let go of S, add power, wait for speed.
- **Land:** slow to about 300 km/h over flat, open ground and tap W to sink gently. Hold Shift to take off again.
- **Dive:** point the nose steeply into the sea. Belly first at speed breaks the ship. Flat and fast skips.
- **Trees are solid.** A wing hit tears the wing off.
- **Cruise:** above 6 km at full power, keep holding Shift.

## What to do out there
- **Follow the marker** to the nearest stronghold. A world has up to five: towns, fleets, and sky patrols.
- **Friend:** raiders attack towns when you come close. Shoot the raiders down, then land on the runway.
- **Conquer:** shoot the locals and the whole world turns on you. Destroy the defenses, then land. Fleets and sky patrols need no landing.
- Each stronghold gives a generated weapon with a quirk. Settle every stronghold on a world to get an ability.
- **M** opens the star map: 28 worlds, each with its own sky, plants, and landmarks. Progress saves by itself.
- Your hull mends a few seconds after the last hit.

macOS uses Control + arrow keys to switch desktops, so do not press those together
(or turn it off in System Settings > Keyboard > Keyboard Shortcuts > Mission Control).

## For building
- **Never run more than one copy of the game at once.** It most likely crashed the Mac's graphics driver twice (2026-12-28). `tools/try.sh` and `tools/shot.sh` refuse to start a second copy.
- Tests without graphics: `tools/battles.sh`, and `TEST=test_campaign`, `TEST=test_galaxy`, or `TEST=test_flight` before it
- Build the app: `godot --headless --path . --export-release Mac`
- Checks in the real game: `godot --path . -- shot=x keys=1 at=sea alt=3000`, `crash=1`, `lap=8`, `switch=1`, `trial=12`
- Pictures: `tools/shot.sh "shot=name at=coast fly=reef alt=-60"`; manoeuvres are in `src/pilot.gd`
- What each part costs: `godot --path . -- shot=x profile=1 at=coast fly=level alt=350`
- Rebuild the ship: `blender -b --factory-startup -P tools/build_ship.py`; sounds: `python3 tools/make_sounds.py`

Free parts used: Tidewater ocean (MIT, `addons/tidewater`), Poly Haven textures and OpenGameArt sounds (CC0; see the SOURCES.md files).
