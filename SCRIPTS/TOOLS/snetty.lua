---------------------------------------------------------------------------
-- SNETTY'S SKY RAID  -  EdgeTX color-LCD tool script (v4)
-- Side-view biplane bombing game.  Copy to SD card: /SCRIPTS/TOOLS/snetty.lua
-- Launch from: SYS (long press) > Tools.
--
-- TO RENAME THE GAME: change GAME_NAME below AND the toolName line under it.
-- EdgeTX scans only the first 1024 bytes of this file for the menu label, so
-- keep the toolName line near the top and never write the tag markers
-- anywhere else in this file (not even in a comment).
---------------------------------------------------------------------------
local GAME_NAME = "Snetty's Sky Raid"
local toolName = "TNS|Sky Raid|TNE"

------------------------------ CONFIG -------------------------------------
local ROLL_SOURCE     = "ail"  -- aileron/roll stick (Mode 2 right stick left/right)
local ROLL_ENABLED    = true   -- push roll stick hard to either side = half roll (upright <-> inverted)
local ROLL_TRIGGER    = 820    -- (of 1024) deflection that triggers a roll (~80%)
local ROLL_RELEASE    = 300    -- must come back below this (~30%) before it can trigger again
local BOMB_SWITCH     = "sh"   -- source name of bomb button/momentary switch
local BOMB_THRESHOLD  = 600    -- how far (of +-1024) it must move from rest
local FLIP_SWITCH     = "sa"   -- flip/turn-around switch ("" or nil = off)
local FLIP_MOMENTARY  = false  -- false: ANY change of the switch flips
                               -- true : flips when pressed (moved from rest)
local FLIP_THRESHOLD  = 600
local ELEVATOR_SRC    = "ele"  -- elevator stick (Mode 2 = right stick up/down)
local THROTTLE_SRC    = "thr"  -- throttle stick (Mode 2 = left stick up/down)
local USE_THROTTLE    = true   -- throttle stick sets speed (needed to land slow)
local PULL_BACK_TO_CLIMB = true -- true: stick back = nose up (like a real plane)
local START_LIVES     = 3
local MAX_FUEL        = 100
local FUEL_BURN       = 1.5    -- fuel units per second (~65 s per tank)
local MAX_BOMBS       = 10
local HIGH_FILE       = "/SCRIPTS/TOOLS/snetty.dat"
local DIRT_R, DIRT_G, DIRT_B = 150, 78, 28   -- ground colour (brown)

-- flight model
local TURN_RATE   = 2.6   -- max rotation, radians/second (full stick = loop)
local ATT_MAX     = 0.68  -- stick-proportional climb/dive angle (rad) below LOOP_STICK
local LOOP_STICK  = 0.85  -- stick beyond this (of full) = keep rotating (loop)
local FLIP_TIME   = 0.45  -- seconds for the flip animation

-- world layout (columns are STEP px wide; one base every BASE_COLS columns)
local BASE_COLS = 300
local FLAT      = 26           -- runway length in columns
local RAMP      = 6            -- blend columns either side of the runway
local DENS      = 0.68         -- chance that a target slot holds a target

-- gun targets (the tanks with a barrel) shoot back
local GUNS_FIRE_LEVEL = 3      -- tanks start firing at the plane from this level
local MAX_BULLETS     = 4      -- most bullets in the air at once
local GUN_RANGE       = 260    -- px (at 480 wide): guns only fire at a plane this close
local GUN_INTERVAL    = 2.6    -- seconds between shots of one gun at level 3
local GUN_WARN        = 0.6    -- seconds of warning flash before a shot
local GUN_SPEED       = 120    -- bullet speed px/s (at 480 wide) at level 3
local GUN_LEVEL_STEP  = 0.12   -- per level above 3: faster bullets / shorter interval
local GUN_LEVEL_MAX   = 4      -- ...capped after this many levels above 3
local RESPAWN_INVULN  = 2.0    -- seconds of invulnerability after (re)spawn

------------------------------ LOCALS -------------------------------------
local sqrt = math.sqrt
local floor, ceil, sin, cos, abs, min, max, random =
  math.floor, math.ceil, math.sin, math.cos, math.abs, math.min, math.max, math.random
local PI = math.pi
local TWO_PI = PI * 2

local MODE_TITLE, MODE_PLAY, MODE_PAUSE, MODE_CRASH, MODE_OVER, MODE_CONTROLS = 0, 1, 2, 3, 4, 5

local W, H, SC, U, STEP, NC, NR, HUDH, TOPY, BASEH, SLOT
local ready, colorsReady, layoutReady = false, false, false
local S = {}      -- game state
local C = {}      -- colors
local HX = {}     -- HUD layout (measured once)
local FONTS = {}  -- font flags, biggest first
local terC, terH = {}, {}
local NB, NE = 8, 10
local bmX, bmY, bmVX, bmVY, bmOn = {}, {}, {}, {}, {}
local exX, exY, exT, exR = {}, {}, {}, {}
local deadSet, deadRing = {}, {}
local DEAD_MAX = 40
local fcirc
local PC, PS, PSD, PXSC, PPX, PPY, PU = 1, 0, 1, 1, 0, 0, 1  -- plane draw transform
local slotType = 1
local HPX = { 9, -9, 3, 0 }       -- collision points (local x, y), x U
local HPY = { 0, 0, -5, 5 }
local pr_str, pr_font, pr_col, pr_w, pr_h = {}, {}, {}, {}, {}
local blX, blY, blVX, blVY, blOn, blLife = {}, {}, {}, {}, {}, {}
local guK, guT, guW, guF = {}, {}, {}, {}
local NG = 16
local CTL = {}          -- controls screen layout (measured once)
local TITLE_HINT = "Scroll: move   ENTER: select   RTN: exit"
local GUN_LEVEL_TXT = nil

------------------------------ SETUP --------------------------------------
local function setup()
  W = LCD_W or 480
  H = LCD_H or 272
  SC = min(W / 480, H / 272)
  U = SC * 1.5                       -- plane size unit
  STEP = max(4, floor(8 * SC + 0.5))
  NC = ceil(W / STEP) + 2
  NR = NC + 24
  SLOT = floor(75 * SC)
  BASEH = floor(58 * SC)             -- ground height (above bottom) at bases
  HUDH = floor(22 * SC)              -- refined by buildLayout()
  TOPY = HUDH + floor(4 * SC)
  for i = 0, NR - 1 do terC[i] = -1000000000; terH[i] = 0 end
  for i = 1, NB do bmX[i] = 0; bmY[i] = 0; bmVX[i] = 0; bmVY[i] = 0; bmOn[i] = false end
  for i = 1, NE do exX[i] = 0; exY[i] = 0; exT[i] = -1; exR[i] = 0 end
  for i = 1, DEAD_MAX do deadRing[i] = false end
  for i = 1, MAX_BULLETS do blX[i] = 0; blY[i] = 0; blVX[i] = 0; blVY[i] = 0; blOn[i] = false; blLife[i] = 0 end
  for i = 1, NG do guK[i] = false; guT[i] = 0; guW[i] = 0; guF[i] = 0 end
  GUN_LEVEL_TXT = "GUNS FIRE FROM LEVEL " .. GUNS_FIRE_LEVEL
  FONTS[1] = DBLSIZE or 0; FONTS[2] = MIDSIZE or 0; FONTS[3] = 0; FONTS[4] = SMLSIZE or 0
  fcirc = lcd.drawFilledCircle
  ready = true
