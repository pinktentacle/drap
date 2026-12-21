-- the picture of the sheet, computed point by point into an image of
-- 128 x 64 levels, then put on the screen at once.
--
-- The sheet hangs from a line seen at an angle, its left side nearer. Each
-- of its points is where the cloth says: out of its plane by z, and as cloth
-- does not stretch, a fold draws its sides in and its hem up. The light
-- comes from the upper left, low over the sheet, so that each slope is seen.

local Sheet = {}

local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min
local sin, cos, pi, exp = math.sin, math.cos, math.pi, math.exp
local char, concat, unpack = string.char, table.concat, table.unpack

local W, H, P = 16, 8, 18
local SW, SH = 128, 64

local img = {}                     -- [1..8192] levels, not yet whole numbers
for k = 1, SW * SH do img[k] = 0 end
Sheet.img = img

-- the camera: how far round, how far, and where the sheet falls
local YAW = 0.40
local DIST = 27
local F = 196
local RISE = 0.86                  -- the height of a row, against its width
local EYE = 3.7                    -- the eye's height, in rows under the line
local MX, MY = 60, 29
local CA, SA = cos(YAW), sin(YAW)

local function project(x, y, z)
  x = x - 8.5
  local d = F / (DIST - z * CA + x * SA)
  return MX + (x * CA + z * SA) * d, MY + (y - EYE) * RISE * d
end
Sheet.project = project

-- ------------------------------------------------------------------------
-- the mesh: two steps to each of the lattice's, 31 x 15

local U, V = 2 * W - 1, 2 * H - 1
Sheet.U, Sheet.V = U, V
local nx, ny, nz = {}, {}, {}      -- the lattice's points, in space
local mx, my, ml = {}, {}, {}      -- the mesh: on the screen, and its light
Sheet.mx, Sheet.my, Sheet.ml = mx, my, ml

-- what each cloth looks like. body: its light when flat; steep: how much a
-- slope changes it; gloss: how hard its highlights are; gaps: it is strands;
-- print(a, b): what is added to the light of a patch of the mesh
local LOOKS = {
  { body = 7.6, steep = 7.2, gloss = 2.8 },
  { body = 8.2, steep = 6.8, gloss = 0.6, print = function(a, b)
    if b == 12 or b == 10 then return -3.8 end
    return (a % 5 == 3 or b % 5 == 4) and -1.3 or 0
  end },
  { body = 6.8, steep = 5.6, gloss = 0.0, print = function(a, b) return (b % 2 == 0 and 0.7 or -0.7) + (a % 2 == 0 and 0.5 or -0.5) end },
  { body = 4.4, steep = 6.0, gloss = 6.0 },
  { body = 6.4, steep = 5.0, gloss = 1.6, gaps = true, print = function(_, b) return b % 2 == 0 and 2.0 or -2.0 end },
}

local prints = {}
for n, l in ipairs(LOOKS) do
  prints[n] = {}
  for b = 1, V - 1 do
    for a = 1, U - 1 do prints[n][(b - 1) * U + a] = l.print and l.print(a, b) or 0 end
  end
end

-- the lattice in space
local function place(cloth)
  local z, drop = cloth.z, cloth.drop
  local down = cloth.ground()
  local FL = cloth.FLOOR
  -- the top edge, from its first peg to its last: a free corner also comes in
  local first, last
  for i = 1, W do if cloth.peg[i] then first = first or i; last = i end end
  if not first then first, last = 8, 9 end
  local topx = {}
  for i = 1, W do topx[i] = i end
  for i = last + 1, W do
    local s = min(0.9, math.abs(drop[i] - drop[i - 1]))
    topx[i] = topx[i - 1] + sqrt(1 - s * s)
  end
  for i = first - 1, 1, -1 do
    local s = min(0.9, math.abs(drop[i] - drop[i + 1]))
    topx[i] = topx[i + 1] - sqrt(1 - s * s)
  end
  for j = 1, H do
    local k0 = j * P + 1
    local n0 = (j - 1) * W
    -- along the row, the width the folds take up
    local x, mean = 0, 0
    for i = 1, W do
      if i > 1 then
        local d = (z[k0 + i] - z[k0 + i - 1]) * 0.8
        x = x + sqrt(max(0.3, 1 - d * d))
      end
      nx[n0 + i] = x
      mean = mean + x
    end
    mean = mean / W
    local f = min(1, (j - 1) / 3)
    for i = 1, W do
      local k = n0 + i
      nx[k] = topx[i] + (8.5 + nx[k] - mean - i) * f
      local zz = z[k0 + i]
      nz[k] = zz
      local y
      if j == 1 then y = drop[i]
      else
        local d = (zz - z[k0 + i - P]) * 0.8
        y = ny[k - W] + sqrt(max(0.35, 1 - d * d)) * (1 - 0.05 * min(4, drop[i]))
      end
      ny[k] = y
    end
  end
  -- on the ground: what comes down piles up
  if drop[8] > 0.8 and (down > 0 or not cloth.hung) then
    for j = 1, H do
      for i = 1, W do
        local k = (j - 1) * W + i
        local over = ny[k] - (FL - 0.2)
        if over > 0 then
          local x = (i - 0.5) / W
          local pile = (sin(pi * x) ^ 0.6) * (1.5 + 0.35 * sin(x * 11 + 0.7) + 0.25 * sin(x * 23))
          local u = min(1, over / 7)
          ny[k] = FL - 0.2 - pile * (1 - u) * min(1, over / 2) - 0.22 * nz[k] * min(1, over)
          nz[k] = nz[k] * 0.9 + 3 * (u - 0.35) * min(1, over)
          nx[k] = nx[k] + 0.35 * sin(j * 1.7 + i * 0.4) * min(1, over)
        end
      end
    end
  end
