# Snetty's Sky Raid

A side-scrolling biplane bombing game for EdgeTX color radios. Loop, roll and bomb your way to a high score using your real sticks.

<p>
  <img src="docs/screenshots/title.png" alt="Title screen" width="220">
  <img src="docs/screenshots/play.png" alt="Play" width="220">
  <img src="docs/screenshots/flak.png" alt="Flak" width="220">
  <img src="docs/screenshots/controls.png" alt="Controls" width="220">
</p>

Strap into Sgt. Snetty's biplane and take the fight to the ground. Sky Raid is a side-scrolling bombing run built for your EdgeTX radio, flown with real sticks. The elevator sets your pitch, the throttle sets your speed, and full stick throws the plane into loops. Snap the roll stick to go inverted, or flick SA to turn the raid around.

Drop bombs on SH to take out ground targets, but watch your fuel and ammo. When you're running low, skim a runway low and slow to refuel and rearm. From level 3 on, the tanks fire back, so watch for the yellow warning flash and get out of the way.

Chase a high score in Play mode, or practice your loops and bomb runs without taking damage. Your radio is the controller. How long can you keep Snetty in the air?

## Requirements

EdgeTX 2.11 or newer, on a radio with a color 480×272 screen. Tested on a HelloRadioSky V12.

## Install

1. Connect the radio in USB Storage (SD) mode.
2. Copy `SCRIPTS/TOOLS/snetty.lua` to `/SCRIPTS/TOOLS/` on the SD card.
3. Delete any old `snetty.luac` in that folder.
4. Eject the radio.
5. Open **SYS** (long press) > **Tools** > **Sky Raid**.

## Controls

| Control | Action |
| --- | --- |
| Elevator | Pitch. Full stick throws a loop |
| Throttle | Speed |
| Aileron, hard over | Half roll to inverted, and back |
| SA or scroll wheel | Turn around |
| SH or ENTER | Drop a bomb |
| Long-press ENTER | Pause (long-press again to resume) |
| RTN | Pause in play; back or exit on other screens |
| Refuel / rearm | Fly low, slow, and upright over a runway |

## Modes

- **Play** — chase a high score. Hits cost a life.
- **Practice** — unlimited lives and fuel. A crash respawns you without costing a life, gunfire only flashes the screen, and the score is not saved.
- **Controls** — the control list, including the level at which the tanks start firing.

## High score

Play mode saves the high score to `snetty.dat` next to the script (`/SCRIPTS/TOOLS/snetty.dat`).