end

local function buildColors()
  local c = lcd.RGB
  C.sky1 = c(70, 140, 230);   C.sky2 = c(135, 195, 245)
  C.sun = c(255, 235, 120);   C.cloud = c(250, 250, 255)
  C.grass = c(60, 165, 60);   C.dirt = c(DIRT_R, DIRT_G, DIRT_B)
  C.runway = c(80, 80, 88);   C.white = c(245, 245, 245)
  C.hangar = c(175, 175, 185); C.roof = c(170, 60, 50)
  C.dark = c(30, 30, 40);     C.hud = c(20, 25, 45)
  C.red = c(215, 40, 40);     C.dred = c(120, 20, 20)
  C.orange = c(245, 125, 20); C.yellow = c(250, 215, 60)
  C.green = c(70, 210, 90);   C.gray = c(110, 110, 115)
  C.char = c(55, 45, 40);     C.panel = c(15, 20, 40)
  C.fire = c(255, 150, 30);   C.hot = c(255, 240, 120)
  C.smoke = c(70, 70, 75)
  C.bullet = c(255, 245, 170); C.flash = c(255, 255, 255)
  colorsReady = true
end

------------------------------ TEXT MEASURING -----------------------------
-- width,height of text in a pure font flag (no colour). Falls back to a
-- pessimistic estimate if lcd.sizeText is missing.
local function textSize(str, font)
  if lcd.sizeText then
    local w, h = lcd.sizeText(str, font)
    if w and w > 0 then return w, (h and h > 0) and h or 18 end
  end
  local cw, ch = 13, 22
  if font == FONTS[1] and font ~= 0 then cw, ch = 26, 44
  elseif font == FONTS[2] and font ~= 0 then cw, ch = 19, 34
  elseif font == FONTS[4] and font ~= 0 then cw, ch = 11, 17 end
  return #str * cw, ch
end

-- first font (index start..4) in which str is at most maxw wide
local function pickFont(str, maxw, start)
  local w, h
  for i = start, 4 do
    w, h = textSize(str, FONTS[i])
    if w <= maxw then return i, w, h end
  end
  return 4, w, h
end

local function rect(x, y, w, h, col)
  lcd.drawFilledRectangle(floor(x), floor(y), max(1, floor(w)), max(1, floor(h)), col)
end

local function circ(x, y, r, col)
  if fcirc then fcirc(floor(x), floor(y), max(1, floor(r)), col)
  else rect(x - r, y - r, r * 2, r * 2, col) end
end

-- text centred on screen, returns its height
local function ctext(y, str, font, col)
  local w, h = textSize(str, font)
  lcd.drawText(floor((W - w) / 2), floor(y), str, font + col)
  return h
end

-- text with a measured background box (centred horizontally)
local function boxText(y, str, font, col, bg, border, padx, pady)
  local w, h = textSize(str, font)
  local bw, bh = w + 2 * padx, h + 2 * pady
  local bx = floor((W - bw) / 2)
  if border then rect(bx - 2, y - 2, bw + 4, bh + 4, border) end
  rect(bx, y, bw, bh, bg)
  lcd.drawText(bx + padx, floor(y + pady), str, font + col)
  return bh
end

-- generic centred panel from pr_* rows (n rows); every size is measured
local function drawPanel(n, ytop)
  local padx, pady, gap = floor(14 * SC), floor(10 * SC), floor(6 * SC)
  local maxw, toth = 0, 0
  for i = 1, n do
    local w, h = textSize(pr_str[i], pr_font[i])
    pr_w[i] = w; pr_h[i] = h
    if w > maxw then maxw = w end
    toth = toth + h
  end
  toth = toth + gap * (n - 1)
  local bw, bh = maxw + 2 * padx, toth + 2 * pady
  local bx = floor((W - bw) / 2)
  local by = ytop or floor((H - bh) / 2)
  rect(bx - 2, by - 2, bw + 4, bh + 4, C.white)
  rect(bx, by, bw, bh, C.panel)
  local y = by + pady
  for i = 1, n do
    lcd.drawText(floor((W - pr_w[i]) / 2), floor(y), pr_str[i], pr_font[i] + pr_col[i])
    y = y + pr_h[i] + gap
  end
  return by + bh
end

local function buildLayout()
  local f = FONTS[4]
  local sw, th = textSize("SCORE", f)
  local nw = textSize("000000", f)
  local pw = textSize("PRACTICE", f)
  local fw = textSize("F", f)
  local bw = textSize("BOMBS", f)
  local n2 = textSize("00", f)
  local lw = textSize("LV", f)
  local pad, gap, tg = floor(6 * SC), floor(8 * SC), 4
  HUDH = th + 2 * floor(3 * SC)
  TOPY = HUDH + floor(4 * SC)
  HX.ty = floor((HUDH - th) / 2)
  HX.bh = min(HUDH - 4, max(6, floor(10 * SC)))
  HX.by = floor((HUDH - HX.bh) / 2)
  HX.liveW = floor(16 * SC)
  HX.fuelW = floor(46 * SC)
  HX.spdW = floor(34 * SC)
  local fixed = pad + sw + tg + nw + gap + max(START_LIVES * HX.liveW, pw) + gap
              + fw + tg + gap + bw + tg + n2 + gap + lw + tg + n2 + gap + pad
  local over = fixed + HX.fuelW + HX.spdW - W
  if over > 0 then                    -- wide fonts: squeeze the two bars
    local cut = ceil(over / 2)
    HX.fuelW = max(10, HX.fuelW - cut)
    HX.spdW = max(10, HX.spdW - cut)
  end
  local x = pad
  HX.scoreL = x; x = x + sw + tg
  HX.scoreN = x; x = x + nw + gap
  HX.lives = x;  x = x + max(START_LIVES * HX.liveW, pw) + gap
  HX.fuelL = x;  x = x + fw + tg
  HX.fuelB = x;  x = x + HX.fuelW + gap
  HX.bombL = x;  x = x + bw + tg
  HX.bombN = x;  x = x + n2 + gap
  HX.lvL = x;    x = x + lw + tg
  HX.lvN = x;    x = x + n2 + gap
  HX.spdB = x
  layoutReady = true
end

------------------------------ HIGH SCORE ---------------------------------
local function loadHigh()
  S.high = 0
  local ok, f = pcall(io.open, HIGH_FILE, "r")
  if ok and f then
    local ok2, s = pcall(io.read, f, 16)
    pcall(io.close, f)
    if ok2 and s then
      local n = tonumber(string.match(s, "%d+"))
      if n then S.high = n end
    end
  end
end

local function saveHigh()
  local ok, f = pcall(io.open, HIGH_FILE, "w")
  if ok and f then
    pcall(io.write, f, tostring(S.high))
    pcall(io.close, f)
  end
