-- the cloth: 16 x 8 masses and springs, hung from 16 pegs.
--
-- What is solved is how far each point stands out of the plane of the hung
-- sheet (z, in steps of the lattice), as in the finite element models of
-- scanned synthesis: springs to the neighbours, a spring to the place where
-- the point hangs at rest, a little bending, two kinds of damping. All of it
-- slow: the lowest mode is the "speed", in Hz, and nothing is let go faster
-- than 14 Hz, so the shapes can be told thirty or forty times a second.
--
-- A second, simpler motion is the drop: where a peg is off, the top edge
-- sags between the pegs left, a free corner hangs, and with no peg at all the
-- sheet falls to the ground. A sag has slack, and the slack is folds: they
-- are the rest shape of the springs, so a sheet with a peg off is never
-- quite flat, and never quite silent.

local Cloth = {}

local W, H = 16, 8
local N = W * H
local P = W + 2                    -- a row of the padded arrays
local pi, sin, cos, sqrt, exp, abs = math.pi, math.sin, math.cos, math.sqrt, math.exp, math.abs
local max, min = math.max, math.min

Cloth.W, Cloth.H, Cloth.N, Cloth.P = W, H, N, P
Cloth.FLOOR = 8.3                  -- the ground, in steps under the line
Cloth.LIMIT = 14                   -- the fastest mode let go (Hz)
Cloth.STEP = 1 / 120               -- a step of the solver (s)
local ZMAX = 6

-- What each is made of. across, along: how much of the tension goes each
-- way. bend: stiffness of a fold. rub: friction inside the cloth, it takes
-- the small folds first. wind: how well it catches the wind. loose: how
-- much its stiffness is moved from the one asked for (0..1). ring: how long
-- it moves, against cotton.
Cloth.FABRICS = {
  { name = "silk",   across = 0.8, along = 1.0, bend = 0.00, rub = 0.012, wind = 1.5, loose = -0.12, ring = 1.2 },
  { name = "cotton", across = 1.0, along = 1.0, bend = 0.04, rub = 0.030, wind = 1.0, loose = 0,     ring = 1.0 },
  { name = "canvas", across = 1.0, along = 1.2, bend = 0.50, rub = 0.090, wind = 0.6, loose = 0.15,  ring = 0.7 },
  { name = "rubber", across = 1.6, along = 1.6, bend = 0.02, rub = 0.004, wind = 0.6, loose = 0.10,  ring = 2.5 },
  { name = "chain",  across = 0.0, along = 1.6, bend = 0.00, rub = 0.010, wind = 0.9, loose = 0,     ring = 1.6 },
}

local function at(i, j) return j * P + i + 1 end        -- i 1..16, j 1..8
Cloth.at = at

-- the state
local z = {}                       -- [padded] out of the plane
local rest = {}                    -- [padded] where each point hangs at rest
local u, v = {}, {}                -- [padded] z from there, and its speed
local lap, old = {}, {}            -- [padded] the curvature of u, the one before
local push = {}                    -- [padded] the wind's force
local drop, dv, dto = {}, {}, {}   -- [1..16] the top edge: its drop, its speed, its place
local side = {}                    -- [1..16] which way a free corner leans
local peg = {}                     -- [1..16] on
local down = 0                     -- 0 hung, 1 on the ground
local holds = {}                   -- [key] a finger: { i, j, z, wide }
Cloth.z, Cloth.v, Cloth.drop, Cloth.peg, Cloth.holds = z, v, drop, peg, holds
Cloth.rest, Cloth.u = rest, u

-- what it is made of now
local fab = Cloth.FABRICS[2]
local stiff, speed, ring, wind, from, gusts = 0.4, 0.7, 4, 0.3, 0, 0.5
local S, C, Tx, B, d0, d1 = 1, 1, 1, 0, 1, 0.1
local Ty = {}                      -- [j] between the rows j and j + 1
local tau = 0                      -- the cloth's own time, in periods of its lowest mode
local gust = 1
local g1, g2 = 0, 0

