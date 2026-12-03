# QA Round 4: test pass (WIP)

Work in progress; see the final version below once complete.

## Findings so far
- CI for 4fa9505 failed on the clock-tower gear smoke check (timing-sensitive); fixed in a01b72e (test only). Testing uses a local web export of 4fa9505 (game content identical to a01b72e).
- Lair: renders, stations work, wardrobe try-on works (coat, hat), Begin the Hunt reaches the intro.
- Hunt: QA3 #2 (Descent T-pose) and #3 (Hollow Pines sign) fixed in the browser.
- "PERFECT DODGE" popup and "FRENZY / The beast is loose" announce are still on-screen move captions.
- Manor hall 656k primitives on Medium (native).
- Real Start (5e7c2c0 local web): fresh menu shows Load Game (disabled) / New Game; New Game -> lair -> gate -> Begin the Hunt cutscene (boots, jacket, shades, tunnel) -> intro -> Hunt. Quit to Menu then shows Continue (Slot 1); persists across page reload; Load Game lists 3 slots + Autosave.
- Cutscene shot 1 (boots): hands float at knee height, head bent hard with a torn-looking shirt/jacket patch (w_menu/cs02.png); neck veins glow through the cutscene (cs07-09).
- Native draws per tier recorded (nat_<tier>.log). Manor hall 656k / dining 700k (High) prims.