end

local function commitScore()
  if not S.practice and S.score > S.high then
    S.high = S.score
    S.newHigh = true
    saveHigh()
  end
end

------------------------------ TERRAIN ------------------------------------
local function colH(c)
  local p = c % BASE_COLS
  local w
  if p < FLAT then w = 1
  elseif p < FLAT + RAMP then w = 1 - (p - FLAT + 1) / RAMP
  elseif p >= BASE_COLS - RAMP then w = (p - (BASE_COLS - RAMP) + 1) / RAMP
  else w = 0 end
  if w >= 1 then return BASEH end
  local ph = floor(c / BASE_COLS) * 1.7
  local h = BASEH + SC * (30 * sin(c * 0.045 + ph) + 16 * sin(c * 0.13 + ph * 2.1 + 1.3)
                          + 6 * sin(c * 0.31 + ph))
  h = max(floor(24 * SC), h)
  return h * (1 - w) + BASEH * w
end

local function colAt(c)
  local i = c % NR
  if terC[i] ~= c then terC[i] = c; terH[i] = colH(c) end
  return terH[i]
end

-- ground screen-y at world x (interpolated between column centres)
local function groundAt(wx)
  local u = wx / STEP - 0.5
  local c = floor(u)
  local h0 = colAt(c)
  return H - (h0 + (colAt(c + 1) - h0) * (u - c))
end

local function onRunway(wx)
  return (floor(wx / STEP) % BASE_COLS) < FLAT
end

------------------------------ TARGETS (deterministic slots) --------------
-- Target slot k lives at a fixed world x derived from a per-game seed, so
-- targets exist (and stay where they were) whichever way you fly.
local function slotX(k)
  local r = sin(k * 12.9898 + S.seed * 78.233) * 43758.5453
  r = r - floor(r)
  if r >= DENS then return nil end
  local u = r / DENS
  local tx = (k + 0.15 + 0.7 * u) * SLOT
  local p = floor(tx / STEP) % BASE_COLS
  if p < FLAT + RAMP + 3 or p >= BASE_COLS - RAMP - 3 then return nil end
  slotType = (floor(u * 1000) % 3 == 0) and 2 or 1
  return tx
end

local deadPtr = 0
local function markDead(k)
  deadPtr = deadPtr % DEAD_MAX + 1
  local old = deadRing[deadPtr]
  if old then deadSet[old] = nil end
  deadRing[deadPtr] = k
  deadSet[k] = true
end

local function clearDead()
  for i = 1, DEAD_MAX do
    local k = deadRing[i]
    if k then deadSet[k] = nil end
    deadRing[i] = false
  end
end

------------------------------ EXPLOSIONS / BOMBS -------------------------
local function addExplosion(x, y, r)
  for i = 1, NE do
    if exT[i] < 0 then exX[i] = x; exY[i] = y; exT[i] = 0; exR[i] = r; return end
  end
end

local function dropBomb()
  if S.bombs <= 0 or S.bombCool > 0 then return end
  for i = 1, NB do
    if not bmOn[i] then
      bmOn[i] = true
      bmX[i] = S.pwx
      bmY[i] = S.py + 6 * U
      bmVX[i] = S.spd * cos(S.ang) * 0.9
      bmVY[i] = -S.spd * sin(S.ang)
      S.bombs = S.bombs - 1
      S.bombCool = 0.25
      return
    end
  end
end

local function bombImpact(ix, iy)
  addExplosion(ix, iy, 16 * SC)
  local hits = 0
  local reach = 20 * SC
  for k = floor((ix - reach) / SLOT), floor((ix + reach) / SLOT) do
    if not deadSet[k] then
      local tx = slotX(k)
      if tx and abs(tx - ix) < reach then
        markDead(k)
        hits = hits + 1
        S.score = S.score + 100 + 50 * (hits - 1)
        S.kills = S.kills + 1
        addExplosion(tx, groundAt(tx) - 6 * SC, 20 * SC)
      end
    end
  end
  if hits > 0 then S.level = 1 + floor(S.kills / 8) end
end

------------------------------ GUNS / BULLETS -----------------------------
local crash   -- forward declaration (defined under GAME FLOW)
local function clearBullets()
  for i = 1, MAX_BULLETS do blOn[i] = false end
  for i = 1, NG do guK[i] = false end
end

-- gun state slot for target k (creates it with a staggered first-shot timer)
local function gunState(k)
  local free = 0
  for i = 1, NG do
    if guK[i] == k then return i end
    if free == 0 and guK[i] == false then free = i end
  end
  if free == 0 then free = 1 end
  guK[free] = k; guW[free] = 0; guF[free] = 0
  guT[free] = 0.8 + 0.5 * (k % 4)
  return free
end

local function fireBullet(tx, ty, px, py, vx, vy, speed)
  for i = 1, MAX_BULLETS do
    if not blOn[i] then
      local dx, dy = px - tx, py - ty
      local dist = sqrt(dx * dx + dy * dy)
      local t = dist / speed
      if t > 1.5 then t = 1.5 end
      dx = px + vx * t * 0.6 - tx          -- slight lead
      dy = py + vy * t * 0.6 - ty
      local l = sqrt(dx * dx + dy * dy)
      if l < 1 then l = 1 end
      blOn[i] = true
      blX[i] = tx; blY[i] = ty
      blVX[i] = dx / l * speed
      blVY[i] = dy / l * speed
      blLife[i] = 4.0
      return
    end
  end
end

local function bulletHit()
  if S.invuln > 0 then return end
  addExplosion(S.pwx, S.py, 22 * SC)
  if S.practice then
    S.hitFlash = 0.5
  else
    crash()
  end
end

local function updateGuns(dt)
  local lvl = S.level
  local firing = lvl >= GUNS_FIRE_LEVEL
  local step = lvl - GUNS_FIRE_LEVEL
  if step > GUN_LEVEL_MAX then step = GUN_LEVEL_MAX elseif step < 0 then step = 0 end
  local interval = GUN_INTERVAL / (1 + GUN_LEVEL_STEP * step)
  local bspeed = GUN_SPEED * SC * (1 + GUN_LEVEL_STEP * step)
  local cam = S.cam
  local pwx, py = S.pwx, S.py
  local pvx = S.spd * cos(S.ang)
  local pvy = -S.spd * sin(S.ang)
  local canFire = firing and S.invuln <= 0 and not S.onGround

  if firing then
    local range = GUN_RANGE * SC
    for k = floor((cam - 20 * SC) / SLOT), floor((cam + W + 20 * SC) / SLOT) do
      if not deadSet[k] then
        local tx = slotX(k)
        if tx and slotType == 1 then
          local sx = tx - cam
          if sx > 4 and sx < W - 4 then
            local gy = groundAt(tx)
            local dx, dy = pwx - tx, py - (gy - 12 * SC)
            local i = gunState(k)
            if dx * dx + dy * dy < range * range then
              if guW[i] > 0 then
                guW[i] = guW[i] - dt
                if guW[i] <= 0 then
                  guW[i] = 0
                  guT[i] = interval * (0.85 + 0.3 * random())
                  if canFire then
                    guF[i] = 0.12
                    fireBullet(tx + 11 * SC, gy - 12 * SC, pwx, py, pvx, pvy, bspeed)
                  end
                end
              else
                guT[i] = guT[i] - dt
                if guT[i] <= 0 then
                  if canFire then guW[i] = GUN_WARN else guT[i] = 0.3 end
                end
              end
            else
              guW[i] = 0
            end
            if guF[i] > 0 then guF[i] = guF[i] - dt end
          end
        end
      end
    end
  end

  -- bullets
  local hitR = 9 * U
  for i = 1, MAX_BULLETS do
    if blOn[i] then
      local x = blX[i] + blVX[i] * dt
      local y = blY[i] + blVY[i] * dt
      blX[i] = x; blY[i] = y
      blLife[i] = blLife[i] - dt
      if blLife[i] <= 0 or x < cam - 30 or x > cam + W + 30 or y < -30 or y > H + 30
         or y >= groundAt(x) then
        blOn[i] = false
      elseif S.mode == MODE_PLAY then
        local ddx, ddy = x - pwx, y - py
        if ddx * ddx + ddy * ddy < hitR * hitR then
          blOn[i] = false
          bulletHit()
          if S.mode ~= MODE_PLAY then return end
        end
      end
    end
  end
