-- drap
-- a sheet you shake: its
-- folds are the wave heard
-- (scanned synthesis)
--
-- E1 chord
-- E2 stiffness
-- E3 speed of the cloth
-- K2 shake it; held: more
-- K3 freeze, let go
-- K1+E1 page
-- K1+E2 how long it rings
-- K1+E3 wind
-- K1+K2 pegs off, on
-- K1+K3 another thread
--
-- pages: the sheet; what
-- it is made of; the wave;
-- the notes
--
-- grid: the sheet itself.
-- top row: the pegs
-- low row: the notes
-- arc, knobs, faders, midi

engine.name = "Drap"

local Cloth = include("lib/cloth")
local Path = include("lib/path")
local Sheet = include("lib/sheet")
local Notes = include("lib/notes")
local View = include("lib/view")
local Splash = include("lib/splash")
local Controllers = include("lib/controllers")

local floor, max, min = math.floor, math.max, math.min
local clamp = util.clamp

local DATA = _path.data .. "drap/"
local VERSION = 1

local RATE = 40                  -- shapes a second, and steps of the cloth
local PAGES = 4
local page = 1
local k1 = false
local ready = false
local opened = nil               -- when the opening began
local started = false            -- the notes have begun
local frame = 0
local last_t, last_draw = 0, 0
local drawn, slow = 0, 0         -- the step last drawn; what a picture takes (s)

-- ------------------------------------------------------------------------
-- the shape: the cloth read along the thread

local wave, wave2 = {}, {}       -- what is sent and drawn; the thread before
for k = 1, Path.N do wave[k], wave2[k] = 0, 0 end
local rms, loud = 0, 0
local thread, before = 1, nil    -- the path read, and the one it comes from
local turning = 1                -- 0..1 from one to the other
local thread_until = 0
local run = 0                    -- where the light of the thread is
local frozen = false
local stale = 0                  -- shapes sent since the last thing moved

-- A soft automatic level. `r` is how far the cloth stands out along the
-- thread (root mean square, steps). Ten times less cloth is 6 dB less sound,
-- twice as much is 1 dB more: a ripple is already music, a storm is not a
-- wall; and a sheet at rest is silent.
local function loudness(r)
  return min(1.4, (r / 0.4) ^ (r < 0.4 and 0.3 or 0.18) * r / (r + 0.004))
end

local GAIN = 0.043               -- a reader's level at loudness 1

local function shape(dt, moved)
  rms = Path.read(Path.LIST[thread], Cloth.z, wave)
  if before then
    turning = min(1, turning + dt / 0.35)
    Path.read(Path.LIST[before], Cloth.z, wave2)
    local a = turning * turning * (3 - 2 * turning)
    local e = 0
    for k = 1, Path.N do
      local s = wave2[k] + (wave[k] - wave2[k]) * a
      wave[k] = s
      e = e + s * s
    end
    rms = (e / Path.N) ^ 0.5
    if turning >= 1 then before = nil end
    moved = true
  end
  -- (in a heap on the ground, it is muffled)
  loud = loudness(rms) * (1 - 0.5 * Cloth.ground())
  stale = moved and 0 or stale + 1
  -- a few more once it is still, for a message that was dropped
  if stale < 4 then
    engine.shape(GAIN * loud / max(rms, 0.0005), loud, table.unpack(wave))
  end
end

-- ------------------------------------------------------------------------
-- gestures

local hand = nil                 -- K2 held: { i, j, way, t }
local walk = 0                   -- shakes so far: where the next one is

-- A place that walks over the lower half of the sheet, never the same twice
-- in a row (the golden ratio), from one side then the other.
local function next_place()
  walk = walk + 1
  local x = walk * 0.6180339887 % 1
  local y = walk * 0.7548776662 % 1
  return 2 + floor(x * 13 + 0.5), 5 + floor(y * 3 + 0.5), walk % 2 == 0 and 1 or -1
end

local function shake(strength, i, j, way)
  if not i then i, j, way = next_place() end
  Cloth.push(i, j, strength * 2.6 * way, 1.2)
end

local function grab()
  local i, j, way = next_place()
  hand = { i = i, j = j, way = way, t = 0 }
  Cloth.holds.hand = { i = i, j = j, z = 0, wide = true }
end

local function let_go()
  if not hand then return end
  local far = min(1, hand.t / 1.2)
  Cloth.holds.hand = nil
  shake(params:get("shake") * (0.55 + 1.1 * far), hand.i, hand.j, -hand.way)
  hand = nil
