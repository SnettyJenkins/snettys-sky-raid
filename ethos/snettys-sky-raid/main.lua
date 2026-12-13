---------------------------------------------------------------------------
-- SNETTY'S SKY RAID  -  FrSky ETHOS Lua system tool
-- Side-view biplane bombing game, ported from the EdgeTX tool.
--
-- Install: copy this folder to the SD card as /scripts/snettys-sky-raid/
--          (main.lua and icon.png together). Restart the radio, then open
--          System > Tools > Sky Raid.
--
-- High score file: /scripts/snettys-sky-raid/snetty.dat
-- Gameplay matches the EdgeTX script (loops, half-rolls, turn-arounds,
-- bombs, fuel, runway rearm, flak from level 3, practice mode).
---------------------------------------------------------------------------
local GAME_NAME = "Snetty's Sky Raid"

------------------------------ CONFIG -------------------------------------
local ROLL_ENABLED    = true
local ROLL_TRIGGER    = 820    -- of +-1024; hard roll-stick throw
local ROLL_RELEASE    = 300    -- must return below this before another roll
local BOMB_THRESHOLD  = 600
local FLIP_MOMENTARY  = false  -- false: any SA change turns around
local FLIP_THRESHOLD  = 600
local USE_THROTTLE    = true
local PULL_BACK_TO_CLIMB = true -- stick back (negative elevator) = nose up
local START_LIVES     = 3
local MAX_FUEL        = 100
local FUEL_BURN       = 1.5
local MAX_BOMBS       = 10

local TURN_RATE   = 2.6
local ATT_MAX     = 0.68
local LOOP_STICK  = 0.85
local FLIP_TIME   = 0.45

local BASE_COLS = 300
local FLAT      = 26
local RAMP      = 6
local DENS      = 0.68

local GUNS_FIRE_LEVEL = 3
local MAX_BULLETS     = 4
local GUN_RANGE       = 260
local GUN_INTERVAL    = 2.6
local GUN_WARN        = 0.6
local GUN_SPEED       = 120
local GUN_LEVEL_STEP  = 0.12
local GUN_LEVEL_MAX   = 4
local RESPAWN_INVULN  = 2.0

-- Tried in order. Analog stick sources ignore stick mode (they are by
-- function: elevator / throttle / aileron). Switches are hardware names.
local NAMES = {
  ele = { "Elevator", "ele", "Ele" },
  thr = { "Throttle", "thr", "Thr" },
  roll = { "Aileron", "ail", "Ail" },
  bomb = { "SH", "sh", "Sh", "Switch H", "SwH" },
  flip = { "SA", "sa", "Sa", "Switch A", "SwA" },
}

local HIGH_FILES
if type(SKY_RAID_HIGHSCORE_FILE) == "string" and SKY_RAID_HIGHSCORE_FILE ~= "" then
  HIGH_FILES = { SKY_RAID_HIGHSCORE_FILE }
else
  HIGH_FILES = { "/scripts/snettys-sky-raid/snetty.dat", "snetty.dat" }
end

------------------------------ LOCALS -------------------------------------
local MODE = { title = 0, play = 1, pause = 2, crash = 3, over = 4, controls = 5 }

local W, H, SC, U, STEP, NC, NR, HUDH, TOPY, BASEH, SLOT = 800, 480, 1, 1.5, 8, 100, 124, 22, 26, 58, 75
local ready, colorsReady, layoutReady = false, false, false
local S
local C = {}
local HX = {}
local FONTS = {}
local terC, terH = {}, {}
local NB, NE = 8, 10
local bmX, bmY, bmVX, bmVY, bmOn = {}, {}, {}, {}, {}
local exX, exY, exT, exR = {}, {}, {}, {}
local deadSet, deadRing = {}, {}
local DEAD_MAX = 40
local PC, PS, PSD, PXSC, PPX, PPY, PU = 1, 0, 1, 1, 0, 0, 1
local slotType = 1
local HPX = { 9, -9, 3, 0 }
local HPY = { 0, 0, -5, 5 }
local pr_str, pr_font, pr_col, pr_w, pr_h = {}, {}, {}, {}, {}
local blX, blY, blVX, blVY, blOn, blLife = {}, {}, {}, {}, {}, {}
local guK, guT, guW, guF = {}, {}, {}, {}
local NG = 16
local CTL = {}
local TITLE_HINT = "Rotary: move   ENTER: select   RTN: exit"
local GUN_LEVEL_TXT = "GUNS FIRE FROM LEVEL " .. GUNS_FIRE_LEVEL

local tone
local crash
local commitScore
local startGame

------------------------------ SMALL HELPERS ------------------------------
local function nowSec()
  if os and os.clock then
    local ok, t = pcall(os.clock)
    if ok and type(t) == "number" then return t end
  end
  if S then
    S._synth = (S._synth or 0) + 0.02
    return S._synth
  end
  return 0
end

local function readSize()
  if lcd and lcd.getWindowSize then
    local ok, w, h = pcall(lcd.getWindowSize)
    if ok and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
      return w, h
    end
  end
  return 800, 480
end

local function rgb(r, g, b)
  if lcd and lcd.RGB then
    local ok, c = pcall(lcd.RGB, r, g, b)
    if ok and c ~= nil then return c end
  end
  return r * 65536 + g * 256 + b
end

local function rect(x, y, w, h, col)
  w = math.floor(w)
  h = math.floor(h)
  if w < 1 or h < 1 then return end
  lcd.color(col)
  lcd.drawFilledRectangle(math.floor(x), math.floor(y), w, h)
end

local function frame(x, y, w, h, col)
  w = math.floor(w)
  h = math.floor(h)
  if w < 1 or h < 1 then return end
  lcd.color(col)
  lcd.drawRectangle(math.floor(x), math.floor(y), w, h, 2)
end

local function circ(x, y, r, col)
  r = math.floor(r)
  if r < 1 then r = 1 end
  lcd.color(col)
  lcd.drawFilledCircle(math.floor(x), math.floor(y), r)
end

local function ring(x, y, r, col)
  r = math.floor(r)
  if r < 1 then r = 1 end
  lcd.color(col)
  lcd.drawCircle(math.floor(x), math.floor(y), r)
end

