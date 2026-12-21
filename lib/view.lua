-- the pages. The sheet itself is in sheet.lua; here, what is written on it
-- and the two other pages: the wave, and the notes.

local View = {}

local app, Path, Sheet
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function lv(x) return x <= 0 and 0 or (x >= 15 and 15 or floor(x + 0.5)) end

function View.start(a) app, Path, Sheet = a, a.Path, a.Sheet end

-- text that stays readable over a picture
local function plate(x, w, y) screen.level(0); screen.rect(x, y or 54, w, 10); screen.fill() end

-- what was just turned: its name, where it stands, its value
local function gauge(g, page)
  if page > 2 then plate(0, 128) end
  screen.level(6)
  screen.move(3, 61)
  screen.text(g.name)
  screen.level(15)
  screen.move(125, 61)
  screen.text_right(g.text)
  local a = 3 + screen.text_extents(g.name) + 5
  local b = 125 - screen.text_extents(g.text) - 5
  if g.at and b - a > 12 then
    screen.level(2)
    screen.rect(a, 58, b - a, 1)
    screen.fill()
    screen.level(10)
    screen.rect(a, 58, max(1, (b - a) * g.at), 1)
    screen.fill()
    screen.level(15)
    screen.rect(floor(a + (b - a - 2) * g.at), 56, 2, 5)
    screen.fill()
  end
end

-- three values along the bottom, one an encoder
local function three(a, b, c, l)
  screen.level(l or 9)
  screen.move(3, 62)
  screen.text(a)
  screen.move(64, 62)
  screen.text_center(b)
  screen.move(125, 62)
  screen.text_right(c)
end

-- ------------------------------------------------------------------------
-- the sheet

local stitches = 0               -- the thread comes up when it is changed

local function sheet_page(now, dt)
  local opening = app.opening()
  local want = (app.page() == 2 or now < app.thread_until()) and 13 or 10.5
  stitches = stitches + (want - stitches) * min(1, dt * 6)
  Sheet.paint(app.cloth, {
    fabric = params:get("fabric"), path = app.path(), run = app.run(),
    thread = opening and 0 or stitches, ink = app.ink(),
    -- where something is written along the bottom, the sheet goes into the dark
    dark = not opening and (app.page() == 2 or app.gauge() or type(app.hint()) == "table") and 49 or nil,
  })
  Sheet.show()
  if opening then
    app.caption()
    return
  end
  if app.gauge() or app.hint() then return end
  if app.page() == 2 then
    three(params:string("fabric"), params:string("path"), params:string("pegs"))
    return
  end
  local s = app.chord_text()
  if s then
    -- edged with black, for when the sheet hangs as low as this
    local x = 125 - screen.text_extents(s)
    screen.level(0)
    for q = 1, 4 do
      screen.move(x + (q == 1 and -1 or (q == 2 and 1 or 0)), 62 + (q == 3 and -1 or (q == 4 and 1 or 0)))
      screen.text(s)
    end
    screen.level(app.frozen() and 5 or 11)
    screen.move(x, 62)
    screen.text(s)
  end
end

-- ------------------------------------------------------------------------
-- the wave: the last shapes one behind the other, the one heard in front,
-- and its harmonics

local PAST = 11
local past = {}                  -- shapes, the newest first: 64 heights each
local since = 0
local bins = {}

local function remember(wave, size)
  local t = past[PAST]
  if t then table.remove(past) else t = {} end
  for k = 1, 64 do t[k] = wave[2 * k - 1] * size end
  table.insert(past, 1, t)
end