end

-- one more point between each two, on a smooth curve
local function finer(src, dst)
  for j = 0, H - 1 do
    local s0, d0 = j * W, j * 2 * U
    for i = 1, W do dst[d0 + 2 * i - 1] = src[s0 + i] end
    for i = 1, W - 1 do
      local a, b = src[s0 + i], src[s0 + i + 1]
      local p, q = i > 1 and src[s0 + i - 1] or 2 * a - b, i < W - 1 and src[s0 + i + 2] or 2 * b - a
      dst[d0 + 2 * i] = (a + b) * 0.5625 - (p + q) * 0.0625
    end
  end
  for j = 1, H - 1 do
    local m = (2 * j - 1) * U
    for i = 1, U do
      local a, b = dst[m - U + i], dst[m + U + i]
      local p = j > 1 and dst[m - 3 * U + i] or 2 * a - b
      local q = j < H - 1 and dst[m + 3 * U + i] or 2 * b - a
      dst[m + i] = (a + b) * 0.5625 - (p + q) * 0.0625
    end
  end
end

local fx, fy, fz = {}, {}, {}

-- small gathers under the pegs: the cloth is a little wider than the line is
-- long. Seen, not heard.
local gather = {}
local function gathers(cloth)
  for b = 0, V - 1 do
    local f = exp(-b / 4.5)
    for a = 1, U do
      local i = (a + 1) // 2
      local here = a % 2 == 1 and cloth.peg[i]
      local near = cloth.peg[i] and cloth.peg[i + 1]
      gather[b * U + a] = here and 1.5 * f or (a % 2 == 0 and near and -1.3 * f or 0)
      if b == 0 and a % 2 == 0 and near then fy[a] = fy[a] + 0.16 end
    end
  end
end

local function build(cloth, look)
  place(cloth)
  finer(nx, fx)
  finer(ny, fy)
  finer(nz, fz)
  gathers(cloth)
  local gloss, body, steep = look.gloss, look.body, look.steep
  for b = 0, V - 1 do
    local r = b * U
    local up, dn = b > 0 and U or 0, b < V - 1 and U or 0
    local sy = (up > 0 and dn > 0) and 1 or 2
    for a = 1, U do
      local k = r + a
      local lf, rt = a > 1 and 1 or 0, a < U and 1 or 0
      local gx = (fz[k + rt] - fz[k - lf]) * ((lf + rt == 2) and 1 or 2)
      local gy = (fz[k + dn] - fz[k - up]) * sy
      -- (project(), written out)
      local x, z = fx[k] - 8.5, fz[k]
      local d = F / (DIST - z * CA + x * SA)
      mx[k], my[k] = MX + (x * CA + z * SA) * d, MY + (fy[k] - EYE) * RISE * d
      -- the slope toward the light, held back where it is steep; the hollows
      -- darker; the far side a little too
      local s = 1.0 * gx + 0.6 * gy
      local l = body + steep * s / sqrt(1 + 1.1 * s * s) + 0.8 * z - (a - 16) * 0.07
      if gloss > 0 and s > 0 then
        local h = s - 0.6
        l = l + gloss * exp(-9 * h * h)
      end
      ml[k] = l + gather[k]
    end
  end
end

-- ------------------------------------------------------------------------
-- filling: each patch of the mesh, a triangle pair, light run smoothly over it

