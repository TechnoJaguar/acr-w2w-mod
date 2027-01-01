-- trail.lua: after a crash the next start knows at which step it was, after a proper end it says nothing.
package.path = arg[1] .. "/?.lua;" .. package.path
local bad = 0; local function is(good, what) print((good and "ok   " or "FAIL ") .. "trail: " .. what); if not good then bad = bad + 1 end end
local path = os.tmpname(); local function new() package.loaded.trail = nil; return require("trail") end -- a new game, the old one's file still open: as after a crash
local T = new(); is(T.open(path) == nil, "the first start says nothing"); T.enter(); T.mark("far away"); T.leave(); T = new(); is(T.open(path) == nil, "nor after a proper picture")
T.enter(); T.mark("not told"); T = new(); is(T.open(path) == "start of a picture", "a crash in a plain picture is told, without its step")
T.car(os.clock()); T.mark("outside"); T.enter(); T.mark("a long step"); T.mark("shape"); T = new(); is(T.open(path) == "shape", "with a new car the last step is told, and nothing is left of a longer one")
T.car(os.clock()); T.enter(); T.mark(("x"):rep(200)); T = new(); is(T.open(path) == ("x"):rep(60), "a long one is cut"); is(T.open(path) == nil, "and it is told once")
local t = os.clock(); for i = 1, 20000 do T.enter(); T.leave() end; print(string.format("     %.1f us per picture", (os.clock() - t) / 20000 * 1e6))
T = new(); is(T.open("/no/such/folder/trail.txt") == nil and pcall(T.enter) and pcall(T.leave), "without a file it does nothing")
os.remove(path); assert(bad == 0, bad .. " failed")