end

-- ------------------------------------------------------------------------
-- the pegs. Each is a param; a pattern sets them all.

local PATTERNS = {
  { "by hand" },
  { "all on", function() return true end },
  { "swags", function(i) return i % 5 == 1 end },
  { "one sag", function(i) return i <= 5 or i >= 12 end },
  { "corners", function(i) return i == 1 or i == 16 end },
  { "left", function(i) return i <= 9 end },
  { "right", function(i) return i >= 8 end },
  { "middle", function(i) return i >= 6 and i <= 11 end },
  { "all off", function() return false end },
}
local ALL_ON, ALL_OFF = 2, #PATTERNS
local kept_pegs = ALL_ON         -- the pattern K1 + K2 comes back to
local kept_by_hand = nil

local function set_pegs(n)
  local f = PATTERNS[n][2]
  if not f then return end
  local same = true
  local t = {}
  for i = 1, 16 do
    t[i] = f(i)
    if Cloth.peg[i] ~= t[i] then same = false end
    params:set("peg_" .. i, t[i] and 1 or 0, true)
  end
  if same then return end
  -- one by one they spring; all at once the sheet falls, or is hoisted
  if n == ALL_OFF or not Cloth.hung then Cloth.pegs(t)
  else for i = 1, 16 do Cloth.set_peg(i, t[i]) end end
end

local function drop_or_hoist()
  if Cloth.hung then
    kept_pegs = params:get("pegs")
    kept_by_hand = nil
    if kept_pegs == 1 then
      kept_by_hand = {}
      for i = 1, 16 do kept_by_hand[i] = Cloth.peg[i] end
    end
    params:set("pegs", ALL_OFF)
  elseif kept_by_hand then
    for i = 1, 16 do params:set("peg_" .. i, kept_by_hand[i] and 1 or 0, true) end
    Cloth.pegs(kept_by_hand)
    params:set("pegs", 1, true)
  else
    params:set("pegs", (kept_pegs == ALL_OFF or kept_pegs == 1) and ALL_ON or kept_pegs)
  end
end

-- the sheet hangs as the params say
local function pegs_as_set()
  local any, t = false, {}
  for i = 1, 16 do
    t[i] = params:get("peg_" .. i) == 1
    any = any or t[i]
  end
  if not any then Cloth.pegs(false)
  else for i = 1, 16 do Cloth.set_peg(i, t[i]) end end
end

-- ------------------------------------------------------------------------
-- the notes

local PLAYS = { "chord", "arpeggio", "both", "keys only" }
local DEGREES = { "in turn", "1", "2", "3", "4", "5", "6", "7" }
local EVERY = { 0, 1, 2, 4, 8, 16, 32 }
local EVERY_NAMES = { "never", "1 beat", "2 beats", "4 beats", "8 beats", "16 beats", "32 beats" }
local RATES = { 1, 1 / 2, 1 / 3, 1 / 4, 1 / 6, 1 / 8 }
local RATE_NAMES = { "1/4", "1/8", "1/8 t", "1/16", "1/16 t", "1/32" }

local chord = {}                 -- the notes of the chord now, low to high
local chord_degree = 1
local at_step = 1                -- where the walk is
local by_hand = {}               -- [scale step] chosen on a grid: instead of a chord
local slots = {}                 -- [1..6] { note, on, amp }: the chord's readers
for s = 1, 6 do slots[s] = { amp = 0 } end
local plucks = {}                -- [note] when it was last plucked
local keys = {}                  -- [id] { note, vel }: held on a keyboard or a grid
local arp_at = 0
local arp_id = 0

local ID_ARP, ID_KEY = 20, 40

local PANS = { 0, -0.45, 0.4, -0.2, 0.6, -0.65 }
local function pan_of(i) return PANS[i] or 0 end

-- where a note takes hold of the sheet: low ones to the left
local function place_of(note)
  return clamp(1 + floor((note - 34) / 50 * 15 + 0.5), 1, 16), 5 + note % 4
end

local function hand_chosen() return next(by_hand) ~= nil end

local function voice_gain(s)
  local db = params:get("voice_" .. s)
  return db <= -39.5 and 0 or 10 ^ (db / 20)
end

