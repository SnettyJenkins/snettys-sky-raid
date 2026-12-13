-- Headless ETHOS API simulation for Snetty's Sky Raid.
-- Run from the repository root:
--   lua5.4 ethos/tests/sim_ethos.lua
--
-- Steps create, menu keys and touch, Play, Practice, Controls, sticks,
-- switches, bombs, refuel, guns, crash / game over, high score, and close
-- on both 800x480 and 480x320.

local script = "ethos/snettys-sky-raid/main.lua"
local iconDir = "ethos/snettys-sky-raid/"

do
  local f = io.open(script, "r")
  if not f then
    error("run from the repository root so " .. script .. " can be loaded")
  end
  f:close()
end

EVT_KEY = 1
EVT_TOUCH = 2
KEY_ENTER_FIRST = 32
KEY_ENTER_BREAK = 33
KEY_ENTER_LONG = 35
KEY_EXIT_FIRST = 36
KEY_EXIT_BREAK = 34
KEY_EXIT_LONG = 37
KEY_RTN_FIRST = 136
KEY_RTN_BREAK = 134
KEY_RTN_LONG = 137
KEY_ROTARY_LEFT = 4099
KEY_ROTARY_RIGHT = 4100
ROTARY_LEFT = 4099
ROTARY_RIGHT = 4100
KEY_UP_BREAK = 50
KEY_DOWN_BREAK = 51
KEY_LEFT_BREAK = 52
KEY_RIGHT_BREAK = 53
KEY_PAGE_UP = 60
KEY_PAGE_DOWN = 61
KEY_PAGE_PREVIOUS = 62
KEY_PAGE_NEXT = 63
TOUCH_START = 16640
TOUCH_END = 16641
TOUCH_MOVE = 16642
TOUCH_LONG = 16643

CATEGORY_ANALOG = 7
ANALOG_STICK_RUDDER = 0
ANALOG_STICK_ELEVATOR = 1
ANALOG_STICK_THROTTLE = 2
ANALOG_STICK_AILERON = 3

FONT_XXS, FONT_XS, FONT_S, FONT_STD = 1, 2, 3, 4
FONT_L, FONT_XL, FONT_XXL = 5, 6, 7
local FONT_CW = { [1]=7, [2]=8, [3]=10, [4]=12, [5]=14, [6]=18, [7]=22 }
local FONT_CH = { [1]=13, [2]=15, [3]=18, [4]=22, [5]=26, [6]=34, [7]=40 }

local windowW, windowH = 800, 480
local sources = { ele = 0, thr = 0, ail = 0, sh = 0, sa = 0 }
local useRaw = true
local blind = false
local registered
local exited = false
local draws = { filled = 0, rect = 0, line = 0, circle = 0, filledCircle = 0, text = 0, font = 0, color = 0 }
local texts = {}
local tones = {}
local invalidates = 0

local function resetStats()
  draws = { filled = 0, rect = 0, line = 0, circle = 0, filledCircle = 0, text = 0, font = 0, color = 0 }
  texts = {}
  tones = {}
  invalidates = 0
  exited = false
end

local function makeSource(key)
  local src = {}
  function src:rawValue()
    if not useRaw then return nil end
    return sources[key]
  end
  function src:value()
    if useRaw then return sources[key] end
    return sources[key] / 10.24
  end
  function src:maximum()
    if useRaw then return 1024 end
    return 100
  end
  function src:minimum()
    return -self:maximum()
  end
  function src:name()
    return key
  end
  return src
end

local sticks = {
  ele = makeSource("ele"),
  thr = makeSource("thr"),
  ail = makeSource("ail"),
  sh = makeSource("sh"),
  sa = makeSource("sa"),
}

local function num(v, what)
  if type(v) ~= "number" then
    error(what .. " expected number, got " .. type(v))
  end
end