function Cloth.tune()
  -- how far a push is felt, in steps: the square root of tension over the
  -- spring to rest. Small: each point on its own, many little folds. Large:
  -- the sheet moves as one.
  local s = max(0, min(1, stiff + fab.loose))
  local reach = 0.55 * (9 / 0.55) ^ s
  local T = reach * reach
  local function lowest(q)
    -- Rayleigh's quotient, with the shape of the lowest mode of a sheet
    -- pegged all along
    local num, den = 0, 0
    for j = 2, H do
      local a, b = sin(pi / 2 * (j - 2) / 7.5), sin(pi / 2 * (j - 1) / 7.5)
      local w = fab.along * (1.25 - 0.5 * (j - 1) / (H - 1))
      num = num + q * T * w * (b - a) ^ 2
      den = den + b * b
    end
    return 1 + num / den
  end
  local top = T * 4 * (fab.across + 1.25 * fab.along) + 64 * fab.bend * T
  local q = 1
  local lim = (2 * pi * Cloth.LIMIT) ^ 2
  for _ = 1, 4 do
    S = (2 * pi * speed) ^ 2 / lowest(q)
    if S * (1 + q * top) > lim then q = max(0, (lim / S - 1) / top) end
  end
  S = (2 * pi * speed) ^ 2 / lowest(q)
  C = S
  Tx = S * q * T * fab.across
  B = S * q * T * fab.bend
  for j = 1, H - 1 do Ty[j] = S * q * T * fab.along * (1.25 - 0.5 * (j - 1) / (H - 1)) end
  -- 60 dB of the amplitude in `ring` seconds
  -- (never so much that it only creeps back)
  d0 = min(2 * 6.9078 / max(0.05, ring * fab.ring), 1.4 * 2 * pi * speed)
  -- the stiffer, the sooner the small folds go, at the cloth's own pace
  d1 = (fab.rub * (1 + 5 * s) + 0.25 * (1 - q) * s) * 2 * pi * max(speed, 0.25)
  d1 = min(d1, 0.06 / Cloth.STEP)
  Cloth.top_hz = sqrt(S * (1 + q * top)) / (2 * pi)
  Cloth.reach = reach * sqrt(q)
  Cloth.retuned = true
end

function Cloth.set(o)
  if o.fabric then fab = Cloth.FABRICS[o.fabric] or fab end
  stiff, speed, ring = o.stiff or stiff, o.speed or speed, o.ring or ring
  wind, from, gusts = o.wind or wind, o.from or from, o.gusts or gusts
  Cloth.tune()
end

-- ------------------------------------------------------------------------
-- the pegs

local heap = {}                    -- [padded] the folds of a sheet on the ground
do
  -- a few waves across one another: a heap, always the same one
  local ws = { { 0.95, 0.5, 0.3 }, { -0.62, 1.1, 1.9 }, { 1.7, -0.7, 4.1 }, { 0.4, 1.9, 0.8 } }
  for j = 1, H do
    for i = 1, W do
      local s = 0
      for k, w in ipairs(ws) do s = s + sin(w[1] * i + w[2] * j + w[3]) / (0.8 + 0.4 * k) end
      heap[at(i, j)] = 0.55 * s
    end
  end
end

-- where the top edge goes with these pegs, and how the slack folds
local function hang()
  local first, last
  for i = 1, W do
    if peg[i] then first = first or i; last = i end
  end
  Cloth.hung = first ~= nil
  for i = 1, W do side[i] = 0 end
  if not first then
    for i = 1, W do dto[i] = Cloth.FLOOR end
  else
    local a = first
    for i = 1, W do
      if peg[i] then
        dto[i] = 0
        a = i
      elseif i < first then
        dto[i] = 0.55 * (first - i)
        side[i] = first - i
      elseif i > last then
        dto[i] = 0.55 * (i - last)
        side[i] = i - last
      else
        local b = i
        while not peg[b] do b = b + 1 end
        local span = b - a
        local x = (i - a) / span
        dto[i] = 1.15 * span * x * (1 - x)
      end
    end
  end
end

local function set_rest()
  -- a stiff cloth folds wide and shallow
  local deep = 0.95 / (1 + 0.28 * Cloth.reach)
  local long = 3.5 + 0.2 * Cloth.reach
  for i = 1, W do
    local D = drop[i]
    local up = min(1, max(0, (Cloth.FLOOR - D) / 3))
    local a = 1.6 * D / (1 + D) * deep * up
    for j = 1, H do
      local k = at(i, j)
      local f = 0
      if a > 0.001 then
        f = a * sin(2 * pi * ((j - 1) / long + side[i] / 6) + 0.5) * exp(-(j - 1) / 5)
      end
      rest[k] = f + down * heap[k]
    end
  end
end

-- a blow: every point within `r` steps gains speed, as if sent `amount` out
function Cloth.push(i, j, amount, r)
  -- the stiffer, the wider the part that goes with it
  r = (r or 1) * (0.8 + 0.25 * Cloth.reach)
  local w0 = sqrt(S) * amount * 2.2
  for jj = max(1, math.floor(j - 2 * r)), min(H, math.ceil(j + 2 * r)) do
    for ii = max(1, math.floor(i - 2 * r)), min(W, math.ceil(i + 2 * r)) do
      local d = ((ii - i) ^ 2 + (jj - j) ^ 2) / (r * r)
      local k = at(ii, jj)
      v[k] = v[k] + w0 * exp(-d)
    end
  end