local function tri(x1, y1, l1, x2, y2, l2, x3, y3, l3, add)
  if y2 < y1 then x1, y1, l1, x2, y2, l2 = x2, y2, l2, x1, y1, l1 end
  if y3 < y1 then x1, y1, l1, x3, y3, l3 = x3, y3, l3, x1, y1, l1 end
  if y3 < y2 then x2, y2, l2, x3, y3, l3 = x3, y3, l3, x2, y2, l2 end
  -- (x // 1 | 0 is floor(x), without a call: this runs for every line of every
  -- patch)
  local ya, yb = (y1 + 0.5) // 1 | 0, (y3 - 0.5) // 1 | 0
  if ya < 0 then ya = 0 end
  if yb > SH - 1 then yb = SH - 1 end
  if yb < ya then return end
  local long = 1 / (y3 - y1)
  local x31, l31 = (x3 - x1) * long, (l3 - l1) * long
  local ha, hb = y2 - y1, y3 - y2
  local xa, la = ha > 0 and (x2 - x1) / ha or 0, ha > 0 and (l2 - l1) / ha or 0
  local xb, lb = hb > 0 and (x3 - x2) / hb or 0, hb > 0 and (l3 - l2) / hb or 0
  for y = ya, yb do
    local t = y + 0.5 - y1
    local ax, al = x1 + x31 * t, l1 + l31 * t
    local bx, bl
    if t < ha then bx, bl = x1 + xa * t, l1 + la * t
    else t = t - ha; bx, bl = x2 + xb * t, l2 + lb * t end
    if bx < ax then ax, al, bx, bl = bx, bl, ax, al end
    local pa, pb = (ax + 0.5) // 1 | 0, (bx - 0.5) // 1 | 0
    if pa < 0 then pa = 0 end
    if pb > SW - 1 then pb = SW - 1 end
    if pb >= pa then
      local dl = bx > ax and (bl - al) / (bx - ax) or 0
      local l = al + (pa + 0.5 - ax) * dl + add
      local row = y * SW + 1
      for k = row + pa, row + pb do
        img[k] = l
        l = l + dl
      end
    end
  end
end

-- words printed on the sheet: each cell of their letters is a patch
local ink = {}
function Sheet.print(cells, a0, b0)
  for _, c in ipairs(cells) do ink[(b0 + c[2] - 1) * U + a0 + c[1]] = true end
end

local function fill(look, pr, inked)
  -- from the far side to the near one
  local skip = look.gaps
  for a = U - 1, 1, -1 do
    if not skip or a % 2 == 0 then
      for b = 0, V - 2 do
        local k = b * U + a
        local n = k + U
        local add = pr[k]
        if inked > 0 and ink[k] then add = add - 11 * inked end
        local x1, y1, x2, y2, x3, y3, x4, y4 = mx[k], my[k], mx[k + 1], my[k + 1], mx[n + 1], my[n + 1], mx[n], my[n]
        local l1, l3 = ml[k], ml[n + 1]
        tri(x1, y1, l1, x2, y2, ml[k + 1], x3, y3, l3, add)
        tri(x1, y1, l1, x4, y4, ml[n], x3, y3, l3, add)
      end
    end
  end
end

-- ------------------------------------------------------------------------
-- what is drawn over it

-- a line of the image; `f` changes a point's level
local function dot(x, y, l)
  x, y = floor(x), floor(y)
  if x >= 0 and x < SW and y >= 0 and y < SH then img[y * SW + x + 1] = l end
end
local function dim(x, y, d)
  x, y = floor(x), floor(y)
  if x >= 0 and x < SW and y >= 0 and y < SH then
    local k = y * SW + x + 1
    img[k] = max(0, img[k] - d)
  end
end
Sheet.dot = dot

-- where a place of the cloth is on the screen
local function on_screen(x, y)
  local a, b = 2 * (x - 1), 2 * (y - 1)
  local i, j = min(floor(a), U - 2), min(floor(b), V - 2)
  local f, g = a - i, b - j
  local k = j * U + i + 1
  local p, q, r, s = (1 - f) * (1 - g), f * (1 - g), (1 - f) * g, f * g
  return p * mx[k] + q * mx[k + 1] + r * mx[k + U] + s * mx[k + U + 1],
    p * my[k] + q * my[k + 1] + r * my[k + U] + s * my[k + U + 1]
end
Sheet.on_screen = on_screen

