-- When a mark and a name are to be seen over a car, and that names never lie over each other.
StaticFindObject = function() return nil end; package.path = arg[1] .. "/?.lua;" .. package.path; local T = require("tags")
local function is(far, since, mode, mark, name, what) local m, n = T.much(far, since, mode); assert(math.abs(m - mark) < 0.01 and math.abs(n - name) < 0.01, what .. ": " .. m .. " " .. n) end
is(800, 0, "smart", 0, 0, "nothing over a car close by"); is(800, 0, "names", 0, 0, "not even if names are always on"); is(5000, 0, "smart", 1, 1, "the name when it comes into view"); is(5000, 5, "smart", 1, 0, "then only the mark")
is(5000, 500, "names", 1, 1, "always"); is(5000, 0, "off", 0, 0, "off"); is(90000, 0, "names", 0, 0, "too far"); is(2250, 9, "smart", 0.5, 0, "fades when it comes closer")
math.randomseed(3); for _ = 1, 2000 do local l = {}; for i = 1, 3 do l[i] = { x = math.random(0, 400), y = math.random(0, 60), wide = math.random(12, 180) } end; T.apart(l)
    for i = 1, 3 do for j = 1, i - 1 do local a, b = l[i], l[j]; assert(math.abs(a.x - b.x) >= (a.wide + b.wide) / 2 or math.abs(a.y - b.y) >= 21.9, "two names over each other") end end end
-- nine others: the five nearest that are in the picture have a mark, and with fewer everybody
do local O = {}; O.__index = function(_, k) return O[k] or function() end end; O.IsValid = function() return true end; local function make() return setmetatable({ Font = {} }, O) end; function FText(s) return s end
    O.AddChildToCanvas = function(_, w) local s = setmetatable({}, O); w.slot = s; s.SetPosition = function(_, p) s.p = p end; return s end; O.SetVisibility = function(w, v) w.v = v end
    StaticFindObject = function() return { GetViewportScale = function() return 1 end, GetViewportSize = function() return { X = 1920, Y = 1080 } end } end; package.loaded.tags = nil; T = require("tags"); local t = T.build(make(), make(), make, nil); local asked = 0
    local pc = { ProjectWorldLocationToScreen = function(_, p, at) asked = asked + 1; at.X = p.X; at.Y = 500; return p.X > 0 end }; local all = {}; for i = 1, 9 do all[i] = { id = i, slot = i, name = "P" .. i, pos = { X = i == 2 and -5 or i * 100, Y = 0, Z = 0 }, pivot = true, p = {}, far = 4000 + (i * 7 % 10) * 1000, state = { flags = 0 }, actor = {} } end
    local function marked() local r = {}; for _, g in ipairs(t) do if g.mark.v == 3 then r[#r + 1] = math.floor((g.s_mark.p.X + 3.5) / 100 + 0.5) end end; table.sort(r); return table.concat(r, " ") end
    for i = 1, 5 do T.show(t, all, pc, 10 + i * 0.016, "smart", {}, function() return false end) end; local m = marked(); assert(m == "3 5 6 8 9", "marked: " .. m) -- the nearest in turn are 3, 6, 9, 2, 5 and 8; 2 is behind you
    for i = 4, 9 do all[i] = nil end; T.show(t, all, pc, 11, "smart", {}, function() return false end); assert(marked() == "1 3", "marked: " .. marked()) end
print("ok   tags: marks and names, and of many cars the nearest")