local function chord_notes()
  if hand_chosen() then
    local t = {}
    for step in pairs(by_hand) do
      t[#t + 1] = Notes.step(params:get("root"), params:get("scale"), step)
    end
    table.sort(t)
    while #t > 6 do table.remove(t) end
    return t
  end
  local d = params:get("chord") - 1
  if d == 0 then
    local w = Notes.WALKS[params:get("walk")]
    d = w[(at_step - 1) % #w + 1]
  end
  chord_degree = d
  return Notes.chord(params:get("root"), params:get("scale"), d, params:get("voicing"), params:get("voices"))
end

local function holds_chord()
  local p = params:get("play")
  return started and (p == 1 or p == 3)
end

-- The chord becomes what the params say: a reader whose note is in both
-- chords goes on, the others fade out and in.
local function refresh()
  if not ready then return end
  chord = chord_notes()
  local want = {}
  if holds_chord() then for _, n in ipairs(chord) do want[n] = true end end
  for s = 1, 6 do
    local v = slots[s]
    if v.on then
      if want[v.note] then want[v.note] = nil
      else
        engine.off(s)
        v.on = false
      end
    end
  end
  local soft = params:get("play") == 3 and 0.6 or 1
  for i, n in ipairs(chord) do
    if want[n] then
      for s = 1, 6 do
        local v = slots[s]
        if not v.on then
          v.note, v.on, v.soft = n, true, soft
          -- the higher a voice, the later it is there
          local a = params:get("attack") * (1 + 0.12 * (i - 1))
          engine.on(s, Notes.hz(n), 0.75 * soft * voice_gain(s), pan_of(i), a, params:get("release"), 0)
          break
        end
      end
    end
  end
  local sounds = started and #chord > 0 and params:get("play") ~= 4
  if sounds then
    -- the quiet sine: the bass, brought down between 37 and 73 Hz
    local n = chord[1]
    while n > 38 do n = n - 12 end
    while n < 26 do n = n + 12 end
    engine.sub(Notes.hz(n))
  end
  engine.sublevel(sounds and params:get("sub") * (({ 0.22, 0.12, 0.15 })[params:get("play")] or 0) or 0)
end

-- played another way: the readers begin again
local function restart_chord()
  for s = 1, 6 do
    if slots[s].on then
      engine.off(s)
      slots[s].on = false
    end
  end
  refresh()
end

local function set_by_hand(steps)
  by_hand = {}
  local n = 0
  for q in tostring(steps):gmatch("%d+") do
    if n < 6 then by_hand[tonumber(q)] = true end
    n = n + 1
  end
end

local function toggle_step(step)
  if by_hand[step] then by_hand[step] = nil
  else
    local n = 0
    for _ in pairs(by_hand) do n = n + 1 end
    if n >= 6 then return end
    by_hand[step] = true
  end
  local t = {}
  for s in pairs(by_hand) do t[#t + 1] = s end
  table.sort(t)
  params:set("by_hand", table.concat(t, " "), true)
  refresh()
end

-- Choosing a chord puts an end to the one made by hand.
local function drop_hand()
  if hand_chosen() then
    by_hand = {}
    params:set("by_hand", "", true)
  end
end

local function arp_step()
  local p = params:get("play")
  if not started or (p ~= 2 and p ~= 3) or #chord == 0 then return end
  local i = Notes.order(params:get("order"), #chord, arp_at)
  arp_at = arp_at + 1
  local n = chord[i] + (p == 3 and 12 or 0)
  arp_id = (arp_id + 1) % 8
  -- alone, the plucks carry the music: louder than over a chord
  local vel = ((arp_at % 4 == 1) and 0.85 or 0.65) * (p == 2 and 2.3 or 1.5)
  engine.on(ID_ARP + arp_id, Notes.hz(n), vel * voice_gain(i), pan_of(i), 0.004, 0.3, params:get("length"))
  plucks[n] = util.time()
  local a, b = place_of(n)
  Cloth.push(a, b, params:get("touch") * 1.1 * (arp_at % 2 == 0 and 1 or -1), 0.9)
end

-- A note from a keyboard or a grid: it plays, and takes the sheet by a
-- corner. Eight at most; the oldest gives way.
local function key_off(id)
  local k = keys[id]
  if not k then return end
  keys[id] = nil
  engine.off(ID_KEY + k.slot)
end

local function key_on(id, note, vel)
  key_off(id)
  local used, oldest = {}, nil
  for kid, k in pairs(keys) do
    used[k.slot] = true
    if not oldest or k.t < keys[oldest].t then oldest = kid end
  end
  local slot
  for s = 0, 7 do if not used[s] then slot = s break end end
  if not slot then
    slot = keys[oldest].slot
    keys[oldest] = nil
  end
  keys[id] = { note = note, vel = vel, slot = slot, t = util.time() }
  engine.on(ID_KEY + slot, Notes.hz(note), 0.35 + 0.6 * vel, ((note % 5) - 2) * 0.2,
    params:get("key_attack"), params:get("release"), 0)
  plucks[note] = util.time()
  local i, j = place_of(note)
  Cloth.push(i, j, params:get("touch") * vel * 3.4 * (note % 2 == 0 and 1 or -1), 1)
end

-- ------------------------------------------------------------------------
-- what is said on the screen

local gauge, gauge_until = nil, 0
local hint, hint_until = nil, 0

local NAMES = {
  stiff = "stiffness", shake = "shake", path = "thread", fabric = "cloth", walk = "chords",
}

-- where a param stands in its range, 0 to 1
local function share(id)
  local p = params:lookup_param(id)
  if p.t == params.tOPTION then return p.count > 1 and (p.selected - 1) / (p.count - 1) or 0
  elseif p.t == params.tNUMBER then
    local r = params:get_range(id)
    return (params:get(id) - r[1]) / max(1, r[2] - r[1])
  elseif p.t == params.tBINARY then return params:get(id) end
  return params:get_raw(id)
end

local function say(s, dur) hint, hint_until = s, util.time() + (dur or 1.8) end

local function chord_text()
  if params:get("play") == 4 and not hand_chosen() then return "keys only" end
  if #chord == 0 then return nil end
  if hand_chosen() then return Notes.hand_name(chord) end
  return Notes.chord_name(chord[1], chord)
end

local function show(id)
  if not ready or opened then return end
  local name, text = NAMES[id] or params:lookup_param(id).name, params:string(id)
  if id == "chord" then
    local d = params:get("chord") - 1
    name = d == 0 and "chords in turn" or "chord " .. d
    text = chord_text() or ""
  end
  gauge = { name = name, text = tostring(text), at = share(id), id = id }
  gauge_until = util.time() + 1.5
  hint = nil
end

-- the list of the last page
local ITEMS = {
  { id = "play", name = "play" }, { id = "chord", name = "chord" },
  { id = "change", name = "change" }, { id = "walk", name = "turn" },
  { id = "root", name = "root" }, { id = "scale", name = "scale" },
  { id = "voicing", name = "voicing" }, { id = "voices", name = "voices" },
  { id = "attack", name = "attack" }, { id = "release", name = "release" },
  { id = "order", name = "arp" }, { id = "rate", name = "rate" },
  { id = "length", name = "length" }, { id = "clock_tempo", name = "tempo" },
  { id = "shake_every", name = "shake" }, { id = "shake", name = "strength" },
  { id = "touch", name = "touch" }, { id = "sub", name = "sub" },
}
local item = 1

local HINTS = {
  "K2: shake it. Hold: harder", { "cloth", "thread", "pegs" }, { "tone", "width", "room" }, nil,
}

-- how many ticks of an encoder make a step: one for what is smooth, a few for
-- what is chosen in a list, so that a finger stops where it wants
local felt = {}
local function feel()
  local e1, e2, e3 = 4, 1, 1
  if not k1 then
    if page == 2 then e2, e3 = 4, 4
    elseif page == 3 then e1 = 1
    elseif page == 4 then
      local t = params:lookup_param(ITEMS[item].id).t
      e2, e3 = 3, (t == params.tOPTION or t == params.tNUMBER) and 3 or 1
    end
  end
  for n, s in ipairs({ e1, e2, e3 }) do
    if felt[n] ~= s then
      felt[n] = s
      norns.enc.sens(n, s)
      norns.enc.accel(n, s == 1)
    end
  end
end

local function set_page(p)
  p = clamp(p, 1, PAGES)
  if p == page then return end
  page = p
  feel()
  gauge = nil
  if p ~= 1 and HINTS[p] then say(HINTS[p], 1.3) else hint = nil end
end

-- ------------------------------------------------------------------------
-- keys and encoders

local function begin()
  opened = nil
  started = true
  pegs_as_set()
  refresh()
end

local function skip_splash()
  if not opened then return false end
  if not Cloth.hung then Cloth.pegs(true) end
  begin()
  return true
end

local function turn(id, d)
  params:delta(id, d)
  show(id)
end

function enc(n, d)
  if skip_splash() then return end
  local one = d > 0 and 1 or -1
  if k1 then
    if n == 1 then set_page(page + one)
    elseif n == 2 then turn("ring", d)
    else turn("wind", d) end
    return
  end
  if page == 2 then
    if n == 1 then turn("fabric", one)
    elseif n == 2 then turn("path", one)
    else
      -- "by hand" is not chosen: single pegs make it
      local p = params:get("pegs") + one
      if p >= 2 and p <= #PATTERNS then params:set("pegs", p) end
      show("pegs")
    end
  elseif page == 3 then
    turn(({ "tone", "width", "room" })[n], d)
  elseif n == 1 then turn("chord", one)
  elseif page == 4 then
    if n == 2 then
      item = clamp(item + one, 1, #ITEMS)
      feel()
    else
      local id = ITEMS[item].id
      local t = params:lookup_param(id).t
      params:delta(id, (t == params.tOPTION or t == params.tNUMBER) and one or d)
    end
  elseif n == 2 then turn("stiff", d)
  else turn("speed", d) end
end

function key(n, z)
  if n == 1 then
    k1 = z == 1
    if z == 1 and skip_splash() then k1 = false end
    feel()
    return
  end
  if z == 1 and skip_splash() then return end
  if n == 2 then
    if z == 0 then let_go()
    elseif k1 then
      drop_or_hoist()
      show("pegs")
    else grab() end
  elseif z == 1 then
    if k1 then
      params:set("path", params:get("path") % #Path.LIST + 1)
      show("path")
    else params:set("freeze", frozen and 0 or 1) end
  end
end

-- ------------------------------------------------------------------------
-- MIDI

local pedal, waiting = false, {} -- notes let go while the pedal is down
local last_key = 60

local function midi_event(port, data)
  local from = params:get("midi_in") - 1
  if from > 0 and port ~= from then return end
  if Controllers.knows(midi.vports[port].device) then return end
  local m = midi.to_msg(data)
  local ch = params:get("midi_ch")
  if ch > 1 and m.ch ~= ch - 1 then return end
  if m.type == "note_on" and m.vel > 0 then
    if skip_splash() then return end
    waiting[m.note] = nil
    last_key = m.note
    key_on("m" .. m.note, m.note, m.vel / 127)
  elseif m.type == "note_off" or m.type == "note_on" then
    if pedal then waiting[m.note] = true else key_off("m" .. m.note) end
  elseif m.type == "pitchbend" then
    engine.bend(2 ^ ((m.val - 8192) / 8192 * params:get("bend_range") / 12))
  elseif m.type == "channel_pressure" or m.type == "key_pressure" then
    -- leaning on a key leans on the sheet
    local i, j = place_of(m.note or last_key)
    local v = m.val / 127
    if v < 0.02 then Cloth.holds.lean = nil
    else
      local h = Cloth.holds.lean
      if not h or h.i ~= i then
        h = { i = i, j = j, wide = true }
        Cloth.holds.lean = h
      end
      h.z = v * 3
    end
  elseif m.type == "cc" then
    if m.cc == 1 then
      params:set("wind", m.val / 127)
      show("wind")
    elseif m.cc == 64 then
      pedal = m.val >= 64
      if not pedal then
        for n in pairs(waiting) do key_off("m" .. n) end
        waiting = {}
      end
    end
  end
end

-- ------------------------------------------------------------------------
-- what the pages and the controllers see and do

local app = {
  cloth = Cloth, Path = Path, Sheet = Sheet, Notes = Notes,
  page = function() return page end,
  path = function() return Path.LIST[thread] end,
  run = function() return run end,
  thread_until = function() return thread_until end,
  ink = function() return opened and Splash.ink(util.time() - opened) or 0 end,
  opening = function() return opened and util.time() - opened or nil end,
  caption = function() if opened then Splash.caption(util.time() - opened) end end,
  skip_splash = skip_splash,
  frozen = function() return frozen end,
  wave = function() return wave end,
  rms = function() return rms end,
  loud = function() return loud end,
  -- what to multiply the wave by so that it stands for what is heard
  size = function() return 0.62 * loud / max(rms, 0.0005) end,
  chord_text = chord_text,
  degree = function() return hand_chosen() and 0 or chord_degree end,
  hand_chosen = hand_chosen,
  in_hand = function(step) return by_hand[step] end,
  toggle_step = toggle_step,
  key_on = key_on,
  key_off = key_off,
  shake = shake,
  show = show,
  share = share,
  k1 = function() return k1 end,
  drop_or_hoist = drop_or_hoist,
  gauge = function() return gauge and util.time() < gauge_until and gauge or nil end,
  hint = function() return hint and util.time() < hint_until and hint or nil end,
  items = function() return ITEMS end,
  item = function() return item end,
  in_chord = function(note)
    for _, n in ipairs(chord) do if n == note then return true end end
    return false
  end,
  -- how much a note has just been played, 0 to 1; held, 1
  sounding = function(note)
    for _, k in pairs(keys) do if k.note == note then return 1 end end
    local t = plucks[note]
    return t and max(0, 1 - (util.time() - t) / 0.35) or 0
  end,
  -- the readers of the chord, low to high
  voices = function()
    local t = {}
    if params:get("play") == 2 then
      for _, n in ipairs(chord) do
        local a = plucks[n] and (util.time() - plucks[n]) / params:get("length") or 9
        t[#t + 1] = { name = Notes.name(n, true), hz = Notes.hz(n), note = n, amp = max(0, 1 - a) }
      end
    else
      local seen = {}
      for s = 1, 6 do
        local v = slots[s]
        if v.on then
          seen[v.note] = true
          t[#t + 1] = { name = Notes.name(v.note, true), hz = Notes.hz(v.note), note = v.note, amp = v.amp }
        end
      end
      for _, k in pairs(keys) do
        if #t < 6 and not seen[k.note] then
          seen[k.note] = true
          t[#t + 1] = { name = Notes.name(k.note, true), hz = Notes.hz(k.note), note = k.note, amp = k.vel }
        end
      end
    end
    table.sort(t, function(a, b) return a.note < b.note end)
    return t
  end,
}

-- ------------------------------------------------------------------------
-- the clock

local told = {}
local function safely(what, f, ...)
  local ok, err = pcall(f, ...)
  if not ok and not told[tostring(err)] then
    told[tostring(err)] = true
    print("drap: " .. what .. ": " .. tostring(err))
  end
end

local function advance(dt, now)
  if opened then
    local t = now - opened
    if t >= Splash.DUR then
      begin()
      say(HINTS[1], 3.5)
    else Splash.advance(t) end
  end
  if hand then
    hand.t = hand.t + dt
    local far = min(1, hand.t / 1.2)
    Cloth.holds.hand.z = hand.way * (0.5 + 2.6 * far ^ 0.8) * (0.4 + 0.6 * params:get("shake"))
  end
  if not frozen or opened then
    Cloth.advance(dt)
    run = (run + dt * 0.3) % 1
  end
  -- (the opening is silent: nothing is read)
  if not opened then shape(dt, not frozen) end
  -- the readers' own swell, for the picture
  for s = 1, 6 do
    local v = slots[s]
    local t = v.on and params:get("attack") * 0.5 or params:get("release") * 0.3
    v.amp = v.amp + ((v.on and 1 or 0) - v.amp) * min(1, dt / max(0.02, t))
  end
end

function redraw()
  if not ready then return end
  local now = util.time()
  View.draw(now, clamp(now - last_draw, 0.01, 0.2))
end

local function tick()
  local now = util.time()
  local dt = clamp(now - last_t, 0.004, 0.08)
  last_t = now
  frame = frame + 1
  advance(dt, now)
  -- the picture every other step, 20 a second; where drawing is slow, less
  -- often, so that the shapes are told on time
  if frame - drawn >= (slow > 0.012 and 3 or 2) then
    drawn = frame
    redraw()
    Controllers.redraw(now)
    last_draw = now
    slow = slow + (util.time() - now - slow) * 0.1
  end
end

local function life()
  local due = util.time()
  while true do
    -- on time whatever a step took; what was lost is not caught up
    due = max(due + 1 / RATE, util.time() - 0.05)
    clock.sleep(max(0.002, due - util.time()))
    safely("tick", tick)
  end
end

local beats = 0
local function beat()
  if not started then return end
  beats = beats + 1
  local c = EVERY[params:get("change")]
  if c > 0 and beats % c == 0 then
    at_step = at_step + 1
    if params:get("chord") == 1 and not hand_chosen() then refresh() end
  end
  local s = EVERY[params:get("shake_every")]
  if s > 0 and beats % s == 0 then shake(params:get("shake") * 0.75) end
end

-- ------------------------------------------------------------------------
-- params

local function control(id, name, lo, hi, warp, default, fmt, action)
  params:add_control(id, name, controlspec.new(lo, hi, warp, 0, default, "", 0.01),
    function(p) return fmt(p:get()) end)
  params:set_action(id, action or function() end)
end

local function percent(v) return floor(v * 100 + 0.5) .. "%" end
local function seconds(v)
  if v < 1 then return floor(v * 1000 + 0.5) .. " ms" end
  return string.format(v < 10 and "%.1f s" or "%.0f s", v)
end
local function to_cloth(what) return function(v) Cloth.set({ [what] = v }) end end

local function names(list)
  local t = {}
  for i, f in ipairs(list) do t[i] = f.name or f[1] end
  return t
end

local function add_params()
  params:add_separator("drap_cloth", "the sheet")
  params:add_option("fabric", "cloth", names(Cloth.FABRICS), 2)
  params:set_action("fabric", to_cloth("fabric"))
  control("stiff", "stiffness", 0, 1, "lin", 0.35, percent, to_cloth("stiff"))
  control("speed", "speed", 0.1, 6, "exp", 0.6, function(v) return string.format("%.2f Hz", v) end, to_cloth("speed"))
  control("ring", "rings for", 0.3, 30, "exp", 5, seconds, to_cloth("ring"))
  control("wind", "wind", 0, 1, "lin", 0.4, percent, to_cloth("wind"))
  params:add_number("from", "wind blows to", 0, 345, 15, function(p) return p:get() .. "°" end, true)
  params:set_action("from", to_cloth("from"))
  control("gusts", "gusts", 0, 1, "lin", 0.5, percent, to_cloth("gusts"))
  params:add_option("path", "thread", names(Path.LIST), 1)
  params:set_action("path", function(v)
    if v == thread then return end
    before, thread, turning = thread, v, 0
    thread_until = util.time() + 2
  end)
  params:add_binary("freeze", "freeze", "toggle", 0)
  params:set_action("freeze", function(v)
    frozen = v == 1
    stale = 0
  end)
  params:set_save("freeze", false)

  params:add_separator("drap_hand", "what shakes it")
  control("shake", "shake strength", 0.1, 1, "lin", 0.6, percent)
  params:add_option("shake_every", "shaken every", EVERY_NAMES, 4)
  control("touch", "notes take hold", 0, 1, "lin", 0.35, percent)
  params:add_binary("shake_now", "shake", "trigger")
  params:set_action("shake_now", function() shake(params:get("shake")) end)

  params:add_separator("drap_pegs", "the pegs")
  params:add_option("pegs", "pegs", names(PATTERNS), ALL_ON)
  params:set_action("pegs", set_pegs)
  params:add_group("drap_each_peg", "each peg", 16)
  for i = 1, 16 do
    params:add_binary("peg_" .. i, "peg " .. i, "toggle", 1)
    params:set_action("peg_" .. i, function(v)
      if Cloth.peg[i] == (v == 1) then return end
      Cloth.set_peg(i, v == 1)
      params:set("pegs", 1, true)
    end)
  end
  params:add_group("drap_columns", "columns held", 16)
  for i = 1, 16 do
    control("column_" .. i, "column " .. i, 0, 1, "lin", 0, percent, function(v)
      for n, j in ipairs({ 4, 6, 8 }) do
        Cloth.holds["c" .. i .. "," .. j] = v > 0.01 and { i = i, j = j, z = v * ({ 1.2, 2.4, 3.2 })[n] } or nil
      end
    end)
  end

  params:add_separator("drap_notes", "the notes")
  params:add_option("play", "plays", PLAYS, 1)
  params:set_action("play", restart_chord)
  params:add_option("chord", "chord", DEGREES, 1)
  params:set_action("chord", function()
    if ready then drop_hand() end
    refresh()
  end)
  params:add_option("change", "change every", EVERY_NAMES, 5)
  local walks = {}
  for i in ipairs(Notes.WALKS) do walks[i] = Notes.walk_name(i) end
  params:add_option("walk", "chords in turn", walks, 1)
  params:set_action("walk", function()
    at_step = 1
    refresh()
  end)
  params:add_number("root", "root", 26, 57, 38, function(p) return Notes.name(p:get(), true) end)
  params:set_action("root", refresh)
  params:add_option("scale", "scale", names(Notes.SCALES), 1)
  params:set_action("scale", refresh)
  params:add_option("voicing", "voicing", names(Notes.VOICINGS), 1)
  params:set_action("voicing", refresh)
  params:add_number("voices", "voices", 1, 6, 5)
  params:set_action("voices", refresh)
  control("attack", "attack", 0.01, 12, "exp", 1.4, seconds)
  control("release", "release", 0.05, 20, "exp", 2.6, seconds)
  params:add_option("order", "arpeggio", Notes.ORDERS, 3)
  params:add_option("rate", "arpeggio's notes", RATE_NAMES, 2)
  control("length", "they last", 0.08, 4, "exp", 0.7, seconds)
  params:add_text("by_hand", "chord by hand", "")
  params:set_action("by_hand", function(s)
    set_by_hand(s)
    refresh()
  end)
  params:hide("by_hand")

  params:add_separator("drap_sound", "the sound")
  control("tone", "tone", 200, 12000, "exp", 2600, function(v)
    return v < 1000 and tostring(floor(v + 0.5)) or string.format("%.1fk", v / 1000)
  end, function(v) engine.tone(v) end)
  control("width", "width", 0, 1, "lin", 0.6, percent, function(v) engine.width(v) end)
  control("room", "room", 0, 1, "lin", 0.35, percent, function(v) engine.room(v) end)
  control("tail", "room's tail", 0.4, 12, "exp", 3.5, seconds, function(v) engine.tail(v) end)
  control("sub", "sub", 0, 1, "lin", 0.4, percent, refresh)
  control("level", "level", 0, 1.5, "lin", 1, percent, function(v) engine.level(v) end)
  params:add_group("drap_voices", "voices' levels", 6)
  for s = 1, 6 do
    control("voice_" .. s, "voice " .. s, -40, 6, "lin", 0,
      function(v) return v <= -39.5 and "off" or string.format("%.0f dB", v) end,
      function() engine.amp(s, 0.75 * (slots[s].soft or 1) * voice_gain(s)) end)
  end

  params:add_separator("drap_devices", "keyboard, grid, faders")
  local ports = { "every port" }
  for i = 1, 16 do ports[i + 1] = "port " .. i end
  params:add_option("midi_in", "midi in", ports, 1)
  local channels = { "all" }
  for i = 1, 16 do channels[i + 1] = tostring(i) end
  params:add_option("midi_ch", "channel", channels, 1)
  control("key_attack", "keys' attack", 0.003, 4, "exp", 0.04, seconds)
  params:add_number("bend_range", "bend range", 1, 24, 2)
  Controllers.add_params()
end

-- ------------------------------------------------------------------------
-- the state: a PSET, and beside it what is not a param

local function save()
  util.make_dir(DATA)
  params:write(DATA .. "state.pset")
  local f = io.open(DATA .. "state.txt", "w")
  if f then
    f:write("version " .. VERSION .. "\npage " .. page .. "\n")
    f:close()
  end
end

local function recall()
  local f = io.open(DATA .. "state.txt", "r")
  if not f then return false end
  local s = f:read("*a") or ""
  f:close()
  if tonumber(s:match("version (%d+)")) ~= VERSION then return false end
  if not util.file_exists(DATA .. "state.pset") then return false end
  params:read(DATA .. "state.pset", true)
  page = clamp(tonumber(s:match("page (%d+)")) or 1, 1, PAGES)
  return true
end

function init()
  add_params()
  View.start(app)
  Controllers.start(app)
  for i = 1, 16 do midi.connect(i).event = function(data) midi_event(i, data) end end
  local ok, known = pcall(recall)
  if not ok then print("drap: the last state could not be read: " .. tostring(known)) end
  -- a first start has a slow pulse; after that the tempo is yours
  if not (ok and known) then params:set("clock_tempo", 72) end
  params:bang()
  feel()
  engine.fade(1 / RATE)
  engine.bend(1)
  Splash.start(Cloth, Sheet)
  opened = util.time()
  last_t, last_draw = opened, opened
  ready = true
  clock.run(life)
  clock.run(function()
    while true do
      clock.sync(1)
      safely("beat", beat)
    end
  end)
  clock.run(function()
    while true do
      clock.sync(RATES[params:get("rate")])
      safely("arpeggio", arp_step)
    end
  end)
end

function cleanup()
  pcall(save)
end
