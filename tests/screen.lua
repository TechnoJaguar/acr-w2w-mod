-- On three monitors the lists are on the middle one; on a single screen they are where they always were.
package.path = arg[1] .. "/?.lua;" .. package.path; local S = require("screen"); local bad = false
local function is(c, what) print((c and "ok   " or "FAIL ") .. "screen: " .. what); if not c then bad = true end end
local function near(a, b) return math.abs(a - b) < 1 end
for _, q in ipairs({ { 1920, 1080 }, { 2560, 1600 }, { 1280, 1024 }, { 3440, 1440 }, { 3840, 1600 }, { 5120, 1440 }, { 3840, 1080 }, { 3840, 2160 }, { 0, 0 } }) do is(S.side(q[1], q[2]) == 0, q[1] .. " x " .. q[2] .. " is one screen") end
for _, q in ipairs({ { 5760, 1080, 1920 }, { 7680, 1440, 2560 }, { 11520, 2160, 3840 }, { 10320, 1440, 3440 }, { 7680, 1080, 2560 }, { 5760, 1200, 1920 }, { 3840, 1024, 1280 }, { 15360, 1440, 5120 } }) do is(near(S.side(q[1], q[2]), q[3]), q[1] .. " x " .. q[2] .. ": the middle one begins at " .. q[3]) end
is(near(S.side(6000, 1080), 2040) and near(S.side(7880, 1440), 2660), "with bezel correction the middle monitor keeps its own width"); is(S.side(nil, nil) == 0, "no size known: as on one screen")

-- All three lists on a made-up game: where each edge of each box comes to lie, in pixels.
local view, offsets, scale = { X = 5760, Y = 1080 }, {}, 1; local clock = 0; os.clock = function() return clock end
package.preload.UEHelpers = function() return { GetWorld = function() return {} end } end
local O = {}; O.__index = function(_, k) return O[k] or function() end end
function StaticFindObject(s) if s:find("WidgetLayoutLibrary") then return { GetViewportSize = function() return view end, GetViewportScale = function() return scale end } end; return setmetatable({}, O) end
function FText(s) return s end
O.IsValid = function() return true end; local boxes, layer
local function make(class) local o = setmetatable({ Font = {}, class = class }, O); return o end
O.AddChildToCanvas = function(self, child) local s = setmetatable({ on = self }, O); s.SetAnchors = function(_, a) s.a = a end; s.SetPosition = function(_, p) s.p = p end; s.SetSize = function(_, p) s.size = p end; s.SetOffsets = function(_, o) s.o = o; offsets[#offsets + 1] = o end; if child.class == "CanvasPanel" then layer = s; layer.child = child else boxes[#boxes + 1] = s end; return s end
local t = { make = make, rgb = function() return {} end, instance = function() return make("i") end, font = "f" }
local function span() local lo, hi = 1e9, -1e9; for _, s in ipairs(boxes) do assert(s.on == layer.child, "a box that isn't in the layer"); local w = view.X / scale - layer.o.Left - layer.o.Right; local x = layer.o.Left + w * s.a.Minimum.X + s.p.X; lo = math.min(lo, x); hi = math.max(hi, x + s.size.X) end; return lo * scale, hi * scale end
local logs = {}; S.log = function(s) logs[#logs + 1] = s end
local K, C = require("kick"), require("cars"); local who = { { id = 1, name = "Bor", stage = "" } }
boxes = {}; K.step(t, who, true, nil, 1); local a, b = span(); is(a == 1960 and b == 2400, "REMOVE A PLAYER: at the left of the middle monitor"); is(#logs == 1 and logs[1]:find("5760 x 1080") and logs[1]:find("three monitors") and logs[1]:find("1920 to 3840"), "the log says which screen was found")
view = { X = 1920, Y = 1080 }; clock = 0.5; K.step(t, who, true, nil, 1); is(layer.o.Left == 1920, "the size is looked at once a second"); clock = 2; K.step(t, who, true, nil, 2); a, b = span(); is(a == 40 and b == 480 and #logs == 2 and logs[2]:find("one monitor"), "triple screen switched off: back where it always was")
local n = #offsets; clock = 9; K.step(t, who, true, nil, 3); is(#offsets == n and #logs == 2, "nothing is moved or said while nothing changes")
view = { X = 11520, Y = 2160 }; scale = 2; boxes = {}; clock = 20; C.step(t, who, {}, false, true); a, b = span(); is(a >= 3840 and b == 7680 - 80, "the cars: at the right of the middle monitor, in 4K too")

view = { X = 6001.5, Y = 1081 }; scale = 1; boxes = {}; clock = 25; K.h = nil; K.step(t, who, true, nil, 9); a = span(); is(near(a, (6001.5 - 1081 * 16 / 9) / 2 + 40), "a size that isn't a round number")
local e = { IsValid = function() return true end, GetCameraLocation = function() return { X = 0, Y = 0, Z = 0 } end, GetCameraRotation = function() return { Yaw = 10 } end, GetFOVAngle = function() return 120 end }
logs = {}; local pc = { PlayerCameraManager = e, ProjectWorldLocationToScreen = function(_, p, at) at.X = 3000.4 + p.Y; return true end }; S.view(pc); S.view(pc); is(#logs == 1 and logs[1]:find("view angle 120.0") and logs[1]:find("0 deg at"), "the log says once where the game sees things")

-- The very lines of main.lua that build the display in a race.
local f = assert(io.open(arg[1] .. "/main.lua", "rb")); local src = f:read("a"); f:close(); local part = assert(src:match("\n(local function build_hud%(%).-\nend)\n"), "build_hud isn't where it was")
local marks_on; local env = setmetatable({ make = make, U = { GetGameInstance = function() end }, ok = function() return true end, rgb = t.rgb, FONT = "f", WHITE = 1, DARK = 1, RED = 1, GREY = 1, COLOUR = {}, log = S.log, names = { build = function(_, page) marks_on = page; return {} end } }, { __index = _G })
local build = assert(load(part .. "\nreturn build_hud", "hud", "t", env))(); view = { X = 5760, Y = 1080 }; scale = 1; boxes = {}; clock = 30; local h = build(); a, b = span()
is(a >= 1920 and b == 3840 - 40, "places, gaps and ping: at the right of the middle monitor"); is(marks_on ~= layer.child and marks_on == layer.on, "the marks over the cars stay with the cars"); view = { X = 2560, Y = 1440 }; scale = 4 / 3; clock = 40; h.fit(); a, b = span(); is(near(b, 2560 - 40 * scale), "and on a single screen at its right edge")
os.exit(bad and 1 or 0)