local function line(x1, y1, x2, y2, col)
  lcd.color(col)
  lcd.drawLine(math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
end

tone = function(freq, ms, force)
  if not S then return end
  local t = S.sndT or 0
  if not force and S.sndAt and (t - S.sndAt) < 0.07 then return end
  S.sndAt = t
  if system and system.playTone then
    pcall(system.playTone, freq, ms or 50, 0)
  end
end

local function addHit(x, y, w, h, id)
  if not S.hits then S.hits = {} end
  local n = #S.hits + 1
  S.hits[n] = { x = x, y = y, w = w, h = h, id = id }
end

local function hitTest(x, y)
  if not S.hits or x == nil or y == nil then return nil end
  for i = #S.hits, 1, -1 do
    local r = S.hits[i]
    if x >= r.x - 6 and x < r.x + r.w + 6 and y >= r.y - 6 and y < r.y + r.h + 6 then
      return r.id
    end
  end
  return nil
end

------------------------------ TEXT / LAYOUT ------------------------------
local function buildFontList()
  FONTS = {}
  local function add(f)
    if f ~= nil then FONTS[#FONTS + 1] = f end
  end
  add(FONT_XXL)
  add(FONT_XL)
  add(FONT_L)
  add(FONT_STD)
  add(FONT_S)
  add(FONT_XS)
  add(FONT_XXS)
  if #FONTS == 0 then FONTS[1] = 0 end
end

local function textSize(str, font)
  str = tostring(str)
  if lcd.font then lcd.font(font) end
  if lcd.getTextSize then
    local w, h = lcd.getTextSize(str)
    if w and w > 0 then return w, (h and h > 0) and h or 18 end
  end
  return #str * 11, 18
end

local function fontAt(i)
  if i < 1 then i = 1 end
  if i > #FONTS then i = #FONTS end
  return FONTS[i]
end

local function pickFont(str, maxw, start)
  local w, h
  local i = start or 1
  if i < 1 then i = 1 end
  for n = i, #FONTS do
    w, h = textSize(str, FONTS[n])
    if w <= maxw then return n, w, h end
  end
  return #FONTS, w, h
end

local function drawText(x, y, str, font, col)
  str = tostring(str)
  if lcd.font then lcd.font(font) end
  lcd.color(col)
  lcd.drawText(math.floor(x), math.floor(y), str)
end

local function ctext(y, str, font, col)
  local w, h = textSize(str, font)
  drawText((W - w) / 2, y, str, font, col)
  return h
end

local function boxText(y, str, font, col, bg, border, padx, pady)
  local w, h = textSize(str, font)
  local bw, bh = w + 2 * padx, h + 2 * pady
  local bx = math.floor((W - bw) / 2)
  if border then
    rect(bx - 2, y - 2, bw + 4, bh + 4, border)
    frame(bx - 2, y - 2, bw + 4, bh + 4, border)
  end
  rect(bx, y, bw, bh, bg)
  drawText(bx + padx, y + pady, str, font, col)
  return bh, bx, bw
end

local function drawPanel(n, ytop)
  local padx, pady, gap = math.floor(14 * SC), math.floor(10 * SC), math.floor(6 * SC)
  local maxw, toth = 0, 0
  for i = 1, n do
    local w, h = textSize(pr_str[i], pr_font[i])
    pr_w[i] = w
    pr_h[i] = h
    if w > maxw then maxw = w end
    toth = toth + h
  end
  toth = toth + gap * (n - 1)
  local bw, bh = maxw + 2 * padx, toth + 2 * pady
  local bx = math.floor((W - bw) / 2)
  local by = ytop or math.floor((H - bh) / 2)
  rect(bx - 2, by - 2, bw + 4, bh + 4, C.white)
  frame(bx - 2, by - 2, bw + 4, bh + 4, C.white)
  rect(bx, by, bw, bh, C.panel)
  local y = by + pady
  for i = 1, n do
    drawText((W - pr_w[i]) / 2, y, pr_str[i], pr_font[i], pr_col[i])
    y = y + pr_h[i] + gap
  end
  return by + bh
end

local function buildLayout()
  local f = fontAt(#FONTS)
  local sw, th = textSize("SCORE", f)
  local nw = textSize("000000", f)
  local pw = textSize("PRACTICE", f)
  local fw = textSize("F", f)
  local bw = textSize("BOMBS", f)
  local n2 = textSize("00", f)
  local lw = textSize("LV", f)
  local pad, gap, tg = math.floor(6 * SC), math.floor(8 * SC), 4
  HUDH = th + 2 * math.floor(3 * SC)
  if HUDH < math.floor(18 * SC) then HUDH = math.floor(18 * SC) end
  TOPY = HUDH + math.floor(4 * SC)
  HX.font = f
  HX.ty = math.floor((HUDH - th) / 2)
  HX.bh = math.min(HUDH - 4, math.max(6, math.floor(10 * SC)))
  HX.by = math.floor((HUDH - HX.bh) / 2)
  HX.liveW = math.floor(16 * SC)
  HX.fuelW = math.floor(46 * SC)
  HX.spdW = math.floor(34 * SC)
  local fixed = pad + sw + tg + nw + gap + math.max(START_LIVES * HX.liveW, pw) + gap
              + fw + tg + gap + bw + tg + n2 + gap + lw + tg + n2 + gap + pad
  local over = fixed + HX.fuelW + HX.spdW - W
  if over > 0 then
    local cut = math.floor(over / 2) + 1
    HX.fuelW = math.max(10, HX.fuelW - cut)
    HX.spdW = math.max(10, HX.spdW - cut)
  end
  local x = pad
  HX.scoreL = x; x = x + sw + tg
  HX.scoreN = x; x = x + nw + gap
  HX.lives = x;  x = x + math.max(START_LIVES * HX.liveW, pw) + gap
  HX.fuelL = x;  x = x + fw + tg
  HX.fuelB = x;  x = x + HX.fuelW + gap
  HX.bombL = x;  x = x + bw + tg
  HX.bombN = x;  x = x + n2 + gap
  HX.lvL = x;    x = x + lw + tg
  HX.lvN = x;    x = x + n2 + gap
  HX.spdB = x
  layoutReady = true
end

local CTL_L = { "Elevator", "Throttle", "Roll stick hard", "SH or ENTER", "SA or rotary", "ENTER long", "RTN" }
local CTL_R = { "pitch / loops", "speed", "invert / upright", "drop bomb", "turn around", "pause", "back / exit" }
local CTL_REFUEL = "Refuel/rearm: fly low + slow over a runway"
local CTL_BACK = "RTN, ENTER, or tap: menu"

local function buildControls()
  local m = math.floor(4 * SC)
  local fs = fontAt(#FONTS)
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
  local gap = math.floor(10 * SC)
  CTL.font = fs
  CTL.two = false
  if lw + gap + rw > W - 4 * m then
    CTL.two = true
    for i = 1, n do CTL[i] = CTL_L[i] .. ": " .. CTL_R[i] end
  end
  local total = lw + gap + rw
  CTL.lx = math.floor((W - total) / 2) + lw
  CTL.rx = CTL.lx + gap
  local titleFont = fontAt(math.min(3, #FONTS))
  local tw, tH = textSize("CONTROLS", titleFont)
  if tw > W - 40 then
    titleFont = fs
    _, tH = textSize("CONTROLS", fs)
  end
  CTL.titleFont = titleFont
  CTL.titleH = tH
  CTL.lh = lh
  CTL.rowGap = 2
  CTL.y0 = m
end

local function applyGeometry(w, h)
  W, H = w, h
  SC = math.min(W / 480, H / 272)
  if SC < 0.4 then SC = 0.4 end
  U = SC * 1.5
  STEP = math.max(4, math.floor(8 * SC + 0.5))
  NC = math.ceil(W / STEP) + 2
  if NC < 8 then NC = 8 end
  NR = NC + 24
  SLOT = math.floor(75 * SC)
  if SLOT < 8 then SLOT = 8 end
  BASEH = math.floor(58 * SC)
  HUDH = math.floor(22 * SC)
  TOPY = HUDH + math.floor(4 * SC)
  for i = 0, NR - 1 do terC[i] = -1000000000; terH[i] = 0 end
  for i = 1, NB do bmX[i] = 0; bmY[i] = 0; bmVX[i] = 0; bmVY[i] = 0; bmOn[i] = false end
  for i = 1, NE do exX[i] = 0; exY[i] = 0; exT[i] = -1; exR[i] = 0 end
  for i = 1, DEAD_MAX do deadRing[i] = false end
  for i = 1, MAX_BULLETS do
    blX[i] = 0; blY[i] = 0; blVX[i] = 0; blVY[i] = 0; blOn[i] = false; blLife[i] = 0
  end
  for i = 1, NG do guK[i] = false; guT[i] = 0; guW[i] = 0; guF[i] = 0 end
  buildFontList()
  ready = true
  colorsReady = false
  layoutReady = false
  if S then
    S.w = W
    S.h = H
    S.scale = SC
    S.step = STEP
    S.flatCols = FLAT
    S.rampCols = RAMP
    S.baseCols = BASE_COLS
    S.slot = SLOT
    S.dens = DENS
  end
end

local function buildColors()
  C.sky1 = rgb(70, 140, 230);    C.sky2 = rgb(135, 195, 245)
  C.sun = rgb(255, 235, 120);    C.cloud = rgb(250, 250, 255)
  C.grass = rgb(60, 165, 60);    C.dirt = rgb(150, 78, 28)
  C.runway = rgb(80, 80, 88);    C.white = rgb(245, 245, 245)
  C.hangar = rgb(175, 175, 185); C.roof = rgb(170, 60, 50)
  C.dark = rgb(30, 30, 40);      C.hud = rgb(20, 25, 45)
  C.red = rgb(215, 40, 40);      C.dred = rgb(120, 20, 20)
  C.orange = rgb(245, 125, 20);  C.yellow = rgb(250, 215, 60)
  C.green = rgb(70, 210, 90);    C.gray = rgb(110, 110, 115)
  C.char = rgb(55, 45, 40);      C.panel = rgb(15, 20, 40)
  C.fire = rgb(255, 150, 30);    C.hot = rgb(255, 240, 120)
  C.smoke = rgb(70, 70, 75)
  C.bullet = rgb(255, 245, 170); C.flash = rgb(255, 255, 255)
  colorsReady = true
end

local function ensureWorld()
  local w, h = readSize()
  if not ready or w ~= W or h ~= H then applyGeometry(w, h) end
  if S then
    S.w = W
    S.h = H
    S.scale = SC
    S.step = STEP
    S.flatCols = FLAT
    S.rampCols = RAMP
    S.baseCols = BASE_COLS
    S.slot = SLOT
    S.dens = DENS
  end
  if not colorsReady then buildColors() end
  if not layoutReady then
    buildLayout()
    buildControls()
  end
end

------------------------------ HIGH SCORE ---------------------------------
local function readFile(path)
  if not io or not io.open then return nil end
  local ok, f = pcall(io.open, path, "r")
  if not ok or not f then return nil end
  local ok2, data = pcall(function() return f:read("*a") end)
  pcall(function() f:close() end)
  if ok2 and type(data) == "string" then return data end
  return nil
end

local function writeFile(path, data)
  if not io or not io.open then return false end
  local ok, f = pcall(io.open, path, "w")
  if not ok or not f then return false end
  local okw = pcall(function() f:write(data) end)
  local okc = pcall(function() f:close() end)
  return okw and okc
end

local function loadHigh()
  S.high = 0
  for i = 1, #HIGH_FILES do
    local data = readFile(HIGH_FILES[i])
    if data then
      local n = tonumber(string.match(data, "%d+"))
      if n and n >= 0 and n < 100000000 then S.high = math.floor(n) end
      return
    end
  end
end

local function saveHigh()
  local data = tostring(math.floor(S.high))
  for i = 1, #HIGH_FILES do
    if writeFile(HIGH_FILES[i], data) then return end
  end
end

commitScore = function()
  if S and not S.practice and S.score and S.high and S.score > S.high then
    S.high = S.score
    S.newHigh = true
    saveHigh()
    tone(1040, 140, true)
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
  local ph = math.floor(c / BASE_COLS) * 1.7
  local h = BASEH + SC * (30 * math.sin(c * 0.045 + ph) + 16 * math.sin(c * 0.13 + ph * 2.1 + 1.3)
                          + 6 * math.sin(c * 0.31 + ph))
  h = math.max(math.floor(24 * SC), h)
  return h * (1 - w) + BASEH * w
end

local function colAt(c)
  local i = c % NR
  if terC[i] ~= c then terC[i] = c; terH[i] = colH(c) end
  return terH[i]
end

local function groundAt(wx)
  local u = wx / STEP - 0.5
  local c = math.floor(u)
  local h0 = colAt(c)
  return H - (h0 + (colAt(c + 1) - h0) * (u - c))
end

local function onRunway(wx)
  return (math.floor(wx / STEP) % BASE_COLS) < FLAT
end

------------------------------ TARGETS ------------------------------------
local function slotX(k)
  local r = math.sin(k * 12.9898 + S.seed * 78.233) * 43758.5453
  r = r - math.floor(r)
  if r >= DENS then return nil end
  local u = r / DENS
  local tx = (k + 0.15 + 0.7 * u) * SLOT
  local p = math.floor(tx / STEP) % BASE_COLS
  if p < FLAT + RAMP + 3 or p >= BASE_COLS - RAMP - 3 then return nil end
  slotType = (math.floor(u * 1000) % 3 == 0) and 2 or 1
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
  deadPtr = 0
end

------------------------------ BOMBS / EXPLOSIONS -------------------------
local function addExplosion(x, y, r)
  for i = 1, NE do
    if exT[i] < 0 then
      exX[i] = x; exY[i] = y; exT[i] = 0; exR[i] = r
      return
    end
  end
end

local function dropBomb()
  if S.bombs <= 0 or S.bombCool > 0 then return end
  for i = 1, NB do
    if not bmOn[i] then
      bmOn[i] = true
      bmX[i] = S.pwx
      bmY[i] = S.py + 6 * U
      bmVX[i] = S.spd * math.cos(S.ang) * 0.9
      bmVY[i] = -S.spd * math.sin(S.ang)
      S.bombs = S.bombs - 1
      S.bombCool = 0.25
      tone(196, 45, true)
      return
    end
  end
end

local function bombImpact(ix, iy)
  addExplosion(ix, iy, 16 * SC)
  local hits = 0
  local reach = 20 * SC
  for k = math.floor((ix - reach) / SLOT), math.floor((ix + reach) / SLOT) do
    if not deadSet[k] then
      local tx = slotX(k)
      if tx and math.abs(tx - ix) < reach then
        markDead(k)
        hits = hits + 1
        S.score = S.score + 100 + 50 * (hits - 1)
        S.kills = S.kills + 1
        addExplosion(tx, groundAt(tx) - 6 * SC, 20 * SC)
      end
    end
  end
  if hits > 0 then
    S.level = 1 + math.floor(S.kills / 8)
    tone(620, 70, true)
  else
    tone(140, 50, false)
  end
end

------------------------------ GUNS ---------------------------------------
local function clearBullets()
  for i = 1, MAX_BULLETS do blOn[i] = false end
  for i = 1, NG do guK[i] = false end
end

local function gunState(k)
  local free = 0
  for i = 1, NG do
    if guK[i] == k then return i end
    if free == 0 and guK[i] == false then free = i end
  end
  if free == 0 then free = 1 end
  guK[free] = k
  guW[free] = 0
  guF[free] = 0
  guT[free] = 0.8 + 0.5 * (k % 4)
  return free
end

local function fireBullet(tx, ty, px, py, vx, vy, speed)
  for i = 1, MAX_BULLETS do
    if not blOn[i] then
      local dx, dy = px - tx, py - ty
      local dist = math.sqrt(dx * dx + dy * dy)
      local t = dist / speed
      if t > 1.5 then t = 1.5 end
      dx = px + vx * t * 0.6 - tx
      dy = py + vy * t * 0.6 - ty
      local l = math.sqrt(dx * dx + dy * dy)
      if l < 1 then l = 1 end
      blOn[i] = true
      blX[i] = tx
      blY[i] = ty
      blVX[i] = dx / l * speed
      blVY[i] = dy / l * speed
      blLife[i] = 4.0
      tone(980, 24, false)
      return
    end
  end
end

local function bulletHit()
  if S.invuln > 0 then return end
  addExplosion(S.pwx, S.py, 22 * SC)
  if S.practice then
    S.hitFlash = 0.5
    tone(320, 40, true)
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
  local pvx = S.spd * math.cos(S.ang)
  local pvy = -S.spd * math.sin(S.ang)
  local canFire = firing and S.invuln <= 0 and not S.onGround

  if firing then
    local range = GUN_RANGE * SC
    for k = math.floor((cam - 20 * SC) / SLOT), math.floor((cam + W + 20 * SC) / SLOT) do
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
                  guT[i] = interval * (0.85 + 0.3 * math.random())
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

  local hitR = 9 * U
  for i = 1, MAX_BULLETS do
    if blOn[i] then
      local x = blX[i] + blVX[i] * dt
      local y = blY[i] + blVY[i] * dt
      blX[i] = x
      blY[i] = y
      blLife[i] = blLife[i] - dt
      if blLife[i] <= 0 or x < cam - 30 or x > cam + W + 30 or y < -30 or y > H + 30
         or y >= groundAt(x) then
        blOn[i] = false
      elseif S.mode == MODE.play then
        local ddx, ddy = x - pwx, y - py
        if ddx * ddx + ddy * ddy < hitR * hitR then
          blOn[i] = false
          bulletHit()
          if S.mode ~= MODE.play then return end
        end
      end
    end
  end
end

------------------------------ FLOW ----------------------------------------
local function placeAtBase(seg)
  local startX = seg * BASE_COLS * STEP
  S.pwx = startX + 44 * SC
  S.px = math.floor(W * 0.27)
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

local function normAng(a)
  if a > math.pi then return a - (2 * math.pi) elseif a <= -math.pi then return a + (2 * math.pi) end
  return a
end

local function sourceNumber(src)
  if src == nil then return nil end
  if type(src.rawValue) == "function" then
    local ok, v = pcall(src.rawValue, src)
    if ok and type(v) == "number" then
      if v > 1024 then v = 1024 elseif v < -1024 then v = -1024 end
      return v
    end
  end
  if type(src.value) ~= "function" then return nil end
  local ok, v = pcall(src.value, src)
  if not ok or type(v) ~= "number" then return nil end
  local maxv
  if type(src.maximum) == "function" then
    local okm, m = pcall(src.maximum, src)
    if okm and type(m) == "number" then maxv = math.abs(m) end
  end
  if maxv and maxv > 1 then
    v = v / maxv * 1024
  elseif math.abs(v) <= 102.5 then
    v = v * 10.24
  end
  if v > 1024 then v = 1024 elseif v < -1024 then v = -1024 end
  return v
end

local function resolveSource(member, names)
  if not system or not system.getSource then return nil end
  if member ~= nil and CATEGORY_ANALOG ~= nil then
    local ok, src = pcall(system.getSource, { category = CATEGORY_ANALOG, member = member })
    if ok and src then return src end
  end
  for i = 1, #names do
    local ok, src = pcall(system.getSource, names[i])
    if ok and src then return src end
  end
  return nil
end

local function readStick(member, names)
  return sourceNumber(resolveSource(member, names)) or 0
end

local function seedClock()
  local n = math.floor(math.abs(nowSec()) * 1000)
  if n < 1 then n = 1 end
  pcall(math.randomseed, n % 2147483646 + 1)
end

startGame = function(practice)
  S.practice = practice and true or false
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
  S.resume = MODE.play
  S.seed = math.random(0, 9999)
  clearDead()
  for i = 1, NE do exT[i] = -1 end
  placeAtBase(1)
  S.bombRest = readStick(nil, NAMES.bomb)
  S.flipRest = readStick(nil, NAMES.flip)
  S.flipLast = S.flipRest
  S.flipWas = false
  S.rollReq = false
  S.rollArmed = (not ROLL_ENABLED) or (math.abs(readStick(ANALOG_STICK_AILERON, NAMES.roll)) < ROLL_RELEASE)
  S.ele = 0
  S.thr = 0
  S.bombV = S.bombRest
  S.mode = MODE.play
  tone(740, 60, true)
end

crash = function()
  addExplosion(S.pwx, S.py, 34 * SC)
  addExplosion(S.pwx - 8 * SC, S.py + 4 * SC, 22 * SC)
  if not S.practice then S.lives = S.lives - 1 end
  S.mode = MODE.crash
  S.msg = 0
  S.deadT = 0
  tone(82, 220, true)
end

local function respawnOrOver()
  if not S.practice and S.lives <= 0 then
    commitScore()
    S.goScore = "SCORE  " .. S.score
    S.goHigh = (S.newHigh and "NEW HIGH SCORE!") or ("HIGH SCORE  " .. S.high)
    S.mode = MODE.over
    tone(180, 200, true)
    return
  end
  placeAtBase(math.floor(S.pwx / (BASE_COLS * STEP)))
  S.mode = MODE.play
  S.bombRest = readStick(nil, NAMES.bomb)
  S.bombWas = true
end

local function startFlip()
  if S.flipT > 0 then return end
  S.flipKind = (S.side * math.cos(S.ang) < 0) and 1 or 2
  S.flipT = 0.0001
  tone(392, 30, false)
end

local function applyFlip()
  if S.flipKind == 1 then
    S.side = -S.side
  else
    S.ang = normAng(math.pi - S.ang)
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
      bmX[i] = x
      bmY[i] = y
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
  local lvl = math.min(1.5, 1 + 0.07 * (S.level - 1))
  local sf = 1
  if USE_THROTTLE then sf = 0.55 + 0.9 * (S.thr + 1024) / 2048 end
  S.sf = sf
  local vt = 100 * SC * sf * lvl

  if S.flipReq then S.flipReq = false; startFlip() end
  if S.rollReq then
    S.rollReq = false
    if S.flipT <= 0 then S.flipKind = 1; S.flipT = 0.0001; tone(392, 30, false) end
  end
  if S.flipT > 0 then
    local t0 = S.flipT
    S.flipT = t0 + dt / FLIP_TIME
    if t0 < 0.5 and S.flipT >= 0.5 then applyFlip() end
    if S.flipT >= 1 then S.flipT = 0 end
  end

  local cmd = S.ele / 1024
  if PULL_BACK_TO_CLIMB then cmd = -cmd end
  if math.abs(cmd) < 0.06 then cmd = 0 end
  if cmd > 1 then cmd = 1 elseif cmd < -1 then cmd = -1 end

  local a = S.ang
  local side = S.side
  local base = math.floor(a / math.pi + 0.5) * math.pi
  local target
  if not S.practice and S.fuel <= 0 then
    target = base - 0.5 * math.cos(base)
  elseif cmd > LOOP_STICK or cmd < -LOOP_STICK then
    target = a + side * (cmd > 0 and 3 or -3)
  else
    target = base + side * cmd * ATT_MAX
  end
  local d = (target - a) * 6
  if d > TURN_RATE then d = TURN_RATE elseif d < -TURN_RATE then d = -TURN_RATE end
  a = normAng(a + d * dt)
  S.ang = a
  local sa, ca = math.sin(a), math.cos(a)

  local sp = S.spd + ((vt - S.spd) * 1.2 - 70 * SC * sa) * dt
  if sp < vt * 0.4 then sp = vt * 0.4 elseif sp > vt * 1.9 then sp = vt * 1.9 end
  S.spd = sp
  S.pwx = S.pwx + sp * ca * dt
  S.py = S.py - sp * sa * dt
  S.vy = -sp * sa

  if ca > 0.35 then S.dirTar = 1 elseif ca < -0.35 then S.dirTar = -1 end
  local tpx = (S.dirTar > 0) and math.floor(W * 0.27) or math.floor(W * 0.73)
  local k = 2.5 * dt
  if k > 1 then k = 1 end
  S.px = S.px + (tpx - S.px) * k
  S.cam = S.pwx - S.px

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
      S.py = groundAt(pwx) - 5 * U
      if sa < 0 then S.ang = base end
      S.vy = 0
      S.onGround = true
    else
      crash()
      return
    end
  end
  if S.py - 6 * U < TOPY then crash(); return end

  if not S.practice and S.fuel > 0 then
    S.fuel = S.fuel - FUEL_BURN * dt
    if S.fuel < 0 then S.fuel = 0 end
  end

  S.msg = 0
  if onRunway(pwx) and sd * ca > 0.7 and math.abs(sa) < 0.45 then
    local alt = groundAt(pwx) - (S.py + 5 * U)
    if alt < 30 * SC then
      if sf <= 0.85 then
        S.msg = 1
        if S.fuel < MAX_FUEL then S.fuel = math.min(MAX_FUEL, S.fuel + 35 * dt) end
        if S.bombs < MAX_BOMBS then
          S.rearm = S.rearm + dt
          if S.rearm >= 0.3 then S.rearm = 0; S.bombs = S.bombs + 1; tone(523, 30, false) end
        end
        S.refuelSnd = (S.refuelSnd or 0) - dt
        if S.refuelSnd <= 0 then
          S.refuelSnd = 0.5
          tone(587, 28, false)
        end
      else
        S.msg = 2
      end
    end
  end
  if S.msg == 0 and not S.practice then
    if S.fuel <= 0 then
      S.msg = 4
    elseif S.fuel < 20 then
      S.msg = 3
      S.lowSnd = (S.lowSnd or 0) - dt
      if S.lowSnd <= 0 then S.lowSnd = 2.2; tone(466, 50, true) end
    end
  end

  local down = math.abs(S.bombV - S.bombRest) > BOMB_THRESHOLD
  if (down and not S.bombWas) or S.enterBomb then dropBomb() end
  S.bombWas = down
  S.enterBomb = false

  updateBombs(dt)
  updateGuns(dt)
  updateEffects(dt)
end

local function readInputs()
  S.ele = readStick(ANALOG_STICK_ELEVATOR, NAMES.ele)
  S.thr = USE_THROTTLE and readStick(ANALOG_STICK_THROTTLE, NAMES.thr) or 0
  S.bombV = readStick(nil, NAMES.bomb)
  if ROLL_ENABLED then
    local a = readStick(ANALOG_STICK_AILERON, NAMES.roll)
    local m = math.abs(a)
    if S.rollArmed then
      if m > ROLL_TRIGGER then S.rollArmed = false; S.rollReq = true end
    elseif m < ROLL_RELEASE then
      S.rollArmed = true
    end
  end
  local v = readStick(nil, NAMES.flip)
  if FLIP_MOMENTARY then
    local moved = math.abs(v - S.flipRest) > FLIP_THRESHOLD
    if moved and not S.flipWas then S.flipReq = true end
    S.flipWas = moved
  elseif math.abs(v - S.flipLast) > FLIP_THRESHOLD then
    S.flipLast = v
    S.flipReq = true
  end
end

------------------------------ DRAWING ------------------------------------
local function drawBackdrop()
  local cam = S.cam or 0
  rect(0, 0, W, H * 0.62, C.sky1)
  rect(0, H * 0.62, W, H * 0.38 + 1, C.sky2)
  local sunx, suny, sunr = W * 0.82, H * 0.16, math.max(8, 16 * SC)
  circ(sunx, suny, sunr, C.sun)
  ring(sunx, suny, sunr + math.max(2, math.floor(3 * SC)), C.hot)
  local span = W + 140 * SC
  for i = 0, 3 do
    local x = ((i * 197 * SC + 60 - cam * 0.2) % span) - 70 * SC
    local y = H * (0.16 + 0.08 * (i % 3)) + HUDH * 0.25
    rect(x, y, 56 * SC, 9 * SC, C.cloud)
    rect(x + 10 * SC, y - 6 * SC, 32 * SC, 8 * SC, C.cloud)
  end
end

local function drawTerrain()
  local cam = S.cam or 0
  local c0 = math.floor(cam / STEP)
  local xo = c0 * STEP - cam
  local gh = math.max(2, math.floor(5 * SC))
  for i = 0, NC do
    local c = c0 + i
    local gy = H - math.floor(colAt(c))
    local x = math.floor(xo + i * STEP)
    rect(x, gy, STEP + 1, gh, C.grass)
    rect(x, gy + gh, STEP + 1, H - gy - gh, C.dirt)
  end
  local segW = BASE_COLS * STEP
  local seg0 = math.floor(cam / segW)
  local seg1 = math.floor((cam + W) / segW)
  for seg = seg0, seg1 do
    local bx = seg * segW - cam
    local rw = FLAT * STEP
    if bx + rw > 0 and bx < W then
      local gy = H - BASEH
      rect(bx, gy, rw, math.max(2, math.floor(4 * SC)), C.runway)
      frame(bx, gy, rw, math.max(2, math.floor(4 * SC)), C.dark)
      local dash = math.floor(26 * SC)
      if dash < 8 then dash = 8 end
      for dd = 8, rw - 20, dash do
        rect(bx + dd, gy + 1, 12 * SC, math.max(1, math.floor(1.5 * SC)), C.white)
      end
      local hx = bx + rw - 60 * SC
      rect(hx, gy - 24 * SC, 52 * SC, 24 * SC, C.hangar)
      rect(hx - 3 * SC, gy - 29 * SC, 58 * SC, 6 * SC, C.roof)
      rect(hx + 16 * SC, gy - 15 * SC, 20 * SC, 15 * SC, C.dark)
      line(bx + 14 * SC, gy, bx + 14 * SC, gy - 26 * SC, C.dark)
      rect(bx + 14 * SC, gy - 26 * SC, 14 * SC, 5 * SC, C.orange)
      rect(bx + 24 * SC, gy - 26 * SC, 4 * SC, 5 * SC, C.white)
    end
  end
end

local function drawTargets()
  local cam = S.cam or 0
  for k = math.floor((cam - 30 * SC) / SLOT), math.floor((cam + W + 30 * SC) / SLOT) do
    local tx = slotX(k)
    if tx then
      local sx = tx - cam
      local gy = groundAt(tx)
      if deadSet[k] then
        rect(sx - 9 * SC, gy - 4 * SC, 18 * SC, 4 * SC, C.char)
        rect(sx - 4 * SC, gy - 8 * SC, 6 * SC, 4 * SC, C.char)
      elseif slotType == 1 then
        rect(sx - 10 * SC, gy - 4 * SC, 20 * SC, 4 * SC, C.dark)
        rect(sx - 8 * SC, gy - 9 * SC, 16 * SC, 6 * SC, C.red)
        rect(sx - 4 * SC, gy - 13 * SC, 9 * SC, 5 * SC, C.dred)
        rect(sx + 4 * SC, gy - 12 * SC, 9 * SC, 2 * SC, C.dark)
      else
        rect(sx - 10 * SC, gy - 12 * SC, 20 * SC, 12 * SC, C.red)
        rect(sx - 10 * SC, gy - 14 * SC, 20 * SC, 3 * SC, C.dred)
        rect(sx - 3 * SC, gy - 7 * SC, 6 * SC, 7 * SC, C.dark)
        rect(sx + 6 * SC, gy - 22 * SC, math.max(1, math.floor(1.5 * SC)), 8 * SC, C.dark)
        rect(sx + 7 * SC, gy - 22 * SC, 6 * SC, 4 * SC, C.red)
      end
    end
  end
end

local function drawGuns()
  if S.level < GUNS_FIRE_LEVEL then return end
  local cam = S.cam or 0
  for k = math.floor((cam - 30 * SC) / SLOT), math.floor((cam + W + 30 * SC) / SLOT) do
    if not deadSet[k] then
      local tx = slotX(k)
      if tx and slotType == 1 then
        local sx = tx - cam
        if sx > -30 and sx < W + 30 then
          local gy = groundAt(tx)
          for i = 1, NG do
            if guK[i] == k then
              if guW[i] > 0 and S.frame % 6 < 3 then
                circ(sx + 12 * SC, gy - 13 * SC, math.max(2, 4 * SC), C.yellow)
              elseif guF[i] > 0 then
                circ(sx + 13 * SC, gy - 12 * SC, math.max(3, 6 * SC), C.flash)
                circ(sx + 13 * SC, gy - 12 * SC, math.max(2, 3 * SC), C.fire)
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
  local cam = S.cam or 0
  for i = 1, MAX_BULLETS do
    if blOn[i] then
      local x = blX[i] - cam
      circ(x, blY[i], math.max(2, math.floor(3 * SC)), C.bullet)
      ring(x, blY[i], math.max(3, math.floor(4 * SC)), C.orange)
    end
  end
end

local function drawBombs()
  local cam = S.cam or 0
  for i = 1, NB do
    if bmOn[i] then
      local x = bmX[i] - cam
      rect(x - 2 * SC, bmY[i] - 3 * SC, 5 * SC, 7 * SC, C.dark)
      rect(x - 3 * SC, bmY[i] - 4 * SC, 7 * SC, 2 * SC, C.gray)
    end
  end
end

local function drawExplosions()
  local cam = S.cam or 0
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
  line(PPX + (x1 * PC - y1 * PSD * PS) * PU * PXSC,
       PPY - (x1 * PS + y1 * PSD * PC) * PU,
       PPX + (x2 * PC - y2 * PSD * PS) * PU * PXSC,
       PPY - (x2 * PS + y2 * PSD * PC) * PU,
       col)
end

local function drawPlane(x, y, ang, side, xs, ys, frameN)
  PC = math.cos(ang); PS = math.sin(ang); PSD = side * ys; PXSC = xs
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
  if frameN % 2 == 0 then pline(13, -6, 13, 6, C.white) else pline(13, -4, 13, 4, C.white) end
end

local function drawPlayerPlane()
  local xs, ys = 1, 1
  if S.flipT > 0 then
    local c = math.abs(math.cos(math.pi * S.flipT))
    if c < 0.08 then c = 0.08 end
    if S.flipKind == 1 then ys = c else xs = c end
  end
  drawPlane(S.px, S.py, S.ang, S.side, xs, ys, S.frame)
end

local function drawHud()
  rect(0, 0, W, HUDH, C.hud)
  frame(0, 0, W, HUDH, C.white)
  local f = HX.font
  local ty = HX.ty
  drawText(HX.scoreL, ty, "SCORE", f, C.white)
  drawText(HX.scoreN, ty, tostring(S.score), f, C.white)
  if S.practice then
    drawText(HX.lives, ty, "PRACTICE", f, C.yellow)
  else
    for i = 1, S.lives do
      local x = HX.lives + (i - 1) * HX.liveW
      local cy = math.floor(HUDH / 2)
      rect(x, cy - 2 * SC, 11 * SC, 4 * SC, C.orange)
      rect(x + 1 * SC, cy - 5 * SC, 9 * SC, 2 * SC, C.yellow)
      rect(x + 1 * SC, cy + 3 * SC, 9 * SC, 2 * SC, C.yellow)
    end
  end
  drawText(HX.fuelL, ty, "F", f, C.white)
  rect(HX.fuelB, HX.by, HX.fuelW, HX.bh, C.dark)
  frame(HX.fuelB, HX.by, HX.fuelW, HX.bh, C.white)
  local frac = S.fuel / MAX_FUEL
  if S.practice then frac = 1 end
  if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
  local fc = C.green
  if frac < 0.25 then fc = C.red elseif frac < 0.5 then fc = C.yellow end
  rect(HX.fuelB, HX.by, math.max(1, HX.fuelW * frac), HX.bh, fc)
  drawText(HX.bombL, ty, "BOMBS", f, C.white)
  drawText(HX.bombN, ty, tostring(S.bombs), f, (S.bombs == 0) and C.red or C.white)
  drawText(HX.lvL, ty, "LV", f, C.white)
  drawText(HX.lvN, ty, tostring(S.level), f, C.white)
  rect(HX.spdB, HX.by, HX.spdW, HX.bh, C.dark)
  local sw = HX.spdW * (S.sf - 0.5)
  if sw < 1 then sw = 1 elseif sw > HX.spdW then sw = HX.spdW end
  rect(HX.spdB, HX.by, sw, HX.bh, C.hot)
  line(HX.spdB + HX.spdW * 0.35, HX.by - 2, HX.spdB + HX.spdW * 0.35, HX.by + HX.bh + 2, C.white)
  local m = S.msg
  local y = HUDH + 4 * SC
  if m == 1 then ctext(y, "REFUEL + REARM", f, C.green)
  elseif m == 2 then ctext(y, "SLOW DOWN TO REFUEL", f, C.yellow)
  elseif m == 3 and S.frame % 24 < 14 then ctext(y, "LOW FUEL - RETURN TO BASE", f, C.red)
  elseif m == 4 then
    local i = pickFont("OUT OF FUEL", W - 20, 2)
    ctext(y, "OUT OF FUEL", fontAt(i), C.red)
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
    rect(0, HUDH, W, 3, C.red)
    rect(0, H - 3, W, 3, C.red)
  end
  drawHud()
end

local function titleBody(start, draw)
  local m = math.floor(6 * SC)
  local padx, pady = math.floor(12 * SC), math.floor(6 * SC)
  local y = m
  local fi, _, h = pickFont(GAME_NAME, W - 2 * m - 2 * padx - 6, start)
  if draw then boxText(y, GAME_NAME, fontAt(fi), C.yellow, C.panel, C.white, padx, pady) end
  y = y + h + 2 * pady + m + 2
  local f2, _, hP = pickFont("PRACTICE", math.floor(W * 0.7), start)
  local fs = fontAt(#FONTS)
  local sub = "unlimited lives + fuel"
  local wS, hS = textSize(sub, fs)
  if wS > math.floor(W * 0.8) then sub = "no limits"; wS, hS = textSize(sub, fs) end
  local wP = textSize("PRACTICE", fontAt(f2))
  local iw = math.max(wP, wS) + 2 * padx
  if iw > W - 2 * m then iw = W - 2 * m end
  local x0 = math.floor((W - iw) / 2)
  for i = 1, 3 do
    local ih = hP + 2 * pady + ((i == 2) and (hS + 2) or 0)
    if draw then
      local sel = (S.sel == i)
      rect(x0 - 2, y - 2, iw + 4, ih + 4, C.white)
      frame(x0 - 2, y - 2, iw + 4, ih + 4, C.white)
      rect(x0, y, iw, ih, sel and C.orange or C.panel)
      local label = (i == 1) and "PLAY" or ((i == 2) and "PRACTICE" or "CONTROLS")
      local lw = textSize(label, fontAt(f2))
      drawText((W - lw) / 2, y + pady, label, fontAt(f2), sel and C.dark or C.white)
      if i == 2 then
        drawText((W - wS) / 2, y + pady + hP + 2, sub, fs, sel and C.dark or C.yellow)
      end
      addHit(x0, y, iw, ih, i)
    end
    y = y + ih + m
  end
  local hs = S.hsStr or ("HIGH SCORE  " .. tostring(S.high or 0))
  local _, th = textSize(hs, fs)
  if draw then boxText(y, hs, fs, C.white, C.panel, nil, padx, 2) end
  y = y + th + 4 + m
  local hint = TITLE_HINT
  local w1 = textSize(hint, fs)
  if w1 <= W - 2 * m - 2 * padx then
    if draw then boxText(y, hint, fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 4
  else
    if draw then boxText(y, "Rotary: move   ENTER: select", fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 6
    if draw then boxText(y, "RTN: exit   Tap to choose", fs, C.white, C.panel, nil, padx, 2) end
    y = y + th + 4
  end
  if draw then
    local tap = "Tap a button to start"
    local tw = textSize(tap, fs)
    if tw <= W - 2 * m and y + th + 4 < H - 2 then
      boxText(y, tap, fs, C.yellow, C.panel, nil, padx, 2)
      y = y + th + 4
    end
    S.layoutBottom = y
  end
  return y
end

local function drawTitle()
  drawBackdrop()
  drawTerrain()
  local a = math.sin((S.t or 0) * 1.3) * 0.15
  drawPlane(math.floor(W * 0.86), math.floor(H * 0.50 + math.sin((S.t or 0) * 1.3) * 8 * SC), a, 1, 1, 1, math.floor((S.t or 0) * 20))
  local start = 1
  local guard = 0
  while start < #FONTS and titleBody(start, false) > H - 4 and guard < 8 do
    start = start + 1
    guard = guard + 1
  end
  titleBody(start, true)
end

local function drawControls()
  drawBackdrop()
  drawTerrain()
  local m = math.floor(4 * SC)
  rect(m - 2, m - 2, W - 2 * m + 4, H - 2 * m + 4, C.white)
  frame(m - 2, m - 2, W - 2 * m + 4, H - 2 * m + 4, C.white)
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
      drawText(CTL.lx - w, y, CTL_L[i], fs, C.yellow)
      drawText(CTL.rx, y, CTL_R[i], fs, C.white)
    end
    y = y + lh + CTL.rowGap
  end
  y = y + 3
  ctext(y, CTL_REFUEL, fs, C.green)
  y = y + lh + 3
  ctext(y, GUN_LEVEL_TXT, fs, C.orange)
  y = y + lh + 4
  ctext(y, CTL_BACK, fs, C.white)
  S.layoutBottom = y + lh
end

local function drawPausePanel()
  local f = pickFont("PAUSED", W - 40, 1)
  pr_str[1] = "PAUSED"; pr_font[1] = fontAt(f); pr_col[1] = C.yellow
  pr_str[2] = "ENTER long: resume"; pr_font[2] = fontAt(#FONTS); pr_col[2] = C.white
  pr_str[3] = "RTN: exit    tap: resume"; pr_font[3] = fontAt(#FONTS); pr_col[3] = C.white
  drawPanel(3, nil)
end

local function drawOverPanel()
  local fi = pickFont("GAME OVER", W - 40, 1)
  pr_str[1] = "GAME OVER"; pr_font[1] = fontAt(fi); pr_col[1] = C.red
  local score = S.goScore or ("SCORE  " .. tostring(S.score or 0))
  local f2 = pickFont(score, W - 60, 2)
  pr_str[2] = score; pr_font[2] = fontAt(f2); pr_col[2] = C.white
  pr_str[3] = S.goHigh or ("HIGH SCORE  " .. tostring(S.high or 0))
  pr_font[3] = fontAt(#FONTS); pr_col[3] = C.yellow
  pr_str[4] = "ENTER: title    RTN: exit"; pr_font[4] = fontAt(#FONTS); pr_col[4] = C.white
  drawPanel(4, nil)
end

------------------------------ EVENTS -------------------------------------
local function isExit(value)
  return value == KEY_EXIT_BREAK or value == KEY_EXIT_FIRST or value == KEY_EXIT_LONG
      or value == KEY_RTN_BREAK or value == KEY_RTN_FIRST or value == KEY_RTN_LONG
end

local function rotaryDir(value)
  if value == KEY_ROTARY_RIGHT or value == ROTARY_RIGHT or value == KEY_DOWN_BREAK
     or value == KEY_PAGE_NEXT or value == KEY_PAGE_DOWN or value == KEY_RIGHT_BREAK then
    return 1
  end
  if value == KEY_ROTARY_LEFT or value == ROTARY_LEFT or value == KEY_UP_BREAK
     or value == KEY_PAGE_PREVIOUS or value == KEY_PAGE_UP or value == KEY_LEFT_BREAK then
    return -1
  end
  return 0
end

local function isEnterBreak(value)
  return value == KEY_ENTER_BREAK
end

local function isEnterLong(value)
  return value == KEY_ENTER_LONG
end

local function killKey(value)
  if system and system.killEvents and value ~= nil then
    pcall(system.killEvents, value)
  end
end

local function exitTool()
  commitScore()
  if system and system.exit then pcall(system.exit) end
  return false
end

local function goTitle()
  S.mode = MODE.title
  S.hsStr = "HIGH SCORE  " .. tostring(S.high or 0)
end

local function activateHit(id)
  if id == 1 or id == 2 or id == 3 then
    S.sel = id
    tone(880, 50, true)
    if id == 3 then S.mode = MODE.controls else startGame(id == 2) end
    return true
  elseif id == "back" then
    S.mode = MODE.title
    tone(660, 30, true)
    return true
  elseif id == "resume" then
    S.mode = S.resume or MODE.play
    S.guard = 0.4
    S.bombWas = true
    tone(740, 40, true)
    return true
  elseif id == "over" then
    goTitle()
    tone(660, 30, true)
    return true
  end
  return false
end

local function onTouch(value, x, y)
  local release = (value == TOUCH_END) or (value == 16641) or (value == TOUCH_TAP)
  if not release then
    -- Older builds only report the press. Treat a bare tap-like value as a click
    -- when it is not a move/start, so the menu still works.
    if value == TOUCH_START or value == 16640 or value == TOUCH_MOVE or value == TOUCH_LONG then
      return true
    end
    if x == nil then return true end
    release = true
  end
  local id = hitTest(x, y)
  if id ~= nil then activateHit(id) end
  return true
end

local function onKey(value)
  local mode = S.mode
  local dir = rotaryDir(value)

  if mode == MODE.title then
    if dir ~= 0 then
      S.sel = (S.sel - 1 + dir) % 3 + 1
      tone(700, 18, false)
      return true
    elseif isEnterBreak(value) then
      tone(880, 50, true)
      if S.sel == 3 then S.mode = MODE.controls else startGame(S.sel == 2) end
      return true
    elseif isExit(value) then
      return exitTool()
    end
    return true
  end

  if mode == MODE.controls then
    if isExit(value) or isEnterBreak(value) then
      S.mode = MODE.title
      tone(660, 30, true)
      return true
    end
    return true
  end

  if mode == MODE.play then
    if isEnterLong(value) or isExit(value) then
      S.mode = MODE.pause
      S.guard = 0.45
      S.resume = MODE.play
      killKey(KEY_ENTER_BREAK)
      killKey(KEY_ENTER_FIRST)
      tone(494, 40, true)
      return true
    elseif isEnterBreak(value) and S.guard <= 0 then
      S.enterBomb = true
      return true
    elseif dir ~= 0 then
      S.flipReq = true
      return true
    end
    return true
  end

  if mode == MODE.pause then
    if isEnterLong(value) and S.guard <= 0 then
      S.mode = S.resume or MODE.play
      S.guard = 0.4
      S.bombWas = true
      killKey(KEY_ENTER_BREAK)
      tone(740, 40, true)
      return true
    elseif isExit(value) and S.guard <= 0 then
      return exitTool()
    end
    return true
  end

  if mode == MODE.crash then
    if isExit(value) then
      S.mode = MODE.pause
      S.guard = 0.45
      S.resume = MODE.crash
      return true
    end
    return true
  end

  -- game over
  if isEnterBreak(value) then
    goTitle()
    return true
  elseif isExit(value) then
    return exitTool()
  end
  return true
end

------------------------------ TOOL ENTRY ---------------------------------
local function resetTitle()
  seedClock()
  S.mode = MODE.title
  S.sel = 1
  S.t = 0
  S.sndT = 0
  S.cam = BASE_COLS * STEP + 400
  S.py = H * 0.4
  S.seed = 1
  S.px = math.floor(W * 0.27)
  S.pwx = S.cam + S.px
  S.ang = 0
  S.side = 1
  S.flipT = 0
  S.flipKind = 0
  S.dirTar = 1
  S.frame = 0
  S.score = 0
  S.kills = 0
  S.lives = START_LIVES
  S.fuel = MAX_FUEL
  S.bombs = MAX_BOMBS
  S.level = 1
  S.sf = 1
  S.msg = 0
  S.practice = false
  S.bombRest = 0
  S.bombWas = false
  S.enterBomb = false
  S.guard = 0
  S.resume = MODE.play
  S.flipReq = false
  S.rollReq = false
  S.rollArmed = true
  S.invuln = 0
  S.hitFlash = 0
  S.flipRest = 0
  S.flipLast = 0
  S.flipWas = false
  S.ele = 0
  S.thr = 0
  S.bombV = 0
  S.spd = 100 * SC
  S.onGround = false
  S.rearm = 0
  S.deadT = 0
  S.vy = 0
  S.bombCool = 0
  S.newHigh = false
  S.hits = {}
  S.goScore = ""
  S.goHigh = ""
  S.last = nowSec()
  clearDead()
  for i = 1, NE do exT[i] = -1 end
  for i = 1, NB do bmOn[i] = false end
  clearBullets()
end

local function create()
  S = {}
  ensureWorld()
  resetTitle()
  loadHigh()
  S.hsStr = "HIGH SCORE  " .. tostring(S.high)
  return S
end

local function wakeup(widget)
  if widget then S = widget end
  if not S then return end
  ensureWorld()
  local now = nowSec()
  local dt = now - (S.last or now)
  S.last = now
  if dt > 0.12 then dt = 0.12 end
  if dt < 0 then dt = 0 end
  S.sndT = (S.sndT or 0) + dt

  local mode = S.mode
  if mode == MODE.title then
    S.t = (S.t or 0) + dt
    S.cam = (S.cam or 0) + 70 * SC * dt
    S.frame = (S.frame or 0) + 1
  elseif mode == MODE.controls then
    S.t = (S.t or 0) + dt
    S.cam = (S.cam or 0) + 36 * SC * dt
    S.frame = (S.frame or 0) + 1
  elseif mode == MODE.play then
    if S.guard > 0 then S.guard = S.guard - dt end
    readInputs()
    local steps, sdt = 1, dt
    if dt > 0.05 then steps, sdt = 2, dt * 0.5 end
    for _ = 1, steps do
      if S.mode == MODE.play then updatePlay(sdt) end
    end
  elseif mode == MODE.pause then
    if S.guard > 0 then S.guard = S.guard - dt end
  elseif mode == MODE.crash then
    S.deadT = (S.deadT or 0) + dt
    S.frame = (S.frame or 0) + 1
    updateEffects(dt)
    updateBombs(dt)
    if S.deadT > 1.5 then respawnOrOver() end
  end

  if lcd and lcd.invalidate then pcall(lcd.invalidate) end
  if lcd and lcd.resetFocusTimeout then pcall(lcd.resetFocusTimeout) end
end

local function paint(widget)
  if widget then S = widget end
  if not S then return end
  ensureWorld()
  S.hits = {}
  local mode = S.mode
  if mode == MODE.title then
    drawTitle()
  elseif mode == MODE.controls then
    drawControls()
    addHit(0, 0, W, H, "back")
  elseif mode == MODE.play then
    drawScene(true)
  elseif mode == MODE.pause then
    drawScene(S.resume == MODE.play)
    if S.mode == MODE.pause then
      drawPausePanel()
      addHit(0, 0, W, H, "resume")
    end
  elseif mode == MODE.crash then
    drawScene(false)
  else
    drawScene(false)
    drawOverPanel()
    addHit(0, 0, W, H, "over")
  end
end

local function event(widget, category, value, x, y)
  if widget then S = widget end
  if not S then return false end
  if category == EVT_TOUCH then
    return onTouch(value, x, y)
  end
  if category == EVT_KEY then
    if value == nil then return false end
    return onKey(value)
  end
  return false
end

local function close(widget)
  if widget then S = widget end
  if not S then return end
  if S.mode ~= MODE.title and S.mode ~= MODE.controls then
    commitScore()
  end
end

-- ETHOS loads this filename from the script folder. The reference types it as a string.
local function toolIcon()
  return "icon.png"
end

local function init()
  system.registerSystemTool({
    name = "Sky Raid",
    icon = toolIcon(),
    create = create,
    paint = paint,
    wakeup = wakeup,
    event = event,
    close = close,
    title = false,
  })
end

return {
  init = init,
  modes = {
    title = MODE.title,
    play = MODE.play,
    pause = MODE.pause,
    crash = MODE.crash,
    over = MODE.over,
    controls = MODE.controls,
  },
}