lcd = {
  RGB = function(r, g, b, a)
    num(r, "R"); num(g, "G"); num(b, "B")
    if a ~= nil then num(a, "A") end
    return r * 65536 + g * 256 + b
  end,
  color = function(c)
    if c == nil then error("lcd.color(nil)") end
    lcd._color = c
    draws.color = draws.color + 1
    return c
  end,
  font = function(f)
    if f == nil then error("lcd.font(nil)") end
    lcd._font = f
    draws.font = draws.font + 1
    return f
  end,
  getTextSize = function(text)
    if lcd._font == nil then error("getTextSize before lcd.font") end
    if type(text) ~= "string" then error("getTextSize text is " .. type(text)) end
    local cw = FONT_CW[lcd._font] or 10
    local ch = FONT_CH[lcd._font] or 16
    return #text * cw, ch
  end,
  getWindowSize = function()
    return windowW, windowH
  end,
  drawFilledRectangle = function(x, y, w, h, extra)
    if extra ~= nil then error("drawFilledRectangle takes no color argument") end
    if lcd._color == nil then error("filled rect without color") end
    num(x, "x"); num(y, "y"); num(w, "w"); num(h, "h")
    if w < 1 or h < 1 then error("non-positive filled rect " .. w .. "x" .. h) end
    draws.filled = draws.filled + 1
  end,
  drawRectangle = function(x, y, w, h, thickness)
    if lcd._color == nil then error("rect without color") end
    num(x, "x"); num(y, "y"); num(w, "w"); num(h, "h")
    if thickness ~= nil then num(thickness, "thickness") end
    if w < 1 or h < 1 then error("non-positive rect") end
    draws.rect = draws.rect + 1
  end,
  drawLine = function(x1, y1, x2, y2, extra)
    if extra ~= nil then error("drawLine takes no color/style argument") end
    if lcd._color == nil then error("line without color") end
    num(x1, "x1"); num(y1, "y1"); num(x2, "x2"); num(y2, "y2")
    draws.line = draws.line + 1
  end,
  drawCircle = function(x, y, r, extra)
    if extra ~= nil then error("drawCircle takes no color argument") end
    if lcd._color == nil then error("circle without color") end
    num(x, "x"); num(y, "y"); num(r, "r")
    if r < 1 then error("circle radius " .. r) end
    draws.circle = draws.circle + 1
  end,
  drawFilledCircle = function(x, y, r, extra)
    if extra ~= nil then error("drawFilledCircle takes no color argument") end
    if lcd._color == nil then error("filled circle without color") end
    num(x, "x"); num(y, "y"); num(r, "r")
    if r < 1 then error("filled circle radius " .. r) end
    draws.filledCircle = draws.filledCircle + 1
  end,
  drawText = function(x, y, text, flags)
    if lcd._color == nil then error("text without color") end
    if lcd._font == nil then error("text without font") end
    num(x, "x"); num(y, "y")
    if type(text) ~= "string" then error("drawText text is " .. type(text)) end
    if flags ~= nil then error("drawText flags are not used; got " .. tostring(flags)) end
    texts[text] = true
    draws.text = draws.text + 1
  end,
  invalidate = function()
    invalidates = invalidates + 1
  end,
  resetFocusTimeout = function() end,
  loadMask = function(path)
    local candidates = { iconDir .. path, path }
    for i = 1, #candidates do
      local f = io.open(candidates[i], "rb")
      if f then
        local sig = f:read(8)
        f:close()
        if not sig or sig:sub(1, 4) ~= "\137PNG" then
          error("icon is not a PNG: " .. candidates[i])
        end
        return { kind = "mask", path = candidates[i] }
      end
    end
    return nil
  end,
}

