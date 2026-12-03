# FPV Park Sim

Keyboard-only FPV drone simulator in Godot 4.7 (Forward+). Fly a 5-inch 6S freestyle quad around a park with an abandoned concrete "bando" and a two-storey glass pavilion, both with interiors you can fly through. There is also a 32 m water tower to dive, a scaffold tower, concrete culverts, 17 freestyle gaps to find and an 11-gate race course.

Run: open the folder in Godot 4.7 and press Play, or `godot --path .`.

## Phone / browser version

Play it in a phone browser: https://subtoferalsloth11.github.io/fpv-park-sim/ (hold the phone sideways).

- **Thumb sticks:** put your left thumb down anywhere on the left half: push up to take off and climb, down to sink, sideways to turn. Your right thumb on the right half flies forward, back and sideways. Push it all the way to the rim to flip or roll, and let go when the quad comes round. The buttons on the right are MENU, CAM, RESET, RACE and REPLAY, and SLOW-MO is at the bottom.
- **Tilt (MENU → Controls → TILT + FLICK FLIPS):** tilting the phone flies the quad, measured from how you held it when tilt started (tap CALIBRATE to reset that). Tilting alone never flips it. A quick flick does one flip: top edge toward you for a backflip, away from you for a front flip, sideways for a roll. Flicks only count when the quad is at least 2.5 m up, and moving your wrist back after a flick doesn't trigger another one. On iPhone, tap the screen once when it asks so the browser allows motion data.
- **Lighter graphics so it holds 60 fps:** 512 px textures, a sparser lawn, no reflection probes, sun shadows off (MOBILE) or short-range (MOBILE HD), 120 Hz physics, and the render resolution drops automatically if frames run late.

Build it with `tools/build_web.sh` (output in `build/web`).

## Controls

Quick start: hold W to take off, fly with the arrow keys, turn with A / D. For a flip, climb high, hold SHIFT and an arrow key (SHIFT + Down is a backflip) and let go of the arrow when the quad comes round; it levels itself.

| Key | Action |
| --- | --- |
| W / S | AUTO-HOVER (default): climb / sink, let go to hold the height; with Shift held, climb or drop three times faster (it brakes before the ground). MANUAL: throttle up / down, it stays where you leave it like a real radio |
| A / D | Yaw left / right |
| Up / Down (or I / K) | Pitch forward / back |
| Left / Right (or J) | Roll left / right |
| Shift (hold) | Full stick throw in HORIZON mode: with an arrow key it flips or rolls the quad. With W / S in AUTO-HOVER: fast climb / drop |
| Z (hold) | Punch to full throttle |
| Space (hold) | Slow motion |
| L | Replay the last 30 seconds from a chase view (L or Esc to exit) |
| Close one | Flying past something within 60 cm at speed without touching it shows "CLOSE ONE!" with the distance |
| Q (hold) | Chop throttle to zero (for flips and dives) |
| E | Arm / disarm. Throttle must be low to arm. With AUTO-HOVER, W arms too |
| R | Reset to the launch pad with a fresh battery |
| E (upside down) | Turtle mode: props spin backwards, push a stick to flip the quad back over |
| F | Flight mode: HORIZON (default: self-levels, a full stick throw flips) / ACRO (rate mode, no self-levelling) / ANGLE (self-levelling, no flips) |
| M | Throttle: AUTO-HOVER / MANUAL |
| G | Rate preset: smooth / freestyle / snappy |
| [ / ] | Stick speed: how fast a held key travels to full stick |
| C | Camera: FPV / chase / line of sight from the pilot spot |
| T | FPV camera uptilt (0-45°) |
| P | Next spawn point: launch pad, bando roof, pavilion balcony, pond shore, skate pad |
| B | Put the quad upright where it is (keeps the battery) |
| N | Race mode: gates appear, the lap timer starts at gate 1, the best lap is saved |
| V | Graphics preset: performance / balanced / high / ultra (SDFGI) |
| H | Help |
| ESC | Pause menu with settings (saved between runs) |
| F11 / F12 | Fullscreen / screenshot (saved to the Godot user folder) |

The pause menu also sets flight mode, throttle mode, airmode, camera FOV, HD digital or analog video, fisheye strength, wind (calm, breeze, gusty), prop damage, the on-screen stick overlay, volume and ambience. When the game runs in its own window, the menu opens by itself if the window loses focus, so keys can't get stuck.