end

------------------------------ GAME FLOW ----------------------------------
local function placeAtBase(seg)
  local startX = seg * BASE_COLS * STEP
  S.pwx = startX + 44 * SC
  S.px = floor(W * 0.27)
  S.dirTar = 1
  S.cam = S.pwx - S.px
  S.py = groundAt(S.pwx) - 5 * U
  S.ang = 0
  S.side = 1
  S.flipT = 0
  S.flipKind = 0
  S.spd = 100 * SC
  S.vy = 0
  S.fuel = MAX_FUEL
  S.bombs = MAX_BOMBS
  S.msg = 0
  S.onGround = true
  S.invuln = RESPAWN_INVULN
  S.hitFlash = 0
  for i = 1, NB do bmOn[i] = false end
  clearBullets()
end

local function flipSwitchOn()
  return FLIP_SWITCH and FLIP_SWITCH ~= "" and FLIP_SWITCH ~= BOMB_SWITCH
end

local function startGame(practice)
  S.practice = practice
  S.score = 0
  S.kills = 0
  S.level = 1
  S.lives = START_LIVES
  S.newHigh = false
  S.bombCool = 0
  S.rearm = 0
  S.sf = 1
  S.deadT = 0
  S.guard = 0.4
  S.frame = 0
  S.bombWas = false
  S.enterBomb = false
  S.flipReq = false
  S.resume = MODE_PLAY
  S.seed = random(0, 9999)
  clearDead()
  for i = 1, NE do exT[i] = -1 end
  placeAtBase(1)
  S.bombRest = tonumber(getValue(BOMB_SWITCH)) or 0
  if flipSwitchOn() then
    S.flipRest = tonumber(getValue(FLIP_SWITCH)) or 0
    S.flipLast = S.flipRest
  end
  S.flipWas = false
  S.rollReq = false
  S.rollArmed = (not ROLL_ENABLED) or (abs(tonumber(getValue(ROLL_SOURCE)) or 0) < ROLL_RELEASE)
  S.mode = MODE_PLAY
end

crash = function()
  addExplosion(S.pwx, S.py, 34 * SC)
  addExplosion(S.pwx - 8 * SC, S.py + 4 * SC, 22 * SC)
  if not S.practice then S.lives = S.lives - 1 end
  S.mode = MODE_CRASH
  S.msg = 0
  S.deadT = 0
end

local function respawnOrOver()
  if not S.practice and S.lives <= 0 then
    commitScore()
    S.goScore = "SCORE  " .. S.score
    S.goHigh = (S.newHigh and "NEW HIGH SCORE!") or ("HIGH SCORE  " .. S.high)
    S.mode = MODE_OVER
    return
  end
  placeAtBase(floor(S.pwx / (BASE_COLS * STEP)))
  S.mode = MODE_PLAY
  S.bombRest = tonumber(getValue(BOMB_SWITCH)) or S.bombRest
end

------------------------------ FLIP ---------------------------------------
local function normAng(a)
  if a > PI then return a - TWO_PI elseif a <= -PI then return a + TWO_PI end
  return a
end

local function startFlip()
  if S.flipT > 0 then return end
  -- upside down: half-roll to upright. Upright: turn around (mirror).
  S.flipKind = (S.side * cos(S.ang) < 0) and 1 or 2
  S.flipT = 0.0001
end

local function applyFlip()
  if S.flipKind == 1 then
    S.side = -S.side
  else
    S.ang = normAng(PI - S.ang)
    S.side = -S.side
  end
end

------------------------------ UPDATE -------------------------------------
local function updateEffects(dt)
  for i = 1, NE do
    if exT[i] >= 0 then
      exT[i] = exT[i] + dt
      if exT[i] > 0.75 then exT[i] = -1 end
    end
  end
end

local function updateBombs(dt)
  local cam = S.cam
  for i = 1, NB do
    if bmOn[i] then
      local x = bmX[i] + bmVX[i] * dt
      local y = bmY[i] + bmVY[i] * dt
      bmVY[i] = bmVY[i] + 280 * SC * dt
      bmVX[i] = bmVX[i] - bmVX[i] * 0.5 * dt
      bmX[i] = x; bmY[i] = y
      local gy = groundAt(x)
      if y >= gy then
        bmOn[i] = false
        bombImpact(x, gy)
      elseif x < cam - 60 * SC or x > cam + W + 60 * SC or y > H + 20 then
        bmOn[i] = false
      end
    end
  end
end

