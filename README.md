# FPV Park Sim

Keyboard-only FPV drone simulator in Godot 4.7 (Forward+). Fly a 5-inch 6S freestyle quad around a park with an abandoned concrete "bando" and a two-storey glass pavilion, both with interiors you can fly through.

Run: open the folder in Godot 4.7 and press Play, or `godot --path .`.

## Controls

| Key | Action |
| --- | --- |
| W / S | Throttle up / down. It stays where you leave it, like a real radio |
| A / D | Yaw left / right |
| Up / Down (or I / K) | Pitch forward / back |
| Left / Right (or J / L) | Roll left / right |
| Space (hold) | Punch to full throttle |
| Q (hold) | Chop throttle to zero (for flips and dives) |
| E | Arm / disarm. Throttle must be low to arm |
| R | Reset to the launch pad with a fresh battery |
| E (upside down) | Turtle mode: props spin backwards, push a stick to flip the quad back over |
| F | Flight mode: ACRO (rate mode, no self-levelling) / ANGLE (self-levelling) |
| G | Rate preset: smooth / freestyle / snappy |
| [ / ] | Stick speed: how fast a held key travels to full stick |
| C | Camera: FPV / chase / line of sight from the pilot spot |
| T | FPV camera uptilt (0-45°) |
| H | Help, ESC pause |
| V | Graphics preset: performance / balanced / high / ultra (SDFGI) |

Each stick key works like an analog stick. A tap gives a small correction and holding moves it further, reaching full stick after about 0.28 s, so flips come from holding the stick, not from a trick button. A power loop is: punch, pitch back and hold, then chop throttle over the top and catch the quad on the way out.

## Flight model

The quad is simulated, not animated:

- **Airframe:** 650 g with real inertia. Four motors give 1.5 kgf each, about 9:1 thrust to weight, so it hovers at around 30% throttle.
- **Motors:** they take time to spin up and slow down even more slowly. Thrust drops as air comes into the props faster, which is what limits climb rate and top speed (about 135 km/h).
- **Flight controller:** Betaflight "Actual" rates feed a rate PID with feed-forward and an airmode mixer, so you keep control at zero throttle. ACRO does not self-level.
- **Aerodynamics:** drag on each axis, rotor H-force, and prop-wash shake when you drop through your own disturbed air.
- **Battery:** a 6S 1100 mAh LiPo whose voltage sags under load (about 21 V on a punch). Thrust follows the voltage, so the quad gets weaker as the pack drains.
- **Wind:** gusty breeze that mostly dies down under a roof.
- **Crashes:** a hit that changes the quad's speed by more than 11 m/s breaks the props and disarms it. Lighter bumps just knock it around.
- **FPV camera:** a wide rectilinear render warped toward fisheye, with chromatic aberration, vignette, slight grain and a Betaflight-style OSD.
- **Motor sound:** synthesized per motor from rpm, so the four motors beat against each other.

## Tests

`godot --headless --path . -s res://tests/run_tests.gd` checks hover throttle, rate tracking, flip time, airmode, angle mode, top speed, battery sag, keyboard stick feel, and the real rigid body: arming rules, take-off, crashing into a wall, reset, turtle mode, and flying in through the pavilion door, the bando loading door and the bando's broken back wall.

`godot --path . -s res://tests/capture_flight.gd` flies a short scripted hop and saves screenshots to `screenshots/`. `godot --path . -s res://tests/bench_graphics.gd` hovers and flies at four spots for each graphics preset and prints fps and the share of frames that missed 60.

## Graphics presets

The game runs with vsync and never lets a frame miss its 60 fps slot. Dynamic resolution keeps it there: whenever a frame runs late it lowers the 3D render scale (down to 50%, upscaled with FSR), and it raises the scale again after a few seconds without late frames. The OSD shows the current scale as RES next to the FPS. If frames still run late at 50%, the cost isn't resolution (SDFGI is the usual cause), so it drops to the next lower preset and says so on the OSD.

V cycles through the presets. PERFORMANCE is the default: on the A18 Pro this was built on it runs at 67-107 fps with no late frames at the pad, the pond, the pavilion atrium and the bando. The higher presets look better but rely on dynamic resolution there. BALANCED adds SSAO and glow. HIGH renders at full resolution and adds SSIL, screen-space reflections and volumetric fog. ULTRA adds SDFGI bounce light, which makes the building interiors look best.

## Credits

World assets are CC0 from Poly Haven and ambientCG; see `assets/CREDITS.md`.