Each stick key works like an analog stick. A tap gives a small correction and holding moves it further, reaching full stick after about 0.28 s. In HORIZON a held arrow stops at 60% stick, which is the full self-levelled tilt; holding Shift lets it go to full stick, where the self-levelling fades out and the quad rotates at acro rates. In ACRO the arrow alone reaches full stick. Either way a flip lasts as long as you hold the stick, so it comes from holding the stick, not from a trick button. AUTO-HOVER cuts the throttle while the quad is flipping or on its side and catches it when it comes back upright. A power loop is: punch, pitch back and hold, then chop throttle over the top and catch the quad on the way out.

## Flight model

The quad is simulated, not animated:

- **Airframe:** 650 g with real inertia. Four motors give 1.5 kgf each, about 9:1 thrust to weight, so it hovers at around 30% throttle.
- **Motors:** they take time to spin up and slow down even more slowly. Thrust drops as air comes into the props faster, which is what limits climb rate and top speed (about 135 km/h).
- **Flight controller:** Betaflight "Actual" rates feed a rate PID with feed-forward and an airmode mixer, so you keep control at zero throttle. ACRO does not self-level.
- **Aerodynamics:** drag on each axis, rotor H-force, and prop-wash shake when you drop through your own disturbed air.
- **Battery:** a 6S 1100 mAh LiPo whose voltage sags under load (about 21 V on a punch). Thrust follows the voltage, so the quad gets weaker as the pack drains.
- **Wind:** gusty breeze that mostly dies down under a roof.
- **Crashes:** a hit that changes the quad's speed by more than 11 m/s breaks the props and disarms it, and the buzzer starts beeping so you can find it. Hits from 3.5 m/s chip the nearest prop: it loses thrust and shakes the frame (and the camera) until you reset.
- **Feel:** Betaflight-style RC smoothing on the sticks, ground effect when hovering low, and an airmode switch (without it, a chopped throttle leaves the quad limp).
- **Prop wash:** close to the ground the props blow up dust (grey indoors), flatten the grass and ripple the pond.
- **Video link:** range from the pilot and walls in between lower the link quality shown on the OSD. HD digital breaks into blocks; analog gets static and rolling lines.
- **FPV camera:** a wide rectilinear render warped toward fisheye, with chromatic aberration, vignette, slight grain and a Betaflight-style OSD.
- **Sound:** motor sound synthesized per motor from rpm, so the four motors beat against each other, plus arming beeps, the low-battery and lost-quad buzzer, impact thuds, and a park ambience of birds, breeze and distant city that is muffled indoors.
- **OSD:** battery, current, mAh, link quality, home arrow and distance, artificial horizon in ANGLE mode, optional stick overlay, trick callouts (rolls, flips, power loops, yaw spins, inverted hangs, dives, proxy passes), gap callouts, race timer, and a flight summary after you disarm.

## Tests

`godot --headless --path . -s res://tests/run_tests.gd` checks hover throttle, rate tracking, flip time, airmode on and off, angle mode, top speed, battery sag, ground effect, prop damage, keyboard stick feel, trick detection, settings persistence, and the real rigid body: arming rules, take-off, crashing into a wall, chipping a prop, reset, turtle mode, recovering upright, and flying in through the pavilion door, the bando loading door and the bando's broken back wall.

`godot --path . -s res://tests/capture_flight.gd` flies a short scripted hop and saves screenshots to `screenshots/`. `godot --path . -s res://tests/bench_graphics.gd` hovers and flies at four spots for each graphics preset and prints fps and the share of frames that missed 60.

## Graphics presets

The game runs with vsync and never lets a frame miss its 60 fps slot. Dynamic resolution keeps it there: whenever a frame runs late it lowers the 3D render scale (down to 50%, upscaled with FSR), and it raises the scale again after a few seconds without late frames. The OSD shows the current scale as RES next to the FPS. If frames still run late at 50%, the cost isn't resolution (SDFGI is the usual cause), so it drops to the next lower preset and says so on the OSD.

V cycles through the presets. PERFORMANCE is the default: on the A18 Pro this was built on it runs at 67-107 fps with no late frames at the pad, the pond, the pavilion atrium and the bando. The higher presets look better but rely on dynamic resolution there. BALANCED adds SSAO and glow. HIGH renders at full resolution and adds SSIL, screen-space reflections and volumetric fog. ULTRA adds SDFGI bounce light, which makes the building interiors look best.

## Credits

World assets are CC0 from Poly Haven and ambientCG; see `assets/CREDITS.md`.
