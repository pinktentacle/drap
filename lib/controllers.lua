-- the controllers, all optional and all at once if wanted: a grid (64, 128
-- or 256), an arc (2 or 4 rings), knobs (a Midi Fighter Twister) and faders
-- (a 16n), found by the names they give. What they show and do is the
-- script's own: see the app table in drap.lua.

local C = {}

local app
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

---------------------------------------------------------------------------
-- the grid is the sheet. What a key is: a kind, and where or which.
--   peg      a peg (two on a 64)
--   cloth    a point of the sheet, i across, j down
--   step     a note: a step of the scale, for the chord made by hand
--   key      a note, for as long as it is held
--   chord, path, fabric   one of them
--   freeze, pegs, shake

local g
local LAYOUT = {}

local function cell(l, kind, x, y, a, b) l[#l + 1] = { kind = kind, x = x, y = y, a = a, b = b } end

-- the low row while K1 is held: the chords, the threads, freeze
local function second(l, cols, y)
  for d = 1, 7 do cell(l, "chord", d, y, d + 1) end
  if cols == 8 then cell(l, "freeze", 8, y) return end
  cell(l, "chord", 8, y, 1)
  for n = 1, 6 do cell(l, "path", 9 + n, y, n) end
  cell(l, "freeze", 16, y)
end

do
  -- 8 x 8: every second column of the sheet
  local l = { more = {} }
  for x = 1, 8 do
    cell(l, "peg", x, 1, 2 * x - 1, 2 * x)
    for y = 2, 7 do cell(l, "cloth", x, y, 2 * x - (x <= 4 and 1 or 0), 2 + (y - 2) * 1.2) end
    cell(l, "step", x, 8, x - 1)
  end
  second(l.more, 8, 8)
  LAYOUT[64] = l

  -- 16 x 8: a key a column; the seven rows under the pegs on six
  l = { more = {} }
  for x = 1, 16 do
    cell(l, "peg", x, 1, x)
    for y = 2, 7 do cell(l, "cloth", x, y, x, 2 + (y - 2) * 1.2) end
    cell(l, "step", x, 8, x - 1)
  end
  second(l.more, 16, 8)
  LAYOUT[128] = l

  -- 16 x 16: a key for each point; under it what it is made of and how it is
  -- read, the chords, and a keyboard in the scale, three steps a row
  l = { more = {} }
  for x = 1, 16 do
    cell(l, "peg", x, 1, x)
    for y = 2, 8 do cell(l, "cloth", x, y, x, y) end
    for y = 11, 16 do cell(l, "key", x, y, x - 1 + (16 - y) * 3) end
  end
  for n = 1, 5 do cell(l, "fabric", n, 9, n) end
  for n = 1, 6 do cell(l, "path", 6 + n, 9, n) end
  cell(l, "pegs", 14, 9)
  cell(l, "shake", 15, 9)
  cell(l, "freeze", 16, 9)
  for d = 0, 7 do cell(l, "chord", d + 1, 10, d + 1) end
  LAYOUT[256] = l
end

local function layout()
  local cols, rows = g.cols or 0, g.rows or 0
  if cols < 16 then return LAYOUT[64] end
  return LAYOUT[rows < 16 and 128 or 256]
end

-- the second row of functions is there while K1 is held
local function row_more(l) return app.k1() and #l.more > 0 end

local shown, shown_on = {}, nil  -- [y * 100 + x] the level it has, on which grid
local held = {}                  -- [y * 100 + x] a key down: what it did

local function note_of(step)
  return app.Notes.step(params:get("root"), params:get("scale"), step)
end

-- the height of the sheet at a key, sagging and falling as it does
local bright, dark = 1, 3
local function height(c)
  local cloth = app.cloth
  local j = c.b - cloth.drop[c.a]
  if not cloth.hung and cloth.drop[8] > cloth.FLOOR - 1.5 then
    -- on the ground: the lowest row is the heap
    if c.b < 7.9 then return c.b > 6.5 and 2 or 0 end
    j = 4
  elseif j < 0.4 then return 0 end
  j = max(1, min(8, j))
  local j0 = min(7, floor(j))
  local f = j - j0
  local z = cloth.z
  local k = j0 * cloth.P + c.a + 1
  local h = z[k] + (z[k + cloth.P] - z[k]) * f
  return max(0, min(14, dark + h * (h > 0 and bright or bright * 0.6)))
end

local function level(c)
  local kind, a = c.kind, c.a
  if kind == "cloth" then
    return held[c.y * 100 + c.x] and 15 or height(c)
  elseif kind == "peg" then
    local cloth = app.cloth
    local on = cloth.peg[a] and cloth.drop[a] < 0.6
    if c.b then
      local other = cloth.peg[c.b] and cloth.drop[c.b] < 0.6
      return (on and other) and 8 or ((on or other) and 5 or 1)
    end
    return on and 8 or 1
  elseif kind == "step" or kind == "key" then
    local note = note_of(a)
    local now = app.sounding(note)
    if now > 0 then return 8 + floor(7 * now) end
    if kind == "step" and app.in_hand(a) then return 12 end
    if app.in_chord(note) then return 7 end
    return a % app.Notes.octave(params:get("scale")) == 0 and 4 or 1
  elseif kind == "chord" then
    if params:get("chord") == a and not app.hand_chosen() then return 15 end
    return a == 1 and 3 or (app.degree() == a - 1 and 8 or 4)
  elseif kind == "path" or kind == "fabric" then return params:get(kind) == a and 13 or 4
  elseif kind == "freeze" then return app.frozen() and 15 or 4
  elseif kind == "pegs" then return app.cloth.hung and 10 or 3
  else return held[c.y * 100 + c.x] and 15 or 5 end
end

local function grid_redraw()
  if not g.device then return end
  local l = layout()
  local on = tostring(g.device) .. (g.cols or 0) .. "x" .. (g.rows or 0)
  if on ~= shown_on then
    shown, shown_on, held = {}, on, {}
    g:all(0)
  end
  -- a little motion is made as plain as a lot
  bright = 10 / (0.4 + 1.2 * app.rms())
  dark = 3.2
  local changed = false
  local opening = app.opening()
  local function put(c, v)
    v = floor(v + 0.5)
    local at = c.y * 100 + c.x
    if shown[at] ~= v then
      shown[at] = v
      g:led(c.x, c.y, v)
      changed = true
    end
  end
  local more = row_more(l) and not opening
  for _, c in ipairs(l) do
    local v
    if opening and c.kind ~= "cloth" and c.kind ~= "peg" then v = 0
    elseif more and c.kind == "step" then v = 0
    else v = level(c) end
    if not (more and c.kind == "step") then put(c, v) end
  end
  if more then
    -- what has nothing in the second row goes out
    local taken = {}
    for _, c in ipairs(l.more) do
      put(c, level(c))
      taken[c.x] = true
    end
    for x = 1, g.cols do if not taken[x] then put({ x = x, y = 8 }, 0) end end
  end
  if changed then g:refresh() end
end

-- Fingers on the sheet push it in; what is between two of them is pinched
-- up into a fold.
local function fingers()
  local holds = app.cloth.holds
  for k in pairs(holds) do
    if type(k) == "string" and k:sub(1, 2) == "g:" then holds[k] = nil end
  end
  local far = 2.6 * params:get("grid_push")
  local l = {}
  for _, c in pairs(held) do
    if c.kind == "cloth" then
      l[#l + 1] = c
      holds["g:" .. c.x .. "," .. c.y] = { i = c.a, j = floor(c.b + 0.5), z = -far }
    end
  end
  for m = 1, #l do
    for n = m + 1, #l do
      local a, b = l[m], l[n]
      local d = max(abs(a.a - b.a), abs(a.b - b.b))
      if d > 1.5 and d < 7.5 then
        holds["g:" .. m .. "-" .. n] = {
          i = floor((a.a + b.a) / 2 + 0.5), j = max(2, floor((a.b + b.b) / 2 + 0.5)), z = far * 1.2,
        }
      end
    end
  end
end

local function press(c)
  local kind, a = c.kind, c.a
  if kind == "cloth" then fingers()
  elseif kind == "peg" then
    local on = app.cloth.peg[a] or (c.b and app.cloth.peg[c.b])
    params:set("peg_" .. a, on and 0 or 1)
    if c.b then params:set("peg_" .. c.b, on and 0 or 1) end
  elseif kind == "step" then
    if params:get("grid_notes") == 1 then app.toggle_step(a)
    else app.key_on("g" .. a, note_of(a), 0.7) end
  elseif kind == "key" then app.key_on("g" .. a .. "," .. c.y, note_of(a), 0.7)
  elseif kind == "chord" then
    -- the same chord again takes one made by hand away
    if params:get("chord") == a then params:lookup_param("chord"):bang()
    else params:set("chord", a) end
    app.show("chord")
  elseif kind == "path" or kind == "fabric" then
    params:set(kind, a)
    app.show(kind)
  elseif kind == "freeze" then params:set("freeze", app.frozen() and 0 or 1)
  elseif kind == "pegs" then app.drop_or_hoist()
  elseif kind == "shake" then app.shake(params:get("shake")) end
end

local function grid_key(x, y, z)
  local at = y * 100 + x
  if z == 0 then
    local c = held[at]
    held[at] = nil
    if not c then return end
    if c.kind == "cloth" then fingers()
    elseif c.kind == "step" then app.key_off("g" .. c.a)
    elseif c.kind == "key" then app.key_off("g" .. c.a .. "," .. c.y) end
    return
  end
  if app.skip_splash() then return end
  local l = layout()
  if y == 8 and row_more(l) then l = l.more end
  for _, c in ipairs(l) do
    if c.x == x and c.y == y then
      held[at] = c
      press(c)
      return
    end
  end
end

---------------------------------------------------------------------------
-- the arc: each ring shows something of the sound, and what it turns for a
-- moment when it is turned.
--   1  stiffness   the wave heard, once round
--   2  speed       the last turns of the cloth's clock, as loud as they were
--   3  wind        where it blows to, as wide as it is strong
--   4  rings for   the harmonics, the first at the top, both ways down

local RINGS = { "stiff", "speed", "wind", "ring" }
local ring
local rings_shown = {}           -- [ring * 100 + led] the level it has
local turned = {}                -- [ring] until when its value is shown
local past = {}                  -- [1..64] loudness round the second ring
for k = 1, 64 do past[k] = 0 end
local needle, last_now = 0, 0
local bins = {}

local ARC_STEP = { 1 / 800, 1 / 400, 1 / 150 } -- a share of the range for a tick

local function ring_delta(n, d)
  if app.skip_splash() then return end
  local id = RINGS[n]
  if not id then return end
  params:set_raw(id, max(0, min(1, params:get_raw(id) + d * ARC_STEP[params:get("arc_speed")])))
  turned[n] = util.time() + 0.9
  app.show(id)
end

local function ring_gauge(n, put)
  -- 48 lights over three quarters of the ring, from the lower left
  local b = floor(app.share(RINGS[n]) * 47 + 0.5)
  for k = 0, 63 do put(n, (k - 24) % 64 + 1, k > 47 and 0 or (k == b and 15 or (k < b and 6 or 1))) end
end

local function draw_rings(now, put)
  local dt = min(0.2, max(0, now - last_now))
  last_now = now
  local wave, size = app.wave(), app.size()
  local opening = app.opening()
  if opening then
    -- the sheet comes up: so do the rings, both ways from the bottom
    local up = min(1, max(0, (opening - 0.35) / 0.6))
    for n = 1, 4 do
      for k = 1, 64 do
        local h = 1 - abs((k - 1) / 32 - 1)      -- 0 at the top, 1 at the bottom
        put(n, k, (1 - h) < up and 3 + 3 * math.sin(k * 0.6 + opening * 9 + n) * (3.2 - opening) / 3 or 0)
      end
    end
    return
  end
  for n = 1, 4 do
    if turned[n] and now < turned[n] then ring_gauge(n, put)
    elseif n == 1 then
      for k = 1, 64 do
        local h = wave[2 * k - 1] * size
        put(1, k, 3.2 + h * (h > 0 and 8.5 or 5))
      end
    elseif n == 2 then
      local before = floor(needle)
      if not app.frozen() then needle = (needle + dt * params:get("speed") * 16) % 64 end
      local k = before
      while true do
        past[k + 1] = min(1.3, app.loud())
        if k == floor(needle) then break end
        k = (k + 1) % 64
      end
      for q = 1, 64 do
        local age = (floor(needle) - (q - 1)) % 64
        put(2, q, age == 0 and 15 or 11 * past[q] * (1 - age / 64) ^ 1.3)
      end
    elseif n == 3 then
      local w = params:get("wind")
      local gust = (app.frozen() and 1 or (app.cloth.gust or 0))
      -- 0 degrees, to the right, is a quarter past
      local at = (16 - params:get("from") / 360 * 64) % 64
      local wide = 2 + 22 * w
      for q = 0, 63 do
        local d = abs((q - at + 32) % 64 - 32)
        local v = d < wide and (1 - d / wide) ^ 0.8 * (3 + 12 * min(1.2, w * (0.35 + 0.65 * gust) * 1.6)) or 0
        put(3, q + 1, max(v, q % 16 == 0 and 2 or 0))
      end
    else
      app.Path.spectrum(wave, 48, bins)
      for q = 0, 63 do
        local h = q <= 32 and q or 64 - q
        -- a light for each harmonic of the note, and one between for those of
        -- the octave under it
        local a = h < 24 and bins[2 * h + 2] or 0
        if h < 24 and bins[2 * h + 1] > a then a = bins[2 * h + 1] * 0.7 end
        local d = 1 + math.log(max(1e-6, a * size)) / 2.302585 / 2
        put(4, q + 1, max(0, d) * 15)
      end
    end
  end
end

local function rings_redraw(now)
  if not ring.device then return end
  local two = tostring(ring.device.name):match("arc 2")
  local changed = false
  draw_rings(now, function(n, k, v)
    if two and n > 2 then return end
    v = max(0, min(15, floor(v + 0.5)))
    local at = n * 100 + k
    if rings_shown[at] ~= v then
      rings_shown[at] = v
      ring:led(n, k, v)
      changed = true
    end
  end)
  if changed then ring:refresh() end
end

---------------------------------------------------------------------------
-- the knobs: four banks of sixteen
--   1  the cloth, the wind, the sound. A press: what is under it
--   2  the columns of the sheet, pulled; a press: its peg
--   3  the notes, then the six voices
--   4  the chords, the cloths; shake, the pegs, freeze: a press chooses

local BANKS = {
  "stiff", "speed", "ring", "wind",
  "from", "gusts", "shake", "touch",
  "tone", "width", "room", "tail",
  "sub", "attack", "release", "level",
  [33] = "root", [34] = "scale", [35] = "voicing", [36] = "voices",
  [37] = "play", [38] = "order", [39] = "rate", [40] = "length",
  [47] = "shake_every", [48] = "change",
}
for s = 1, 6 do BANKS[40 + s] = "voice_" .. s end
for i = 1, 16 do BANKS[16 + i] = "column_" .. i end
-- what a press of the first bank does: the others show their value
local PRESS = { [1] = "shake", [2] = "freeze", [3] = "pegs", [4] = "path" }

local ON, HERE = 64, 25          -- the colours of what is on, of what sounds
local knobs                      -- the device
local sent, colours = {}, {}     -- [cc] the value its ring was last sent, its colour

-- the fourth bank: what a press chooses
local CHOICES = {}
for n = 1, 8 do CHOICES[n] = { "chord", n } end
for n = 1, 5 do CHOICES[8 + n] = { "fabric", n } end
CHOICES[14], CHOICES[15], CHOICES[16] = { "shake" }, { "pegs" }, { "freeze" }

local function knob_turn(cc, v)
  if app.skip_splash() then return end
  local id = BANKS[cc + 1]
  if not id then sent[cc] = nil return end   -- nothing to turn: its ring is put back
  local p = params:lookup_param(id)
  if p.t == params.tOPTION then params:set(id, floor(v / 127 * (p.count - 1) + 1.5))
  elseif p.t == params.tNUMBER then
    local r = params:get_range(id)
    params:set(id, floor(r[1] + v / 127 * (r[2] - r[1]) + 0.5))
  else params:set_raw(id, v / 127) end
  app.show(id)
  -- the ring is where the hand put it: sent again only if the value moves
  sent[cc] = app.share(id)
end

local function knob_press(cc)
  if app.skip_splash() then return end
  local bank, i = cc // 16, cc % 16 + 1
  local what = bank == 0 and PRESS[i] or nil
  local n
  if bank == 3 then what, n = CHOICES[i][1], CHOICES[i][2] end
  if bank == 1 then params:set("peg_" .. i, app.cloth.peg[i] and 0 or 1)
  elseif what == "shake" then app.shake(params:get("shake"))
  elseif what == "freeze" then params:set("freeze", app.frozen() and 0 or 1)
  elseif what == "pegs" then app.drop_or_hoist()
  elseif what == "path" then
    params:set("path", params:get("path") % #app.Path.LIST + 1)
    app.show("path")
  elseif what == "chord" then press({ kind = "chord", a = n })
  elseif what == "fabric" then
    params:set("fabric", n)
    app.show("fabric")
  elseif BANKS[cc + 1] then app.show(BANKS[cc + 1]) end
end

local function knob_colour(cc)
  local bank, i = cc // 16, cc % 16 + 1
  if bank == 0 then return i == 2 and app.frozen() and ON or (i == 3 and not app.cloth.hung and ON) or 0
  elseif bank == 1 then return app.cloth.peg[i] and ON or 0
  elseif bank == 2 then return 0 end
  local what, n = CHOICES[i][1], CHOICES[i][2]
  if what == "chord" then
    if params:get("chord") == n and not app.hand_chosen() then return ON end
    return app.degree() == n - 1 and n > 1 and HERE or 0
  elseif what == "fabric" then return params:get("fabric") == n and ON or 0
  elseif what == "freeze" then return app.frozen() and ON or 0
  elseif what == "pegs" then return app.cloth.hung and ON or 0 end
  return 0
end

local function knobs_redraw()
  if not knobs then return end
  for cc = 0, 63 do
    local id = BANKS[cc + 1]
    local x = id and app.share(id) or (knob_colour(cc) == ON and 1 or 0)
    local c = knob_colour(cc)
    if sent[cc] ~= x then
      knobs:cc(cc, floor(x * 127 + 0.5), 1)
      sent[cc] = x
    end
    if colours[cc] ~= c then
      knobs:cc(cc, c, 2)
      colours[cc] = c
    end
  end
end

---------------------------------------------------------------------------
-- the faders: the sixteen columns of the sheet, or the levels

C.FADERS = { "the columns", "the voices", "the first knobs" }
local VOICES = {}
for s = 1, 6 do VOICES[s] = "voice_" .. s end
for n, id in ipairs({ "sub", "attack", "release", "tone", "width", "room", "tail", "touch", "shake", "level" }) do VOICES[6 + n] = id end

local faders = {}
local function fader_move(n, v)
  if app.opening() then return end
  local mode = params:get("faders")
  if mode == 1 then
    -- pulled, a column is held there; at the bottom it is free
    params:set("column_" .. n, v <= 2 and 0 or v / 127)
    return
  end
  -- the others act once they reach the value they have to move
  local id = mode == 2 and VOICES[n] or BANKS[n]
  local f = faders[n] or {}
  faders[n] = f
  local p = params:lookup_param(id)
  local now = app.share(id) * 127
  if id ~= f.id or (f.set and abs(now - f.set) > 1.5) then f.on = false end
  f.id = id
  if not f.on and (abs(v - now) <= 3 or (f.last and (f.last - now) * (v - now) <= 0)) then f.on = true end
  f.last = v
  if f.on then
    if p.t == params.tNUMBER then
      local r = params:get_range(id)
      params:set(id, floor(r[1] + v / 127 * (r[2] - r[1]) + 0.5))
    else params:set_raw(id, v / 127) end
    f.set = app.share(id) * 127
  end
  app.show(id)
end

---------------------------------------------------------------------------

function C.add_params()
  params:add_option("grid_notes", "grid's row of notes", { "make the chord", "play" }, 1)
  params:add_control("grid_push", "grid's push", controlspec.new(0.2, 1, "lin", 0.01, 0.7),
    function(p) return floor(p:get() * 100 + 0.5) .. "%" end)
  params:add_option("faders", "16 faders", C.FADERS, 1)
  params:set_action("faders", function(v)
    faders = {}
    if v ~= 1 then for i = 1, 16 do params:set("column_" .. i, 0) end end
  end)
  params:add_option("arc_speed", "arc speed", { "slow", "medium", "fast" }, 2)
end

-- is this one of the devices found here (and not a keyboard)
function C.knows(dev)
  local name = dev and dev.name or ""
  return name:match("^16n") ~= nil or name:match("^Midi Fighter Twister") ~= nil
end

local function attach(dev)
  local name = dev and dev.name or ""
  if name:match("^16n") then
    faders = {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type == "cc" and m.ch == 1 and m.cc >= 32 and m.cc <= 47 then fader_move(m.cc - 31, m.val) end
    end
  elseif name:match("^Midi Fighter Twister") then
    knobs, sent, colours = dev, {}, {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type ~= "cc" or m.cc > 63 then return end
      -- turned on channel 1, pressed on channel 2
      if m.ch == 1 then knob_turn(m.cc, m.val)
      elseif m.ch == 2 and m.val > 0 then knob_press(m.cc) end
    end
  end
end

function C.start(a)
  app = a
  g = grid.connect()
  g.key = grid_key
  ring = arc.connect()
  ring.delta = ring_delta
  arc.add = function() rings_shown = {} end
  for _, dev in pairs(midi.devices) do attach(dev) end
  midi.add = attach
  midi.remove = function(dev) if dev == knobs then knobs = nil end end
end

function C.redraw(now)
  if not app then return end
  grid_redraw()
  rings_redraw(now)
  knobs_redraw()
end

return C
