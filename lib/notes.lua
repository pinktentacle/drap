-- the notes: scales, chords and how one chord moves to the next.
-- Numbers only: what plays them is in drap.lua.

local Notes = {}

local NAMES = { "C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" }

Notes.SCALES = {
  { name = "minor", 0, 2, 3, 5, 7, 8, 10 },
  { name = "dorian", 0, 2, 3, 5, 7, 9, 10 },
  { name = "phrygian", 0, 1, 3, 5, 7, 8, 10 },
  { name = "harmonic minor", 0, 2, 3, 5, 7, 8, 11 },
  { name = "major", 0, 2, 4, 5, 7, 9, 11 },
  { name = "lydian", 0, 2, 4, 6, 7, 9, 11 },
  { name = "mixolydian", 0, 2, 4, 5, 7, 9, 10 },
  { name = "minor pentatonic", 0, 3, 5, 7, 10 },
  { name = "major pentatonic", 0, 2, 4, 7, 9 },
  { name = "hirajoshi", 0, 2, 3, 7, 8 },
  { name = "in sen", 0, 1, 5, 7, 10 },
  { name = "whole tones", 0, 2, 4, 6, 8, 10 },
}

-- A voicing: for each of six voices, a step of the chord (0 its root, 2 its
-- third, 4 its fifth, 6 its seventh...) and an octave.
Notes.VOICINGS = {
  { name = "open", { 0, 0 }, { 4, 0 }, { 2, 1 }, { 6, 1 }, { 1, 2 }, { 4, 2 } },
  { name = "close", { 0, 0 }, { 2, 0 }, { 4, 0 }, { 6, 0 }, { 1, 1 }, { 4, 1 } },
  { name = "wide", { 0, 0 }, { 4, 0 }, { 0, 1 }, { 2, 2 }, { 6, 2 }, { 1, 3 } },
  { name = "fifths", { 0, 0 }, { 4, 0 }, { 1, 1 }, { 5, 1 }, { 2, 2 }, { 6, 2 } },
  { name = "fourths", { 0, 0 }, { 3, 0 }, { 6, 0 }, { 2, 1 }, { 5, 1 }, { 1, 2 } },
  { name = "octaves", { 0, 0 }, { 0, 1 }, { 4, 1 }, { 0, 2 }, { 4, 2 }, { 0, 3 } },
}

-- where the chords go, by degrees
Notes.WALKS = {
  { 1, 6, 3, 7 }, { 1, 4 }, { 1, 7, 6, 7 }, { 1, 5, 6, 4 }, { 1, 3, 4, 6 },
  { 6, 4, 1, 5 }, { 1, 2 }, { 1, 1, 4, 5 },
}
function Notes.walk_name(i) return table.concat(Notes.WALKS[i], " ") end

function Notes.name(n, octave)
  local s = NAMES[n % 12 + 1]
  return octave and s .. (n // 12 - 1) or s
end

-- the note `step` steps up a scale from its root (step 0)
function Notes.step(root, scale, step)
  local s = Notes.SCALES[scale]
  return root + 12 * (step // #s) + s[step % #s + 1]
end

-- how many steps make an octave
function Notes.octave(scale) return #Notes.SCALES[scale] end

-- A chord: the notes of its voices, low to high. The upper ones stay near
-- where the chord on the first degree has them, so that from one chord to
-- the next each voice moves a little, and those they share do not move.
function Notes.chord(root, scale, degree, voicing, voices)
  local s = Notes.SCALES[scale]
  local n = #s
  local v = Notes.VOICINGS[voicing]
  local d = (degree - 1) % n
  local out, used = {}, {}
  for i = 1, voices do
    local home = Notes.step(root, scale, v[i][1] + n * v[i][2])
    local note = Notes.step(root, scale, d + v[i][1] + n * v[i][2])
    if i == 1 then
      -- the bass: the chord's own root, less than a fifth over the key's
      if note - root > 6 then note = note - 12 end
    else
      while note - home > 6 do note = note - 12 end
      while note - home < -6 do note = note + 12 end
      while used[note] do note = note + 12 end
    end
    used[note] = true
    out[i] = note
  end
  table.sort(out)
  return out
end

-- "Dm9": from the root and what is above it
function Notes.chord_name(root_note, notes)
  local has = {}
  for _, n in ipairs(notes) do has[(n - root_note) % 12] = true end
  local s = Notes.name(root_note)
  local third = has[3] and "m" or (has[4] and "" or nil)
  local seven = has[10] and "7" or (has[11] and "maj7" or nil)
  if not third then
    if has[7] and not seven then return s .. (has[2] and "sus2" or has[5] and "sus4" or "5") end
    third = has[5] and "sus" or ""
  end
  if has[6] and not has[7] then s = s .. (third == "m" and "dim" or third .. "b5"); third = "" end
  if seven and has[2] then seven = seven:gsub("7", "9") end
  return s .. third .. (seven or (has[2] and "add9" or (has[9] and "6" or "")))
end

-- a name for notes put together by hand: the lowest is the root
function Notes.hand_name(notes)
  if #notes == 0 then return "-" end
  if #notes == 1 then return Notes.name(notes[1], true) end
  return Notes.chord_name(notes[1], notes)
end

-- which of `n` notes an arpeggio plays at its step `k` (0, 1, 2...)
Notes.ORDERS = { "up", "down", "up and down", "spread", "chance" }
function Notes.order(kind, n, k)
  if n <= 1 then return 1 end
  if kind == 1 then return k % n + 1
  elseif kind == 2 then return n - k % n
  elseif kind == 3 then
    local p = k % (2 * n - 2)
    return p < n and p + 1 or 2 * n - 1 - p
  elseif kind == 4 then
    -- outside in: the lowest, the highest, the next...
    local p = k % n
    return p % 2 == 0 and p // 2 + 1 or n - p // 2
  end
  return math.random(n)
end

function Notes.hz(n) return 440 * 2 ^ ((n - 69) / 12) end

return Notes
