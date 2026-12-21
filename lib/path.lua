-- the thread: the closed curve along which the cloth is read, at the speed
-- of the note. 128 places on it, each weighed from the sixteen points
-- of the lattice around it (Catmull-Rom both ways), so the wave is as smooth
-- as the cloth is.
--
-- The first experiments read a plate along "a double spiral", strings round
-- and round or forward and back (Verplank, Shaw and Mathews, 2000). Which
-- harmonics a fold makes depends on how often the thread crosses it.

local Path = {}

local W, H = 16, 8
local P = W + 2
local N = 128
local pi, sin, cos, floor, abs = math.pi, math.sin, math.cos, math.floor, math.abs

Path.N = N

-- The 128 places are two periods of the note. A short path goes round twice
-- in them; a long one, that crosses the sheet four times on its way, goes
-- round once: most of what it makes is then the note's octaves, and under
-- them a trace of the octave below. The crossings are 1, 2, 3, 4: octaves and
-- fifths, not the thirds that would cloud a chord. As every path has the same
-- length, one fades into another.
--
-- t 0..1 over the 128 places -> the place, 1..16 across and 1..8 down
local CX, CY, RX, RY = 8.5, 4.75, 7.1, 3.05
Path.LIST = {
  { name = "ring", turns = 2, f = function(t)
    local a = 4 * pi * t
    return CX + RX * cos(a), CY + RY * sin(a)
  end },
  { name = "eight", turns = 2, f = function(t)
    local a = 4 * pi * t
    return CX + RX * sin(a), CY + 0.15 + RY * sin(2 * a)
  end },
  { name = "weave", turns = 2, f = function(t)
    local a = 4 * pi * t
    return CX + RX * sin(2 * a + 0.3), CY + RY * sin(3 * a)
  end },
  -- in and out again, always turning the same way
  { name = "spiral", turns = 1, f = function(t)
    local r = 0.16 + 0.84 * (0.5 - 0.5 * cos(2 * pi * t))
    local a = 2 * pi * 4 * t
    return CX + RX * r * cos(a), CY + RY * r * sin(a)
  end },
  -- down the sheet from side to side, and up again between
  { name = "rows", turns = 1, f = function(t)
    return CX + RX * sin(2 * pi * 4 * t), CY - RY * cos(2 * pi * t)
  end },
  -- along the hem, where the cloth moves most, and back a little higher
  { name = "hem", turns = 2, f = function(t)
    local a = 4 * pi * t
    return CX + 7.3 * cos(a), 6.9 + 1.0 * sin(a)
  end },
}

local function clamp(x, a, b) return x < a and a or (x > b and b or x) end

-- four points about x, and what each is worth
local function around(x, n)
  x = clamp(x, 1, n)
  local i = math.min(floor(x), n - 1)
  local f = x - i
  local f2, f3 = f * f, f * f * f
  return i, {
    0.5 * (-f + 2 * f2 - f3), 0.5 * (2 - 5 * f2 + 3 * f3),
    0.5 * (f + 4 * f2 - 3 * f3), 0.5 * (-f2 + f3),
  }
end

-- every path, ready to read: x, y of each place, and its points and weights
for _, p in ipairs(Path.LIST) do
  p.x, p.y, p.from, p.k, p.w = {}, {}, {}, {}, {}
  for n = 1, N do
    local x, y = p.f((n - 1) / N)
    p.x[n], p.y[n] = clamp(x, 1, W), clamp(y, 1, H)
    local i, wx = around(x, W)
    local j, wy = around(y, H)
    local sum = {}
    for b = 1, 4 do
      for a = 1, 4 do
        local q = wx[a] * wy[b]
        -- past an edge, the edge
        local k = clamp(j + b - 2, 1, H) * P + clamp(i + a - 2, 1, W) + 1
        if abs(q) > 1e-4 then sum[k] = (sum[k] or 0) + q end
      end
    end
    p.from[n] = #p.k + 1
    for k, q in pairs(sum) do p.k[#p.k + 1], p.w[#p.w + 1] = k, q end
  end
  p.from[N + 1] = #p.k + 1
end

-- the wave: the cloth's heights `z` along the path, its mean taken off; and
-- how large it is (root mean square)
function Path.read(p, z, out)
  local from, k, w = p.from, p.k, p.w
  local sum = 0
  for n = 1, N do
    local s = 0
    for c = from[n], from[n + 1] - 1 do s = s + w[c] * z[k[c]] end
    out[n] = s
    sum = sum + s
  end
  local mean, e = sum / N, 0
  for n = 1, N do
    local s = out[n] - mean
    out[n] = s
    e = e + s * s
  end
  return (e / N) ^ 0.5
end

-- the first `n` harmonics of a wave, as amplitudes
local C, S = {}, {}
for i = 0, N - 1 do C[i], S[i] = cos(2 * pi * i / N), sin(2 * pi * i / N) end
function Path.spectrum(wave, n, out)
  for h = 1, n do
    local a, b, i = 0, 0, 0
    for k = 1, N do
      local q = wave[k]
      a, b = a + q * C[i], b + q * S[i]
      i = (i + h) % N
    end
    out[h] = (a * a + b * b) ^ 0.5 * 2 / N
  end
  return out
end

return Path