end

function Cloth.set_peg(i, on)
  if peg[i] == on then return end
  peg[i] = on
  hang()
  -- it springs off, or is pulled back
  Cloth.push(i, on and 1 or 2, on and -0.8 or 0.9, 1.4)
end

function Cloth.pegs(on)
  for i = 1, W do
    if type(on) == "table" then peg[i] = on[i] and true or false else peg[i] = on end
  end
  hang()
  -- let go, the air gets under it; hoisted, it cracks like a sail
  for i = 2, W, 4 do Cloth.push(i, on and 3 or 6, (i % 8 == 2 and 1 or -1) * (on and 1.6 or 1.2), 1.8) end
end

-- at once, without a fall (a state read again)
function Cloth.settle()
  hang()
  for i = 1, W do drop[i], dv[i] = dto[i], 0 end
  down = Cloth.hung and 0 or 1
  set_rest()
  for k = 1, P * (H + 2) do z[k], u[k], v[k] = rest[k], 0, 0 end
end

function Cloth.flat()
  for k = 1, P * (H + 2) do
    z[k], u[k], v[k], lap[k], old[k], rest[k], push[k] = 0, 0, 0, 0, 0, 0, 0
  end
  for i = 1, W do drop[i], dv[i], dto[i], peg[i], side[i] = 0, 0, 0, true, 0 end
  for k in pairs(holds) do holds[k] = nil end
  down, tau, gust = 0, 0, 1
  hang()
end

-- ------------------------------------------------------------------------
-- the wind: waves running over the sheet the way it blows, long and short
-- ones as strong, the faster the stronger, under gusts; and a steady lean, as
-- a sail has. Which of them it follows is the cloth's affair: a loose one
-- takes the short ones too and is covered with small folds, a stiff one only
-- feels the long ones.

-- each wave: its folds (radians a step), its pace against the lowest mode,
-- how far off the wind's own way it runs
local WAVES = {
  { 0.38, 0.90, -0.5 }, { 0.72, 1.15, 0.35 }, { 1.25, 1.35, -0.2 }, { 2.0, 1.5, 0.6 },
}

local ca, sa = {}, {}
local function blow(dt)
  local w = wind * fab.wind
  if w <= 0.0005 then
    for k = 1, P * (H + 2) do push[k] = 0 end
    Cloth.gust = 0
    return
  end
  -- gusts: noise that wanders, one slow and one quicker
  local rate = dt * speed
  g1 = g1 + (math.random() - 0.5) * 2.4 * sqrt(rate) - g1 * rate * 1.2
  g2 = g2 + (math.random() - 0.5) * 3.6 * sqrt(rate) - g2 * rate * 4
  local target = max(0, 1 + gusts * 1.6 * (g1 + 0.6 * g2))
  gust = gust + (target - gust) * min(1, rate * 6)
  Cloth.gust = gust
  -- a stiff sheet is as large a sail, though it bends less; one on the
  -- ground is out of the wind
  local A = C * w * gust * (1 + 0.2 * Cloth.reach) * (1 - 0.6 * down)
  local a = from / 180 * pi
  local ux, uy = cos(a), -sin(a)
  for k = 1, P * (H + 2) do push[k] = 0 end
  for n, q in ipairs(WAVES) do
    local t = q[3]
    local kx, ky = q[1] * (ux * cos(t) - uy * sin(t)), q[1] * (uy * cos(t) + ux * sin(t))
    local ph = 2 * pi * tau * q[2] * (0.7 + 0.8 * w) + n * 1.7
    for i = 1, W do ca[i], sa[i] = cos(kx * i - ph), sin(kx * i - ph) end
    for j = 1, H do
      local cj, sj = cos(ky * j), sin(ky * j)
      local amp = A * (0.45 + 0.55 * (j - 1) / (H - 1))
      local k = j * P + 1
      for i = 1, W do
        push[k + i] = push[k + i] + amp * (sa[i] * cj + ca[i] * sj)
      end
    end
  end
  local lean = A * 0.35
  for j = 1, H do
    local k = j * P + 1
    for i = 1, W do push[k + i] = push[k + i] + lean end
  end
end

-- ------------------------------------------------------------------------
-- one step

local function edges(t)
  -- free edges: a point beyond the edge stands where the edge does
  for j = 1, H do
    local k = j * P + 1
    t[k], t[k + W + 1] = t[k + 1], t[k + W]
  end
  for i = 1, P do t[i], t[(H + 1) * P + i] = t[P + i], t[H * P + i] end