local function wave_page(now, dt)
  local wave, size = app.wave(), app.size()
  since = since + dt
  if since > 0.09 and not app.frozen() then
    since = 0
    remember(wave, size)
  end
  screen.line_width(1)
  local base = 36
  -- from the furthest to the nearest, each hiding what is behind it
  for n = #past, 1, -1 do
    local q = past[n]
    local f = 1 - n * 0.037
    local y0 = base - n * 2.35
    local x0, dx = 64 - 60 * f, 120 * f / 63
    screen.level(0)
    screen.move(x0, y0 + 6)
    for k = 1, 64 do screen.line(x0 + (k - 1) * dx, y0 - q[k] * 7.5 * f) end
    screen.line(x0 + 63 * dx, y0 + 6)
    screen.fill()
    screen.level(lv(9.5 - n * 0.75))
    screen.move(x0, y0 - q[1] * 7.5 * f)
    for k = 2, 64 do screen.line(x0 + (k - 1) * dx, y0 - q[k] * 7.5 * f) end
    screen.stroke()
  end
  screen.level(0)
  screen.move(4, base + 8)
  for k = 1, 128 do screen.line(4 + (k - 1) * 120 / 127, base - wave[k] * size * 7) end
  screen.line(124, base + 8)
  screen.fill()
  screen.level(15)
  screen.move(4, base - wave[1] * size * 7)
  for k = 2, 128 do screen.line(4 + (k - 1) * 120 / 127, base - wave[k] * size * 7) end
  screen.stroke()
  -- the harmonics, in decibels: the note's own, and between them those of
  -- the octave under it
  screen.level(0)
  screen.rect(0, 46, 128, 18)
  screen.fill()
  Path.spectrum(wave, 40, bins)
  for pass = 0, 1 do
    screen.level(pass == 0 and 5 or 12)
    for h = 1, 40 do
      if h % 2 == 1 - pass then
        local d = 1 + math.log(max(1e-6, bins[h] * size)) / 2.302585 / 2.2     -- 44 dB high
        if d > 0 then
          local y = max(1, floor(d * 10 + 0.5))
          screen.rect(4 + (h - 1) * 3, 54 - y, 2, y)
        end
      end
    end
    screen.fill()
  end
  screen.level(6)
  screen.move(3, 8)
  screen.text(params:string("path"))
  screen.move(125, 8)
  screen.text_right(app.chord_text() or "")
  if not app.gauge() and not app.hint() then
    local function whole(id) return floor(params:get(id) * 100 + 0.5) end
    three("tone " .. params:string("tone"), "width " .. whole("width"), "room " .. whole("room"))
  end
end

-- ------------------------------------------------------------------------
-- the notes: a string for each voice, moving as it sounds; and the list

local function notes_page(now)
  local wave, size = app.wave(), app.size()
  local v = app.voices()
  local n = #v
  local dy = min(10, 50 / max(1, n))
  for i = 1, n do
    local q = v[i]
    local y = 57 - (i - 1) * dy - (50 - n * dy) / 2
    screen.level(lv(3 + 12 * q.amp))
    screen.move(1, y + 2)
    screen.text(q.name)
    -- the higher it sounds, the closer its turns
    local step = max(0.7, 1 + 0.9 * math.log(q.hz / 73, 2))
    local k = now * 40 % 128
    screen.level(lv(2 + 11 * q.amp))
    for x = 0, 27 do
      local i0 = floor(k + x * step)
      local e = min(1, x / 4, (27 - x) / 4)
      local h = (wave[i0 % 128 + 1] + wave[(i0 + 1) % 128 + 1]) * 0.5
      local yy = floor(y - h * size * q.amp * e * min(5, dy * 0.48)) - 0.5
      if x == 0 then screen.move(20.5 + x, yy) else screen.line(20.5 + x, yy) end
    end
    screen.stroke()
  end
  local items, sel = app.items(), app.item()
  local first = max(1, min(sel - 3, #items - 6))
  for r = 0, 6 do
    local it = items[first + r]
    if it then
      local y = 8 + r * 9
      local on = first + r == sel
      if on then
        screen.level(2)
        screen.rect(52, y - 7, 76, 9)
        screen.fill()
      end
      screen.level(on and 12 or 4)
      screen.move(54, y)
      screen.text(it.name)
      screen.level(on and 15 or 7)
      screen.move(126, y)
      screen.text_right(tostring(params:string(it.id)))
    end
  end
end

-- ------------------------------------------------------------------------

function View.draw(now, dt)
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)
  local p = app.page()
  if app.opening() then
    sheet_page(now, dt)
    screen.update()
    return
  end
  if p <= 2 then sheet_page(now, dt)
  elseif p == 3 then wave_page(now, dt)
  else notes_page(now) end
  local g = app.gauge()
  if g and not (p == 4 and g.listed) then gauge(g, p)
  else
    local s = app.hint()
    if type(s) == "table" then
      -- what the three encoders are here, each where its value will be
      if p > 2 then plate(0, 128) end
      three(s[1], s[2], s[3], 15)
    elseif s then
      local w = screen.text_extents(s) + 8
      plate(64 - w / 2, w)
      screen.level(13)
      screen.move(64, 61)
      screen.text_center(s)
    end
  end
  if app.frozen() and p <= 3 and not g then
    -- time is stopped: two bars, as on a tape machine
    local y = p == 3 and 13 or 56
    screen.level(0)
    screen.rect(2, y - 1, 8, 8)
    screen.fill()
    screen.level(15)
    screen.rect(3, y, 2, 6)
    screen.rect(7, y, 2, 6)
    screen.fill()
  end
  screen.update()
end

return View