-- the thread: sewn into the cloth, a stitch over, a stitch under; a light
-- runs along it
local function thread(path, run, bright)
  local n = 128 // path.turns
  local px, py = on_screen(path.x[n], path.y[n])
  local count = 0
  local head = floor(run * n)
  for c = 1, n do
    local x, y = on_screen(path.x[c], path.y[c])
    local dx, dy = x - px, y - py
    local m = max(1, floor(max(math.abs(dx), math.abs(dy)) + 0.5))
    local behind = (head - c) % n
    local lit = behind < n * 0.2 and (1 - behind / (n * 0.2)) or 0
    for q = 1, m do
      local ax, ay = px + dx * q / m, py + dy * q / m
      count = count + 1
      if lit > 0 then
        dim(ax, ay + 1, 5 * lit)
        dot(ax, ay, bright + (15 - bright) * lit)
        if behind == 0 then dot(ax + 1, ay, 15); dot(ax, ay + 1, 15); dot(ax + 1, ay + 1, 15) end
      elseif count % 5 < 3 then
        dim(ax, ay + 1, 3)
        dot(ax, ay, bright)
      end
    end
    px, py = x, y
  end
end

local function rope(cloth)
  -- the line itself, behind the pegs, from one side of the screen to the other
  local x0, y0 = project(-6, -0.15, 0)
  local x1, y1 = project(24, -0.15, 0)
  for x = 0, SW - 1 do
    local y = y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    local k = floor(y) * SW + x + 1
    if y >= 0 then img[k] = max(img[k], 5) end
  end
  for i = 1, W do
    local x, y = project(i, -0.15, 0)
    local tall = 4.6 - i * 0.1
    if cloth.peg[i] and cloth.drop[i] < 0.6 then
      for q = -1, floor(tall) - 1 do dot(x, y + q, q < 1 and 15 or 12) end
      dim(x + 1, y + 1, 3)
      dim(x + 1, y + 2, 3)
    else
      dot(x, y, 9)
      dot(x, y + 1, 5)
    end
  end
end

-- its shadow on the ground, under the hem; fainter where the hem is high
local function shadow(cloth)
  local FL = cloth.FLOOR
  local lx, ly, lh
  for i = 1, U do
    local k = (V - 1) * U + i
    local h = 1 - min(0.8, max(0, (FL - fy[k]) * 0.14))
    local x, y = project(fx[k] + 0.5, FL + 0.15, fz[k] * 0.3 - 0.3)
    if lx and x > lx then
      for c = max(0, floor(lx)), min(SW - 1, floor(x)) do
        local t = (c - lx) / (x - lx)
        local cy, ch = ly + (y - ly) * t, lh + (h - lh) * t
        local from = min(1, (c - 8) / 14, (124 - c) / 14)
        for yy = max(0, floor(cy) - 4), min(SH - 1, floor(cy) + 4) do
          local q = (yy + 0.5 - cy) / 4.2
          if q * q < 1 then img[yy * SW + c + 1] = 2.9 * (1 - q * q) * ch * max(0, from) end
        end
      end
    end
    lx, ly, lh = x, y, h
  end
end

-- the whole picture into the image. o: fabric, path, run (0..1, where the
-- light of the thread is), thread (its level, 0: none), ink (0..1, the words
-- printed on it), dark (the row from which it goes into the dark, over six)
function Sheet.paint(cloth, o)
  for k = 1, SW * SH do img[k] = 0 end
  build(cloth, LOOKS[o.fabric])
  shadow(cloth)
  fill(LOOKS[o.fabric], prints[o.fabric], o.ink or 0)
  if (o.thread or 0) > 0 then thread(o.path, o.run or 0, o.thread) end
  rope(cloth)
  if o.dark then
    for y = o.dark, SH - 1 do
      local f = max(0, 1 - (y - o.dark + 1) / 6)
      for k = y * SW + 1, y * SW + SW do img[k] = img[k] * f end
    end
  end
end

local DARK = ("\0"):rep(SW)

-- the image as bytes, one a point, and on the screen. What is between two
-- levels is told by neighbours, in a pattern of two by two: no bands in the
-- smooth parts, and the grain of a weave.
local rows, bytes = {}, {}
function Sheet.bytes()
  for y = 0, SH - 1 do
    local r = y * SW
    local p, q = 0.2, 0.7
    if y % 2 == 1 then p, q = 0.95, 0.45 end
    local any = 0
    for x = 1, SW, 2 do
      local l, m = img[r + x], img[r + x + 1]
      any = any + l + m
      bytes[x] = l <= 0 and 0 or (l >= 15 and 15 or (l + p) // 1 | 0)
      bytes[x + 1] = m <= 0 and 0 or (m >= 15 and 15 or (m + q) // 1 | 0)
    end
    rows[y + 1] = any == 0 and DARK or char(unpack(bytes, 1, SW))
  end
  return concat(rows)
end

function Sheet.show() screen.poke(0, 0, SW, SH, Sheet.bytes()) end

return Sheet