system = {
  registerSystemTool = function(tool)
    if type(tool) ~= "table" then error("registerSystemTool expects a table") end
    if tool.name ~= "Sky Raid" then error("tool name is " .. tostring(tool.name)) end
    for _, k in ipairs({ "icon", "create", "paint", "wakeup", "event", "close" }) do
      if tool[k] == nil then error("missing tool field " .. k) end
    end
    registered = tool
  end,
  getSource = function(spec)
    if blind then return nil end
    if type(spec) == "table" and spec.category == CATEGORY_ANALOG then
      if spec.member == ANALOG_STICK_ELEVATOR then return sticks.ele end
      if spec.member == ANALOG_STICK_THROTTLE then return sticks.thr end
      if spec.member == ANALOG_STICK_AILERON then return sticks.ail end
      return nil
    end
    if type(spec) ~= "string" then return nil end
    local n = spec:lower()
    if n == "elevator" or n == "ele" then return sticks.ele end
    if n == "throttle" or n == "thr" then return sticks.thr end
    if n == "aileron" or n == "ail" then return sticks.ail end
    if n == "sh" or n == "switch h" or n == "swh" then return sticks.sh end
    if n == "sa" or n == "switch a" or n == "swa" then return sticks.sa end
    return nil
  end,
  playTone = function(freq, duration, pause)
    num(freq, "freq"); num(duration, "duration")
    if pause ~= nil then num(pause, "pause") end
    tones[#tones + 1] = freq
  end,
  killEvents = function(value)
    if value == nil then error("killEvents nil") end
  end,
  exit = function()
    exited = true
  end,
  getStickMode = function()
    return 2
  end,
}

local function fileScore(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return tonumber((data or ""):match("%d+"))
end

local function writeScore(path, text)
  local f = assert(io.open(path, "w"))
  f:write(text)
  f:close()
end

local function runSuite(w, h, path)
  windowW, windowH = w, h
  sources.ele, sources.thr, sources.ail, sources.sh, sources.sa = 0, 0, 0, 0, 0
  useRaw = true
  blind = false
  resetStats()
  os.remove(path)
  SKY_RAID_HIGHSCORE_FILE = path

  local clock = 8000
  os.clock = function() return clock end

  local mod = dofile(script)
  mod.init()
  local tool = registered
  local modes = mod.modes
  if tool.icon ~= "icon.png" then
    error("tool icon should be the PNG filename, got " .. tostring(tool.icon))
  end
  local iconFile = io.open(iconDir .. "icon.png", "rb")
  if not iconFile then error("missing ethos/snettys-sky-raid/icon.png") end
  local sig = iconFile:read(8)
  iconFile:close()
  if not sig or sig:sub(1, 4) ~= "\137PNG" then error("icon.png is not a PNG") end

  local widget
  local function dump()
    if not widget then return "" end
    return string.format(
      " mode=%s sel=%s score=%s high=%s lives=%s fuel=%.2f bombs=%s lv=%s msg=%s ang=%.3f side=%s pwx=%.1f py=%.1f spd=%.1f ele=%.1f prac=%s inv=%.2f %dx%d",
      tostring(widget.mode), tostring(widget.sel), tostring(widget.score), tostring(widget.high),
      tostring(widget.lives), widget.fuel or -1, tostring(widget.bombs), tostring(widget.level),
      tostring(widget.msg), widget.ang or 0, tostring(widget.side), widget.pwx or -1, widget.py or -1,
      widget.spd or -1, widget.ele or 0, tostring(widget.practice), widget.invuln or -1, w, h)
  end
  local function must(cond, msg)
    if not cond then error(msg .. dump(), 2) end
  end
  local function call(fn, what)
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then error(what .. ":\n" .. err, 0) end
  end
  local function step(dt)
    clock = clock + dt
    call(function()
      tool.wakeup(widget)
      tool.paint(widget)
    end, "step")
  end
  local function key(value)
    local ret
    call(function()
      ret = tool.event(widget, EVT_KEY, value, 0, 0)
    end, "key")
    return ret
  end
  local function tap(x, y)
    local ret
    call(function()
      ret = tool.event(widget, EVT_TOUCH, TOUCH_END, x, y)
    end, "touch")
    return ret
  end
  local function paintOnly()
    call(function() tool.paint(widget) end, "paint")
  end

  -- Corrupt save, then a real one.
  writeScore(path, "not-a-score")
  widget = tool.create()
  must(widget.high == 0, "corrupt high score should load as 0")
  writeScore(path, "42\n")
  widget = tool.create()
  must(widget.high == 42, "expected high score 42")
  must(widget.mode == modes.title, "create should open the title")
  must(widget.w == w and widget.h == h, "window size not applied")
  local expectScale = math.min(w / 480, h / 272)
  must(math.abs(widget.scale - expectScale) < 1e-9, "unexpected scale " .. tostring(widget.scale))
  paintOnly()
  must(widget.layoutBottom and widget.layoutBottom <= h + 1, "title layout overflow")
  must(texts["Snetty's Sky Raid"], "title text missing")
  must(texts["PLAY"] and texts["PRACTICE"] and texts["CONTROLS"], "menu labels missing")
  must(draws.filled > 20 and draws.line > 10 and draws.filledCircle > 0 and draws.circle > 0, "title did not draw")

  local sel = widget.sel
  key(KEY_DOWN_BREAK)
  must(widget.sel == (sel % 3) + 1, "KEY_DOWN did not move the menu")
  key(KEY_ROTARY_LEFT)
  must(widget.sel == sel, "rotary left did not undo the move")
  key(KEY_ROTARY_RIGHT)
  key(KEY_ROTARY_RIGHT)
  must(widget.sel == 3, "menu did not reach Controls")
  must(key(KEY_ENTER_BREAK) == true, "enter should be consumed")
  must(widget.mode == modes.controls, "did not open controls")
  paintOnly()
  must(texts["GUNS FIRE FROM LEVEL 3"], "controls missing gun level")
  must(texts["Refuel/rearm: fly low + slow over a runway"], "controls missing refuel tip")
  must(widget.layoutBottom and widget.layoutBottom <= h + 1, "controls layout overflow")
  key(KEY_RTN_BREAK)
  must(widget.mode == modes.title, "RTN should leave controls")

  paintOnly()
  local practiceHit
  for i = 1, #(widget.hits or {}) do
    local hit = widget.hits[i]
    if hit.id == 2 then practiceHit = hit end
  end
  must(practiceHit ~= nil, "practice button has no touch target")
  tap(practiceHit.x + practiceHit.w / 2, practiceHit.y + practiceHit.h / 2)
  must(widget.mode == modes.play and widget.practice == true, "touch did not start practice")
  must(#tones > 0, "no tone on start")

  local function capture()
    return {
      pwx = widget.pwx, py = widget.py, ang = widget.ang, spd = widget.spd,
      px = widget.px, cam = widget.cam, side = widget.side,
    }
  end
  local function restore(sp)
    widget.pwx = sp.pwx
    widget.py = sp.py
    widget.ang = sp.ang
    widget.spd = sp.spd
    widget.px = sp.px
    widget.cam = sp.cam
    widget.side = sp.side
    widget.flipT = 0
    widget.flipKind = 0
    widget.onGround = true
    widget.vy = 0
  end

  local function steer()
    local target = widget.h * 0.38
    if widget.py > target + 18 then
      sources.ele = -640
    elseif widget.py < target - 18 then
      sources.ele = 360
    else
      sources.ele = 0
    end
    sources.thr = 1024
    sources.ail = 0
  end

  local function slotWorld(k)
    local dens = widget.dens or 0.68
    local r = math.sin(k * 12.9898 + widget.seed * 78.233) * 43758.5453
    r = r - math.floor(r)
    if r >= dens then return nil end
    local u = r / dens
    local tx = (k + 0.15 + 0.7 * u) * widget.slot
    local p = math.floor(tx / widget.step) % widget.baseCols
    if p < widget.flatCols + widget.rampCols + 3 or p >= widget.baseCols - widget.rampCols - 3 then
      return nil
    end
    return tx
  end

  local function nextTarget()
    local dir = (math.cos(widget.ang) >= 0) and 1 or -1
    local k0 = math.floor(widget.pwx / widget.slot)
    local best
    for n = 0, 50 do
      local tx = slotWorld(k0 + dir * n)
      if tx and (tx - widget.pwx) * dir > 12 then
        local ahead = (tx - widget.pwx) * dir
        if not best or ahead < best.ahead then
          best = { x = tx, ahead = ahead }
        end
      end
    end
    return best
  end

  local function wantBomb()
    if widget.bombs <= 0 or math.abs(widget.ang) > 0.45 then return false end
    local tgt = nextTarget()
    if not tgt then return false end
    local ground = widget.h - 55 * widget.scale
    local fall = ground - (widget.py + 9 * widget.scale)
    if fall < 20 then fall = 20 end
    local t = math.sqrt((2 * fall) / (280 * widget.scale))
    local lead = math.abs(widget.spd) * 0.9 * t
    if tgt.ahead < lead + 70 and tgt.ahead > lead - 45 then return true end
    if tgt.ahead < 36 then return true end
    return false
  end

  local function fly(limit, bombing)
    local t = 0
    local lastBomb = -1
    while t < limit do
      if widget.mode ~= modes.play then return t end
      steer()
      local drop = bombing and wantBomb() and (t - lastBomb) > 0.28
      if drop then
        sources.sh = 1024
        step(0.03)
        t = t + 0.03
        sources.sh = 0
        lastBomb = t
      else
        sources.sh = 0
        step(0.03)
        t = t + 0.03
      end
      if bombing and widget.score >= 100 and t > lastBomb + 1.1 then
        return t
      end
    end
    return t
  end

  -- Sticks are read, including a percent-scaled source (no rawValue).
  local spawn = capture()
  useRaw = false
  sources.ele = -512
  sources.thr = 256
  step(0.03)
  must(math.abs(widget.ele + 512) < 1, "percent elevator was not scaled")
  must(math.abs(widget.thr - 256) < 1, "percent throttle was not scaled")
  useRaw = true
  sources.ele = 0
  sources.thr = 0
  restore(spawn)

  must(widget.bombs == 10, "practice should start with 10 bombs")
  sources.sh = 1024
  step(0.03)
  sources.sh = 0
  step(0.06)
  must(widget.bombs == 9, "SH did not drop a bomb")

  fly(11, true)
  must(widget.mode == modes.play, "practice flight left play")
  must(widget.score >= 100, "practice bombing did not score")
  must(widget.bombs < 10, "practice never dropped after the first bomb")
  must(widget.lives == 3, "practice lost a life")

  -- Missing sources fall back to neutral instead of throwing.
  blind = true
  step(0.05)
  must(widget.ele == 0 and widget.thr == 0, "missing source did not fall back to 0")
  must(widget.mode == modes.play, "blind step crashed")
  blind = false

  widget.level = 3
  local toneBefore = #tones
  -- Slow cruise so a tank stays on screen long enough to finish its warning.
  do
    local t = 0
    while t < 4.2 do
      if widget.mode ~= modes.play then break end
      local target = widget.h * 0.38
      if widget.py > target + 18 then sources.ele = -420
      elseif widget.py < target - 18 then sources.ele = 280
      else sources.ele = 0 end
      sources.thr = -700
      sources.sh = 0
      sources.ail = 0
      step(0.03)
      t = t + 0.03
    end
  end
  must(widget.mode == modes.play, "gun phase left play")
  local heardGun = false
  for i = toneBefore + 1, #tones do
    if tones[i] >= 900 and tones[i] <= 1000 then heardGun = true end
  end
  must(heardGun, "tanks did not fire")

  local side0 = widget.side
  sources.ele = 0
  sources.ail = 900
  step(0.03)
  sources.ail = 0
  for _ = 1, 30 do
    step(0.03)
    if widget.flipT == 0 and widget.side ~= side0 then break end
  end
  must(widget.side ~= side0 and widget.flipT == 0, "roll stick did not half-roll")
  must(widget.mode == modes.play, "roll crashed")
  sources.ail = -920
  step(0.03)
  sources.ail = 0
  for _ = 1, 30 do
    step(0.03)
    if widget.flipT == 0 and widget.side == side0 then break end
  end
  must(widget.side == side0 and widget.flipT == 0, "second roll did not return upright")

  local ang0 = widget.ang
  sources.sa = 1024
  step(0.04)
  for _ = 1, 22 do step(0.03) end
  must(math.abs(widget.ang - ang0) > 1.0, "SA did not turn around")
  must(widget.mode == modes.play, "turnaround crashed")
  sources.sa = 0
  step(0.04)
  for _ = 1, 22 do
    steer()
    step(0.03)
  end

  -- Rotary also requests a turnaround.
  local ang1 = widget.ang
  key(KEY_ROTARY_RIGHT)
  for _ = 1, 22 do step(0.03) end
  must(math.abs(widget.ang - ang1) > 1.0 or widget.side ~= side0, "rotary did not flip")

  -- Moderate forward stick dives. Full forward is an outside loop and can
  -- miss both the ground and the top of the screen.
  sources.ele = 700
  sources.thr = 200
  sources.ail = 0
  sources.sa = 0
  for _ = 1, 220 do
    step(0.03)
    if widget.mode ~= modes.play then break end
  end
  must(widget.mode == modes.crash, "practice did not crash")
  must(widget.lives == 3, "practice crash spent a life")
  for _ = 1, 90 do
    step(0.03)
    if widget.mode ~= modes.crash then break end
  end
  must(widget.mode == modes.play, "practice did not respawn")
  must(widget.lives == 3, "respawn changed practice lives")

  sources.ele = 0
  key(KEY_ENTER_LONG)
  must(widget.mode == modes.pause, "ENTER long did not pause")
  paintOnly()
  must(texts["PAUSED"], "pause panel missing")
  tap(w / 2, h / 2)
  must(widget.mode == modes.play, "tap did not resume")
  key(KEY_ENTER_LONG)
  must(widget.mode == modes.pause, "second pause failed")
  for _ = 1, 20 do step(0.03) end
  local exitRet = key(KEY_RTN_BREAK)
  must(exitRet == false, "pause RTN should close the tool")
  must(exited, "system.exit was not called")
  must(fileScore(path) == 42, "practice wrote the high score")

  -- Play: refuel on the runway, bomb for a saved score, then lose three lives.
  exited = false
  sources.ele, sources.thr, sources.ail, sources.sh, sources.sa = 0, 0, 0, 0, 0
  widget = tool.create()
  must(widget.high == 42, "reload lost the seeded high score")
  paintOnly()
  must(key(KEY_ENTER_BREAK) == true, "enter play")
  must(widget.mode == modes.play and widget.practice == false, "did not start play")

  spawn = capture()
  sources.sh = 1024
  step(0.03)
  sources.sh = 0
  step(0.05)
  must(widget.bombs == 9, "play bomb did not drop")
  sources.ele = 0
  sources.thr = 1024
  for _ = 1, 8 do step(0.03) end
  local fuelA = widget.fuel
  must(fuelA < 99.6, "fuel did not burn on the runway")
  must(widget.msg == 2, "fast pass should ask to slow down")
  sources.thr = -1024
  for _ = 1, 16 do step(0.03) end
  must(widget.mode == modes.play, "refuel taxi crashed")
  must(widget.fuel > fuelA + 0.4, "idle runway pass did not refuel")
  must(widget.bombs == 10, "idle runway pass did not rearm")
  must(widget.msg == 1, "missing REFUEL message")
  must(texts["REFUEL + REARM"], "refuel banner was not drawn")
  -- The taxi uses up the strip the takeoff needs; put the plane back on the numbers.
  restore(spawn)
  widget.bombs = 10
  widget.fuel = widget.fuel

  fly(12, true)
  must(widget.mode == modes.play, "play flight left play")
  must(widget.score >= 100, "play bombing did not score")
  local fuelCruise = widget.fuel
  must(fuelCruise < 98, "fuel did not burn in flight")

  local function dieOnce()
    sources.ele = 700
    sources.thr = 200
    sources.ail = 0
    sources.sh = 0
    sources.sa = 0
    for _ = 1, 220 do
      step(0.03)
      if widget.mode ~= modes.play then break end
    end
    must(widget.mode == modes.crash or widget.mode == modes.over, "did not crash")
    if widget.mode == modes.crash then
      for _ = 1, 90 do
        step(0.03)
        if widget.mode ~= modes.crash then break end
      end
    end
  end

  dieOnce()
  must(widget.mode == modes.play and widget.lives == 2, "first life was not lost")
  dieOnce()
  must(widget.mode == modes.play and widget.lives == 1, "second life was not lost")
  dieOnce()
  must(widget.mode == modes.over and widget.lives == 0, "game over did not trigger")
  must(widget.newHigh == true, "new high flag")
  must(widget.high == widget.score and widget.high >= 100, "high score value")
  paintOnly()
  must(texts["GAME OVER"], "game over panel missing")
  local saved = fileScore(path)
  must(saved == widget.high, "high score file mismatch")

  key(KEY_ENTER_BREAK)
  must(widget.mode == modes.title, "ENTER should return to the title")
  must(widget.hsStr and widget.hsStr:find(tostring(widget.high), 1, true), "title high score text")

  call(function() tool.close(widget) end, "close")
  widget = tool.create()
  must(widget.high == saved, "create did not reload the high score")
  call(function() tool.close(widget) end, "close title")
  must(fileScore(path) == saved, "closing the title rewrote the high score")
  exited = false
  local closed = key(KEY_EXIT_BREAK)
  must(closed == false and exited, "title RTN should exit")

  must(invalidates > 10, "wakeup did not invalidate")
  must(#tones > 5, "too few tones")
  print(string.format(
    "%dx%d ok  score=%d  high=%d  tones=%d  draws filled=%d line=%d circle=%d text=%d",
    w, h, saved, widget.high, #tones, draws.filled, draws.line, draws.circle, draws.text))
end

runSuite(800, 480, "/tmp/skyraid-800.dat")
runSuite(480, 320, "/tmp/skyraid-480.dat")
print("ethos simulation passed")
