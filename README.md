# Snetty's Sky Raid

A side-scrolling biplane bombing game for EdgeTX and FrSky ETHOS color radios. Loop, roll and bomb your way to a high score using your real sticks.

<p>
  <img src="docs/screenshots/title.png" alt="Title screen" width="220">
  <img src="docs/screenshots/play.png" alt="Play" width="220">
  <img src="docs/screenshots/flak.png" alt="Flak" width="220">
  <img src="docs/screenshots/controls.png" alt="Controls" width="220">
</p>

Strap into Sgt. Snetty's biplane and take the fight to the ground. Sky Raid is a side-scrolling bombing run flown with real sticks. The elevator sets your pitch, the throttle sets your speed, and full stick throws the plane into loops. Snap the roll stick to go inverted, or flick SA to turn the raid around.

Drop bombs on SH to take out ground targets, but watch your fuel and ammo. When you're running low, skim a runway low and slow to refuel and rearm. From level 3 on, the tanks fire back, so watch for the yellow warning flash and get out of the way.

Chase a high score in Play mode, or practice your loops and bomb runs without taking damage. Your radio is the controller. How long can you keep Snetty in the air?

The EdgeTX script and the ETHOS script are the same game. Install only the one that matches your radio.

## Play

- **Play** — chase a high score. Hits cost a life. You start with 3 lives, 10 bombs and a full tank.
- **Practice** — unlimited lives and fuel. A crash respawns you without costing a life, gunfire only flashes the screen, and the score is not saved.
- **Controls** — the control list, including the level at which the tanks start firing.

Bomb the red tanks and bunkers (100 points, plus 50 for each extra target in the same blast). Every 8 kills raises the level and the raid runs a little faster. Hitting the ground, a hill, or the top of the screen costs a life in Play. From level 3, tanks telegraph a shot with a yellow flash, then fire a slow bullet. After a respawn the plane blinks and cannot be hit for a short time.

Fly low, slow, and upright over a runway to refuel and rearm. You can also roll along the runway and take off by pulling back. Out of fuel, the engine quits and the plane glides down.

## EdgeTX

Tested on EdgeTX 2.11 or newer, on a radio with a color 480×272 screen (HelloRadioSky V12). The tool script in this repo is unchanged.

### Install

1. Connect the radio in USB Storage (SD) mode.
2. Copy `SCRIPTS/TOOLS/snetty.lua` to `/SCRIPTS/TOOLS/` on the SD card.
3. Eject the radio.
4. Open **SYS** (long press) > **Tools** > **Sky Raid**.

Tuning (switch names, roll throws, flight feel, gun timing) is at the top of `SCRIPTS/TOOLS/snetty.lua`. `INSTALL.md` has the full EdgeTX notes.

### Controls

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

### High score

Play mode saves the high score to `snetty.dat` next to the script (`/SCRIPTS/TOOLS/snetty.dat`).

## FrSky ETHOS

ETHOS 1.5 or newer, on a color radio. The script reads `lcd.getWindowSize()` and scales the 480×272 layout, so it fits the Tandem X20 series (800×480) and the X18 / X14 series (480×320).

The menu name is **Sky Raid**. The title on screen stays **Snetty's Sky Raid**.

### Install

1. Connect the radio in USB storage mode.
2. On the SD card, create a `scripts` folder if it is not already there.
3. Copy the folder `ethos/snettys-sky-raid` onto the card as `scripts/snettys-sky-raid/`. It must contain `main.lua` and `icon.png` side by side.
4. Eject the card and restart the radio so ETHOS scans new scripts.
5. Open **System** > **Tools** > **Sky Raid**.

### Controls

Sticks are read by function (elevator, throttle, aileron), so stick mode 1–4 all work. Pull back to raise the nose. Full elevator either way throws a loop. If your elevator is backwards, set `PULL_BACK_TO_CLIMB = false` near the top of `ethos/snettys-sky-raid/main.lua`.

Switch sources are tried as `SA` and `SH`. If your radio uses different names, edit the `NAMES` lists in that file.

| Control | Action |
| --- | --- |
| Elevator | Pitch. Full stick throws a loop |
| Throttle | Speed |
| Aileron, hard over | Half roll to inverted, and back |
| SA or rotary | Turn around |
| SH or ENTER | Drop a bomb |
| ENTER long | Pause (long-press again, or tap, to resume) |
| RTN | Pause in play; back or exit on other screens |
| Touch | Tap Play, Practice, or Controls. Tap to leave Controls, resume, or return to the title |
| Refuel / rearm | Fly low, slow, and upright over a runway |

Page and arrow keys move the menu the same way the rotary does. In flight they turn the plane around, like the scroll wheel on EdgeTX.

Short tones mark a bomb, a hit, flak, refuel, a crash, and a new high score.

### High score

Play mode saves the high score to `/scripts/snettys-sky-raid/snetty.dat` (created automatically). Practice does not write it.
