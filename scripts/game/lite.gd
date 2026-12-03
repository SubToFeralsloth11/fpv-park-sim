class_name Lite
extends RefCounted
## Phone / browser build switches. `on` trims the world and graphics so the
## Compatibility renderer holds 60 fps on a phone; `touch` adds the on-screen
## sticks. Run natively with `-- --lite` (and `--touch`) to try them on desktop.

static var on: bool = OS.has_feature("web") or OS.has_feature("mobile") \
		or OS.get_cmdline_user_args().has("--lite")
static var touch: bool = DisplayServer.is_touchscreen_available() \
		or OS.get_cmdline_user_args().has("--touch")
## Physics rate on phones: half the desktop 240 Hz. Jolt in single-threaded
## WebAssembly can't keep 240 steps a second, and every missed step piles more
## steps onto the next frame, which is what made the web build crawl.
const PHYSICS_HZ := 120
