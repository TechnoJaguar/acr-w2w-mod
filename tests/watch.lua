-- The stopwatch of watch.lua: what it says of a standstill, of a slow part of the mod, and that an even picture says nothing.
package.path = arg[1] .. "/?.lua;" .. package.path
local bad = 0; local function is(good, what) print((good and "ok   " or "FAIL ") .. "watch: " .. what); if not good then bad = bad + 1 end end
local W, said; local t, g
local function new() package.loaded.watch = nil; W = require("watch"); said = {}; W.log = function(s) said[#said + 1] = s end; t = 10; g = 100 end
local function pic(d, clock, racing, work) t = t + d; g = g + clock; local skip = W.start(t, g, racing ~= false); if work and not skip then work() end; t = t + 0.002; W.stop(t, racing ~= false); return skip end
new(); local skips = 0; for i = 1, 300 do if pic(0.014, 0.016) then skips = skips + 1 end end; is(#said == 0 and skips == 0, "60 pictures a second say nothing")
pic(0.014, 0.016, true, function() W.did("sound of a hit") end); is(pic(1.3, 0.016) == true, "after a standstill one picture is left out"); is(pic(0.014, 1.302) == false, "and only one")
is(#said == 1 and said[1]:find("stood still for 1300 ms", 1, true) and said[1]:find("went on by 16 ms, and by 1302 ms one picture later", 1, true) and said[1]:find("just before: sound of a hit", 1, true), "how long, what the clock did, and what was just before"); if #said ~= 1 then print(table.concat(said, "\n")) end
for i = 1, 100 do pic(0.014, 0.016) end; pic(0.014, 0.016, true, function() W.did("damage of player 3"); W.took("cars", 0.08); W.took("hud", 0.001); t = t + 0.09 end); is(#said == 2 and said[2]:find("the mod took 92 ms for one picture: cars 80 ms; in it: damage of player 3", 1, true), "a slow part of the mod is named"); print("     " .. tostring(said[2]))
new(); skips = 0; for i = 1, 200 do if pic(0.12, 0.122) then skips = skips + 1 end end; is(skips <= 1 and #said <= 1, "8 pictures a second are slow, not a standstill")
new(); for i = 1, 50 do pic(0.014, 0.016, false) end; is(not pic(2, 2, false) and #said == 0, "in a menu nothing is said")
new(); for i = 1, 50 do pic(0.014, 0.016) end; for i = 1, 4 do pic(0.3, 0.016); pic(0.014, 0.302) end; is(#said == 1, "one line a second at most")
assert(bad == 0, bad .. " failed")
