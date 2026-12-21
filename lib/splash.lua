-- the opening: the sheet lies on the ground, is hoisted, and cracks in the
-- wind with the title printed on it. It is the script's own sheet: when the
-- ink has gone, it is already there to play.

local Title = include("lib/title")

local S = {}

S.DUR = 3.2

local cloth, done

function S.start(c, sheet)
  cloth, done = c, {}
  -- one cell of the letters for each patch of the sheet
  sheet.print(Title.cell_list("drap", 1), 4, 1)
  for i = 1, cloth.W do cloth.peg[i] = false end
  cloth.settle()
end

-- how dark the title is
function S.ink(t)
  if t < S.DUR - 0.5 then return 1 end
  return math.max(0, (S.DUR - t) / 0.5)
end

local function once(name, t, at, f)
  if t >= at and not done[name] then
    done[name] = true
    f()
  end
end

-- what happens to the sheet at t
function S.advance(t)
  once("up", t, 0.3, function() cloth.pegs(true) end)
  once("one", t, 1.15, function() cloth.push(3, 7, 2.2, 1.3) end)
  once("two", t, 1.75, function() cloth.push(14, 7, -2.2, 1.3) end)
  once("three", t, 2.4, function() cloth.push(8, 8, 1.8, 1.5) end)
end

-- under it, once it hangs
function S.caption(t)
  if t < 1.5 then return end
  local l = math.floor(9 * math.min(1, (t - 1.5) / 0.4, (S.DUR - t) / 0.4))
  if l < 1 then return end
  screen.level(l)
  screen.move(125, 62)
  screen.text_right("its folds are the sound")
end

return S
