# Snetty's Sky Raid (v4) - EdgeTX tool script

Side-view biplane bombing game for the HelloRadioSky V12 (EdgeTX 2.11+, 480x272 color LCD).

## Install
1. Copy `SCRIPTS/TOOLS/snetty.lua` to **/SCRIPTS/TOOLS/** on the SD card (USB storage mode or EdgeTX Buddy).
   If you still have v1 there, overwrite it.
2. Launch: SYS (long press) > **Tools** > *Sky Raid*.
3. High score is saved to **/SCRIPTS/TOOLS/snetty.dat** (created automatically).

**Tools-menu name:** EdgeTX reads the button label from the `toolName = "TNS|Name|TNE"` line, searching only the
first 1024 bytes of the file for the first `TNS|` and the first `|TNE`. v1 showed "..." because its header
comment also contained those markers, so EdgeTX read the comment's "..." as the name. v2 has the markers exactly once.
The launch button shows **Sky Raid**; the in-game title stays "Snetty's Sky Raid". Original v2 note: to rename the game change **both** `GAME_NAME` and that `toolName` line (keep the name short, about 20 characters or less, and keep `TNS|` / `|TNE` out of comments).

## Controls (Mode 2)
| Control | Action |
|---|---|
| Elevator (right stick up/down) | Moderate pull/push = climb/dive angle. **Hold full back = loop** (keeps rotating through 360 degrees; push full forward = outside loop). Release and the nose levels off at the nearest horizontal heading |
| Throttle (left stick up/down) | Speed (low = slow). Slow is needed to refuel. Climbing bleeds speed, diving gains it |
| **SH** | Drop a bomb (one per press) |
| **SA** (flip switch) | **Flip:** flick the switch (any change of position) to turn around |
| Roll stick (right stick left/right) | Push hard to either side (past ~80%) = **half roll**: upright -> inverted, again -> back upright. Direction of travel stays the same |
| Scroll wheel (turn it) | Same flip as a fallback. On the menu: move between PLAY / PRACTICE / CONTROLS |
| ENTER | Bomb fallback (title: start) |
| ENTER long-press | Pause / resume |
| RTN | In play: pauses. In pause / title / game over: exit the tool |

### Flip / turning around
- **Upright:** flip = quick turn-around (about 0.45 s animation), you fly the other way and the world scrolls the other way. Do it again to turn back.
- **Upside down** (e.g. after a half loop): flip = half roll back to upright, same heading.
- **Roll stick:** a half roll never turns you around. Holding the stick hard does not repeat; it must come back near centre (below ~30%) before it can roll again.
- **Inverted elevator** stays intuitive: pulling back moves the nose toward the canopy (so it dives when inverted).
- **Immelmann:** hold full back until you are heading the other way (half loop), release (you level off inverted), then flip to roll upright.
- Targets, bases, bombs and refuelling all work in both directions.

## Rules
- Bomb the red tanks/bunkers (100 pts each, +50 for each extra in one blast). Hitting the ground/hill or the top edge costs a life (3 lives); you respawn at the last base.
- Bombs (10) and fuel run out. **Fly low, slow and upright, level over a runway** to refuel and rearm. You can also land and roll on the runway and take off by pulling back.
- Out of fuel = engine out, the plane glides down.
- Collision uses small hit points on the plane, so loops near hills are forgiving; crashing upside down or nose-first into anything is not.
- Every 8 kills = next level (a bit faster). PRACTICE: unlimited lives and fuel, score not saved.

## Settings (top of `SCRIPTS/TOOLS/snetty.lua`)
```lua
local BOMB_SWITCH     = "sh"   -- bomb button/switch source
local ROLL_SOURCE     = "ail"  -- aileron/roll stick
local ROLL_ENABLED    = true   -- false = disable roll-stick rolls
local ROLL_TRIGGER    = 820    -- deflection (~80%) that triggers a roll
local ROLL_RELEASE    = 300    -- must return below this (~30%) before rolling again
local FLIP_SWITCH     = "sa"   -- flip switch source ("" = off); must differ from BOMB_SWITCH
local FLIP_MOMENTARY  = false  -- false: ANY change of the switch flips (use for 2/3-pos switches)
                               -- true : flips only when pressed (use for a spring-return/momentary button)
local TURN_RATE, ATT_MAX, LOOP_STICK, FLIP_TIME   -- flight feel
local DIRT_R, DIRT_G, DIRT_B = 150, 78, 28        -- ground colour
```
Resting positions are read when a run starts, so don't hold either switch while starting. If "sa" is not the name of a free switch on your radio, set `FLIP_SWITCH` to any other free switch/button name.
Other options: `ELEVATOR_SRC`, `THROTTLE_SRC`, `USE_THROTTLE`, `PULL_BACK_TO_CLIMB`, `START_LIVES`, `FUEL_BURN`, `MAX_BOMBS`.

## Menu / text sizing
Every label is measured with `lcd.sizeText` and its box is sized from the measured text (smaller fonts are chosen automatically if something would not fit). If `lcd.sizeText` were unavailable it falls back to wide estimates.

## Files
`SCRIPTS/TOOLS/snetty.lua` (v4). Install only that file. Screenshots are in `docs/screenshots/`.

## v4 additions
- **Main menu:** PLAY / PRACTICE / CONTROLS. Scroll to move, ENTER to select. CONTROLS shows every control, the refuel/rearm tip and the level from which guns fire. RTN or ENTER returns to the menu.
- **Gun targets:** the tanks (the targets with a barrel; bunkers do not shoot) start firing at the plane from level 3 (GUNS_FIRE_LEVEL). A gun flashes yellow for about 0.6 s before each shot, then fires a slow glowing bullet aimed with a slight lead. Guns only fire when on screen and within range, and at most 4 bullets are in the air. Fire rate and bullet speed rise a little each level after 3, up to a cap.
- A bullet hit costs a life. In PRACTICE it only flashes the screen edges red.
- After every (re)spawn the plane blinks for 2 s (RESPAWN_INVULN) and cannot be hit, and guns do not fire during that time.
- Settings: GUNS_FIRE_LEVEL, MAX_BULLETS, GUN_RANGE, GUN_INTERVAL, GUN_WARN, GUN_SPEED, GUN_LEVEL_STEP, GUN_LEVEL_MAX, RESPAWN_INVULN.