end

local function step(h)
  edges(u)
  for k = P + 1, (H + 1) * P do old[k] = lap[k] end
  for j = 1, H do
    for k = j * P + 2, j * P + W + 1 do
      lap[k] = u[k - 1] + u[k + 1] + u[k - P] + u[k + P] - 4 * u[k]
    end
  end
  local bend = B > 0
  if bend then edges(lap) end
  local keep = 1 / (1 + h * (d0 + down * 6))
  for j = 1, H do
    local tu, td = Ty[j - 1] or 0, Ty[j] or 0
    local k0 = j * P + 1
    for i = 1, W do
      if j > 1 or not peg[i] then
        local k = k0 + i
        local uk = u[k]
        local a = Tx * (u[k - 1] + u[k + 1] - 2 * uk) + tu * (u[k - P] - uk)
          + td * (u[k + P] - uk) - C * uk * (1 + 0.12 * uk * uk) + push[k]
        if bend then a = a - B * (lap[k - 1] + lap[k + 1] + lap[k - P] + lap[k + P] - 4 * lap[k]) end
        -- (cloth does not stretch: the further out, the harder it pulls back)
        -- the friction inside: what the curvature changed by since the last step
        v[k] = (v[k] + h * a + d1 * (lap[k] - old[k])) * keep
      end
    end
  end
  -- every speed first, then every place: what keeps it stable
  for j = 1, H do
    for k = j * P + 2, j * P + W + 1 do
      local uk = u[k] + h * v[k]
      if uk > ZMAX then uk, v[k] = ZMAX, 0 elseif uk < -ZMAX then uk, v[k] = -ZMAX, 0 end
      u[k] = uk
    end
  end
  for i = 1, W do
    if peg[i] then
      local k = P + 1 + i
      -- pinned (drawn back in a moment after a fall, not at once)
      u[k], v[k] = u[k] * 0.8, 0
    end
  end
  -- fingers: the point goes where the finger is; a whole hand takes the
  -- points around it as well
  for _, f in pairs(holds) do
    f.w = min(1, (f.w or 0) + h * 12)
    local r = f.wide and 1 or 0
    for j = max(1, f.j - r), min(H, f.j + r) do
      for i = max(1, f.i - r), min(W, f.i + r) do
        if j > 1 or not peg[i] then
          local k = at(i, j)
          local w = 0.5 * f.w * ((i == f.i and j == f.j) and 1 or 0.35)
          u[k] = u[k] + (f.z - rest[k] - u[k]) * w
          v[k] = v[k] * (1 - w)
        end
      end
    end
  end
end

-- `dt` seconds on (a frame's worth)
function Cloth.advance(dt)
  tau = tau + dt * speed
  blow(dt)
  -- the top edge: falls freely, hangs like a spring
  local pace = 2 * pi * max(0.5, min(2.2, speed * 1.6))
  local moving = false
  local h = dt / 2
  for i = 1, W do
    for _ = 1, 2 do
      local a
      if Cloth.hung then a = pace * pace * (dto[i] - drop[i]) - 0.7 * pace * dv[i]
      else a = 14 * (1 + 0.16 * sin(i * 0.42 + 0.4)) - 1.6 * dv[i] end
      dv[i] = dv[i] + h * a
      drop[i] = drop[i] + h * dv[i]
      if drop[i] > Cloth.FLOOR then drop[i], dv[i] = Cloth.FLOOR, 0 end
      if peg[i] and drop[i] < 0 and dv[i] < 0 then dv[i] = dv[i] * 0.5 end
    end
    if abs(dv[i]) > 0.001 then moving = true end
  end
  if Cloth.retuned then moving, Cloth.retuned = true, false end
  if not Cloth.hung then
    local low = 0
    for i = 1, W do low = low + drop[i] end
    local t = max(0, low / W / Cloth.FLOOR * 2 - 1)
    if t > down then down = t end
    set_rest()
  elseif down > 0 then
    down = max(0, down - dt * 1.5)
    set_rest()
  elseif moving then set_rest() end
  local n = max(1, min(6, math.floor(dt / Cloth.STEP + 0.5)))
  for _ = 1, n do step(dt / n) end
  for k = P + 1, P * (H + 1) do z[k] = u[k] + rest[k] end
end

function Cloth.ground() return down end

-- how much it moves: the root mean square of z's speed, in steps a second
function Cloth.motion()
  local s = 0
  for j = 1, H do
    for k = j * P + 2, j * P + W + 1 do s = s + v[k] * v[k] end
  end
  return sqrt(s / N)
end

Cloth.flat()
Cloth.tune()

return Cloth