local function updatePlay(dt)
  S.frame = S.frame + 1
  if S.bombCool > 0 then S.bombCool = S.bombCool - dt end
  if S.invuln > 0 then S.invuln = S.invuln - dt end
  if S.hitFlash > 0 then S.hitFlash = S.hitFlash - dt end
  local lvl = min(1.5, 1 + 0.07 * (S.level - 1))
  local sf = 1
  if USE_THROTTLE then sf = 0.55 + 0.9 * (S.thr + 1024) / 2048 end
  S.sf = sf
  local vt = 100 * SC * sf * lvl

  -- flip / roll requests (SA, scroll = turnaround/flip; roll stick = half roll)
  if S.flipReq then S.flipReq = false; startFlip() end
  if S.rollReq then
    S.rollReq = false
    if S.flipT <= 0 then S.flipKind = 1; S.flipT = 0.0001 end
  end
  if S.flipT > 0 then
    local t0 = S.flipT
    S.flipT = t0 + dt / FLIP_TIME
    if t0 < 0.5 and S.flipT >= 0.5 then applyFlip() end
    if S.flipT >= 1 then S.flipT = 0 end
  end

  -- elevator: +cmd = pull toward the plane's top (nose up when upright)
  local cmd = S.ele / 1024
  if PULL_BACK_TO_CLIMB then cmd = -cmd end
  if abs(cmd) < 0.06 then cmd = 0 end
  if cmd > 1 then cmd = 1 elseif cmd < -1 then cmd = -1 end

  local a = S.ang
  local side = S.side
  local base = floor(a / PI + 0.5) * PI          -- nearest level heading
  local target
  if not S.practice and S.fuel <= 0 then
    target = base - 0.5 * cos(base)              -- engine out: glide down
  elseif cmd > LOOP_STICK or cmd < -LOOP_STICK then
    target = a + side * (cmd > 0 and 3 or -3)     -- keep rotating (loop)
  else
    target = base + side * cmd * ATT_MAX          -- stick = pitch attitude
  end
  local d = (target - a) * 6
  if d > TURN_RATE then d = TURN_RATE elseif d < -TURN_RATE then d = -TURN_RATE end
  a = normAng(a + d * dt)
  S.ang = a
  local sa, ca = sin(a), cos(a)

  -- speed: relaxes to throttle speed, climbing bleeds speed, diving adds
  local sp = S.spd + ((vt - S.spd) * 1.2 - 70 * SC * sa) * dt
  if sp < vt * 0.4 then sp = vt * 0.4 elseif sp > vt * 1.9 then sp = vt * 1.9 end
  S.spd = sp
  S.pwx = S.pwx + sp * ca * dt
  S.py = S.py - sp * sa * dt
  S.vy = -sp * sa

  -- camera: plane sits at the back of the screen, looking ahead
  if ca > 0.35 then S.dirTar = 1 elseif ca < -0.35 then S.dirTar = -1 end
  local tpx = (S.dirTar > 0) and floor(W * 0.27) or floor(W * 0.73)
  local k = 2.5 * dt
  if k > 1 then k = 1 end
  S.px = S.px + (tpx - S.px) * k
  S.cam = S.pwx - S.px

  -- ground contact (small hit-points, so loops near terrain stay fair)
  local pwx, py = S.pwx, S.py
  local sd = S.side
  local hit = false
  for i = 1, 4 do
    local lx, ly = HPX[i], HPY[i]
    local dx = (lx * ca - ly * sd * sa) * U
    local dy = (-lx * sa - ly * sd * ca) * U
    if py + dy >= groundAt(pwx + dx) then hit = true; break end
  end
  S.onGround = false
  if hit then
    if sd * ca > 0.85 and sa > -0.34 and sa < 0.6
       and onRunway(pwx - 12 * U) and onRunway(pwx + 12 * U) then
      S.py = groundAt(pwx) - 5 * U              -- rolling on the runway
      if sa < 0 then S.ang = base end
      S.vy = 0
      S.onGround = true
    else
      crash()
      return
    end
  end
  if S.py - 6 * U < TOPY then crash(); return end

  -- fuel burn
  if not S.practice and S.fuel > 0 then
    S.fuel = S.fuel - FUEL_BURN * dt
    if S.fuel < 0 then S.fuel = 0 end
  end

  -- refuel / rearm: upright, level, low and slow over the base runway
  S.msg = 0
  if onRunway(pwx) and sd * ca > 0.7 and abs(sa) < 0.45 then
    local alt = groundAt(pwx) - (S.py + 5 * U)
    if alt < 30 * SC then
      if sf <= 0.85 then
        S.msg = 1
        if S.fuel < MAX_FUEL then S.fuel = min(MAX_FUEL, S.fuel + 35 * dt) end
        if S.bombs < MAX_BOMBS then
          S.rearm = S.rearm + dt
          if S.rearm >= 0.3 then S.rearm = 0; S.bombs = S.bombs + 1 end
        end
      else
        S.msg = 2
      end
    end
  end
  if S.msg == 0 and not S.practice then
    if S.fuel <= 0 then S.msg = 4 elseif S.fuel < 20 then S.msg = 3 end
  end

  -- bombs: switch edge (relative to resting value) + ENTER fallback
  local down = abs(S.bombV - S.bombRest) > BOMB_THRESHOLD
  if (down and not S.bombWas) or S.enterBomb then dropBomb() end
  S.bombWas = down
  S.enterBomb = false

  updateBombs(dt)
  updateGuns(dt)
  updateEffects(dt)
end

------------------------------ DRAWING ------------------------------------
local function drawBackdrop()
  local cam = S.cam
  rect(0, 0, W, H * 0.6, C.sky1)
  rect(0, H * 0.6, W, H * 0.4 + 1, C.sky2)
  circ(W * 0.82, H * 0.2, 16 * SC, C.sun)
  local span = W + 140
  for i = 0, 3 do
    local x = ((i * 197 + 60 - cam * 0.2) % span) - 70
    local y = H * (0.18 + 0.1 * (i % 3)) + HUDH * 0.3
    rect(x, y, 56 * SC, 9 * SC, C.cloud)
    rect(x + 10 * SC, y - 6 * SC, 32 * SC, 8 * SC, C.cloud)
  end
end

local function drawTerrain()
  local cam = S.cam
  local c0 = floor(cam / STEP)
  local xo = c0 * STEP - cam
  local gh = max(2, floor(5 * SC))
  for i = 0, NC do
    local c = c0 + i
    local gy = H - floor(colAt(c))
    local x = floor(xo + i * STEP)
    rect(x, gy, STEP + 1, gh, C.grass)
    rect(x, gy + gh, STEP + 1, H - gy - gh, C.dirt)
  end
  local segW = BASE_COLS * STEP
  local seg0 = floor(cam / segW)
  local seg1 = floor((cam + W) / segW)
  for seg = seg0, seg1 do
    local bx = seg * segW - cam
    local rw = FLAT * STEP
    if bx + rw > 0 and bx < W then
      local gy = H - BASEH
      rect(bx, gy, rw, 4 * SC, C.runway)
      local dash = floor(26 * SC)
      for dd = 8, rw - 20, dash do
        rect(bx + dd, gy + 1, 12 * SC, 1.5 * SC, C.white)
      end
      local hx = bx + rw - 60 * SC
      rect(hx, gy - 24 * SC, 52 * SC, 24 * SC, C.hangar)
      rect(hx - 3 * SC, gy - 29 * SC, 58 * SC, 6 * SC, C.roof)
      rect(hx + 16 * SC, gy - 15 * SC, 20 * SC, 15 * SC, C.dark)
      lcd.drawLine(floor(bx + 14 * SC), floor(gy), floor(bx + 14 * SC), floor(gy - 26 * SC), SOLID, C.dark)
      rect(bx + 14 * SC, gy - 26 * SC, 14 * SC, 5 * SC, C.orange)
      rect(bx + 24 * SC, gy - 26 * SC, 4 * SC, 5 * SC, C.white)
    end
  end
end

