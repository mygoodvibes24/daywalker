# SKYCRANK

A downhill BMX trick racer for the browser. Trick big, land clean, fill the meter, go CRANKED.

## Play

    npm start

Then open http://localhost:5173. Needs Node 18 or newer; there is nothing to install.
It has to be served (opening `index.html` directly will not work, browsers block modules from `file://`).

| Input | On the ground | In the air |
|---|---|---|
| W / Up | Pedal | Front flip |
| S / Down | Brake | Backflip |
| A D / Left Right | Steer | Spin |
| Space | Hold on the ramp, release at the lip | |
| Shift | Boost | Boost |
| J / K / L | | Tailwhip / Superman / No hander |
| R, Esc, M | Reset, pause, mute | |

Standard gamepads and touch screens work too.

- Let go of flips, spins and tricks before you land. You level out on your own, but not instantly.
- Different moves in one combo raise the multiplier. Rails keep a combo alive.
- A full meter means CRANKED: 12 seconds of free boost, and J / K / L become uber tricks.
- Each landed uber lights a letter. All seven give endless boost for the rest of the run.
- Trick Attack medals: 75,000 / 200,000 / 400,000.

## Code

| File | What it does |
|---|---|
| `src/track.js` | Course shape and where every ramp, rail, pad and high line sits |
| `src/bike.js` | Physics, tricks, scoring (no rendering code) |
| `src/ai.js` | Rivals, which use the same controls as the player |
| `src/roster.js` | Riders: names, looks, skill |
| `src/riderview.js`, `src/world.js`, `src/fx.js` | 3D models, scenery, effects |
| `src/audio.js` | Synthesised music and sound |
| `src/main.js`, `src/input.js` | Game loop, camera, menus, controls |

`npm test` runs the physics and scoring tests. Three.js is bundled in `vendor/` (MIT licence).