local function drawTargets()
  local cam = S.cam
  for k = floor((cam - 30 * SC) / SLOT), floor((cam + W + 30 * SC) / SLOT) do
    local tx = slotX(k)
    if tx then
      local sx = tx - cam
      local gy = groundAt(tx)
      if deadSet[k] then
        rect(sx - 9 * SC, gy - 4 * SC, 18 * SC, 4 * SC, C.char)
        rect(sx - 4 * SC, gy - 8 * SC, 6 * SC, 4 * SC, C.char)
      elseif slotType == 1 then          -- tank
        rect(sx - 10 * SC, gy - 4 * SC, 20 * SC, 4 * SC, C.dark)
        rect(sx - 8 * SC, gy - 9 * SC, 16 * SC, 6 * SC, C.red)
        rect(sx - 4 * SC, gy - 13 * SC, 9 * SC, 5 * SC, C.dred)
        rect(sx + 4 * SC, gy - 12 * SC, 9 * SC, 2 * SC, C.dark)
      else                               -- bunker w/ flag
        rect(sx - 10 * SC, gy - 12 * SC, 20 * SC, 12 * SC, C.red)
        rect(sx - 10 * SC, gy - 14 * SC, 20 * SC, 3 * SC, C.dred)
        rect(sx - 3 * SC, gy - 7 * SC, 6 * SC, 7 * SC, C.dark)
        rect(sx + 6 * SC, gy - 22 * SC, 1.5 * SC, 8 * SC, C.dark)
        rect(sx + 7 * SC, gy - 22 * SC, 6 * SC, 4 * SC, C.red)
      end
    end
  end
end

local function drawGuns()
  if S.level < GUNS_FIRE_LEVEL then return end
  local cam = S.cam
  for k = floor((cam - 30 * SC) / SLOT), floor((cam + W + 30 * SC) / SLOT) do
    if not deadSet[k] then
      local tx = slotX(k)
      if tx and slotType == 1 then
        local sx = tx - cam
        if sx > -30 and sx < W + 30 then
          local gy = groundAt(tx)
          for i = 1, NG do
            if guK[i] == k then
              if guW[i] > 0 and S.frame % 6 < 3 then
                circ(sx + 12 * SC, gy - 13 * SC, 4 * SC, C.yellow)
              elseif guF[i] > 0 then
                circ(sx + 13 * SC, gy - 12 * SC, 6 * SC, C.flash)
                circ(sx + 13 * SC, gy - 12 * SC, 3 * SC, C.fire)
              end
              break
            end
          end
        end
      end
    end
  end
end

local function drawBullets()
  local cam = S.cam
  for i = 1, MAX_BULLETS do
    if blOn[i] then
      local x = blX[i] - cam
      circ(x, blY[i], 3 * SC, C.bullet)
      circ(x - blVX[i] * 0.03, blY[i] - blVY[i] * 0.03, 1.5 * SC, C.orange)
    end
  end
end

local function drawBombs()
  local cam = S.cam
  for i = 1, NB do
    if bmOn[i] then
      local x = bmX[i] - cam
      rect(x - 2 * SC, bmY[i] - 3 * SC, 5 * SC, 7 * SC, C.dark)
      rect(x - 3 * SC, bmY[i] - 4 * SC, 7 * SC, 2 * SC, C.gray)
    end
  end
end

local function drawExplosions()
  local cam = S.cam
  for i = 1, NE do
    local t = exT[i]
    if t >= 0 then
      local x = exX[i] - cam
      local r = exR[i] * (0.35 + 0.65 * t / 0.5)
      if r > exR[i] then r = exR[i] end
      if t < 0.5 then
        circ(x, exY[i], r, C.fire)
        circ(x, exY[i], r * 0.6, C.hot)
      else
        circ(x, exY[i] - (t - 0.5) * 30, r * 0.7, C.smoke)
      end
    end
  end
end

local function pline(x1, y1, x2, y2, col)
  lcd.drawLine(floor(PPX + (x1 * PC - y1 * PSD * PS) * PU * PXSC),
               floor(PPY - (x1 * PS + y1 * PSD * PC) * PU),
               floor(PPX + (x2 * PC - y2 * PSD * PS) * PU * PXSC),
               floor(PPY - (x2 * PS + y2 * PSD * PC) * PU),
               SOLID, col)
end

-- plane at screen (x,y), nose angle ang (any angle), side = +1 normal / -1
-- mirrored (up side flipped); xs/ys squash factors used by the flip animation
local function drawPlane(x, y, ang, side, xs, ys, frame)
  PC = cos(ang); PS = sin(ang); PSD = side * ys; PXSC = xs
  PPX = x; PPY = y; PU = U
  for ly = -2, 2 do pline(-12, ly, 11, ly, C.orange) end
  pline(11, -1, 13, -1, C.dark); pline(11, 0, 13, 0, C.dark); pline(11, 1, 13, 1, C.dark)
  pline(-12, 2, -15, 7, C.dred); pline(-13, 2, -16, 7, C.dred)
  pline(-14, 0, -10, 0, C.dred)
  pline(-2, -2, -2, 5, C.dark); pline(5, -2, 5, 5, C.dark)
  pline(3, -3, 3, -5, C.dark); pline(4, -3, 4, -5, C.dark)
  for ly = -4, -2 do pline(-5, ly, 8, ly, C.yellow) end
  for ly = 5, 7 do pline(-5, ly, 8, ly, C.yellow) end
  pline(0, 3, 2, 3, C.dark); pline(0, 4, 2, 4, C.dark)
  if frame % 2 == 0 then pline(13, -6, 13, 6, C.white) else pline(13, -4, 13, 4, C.white) end
end

local function drawPlayerPlane()
  local xs, ys = 1, 1
  if S.flipT > 0 then
    local c = abs(cos(PI * S.flipT))
    if c < 0.08 then c = 0.08 end
    if S.flipKind == 1 then ys = c else xs = c end
  end
  drawPlane(S.px, S.py, S.ang, S.side, xs, ys, S.frame)
end

local function drawHud()
  rect(0, 0, W, HUDH, C.hud)
  local f = FONTS[4]
  local fw = f + C.white
  local ty = HX.ty
  lcd.drawText(HX.scoreL, ty, "SCORE", fw)
  lcd.drawNumber(HX.scoreN, ty, S.score, fw)
  if S.practice then
    lcd.drawText(HX.lives, ty, "PRACTICE", f + C.yellow)
  else
    for i = 1, S.lives do
      local x = HX.lives + (i - 1) * HX.liveW
      local cy = floor(HUDH / 2)
      rect(x, cy - 2 * SC, 11 * SC, 4 * SC, C.orange)
      rect(x + 1 * SC, cy - 5 * SC, 9 * SC, 2 * SC, C.yellow)
      rect(x + 1 * SC, cy + 3 * SC, 9 * SC, 2 * SC, C.yellow)
    end
  end
  lcd.drawText(HX.fuelL, ty, "F", fw)
  rect(HX.fuelB, HX.by, HX.fuelW, HX.bh, C.dark)
  local frac = S.fuel / MAX_FUEL
  if S.practice then frac = 1 end
  local fc = C.green
  if frac < 0.25 then fc = C.red elseif frac < 0.5 then fc = C.yellow end
  rect(HX.fuelB, HX.by, HX.fuelW * frac, HX.bh, fc)
  lcd.drawText(HX.bombL, ty, "BOMBS", fw)
  lcd.drawNumber(HX.bombN, ty, S.bombs, (S.bombs == 0) and (f + C.red) or fw)
  lcd.drawText(HX.lvL, ty, "LV", fw)
  lcd.drawNumber(HX.lvN, ty, S.level, fw)
  rect(HX.spdB, HX.by, HX.spdW, HX.bh, C.dark)
  rect(HX.spdB, HX.by, HX.spdW * (S.sf - 0.5), HX.bh, C.hot)
  rect(HX.spdB + HX.spdW * 0.35, HX.by - 2, 1, HX.bh + 4, C.white)
  local m = S.msg
  local y = HUDH + 4 * SC
  if m == 1 then ctext(y, "REFUEL + REARM", f, C.green)
  elseif m == 2 then ctext(y, "SLOW DOWN TO REFUEL", f, C.yellow)
  elseif m == 3 and S.frame % 24 < 14 then ctext(y, "LOW FUEL - RETURN TO BASE", f, C.red)
  elseif m == 4 then
    local i = pickFont("OUT OF FUEL", W - 20, 2)
    ctext(y, "OUT OF FUEL", FONTS[i], C.red)
  end
end

local function drawScene(showPlane)
  drawBackdrop()
  drawTerrain()
  drawTargets()
  drawBombs()
  drawGuns()
  drawBullets()
  if showPlane then
    local blink = S.invuln > 0 and S.frame % 8 < 3
    if not blink then drawPlayerPlane() end
  end
  drawExplosions()
  if S.hitFlash and S.hitFlash > 0 then
    rect(0, HUDH, W, 3, C.red); rect(0, H - 3, W, 3, C.red)
  end
  drawHud()
end

-- ---- title screen: everything measured; retries with smaller fonts -------
local function titleBody(start, draw)
  local m = floor(4 * SC)
  local padx, pady = floor(12 * SC), floor(4 * SC)
  local y = m
  local fi, w, h = pickFont(GAME_NAME, W - 2 * m - 2 * padx - 6, start)
  if draw then boxText(y, GAME_NAME, FONTS[fi], C.yellow, C.panel, C.white, padx, pady) end
  y = y + h + 2 * pady + m + 2
  local f2, wP, hP = pickFont("PRACTICE", floor(W * 0.6), start)
  local fs = FONTS[4]
  local sub = "unlimited lives + fuel"
  local wS, hS = textSize(sub, fs)
  if wS > floor(W * 0.7) then sub = "no limits"; wS, hS = textSize(sub, fs) end
  local iw = max(wP, wS) + 2 * padx
  local x0 = floor((W - iw) / 2)
  for i = 1, 3 do
    local ih = hP + 2 * pady + ((i == 2) and (hS + 2) or 0)
    if draw then
      local sel = (S.sel == i)
      rect(x0 - 2, y - 2, iw + 4, ih + 4, C.white)
      rect(x0, y, iw, ih, sel and C.orange or C.panel)
      local label = (i == 1) and "PLAY" or ((i == 2) and "PRACTICE" or "CONTROLS")
      local lw = textSize(label, FONTS[f2])
      lcd.drawText(floor((W - lw) / 2), y + pady, label, FONTS[f2] + (sel and C.dark or C.white))
      if i == 2 then
        lcd.drawText(floor((W - wS) / 2), y + pady + hP + 2, sub, fs + (sel and C.dark or C.yellow))
      end
    end
    y = y + ih + m + 2
  end
  -- high score + hint, each in its own measured box
  local hs = S.hsStr
  local _, th = textSize(hs, fs)
  if draw then boxText(y, hs, fs, C.white, C.panel, nil, padx, 2) end
  y = y + th + 4 + m
  local w1 = textSize(TITLE_HINT, fs)
  if w1 <= W - 2 * m - 2 * padx then
    if draw then boxText(y, TITLE_HINT, fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 4
  else
    if draw then boxText(y, "Scroll: move   ENTER: select", fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 4 + 2
    if draw then boxText(y, "RTN: exit", fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 4
  end
  return y
end

local function drawTitle()
  drawBackdrop()
  drawTerrain()
  local a = sin(S.t * 1.3) * 0.15
  drawPlane(floor(W * 0.86), floor(H * 0.5 + sin(S.t * 1.3) * 8 * SC), a, 1, 1, 1, floor(S.t * 20))
  local start = 2
  while start < 4 and titleBody(start, false) > H - 4 do start = start + 1 end
  titleBody(start, true)
end

-- ---- controls screen: strings are constants; layout measured once --------
local CTL_L = { "Elevator", "Throttle", "Roll stick hard", "SH or ENTER", "SA or scroll wheel", "ENTER (long)", "RTN" }
local CTL_R = { "pitch / loops", "speed", "invert / back upright", "drop bomb",
                "turn around", "pause", "back / exit" }
local CTL_REFUEL = "Refuel/rearm: fly low + slow over a runway"
local CTL_BACK = "RTN or ENTER: back to menu"

local function buildControls()
  local m = floor(4 * SC)
  local fs = FONTS[4]
  local n = #CTL_L
  CTL.n = n
  local lw, rw, lh = 0, 0, 0
  for i = 1, n do
    local a, h = textSize(CTL_L[i], fs)
    local b = textSize(CTL_R[i], fs)
    if a > lw then lw = a end
    if b > rw then rw = b end
    if h > lh then lh = h end
  end
  local gap = floor(10 * SC)
  CTL.font = fs
  CTL.two = false
  if lw + gap + rw > W - 4 * m then
    CTL.two = true
    for i = 1, n do CTL[i] = CTL_L[i] .. ": " .. CTL_R[i] end
  end
  local total = lw + gap + rw
  CTL.lx = floor((W - total) / 2) + lw
  CTL.rx = CTL.lx + gap
  local tw, tH = textSize("CONTROLS", FONTS[2])
  CTL.titleFont = FONTS[2]
  if tw > W - 40 then CTL.titleFont = fs; _, tH = textSize("CONTROLS", fs) end
  CTL.titleH = tH
  CTL.lh = lh; CTL.rowGap = 2
  CTL.y0 = m
end

local function drawControls()
  drawBackdrop()
  drawTerrain()
  local m = floor(4 * SC)
  rect(m - 2, m - 2, W - 2 * m + 4, H - 2 * m + 4, C.white)
  rect(m, m, W - 2 * m, H - 2 * m, C.panel)
  local y = CTL.y0
  ctext(y, "CONTROLS", CTL.titleFont, C.yellow)
  y = y + CTL.titleH + 6
  local fs = CTL.font
  local lh = CTL.lh
  for i = 1, CTL.n do
    if CTL.two then
      ctext(y, CTL[i], fs, C.white)
    else
      local w = textSize(CTL_L[i], fs)
      lcd.drawText(CTL.lx - w, floor(y), CTL_L[i], fs + C.yellow)
      lcd.drawText(CTL.rx, floor(y), CTL_R[i], fs + C.white)
    end
    y = y + lh + CTL.rowGap
  end
  y = y + 3
  ctext(y, CTL_REFUEL, fs, C.green)
  y = y + lh + 3
  ctext(y, GUN_LEVEL_TXT, fs, C.orange)
  y = y + lh + 4
  ctext(y, CTL_BACK, fs, C.white)
end

------------------------------ INPUT --------------------------------------
local function readInputs()
  S.ele = tonumber(getValue(ELEVATOR_SRC)) or 0
  S.thr = USE_THROTTLE and (tonumber(getValue(THROTTLE_SRC)) or 0) or 0
  S.bombV = tonumber(getValue(BOMB_SWITCH)) or 0
  if ROLL_ENABLED then
    local a = tonumber(getValue(ROLL_SOURCE)) or 0
    local m = abs(a)
    if S.rollArmed then
      if m > ROLL_TRIGGER then S.rollArmed = false; S.rollReq = true end
    elseif m < ROLL_RELEASE then
      S.rollArmed = true
    end
  end
  if flipSwitchOn() then
    local v = tonumber(getValue(FLIP_SWITCH)) or 0
    if FLIP_MOMENTARY then
      local moved = abs(v - S.flipRest) > FLIP_THRESHOLD
      if moved and not S.flipWas then S.flipReq = true end
      S.flipWas = moved
    elseif abs(v - S.flipLast) > FLIP_THRESHOLD then
      S.flipLast = v
      S.flipReq = true
    end
  end
end

local function exitTool()
  if S.mode ~= MODE_TITLE then commitScore() end
  return 1
end

local function isScroll(event)
  return event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_PREV
      or event == EVT_VIRTUAL_INC or event == EVT_VIRTUAL_DEC
      or event == EVT_ROT_LEFT or event == EVT_ROT_RIGHT
end

------------------------------ TOOL ENTRY POINTS --------------------------
local function init()
  if not ready then setup() end
  math.randomseed(getTime())
  S.mode = MODE_TITLE
  S.sel = 1
  S.t = 0
  S.cam = BASE_COLS * STEP + 400
  S.py = H * 0.4
  S.seed = 1
  S.px = floor(W * 0.27); S.pwx = S.cam + S.px
  S.ang = 0; S.side = 1; S.flipT = 0; S.flipKind = 0; S.dirTar = 1
  S.frame = 0
  S.score = 0; S.lives = START_LIVES; S.fuel = MAX_FUEL; S.bombs = MAX_BOMBS
  S.level = 1; S.sf = 1; S.msg = 0; S.practice = false; S.bombRest = 0
  S.bombWas = false; S.enterBomb = false; S.guard = 0; S.resume = MODE_PLAY
  S.flipReq = false; S.rollReq = false; S.rollArmed = true; S.invuln = 0; S.hitFlash = 0; S.flipRest = 0; S.flipLast = 0; S.flipWas = false
  S.ele = 0; S.thr = 0; S.bombV = 0; S.spd = 100
  S.last = getTime()
  loadHigh()
  S.hsStr = "HIGH SCORE  " .. S.high
end

local function run(event, touchState)
  if not ready then init() end
  if not colorsReady then buildColors() end
  if not layoutReady then buildLayout(); buildControls() end

  local now = getTime()
  local dt = (now - S.last) * 0.01
  S.last = now
  if dt > 0.12 then dt = 0.12 end
  if dt < 0 then dt = 0 end
  local mode = S.mode

  if mode == MODE_TITLE then
    S.t = S.t + dt
    S.cam = S.cam + 70 * SC * dt
    S.frame = S.frame + 1
    if isScroll(event) then
      local d = (event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_DEC or event == EVT_ROT_LEFT) and -1 or 1
      S.sel = (S.sel - 1 + d) % 3 + 1
    elseif event == EVT_VIRTUAL_ENTER then
      if S.sel == 3 then S.mode = MODE_CONTROLS else startGame(S.sel == 2) end
      return 0
    elseif event == EVT_VIRTUAL_EXIT then
      return exitTool()
    end
    drawTitle()
    return 0
  end

  if mode == MODE_CONTROLS then
    if event == EVT_VIRTUAL_EXIT or event == EVT_VIRTUAL_ENTER then S.mode = MODE_TITLE end
    drawControls()
    return 0
  end

  if mode == MODE_PLAY then
    if event == EVT_VIRTUAL_ENTER_LONG or event == EVT_VIRTUAL_EXIT then
      S.mode = MODE_PAUSE; S.guard = 0.5; S.resume = MODE_PLAY
    elseif event == EVT_VIRTUAL_ENTER and S.guard <= 0 then
      S.enterBomb = true
    elseif isScroll(event) then
      S.flipReq = true
    end
    if S.guard > 0 then S.guard = S.guard - dt end
    if S.mode == MODE_PLAY then
      readInputs()
      local steps = 1
      local sdt = dt
      if dt > 0.05 then steps = 2; sdt = dt * 0.5 end
      for _ = 1, steps do
        if S.mode == MODE_PLAY then updatePlay(sdt) end
      end
    end
    drawScene(true)
    return 0
  end

  if mode == MODE_PAUSE then
    S.guard = S.guard - dt
    if event == EVT_VIRTUAL_ENTER_LONG and S.guard <= 0 then
      S.mode = S.resume; S.guard = 0.4
      S.bombWas = true
    elseif event == EVT_VIRTUAL_EXIT and S.guard <= 0 then
      return exitTool()
    end
    drawScene(S.resume == MODE_PLAY)
    if S.mode == MODE_PAUSE then
      local f = pickFont("PAUSED", W - 40, 1)
      pr_str[1] = "PAUSED"; pr_font[1] = FONTS[f]; pr_col[1] = C.yellow
      pr_str[2] = "ENTER (long): resume"; pr_font[2] = FONTS[4]; pr_col[2] = C.white
      pr_str[3] = "RTN: exit tool"; pr_font[3] = FONTS[4]; pr_col[3] = C.white
      drawPanel(3, nil)
    end
    return 0
  end

  if mode == MODE_CRASH then
    S.deadT = S.deadT + dt
    S.frame = S.frame + 1
    updateEffects(dt)
    updateBombs(dt)
    if event == EVT_VIRTUAL_EXIT then S.mode = MODE_PAUSE; S.guard = 0.5; S.resume = MODE_CRASH end
    drawScene(false)
    if S.mode == MODE_CRASH and S.deadT > 1.5 then respawnOrOver() end
    return 0
  end

  -- MODE_OVER
  if event == EVT_VIRTUAL_ENTER then
    S.mode = MODE_TITLE
    S.hsStr = "HIGH SCORE  " .. S.high
  elseif event == EVT_VIRTUAL_EXIT then
    return 1
  end
  drawScene(false)
  local fi = pickFont("GAME OVER", W - 40, 1)
  pr_str[1] = "GAME OVER"; pr_font[1] = FONTS[fi]; pr_col[1] = C.red
  local f2 = pickFont(S.goScore, W - 60, 2)
  pr_str[2] = S.goScore; pr_font[2] = FONTS[f2]; pr_col[2] = C.white
  pr_str[3] = S.goHigh; pr_font[3] = FONTS[4]; pr_col[3] = C.yellow
  pr_str[4] = "ENTER: title    RTN: exit"; pr_font[4] = FONTS[4]; pr_col[4] = C.white
  drawPanel(4, nil)
  return 0
end

return { init = init, run = run }
